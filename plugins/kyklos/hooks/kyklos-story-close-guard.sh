#!/usr/bin/env bash
# kyklos-story-close-guard.sh (Kyklos) — PreToolUse(Bash). The POKA-YOKE that closes the hole where a GitLab issue
# is CLOSED via the RAW API (curl/python `state_event=close`, or `glab issue close`), BYPASSING the
# `story close` proof gate — so a story got marked Done with NO `## Proof` table ever produced or shown. The Stop-hook
# `story-proof-guard` only catches this RETROACTIVELY (at the next stop, after the close already happened, and only for
# the in-scope story); this guard stops the close BEFORE it happens.
#
# WHAT IT BLOCKS: a Bash command that closes ANY GitLab ISSUE by the raw API/CLI, unless the issue is a CONFORMING,
# PROVEN story (the required SSDLC sections in its body AND the CANONICAL Proof note — the
# `<!-- kyklos:story-proof -->`-marked note the ssdlc-story-proof gate reads, with NO UNPROVEN verdict; a bare table in a
# sibling note does not count), or it carries a non-development disposition/coordination label (the list is in the
# code below). The sanctioned path — `story close <id>` — runs the proof gate + renders the table itself, so it is
# NEVER blocked here.
#
# FAIL-OPEN only where the command is not a close it can identify (can't parse the command, no issue number). The
# project is the one the command names (the issue's address, or glab's repository flag -R / --repo / --repository in any
# position and form), else the configuration (KYKLOS_ISSUES_PROJECT, then STORY_GITLAB_PROJECT). A repository flag whose
# value cannot be read as a project path, or an issue number whose project nothing names, is refused as "cannot verify".
# A close it cannot VERIFY is refused: no GitLab access (no bridge read and no token setting, which the refusal names:
# STORY_GITLAB_TOKEN_ENV), a bridge that cannot read the issue, an empty answer or a missing GitLab API base. Disable with KYKLOS_STORY_CLOSE_GUARD=0. The only override is the
# user-applied proof-override label (lib/owner-labels.sh); there is no agent-touchable escape.
# Wired: PreToolUse, matcher Bash.
# [json-answer-required] Every answer this hook reads goes through the JSON reader; without it a check would exit 127
# and fall into a fail-open path, so the hook refuses by name instead (a broken install). [CySec] CWE-636
. "$(dirname "${BASH_SOURCE[0]}")/lib/json-escape.sh" 2>/dev/null || true   # kyklos_json_escape: the one escaper for text inside a JSON answer
. "$(dirname "${BASH_SOURCE[0]}")/lib/json-answer.sh" 2>/dev/null
if ! command -v json_test >/dev/null 2>&1; then
    printf '{"decision":"block","reason":"BLOCKED (%s): the JSON reader hooks/lib/json-answer.sh did not load (broken install), so this check cannot run. Reinstall or repin the kyklos plugin.%s"}\n' "$(basename "$0")" "$(. "$(dirname "${BASH_SOURCE[0]}")/lib/help-link.sh" 2>/dev/null && kyklos_help_json_suffix broken-install)"
    exit 0
fi
. "$(dirname "${BASH_SOURCE[0]}")/lib/help-link.sh" 2>/dev/null   # kyklos_help_*: the help line naming the troubleshooting guide's section
set +e -uo pipefail

# shellcheck source=lib/control-switch.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib/control-switch.sh" 2>/dev/null || true   # kyklos_control_off: the one control-switch reader
kyklos_control_off "${KYKLOS_STORY_CLOSE_GUARD:-}" && exit 0
INPUT="$(cat || true)"
# [CySec] CWE-636: an input that is not a JSON object is refused naming the cause, never judged from its raw text.
. "$(dirname "${BASH_SOURCE[0]}")/lib/hook-input.sh"   # hook_input_refuse_json: the one hook-input reader
hook_input_refuse_json "$INPUT" && exit 0
command -v jq  >/dev/null 2>&1 || exit 0
command -v curl >/dev/null 2>&1 || exit 0

CMD="$(printf '%s' "$INPUT" | jq -r '.tool_input.command // empty' 2>/dev/null || true)"
[ -n "$CMD" ] || exit 0

STATE_DIR="${KYKLOS_STATE_DIR:-/tmp/kyklos-state}"
# [close-guard hardening] The agent-touchable one-shot `story-close-ok` escape was REMOVED. A marker the agent can
# `touch` itself is a lock whose key the CONSTRAINED party holds - it let the agent self-authorize a full proof-bypass
# (a dev story could be closed with its Documentation dimension, and even a whole README, unproven). This applies the
# same principle the sibling continue-guard already uses, having dropped its agent-touchable stop escapes: an escape the
# constrained party can author is not a gate. A DELIBERATE override is now a USER action: the user-applied proof-override
# label (below) - VISIBLE + AUDITABLE on the issue, the SAME override the proof Stop-gate honors, and one the
# tool-first-guard stops the agent from hand-applying. Retire this gate entirely with KYKLOS_STORY_CLOSE_GUARD=0.
. "$(dirname "${BASH_SOURCE[0]}")/lib/owner-labels.sh"   # fixed owner-label names (never redirected by a variable)
. "$(dirname "${BASH_SOURCE[0]}")/lib/json-answer.sh"   # json_test: an empty or cut answer is never a readable one
_PO_LABEL="$OWNER_OVERRIDE_LABEL"

# Is this command CLOSING a GitLab issue via the raw API/CLI? Two shapes: (a) a REST close = a reference to `issues/<n>`
# together with a `state_event` set to `close`; (b) the glab CLI `glab issue close <n>`. The `story` tool's own
# `story close` is the sanctioned path and self-enforces — never match it here.
_lc="$(printf '%s' "$CMD" | tr '[:upper:]' '[:lower:]')"
# glab's repository flag (-R / --repo / --repository, wherever it stands) names the project the issue number belongs to;
# the command words are read with it removed, and its value is read below. A missing reader is a broken install.
if ! . "$(dirname "${BASH_SOURCE[0]}")/lib/glab-repo-flag.sh" 2>/dev/null || ! command -v glab_repo_strip >/dev/null 2>&1; then
  case "$_lc" in *glab*)
    printf '{"decision":"block","reason":"BLOCKED (story-close-guard): the glab flag reader hooks/lib/glab-repo-flag.sh did not load (broken install), so the project of this glab command cannot be read. Reinstall or repin the kyklos plugin.%s"}' "$(kyklos_help_json_suffix broken-install)"
    exit 0 ;;
  esac
  glab_repo_strip() { printf '%s' "${1:-}"; }
fi
_CMD_NOREPO="$(glab_repo_strip "$CMD")"
_lc_norepo="$(printf '%s' "$_CMD_NOREPO" | tr '[:upper:]' '[:lower:]')"
IS_CLOSE=0
# Match the REST close as a UNIT: an `issues/<n>` reference AND `state_event` BOUND to `close`
# (`state_event=close`, `--data-urlencode state_event=close`, or JSON `"state_event":"close"` — `=`/`:` with
# optional quotes/spaces between), so a command that merely mentions `issues/5`, the word `state_event`, and `close`
# in SEPARATE places does not trigger.
if printf '%s' "$_lc" | grep -Ec 'issues/[0-9]+' \
 >/dev/null   && printf '%s' "$_lc" | grep -Ec 'state_event["'"'"'[:space:]]*[=:]["'"'"'[:space:]]*close' >/dev/null; then IS_CLOSE=1; fi
if printf '%s' "$_lc_norepo" | grep -Ec 'glab[[:space:]]+issue[[:space:]]+close[[:space:]]+[0-9]' >/dev/null; then IS_CLOSE=1; fi
[ "$IS_CLOSE" = 1 ] || exit 0   # not an issue-close -> nothing to guard

# Resolve the target project + issue iid from the command: the project the closed issue's own address names, by number
# or by its url-encoded path (projects/group%2Fname/issues/<n>), so the bridge is asked about exactly that issue, never
# about the same number in the session's project. PROJECT_REF is that segment as the address writes it (the direct-token
# path puts it back into an address); PROJECT is what the bridge is asked (a path decoded). Without a project in the
# address, the glab repository flag, then KYKLOS_ISSUES_PROJECT.
_issue_ref="$(printf '%s' "$CMD" | grep -oE 'projects/[A-Za-z0-9%._-]+/issues/[0-9]+' | head -1 || true)"
PROJECT_REF="$(printf '%s' "$_issue_ref" | sed -E 's#^projects/##; s#/issues/.*##')"
# A glab close names its project with the repository flag (-R / --repo / --repository): that project, decoded to its
# path, never the session's one. A value that cannot be read as a project path is refused as "cannot verify": guessing
# would judge an unrelated issue with the same number. [CySec] CWE-436 / CWE-636
if [ -z "$PROJECT_REF" ]; then
  _glab_seg="$(printf '%s\n' "$CMD" | tr ';|&' '\n\n\n' | while IFS= read -r _s; do
      glab_repo_strip "$_s" | grep -Eic 'glab[[:space:]]+issue[[:space:]]+close[[:space:]]+[0-9]' >/dev/null && { printf '%s' "$_s"; break; }
    done)"
  _glab_repo="$(glab_repo_flag_values "$_glab_seg" 2>/dev/null | tail -n1)"
  if [ -n "$_glab_seg" ] && glab_repo_flag_present "$_glab_seg" 2>/dev/null; then
    _api_host="${STORY_GITLAB_API:-${KYKLOS_ISSUES_API:-}}"; _api_host="${_api_host#*://}"; _api_host="${_api_host%%/*}"; _api_host="${_api_host%%:*}"
    if ! _glab_path="$(glab_repo_project "$_glab_repo" "$_api_host")"; then
      printf '{"decision":"block","reason":"BLOCKED (story-close-guard): cannot verify this close: the glab command names its project with the repository flag as %s, which cannot be read as a GitLab project path (group/name) on this GitLab, so the issue cannot be read. Name the project plainly (glab issue close <n> -R group/name), or close the story with story close <id>.%s"}' "$(kyklos_json_escape "'$(printf '%s' "$_glab_repo" | cut -c1-120)'")" "$(kyklos_help_json_suffix story-close-blocked)"
      exit 0
    fi
    PROJECT_REF="$(printf '%s' "$_glab_path" | sed 's#/#%2F#g')"
  fi
fi
[ -n "$PROJECT_REF" ] || PROJECT_REF="$(printf '%s' "$CMD" | grep -oE 'projects/[0-9]+' | head -1 | grep -oE '[0-9]+' || true)"
# Then the configuration: KYKLOS_ISSUES_PROJECT, then the session's story project, the default project of every agent
# (the environment, else the project's own settings file, read as data, never sourced). Without it a close of a bare
# issue number named no project, and the guard let it through unchecked (a scope from configuration, silently off when
# unset). Each value is read trimmed, and a blank one counts as unset, as the continue guard and the doctor read them.
_cfg_trim() { local v="${1:-}"; v="${v#"${v%%[![:space:]]*}"}"; printf '%s' "${v%"${v##*[![:space:]]}"}"; }
if [ -z "$PROJECT_REF" ]; then
  PROJECT_REF="$(_cfg_trim "${KYKLOS_ISSUES_PROJECT:-}")"
  [ -n "$PROJECT_REF" ] || PROJECT_REF="$(_cfg_trim "${STORY_GITLAB_PROJECT:-}")"
  if [ -z "$PROJECT_REF" ] && . "$(dirname "${BASH_SOURCE[0]}")/lib/standards-env.sh" 2>/dev/null; then
    PROJECT_REF="$(_cfg_trim "$(standards_env_value "${CLAUDE_PROJECT_DIR:-$(pwd)}/.claude/standards.env" STORY_GITLAB_PROJECT 2>/dev/null)")"
  fi
  # A project from a setting enters an address as one segment: only an id or a path shape (an already encoded path
  # included). [CySec] CWE-20 / CWE-88
  case "$PROJECT_REF" in *[!A-Za-z0-9._/%-]*) PROJECT_REF="" ;; esac
  PROJECT_REF="$(printf '%s' "$PROJECT_REF" | sed 's#/#%2F#g')"
fi
PROJECT="$(printf '%s' "$PROJECT_REF" | sed -E 's#%2[Ff]#/#g')"
IID="${_issue_ref##*/}"
[ -n "$IID" ] || IID="$(printf '%s' "$CMD" | grep -oE 'issues/[0-9]+' | head -1 | grep -oE '[0-9]+' || true)"
[ -n "$IID" ] || IID="$(printf '%s' "$_CMD_NOREPO" | grep -oE 'glab[[:space:]]+issue[[:space:]]+close[[:space:]]+[0-9]+' | grep -oE '[0-9]+' | head -1 || true)"
[ -n "$IID" ] || exit 0   # no issue number -> not a close this guard can name (fail-open)
# An issue number whose project neither the command nor the configuration names is a configuration error, never a
# silent pass: the close is refused, naming the settings that give the project. [CySec] Prevents CWE-636.
if [ -z "$PROJECT" ]; then
  printf '{"decision":"block","reason":"BLOCKED (story-close-guard): cannot verify the close of issue %s: the command names no project and none is configured, so the issue cannot be read. Name the project in the command (projects/<id>/issues/%s), or add the story project to the launcher configuration of the agent (STORY_GITLAB_PROJECT=<id>, or KYKLOS_ISSUES_PROJECT=<id>). Or close the story with story close <id>.%s"}' "$(kyklos_json_escape "$IID")" "$(kyklos_json_escape "$IID")" "$(kyklos_help_json_suffix story-close-blocked)"
  exit 0
fi

# READ the issue and its notes. The bridge reads them with its own token (coordination_show / coordination_notes), so
# the container needs none. Only a session with no bridge (a CI job) reads with a direct token, logged on the fallback
# ledger; the direct path keeps its old rules (a missing API base blocks, no token fails open).
. "$(dirname "${BASH_SOURCE[0]}")/lib/coordination-read.sh"   # coordination_read: the bridge answers with its own token
_BRIDGE_READ=0
if _bridge_issue="$(coordination_read coordination_show "$(jq -cn --arg p "$PROJECT" --arg i "$IID" '{project:$p, iid:$i}')" 2>/dev/null)"; then
  _BRIDGE_READ=1
else
  _bridge_rc=$?
  # A bridge that has the verbs but cannot read the issue (unreachable, GitLab failed behind it, or a project it does
  # not serve): the close cannot be verified, so it is refused naming what the bridge said, never let through unchecked.
  # [CySec] Prevents CWE-636 "Not Failing Securely": no GitLab access never reads as "nothing to check".
  if [ "$_bridge_rc" != 4 ]; then
    _why="$(coordination_read_reason)"
    printf '{"decision":"block","reason":"BLOCKED (story-close-guard): cannot verify the close of issue %s: the bridge could not read it (%s). Retry once the bridge answers, or close the story with story close <id>.%s"}' "$(kyklos_json_escape "$IID")" "$(kyklos_json_escape "${_why:-the bridge did not answer}")" "$(kyklos_help_json_suffix story-close-blocked)"
    exit 0
  fi
  coordination_read_fallback story-close-guard "no bridge is configured for this session"
fi
if [ "$_BRIDGE_READ" = 1 ]; then
  _get() {
    case "$1" in
      '') printf '%s' "$_bridge_issue" ;;
      /notes*) coordination_read coordination_notes "$(jq -cn --arg p "$PROJECT" --arg i "$IID" '{project:$p, iid:$i, sort:"desc"}')" 2>/dev/null ;;   # its exit code says whether the notes were read
    esac
  }
else
. "$(dirname "${BASH_SOURCE[0]}")/lib/gitlab-api-base.sh"   # gitlab_api_base: the one API-base resolver
API="$(gitlab_api_base STORY_GITLAB_API 2>/dev/null)" || {
  _why="$(gitlab_api_base STORY_GITLAB_API 2>&1 >/dev/null)"
  printf '{"decision":"block","reason":"BLOCKED (story-close-guard): cannot verify the close. %s%s"}' "$(kyklos_json_escape "$_why")" "$(kyklos_help_json_suffix story-close-blocked)"
  exit 0
}
. "$(dirname "${BASH_SOURCE[0]}")/lib/gitlab-curl.sh"   # gitlab_curl / gitlab_pick_token: the token never leaves the helper
# The NAME of the first setting that holds a token (never the value).
gitlab_pick_token TOKNAME "${KYKLOS_STORY_TOKEN_ENV:-}" "${STORY_GITLAB_TOKEN_ENV:-}" "${KYKLOS_ISSUES_TOKEN_ENV:-}" GITLAB_TOKEN KYKLOS_ISSUES_TOKEN || true
# No bridge read and no token: the close cannot be verified, so it is refused naming the setting that would give
# access (never a silent pass). [CySec] Prevents CWE-636 "Not Failing Securely".
if [ -z "$TOKNAME" ]; then
  printf '{"decision":"block","reason":"BLOCKED (story-close-guard): cannot verify the close of issue %s. %s Or close the story with story close <id>.%s"}' "$(kyklos_json_escape "$IID")" "$(kyklos_json_escape "$(gitlab_access_missing_reason)")" "$(kyklos_help_json_suffix story-close-blocked)"
  exit 0
fi

_get() { gitlab_curl "$TOKNAME" -s --max-time 12 "$API/projects/$PROJECT_REF/issues/$IID$1" 2>/dev/null || true; }
# _scg_page_get <path> -> one page of a list through the direct token; rc 1 unless GitLab answered 200.
_scg_page_get() {
  local resp; resp="$(gitlab_curl "$TOKNAME" -s --max-time 12 -w $'\n%{http_code}' "$API/projects/$PROJECT_REF/issues/$IID$1" 2>/dev/null || true)"
  printf '%s' "$resp" | sed '$d'; [ "$(printf '%s' "$resp" | tail -n1)" = 200 ]
}
fi

ISSUE="$(_get '')"
# The reader decides every check below: without it a check would exit 127 and fall into a fail-open path, so a close
# that cannot be judged is refused instead. [CySec] CWE-636: a missing library never lets a close through.
if ! command -v json_test >/dev/null 2>&1; then
  printf '{"decision":"block","reason":"BLOCKED (story-close-guard): cannot verify the close: the JSON reader hooks/lib/json-answer.sh did not load (broken install). Reinstall or repin the plugin, or close it with story close <id>.%s"}' "$(. "$(dirname "${BASH_SOURCE[0]}")/lib/help-link.sh" 2>/dev/null && kyklos_help_json_suffix broken-install)"
  exit 0
fi
if ! printf '%s' "$ISSUE" | json_test '.iid'; then
  # An EMPTY answer is not "not an issue": the read returned nothing, so the close cannot be judged -> refused, named.
  if [ -z "$ISSUE" ]; then
    printf '{"decision":"block","reason":"BLOCKED (story-close-guard): cannot verify the close. The issue read returned an empty answer; retry, or close it with story close <id>.%s"}' "$(kyklos_help_json_suffix story-close-blocked)"
    exit 0
  fi
  # An answer that is not an issue (a 404 body: the issue is unknown, or the token cannot see its project) cannot show
  # what is closed, so the close is refused naming the answer, never passed. [CySec] Prevents CWE-636.
  _why="$(printf '%s' "$ISSUE" | jq -r '.message // .error // empty' 2>/dev/null | head -c 200)"
  printf '{"decision":"block","reason":"BLOCKED (story-close-guard): cannot verify the close of issue %s: GitLab did not answer with the issue (%s), so its proof cannot be checked (an unknown issue, or a token that cannot see its project). Check the project and issue number, or close the story with story close <id>.%s"}' "$(kyklos_json_escape "$IID")" "$(kyklos_json_escape "${_why:-no issue in the answer}")" "$(kyklos_help_json_suffix story-close-blocked)"
  exit 0
fi
# Any dev-work close: gate EVERY agent-initiated issue-close, NOT just story-labelled ones -
# the hole was a bug/task issue worked + closed OUTSIDE the story lifecycle with no structure/proof.
# A close is allowed ONLY if the issue is a CONFORMING, PROVEN story (the required SSDLC sections in its body AND a
# clean canonical Proof note), OR it carries an explicit NON-DEVELOPMENT disposition label, OR the user applied the
# proof-override label (below).
_labels="$(printf '%s' "$ISSUE" | jq -r '[.labels[]? | ascii_downcase] | join(" ")' 2>/dev/null || true)"
case " $_labels " in
  *" duplicate "*|*" wontfix "*|*" invalid "*|*" status::duplicate "*|*" status::wontfix "*|*" status::invalid "*|*" coordination "*|*" agent-comms "*|*" question "*) exit 0 ;;
esac
# USER-authority deliberate override: a VISIBLE, auditable proof-override label on the issue (the SAME label the proof
# Stop-gate honors). This replaces the removed agent-touchable marker - the override is now on the issue for anyone to
# see, not a silent ephemeral file the agent touched.
# The label counts only when a GitLab user OTHER than this agent applied it (shared authorship check, fail-closed):
# a label the agent put on the issue itself must not authorize its own close.
. "$(dirname "${BASH_SOURCE[0]}")/lib/user-applied-label.sh"
# Named Cause: the label admits the close only when the story also names the cause of its gap; the bridge decides it
# (lib/override-cause.sh). Without its answer the close is judged by the checks below, as without the label.
. "$(dirname "${BASH_SOURCE[0]}")/lib/override-cause.sh"
_label_unread=""   # why the label's author could not be read: the refusal below prints it, or the label seems ignored
if [ -n "$_PO_LABEL" ] && printf ' %s ' "$_labels" | grep -cF " $_PO_LABEL " >/dev/null; then
  if label_user_applied "$PROJECT" "$IID" "$_PO_LABEL"; then
    override_cause_named "$PROJECT" "$IID" && exit 0
  elif [ "$_BRIDGE_READ" = 1 ]; then _label_unread="$(coordination_read_reason)"; fi
fi

# STRUCTURE: the same rule as `story structure` and `story close` (story_min_structure_problem: the 7 required items,
# plus every 2a-2f spec section the close gate requires once a spec is present) - one list, so the guards cannot drift.
# The library is loaded through require_lib, which fails when it stops loading part-way or does not define the rule: a
# broken library must never read as "no section missing", so it BLOCKS the close, naming the broken install.
# [RiskMitigation RA-03]
_SCG_STORY_LIB="$(dirname "${BASH_SOURCE[0]}")/../skills/ssdlc-story/lib/story-lib.sh"
_desc="$(printf '%s' "$ISSUE" | jq -r '.description // ""')"
_miss=""; _broken=""
if { . "$(dirname "${BASH_SOURCE[0]}")/lib/require-lib.sh" 2>/dev/null \
     && require_lib "$_SCG_STORY_LIB" story_min_structure_problem 2>/dev/null; }; then
  _miss="$(story_min_structure_problem "$_desc" | paste -sd, - | sed 's/,/, /g')"
else
  _broken="the structure check cannot run: cannot load $_SCG_STORY_LIB completely, a broken kyklos install (reinstall it)"
fi

# PROOF: the CANONICAL Proof note. The ssdlc-story-proof gate reads ONLY a note whose body STARTS WITH the marker
# '<!-- kyklos:story-proof -->' (or the earlier '<!-- dogma:story-proof -->' of an older note; what `story proof` writes + `backend_proof_read` reads) — a bare `| Quality Dimension |`
# table in a sibling note does NOT count for the gate. Match EXACTLY that so this guard and the Stop-hook proof gate
# agree: if the last marked note exists AND has no UNPROVEN verdict, the close is legitimate.
# Every note (the bridge verb pages itself; the direct path reads every page through the shared reader): a proof note
# older than the newest 100 must still count. An unreadable list is never "no proof note": the close is blocked, and the
# refusal says that the notes were not read and why, so a complete proof is not rebuilt. [RiskMitigation RA-01]
_notes_unread=""
if [ "$_BRIDGE_READ" = 1 ]; then
  NOTES="$(_get '/notes')" || { NOTES='[]'; _notes_unread="$(coordination_read_reason)"; _notes_unread="${_notes_unread:-the bridge did not answer}"; }
else
  . "$(dirname "${BASH_SOURCE[0]}")/lib/gitlab-paged.sh"   # gitlab_paged_walk: the one rule for reading a whole list
  NOTES="$(gitlab_paged_walk _scg_page_get '/notes?sort=desc' 2>/dev/null)" || { NOTES='[]'; _notes_unread="GitLab did not answer with the whole list"; }
fi
MARKER='<!-- kyklos:story-proof -->'
FORMER_MARKER='<!-- dogma:story-proof -->'
HAS_PROOF=0; HAS_UNPROVEN=0
if printf '%s' "$NOTES" | json_test '.[]?.body // "" | select(startswith($m) or startswith($f))' --arg m "$MARKER" --arg f "$FORMER_MARKER"; then HAS_PROOF=1; fi
if [ "$HAS_PROOF" = 1 ] && printf '%s' "$NOTES" | jq -r --arg m "$MARKER" --arg f "$FORMER_MARKER" '[.[]? | select((.body//"")|startswith($m) or startswith($f))] | sort_by(.created_at) | (last // {}) | .body // ""' 2>/dev/null | grep -ciE 'UNPROVEN' >/dev/null; then HAS_UNPROVEN=1; fi

# CONFORMING + PROVEN story -> allow. BOTH the 7 structural items AND a clean canonical Proof note are required.
if [ -z "$_broken" ] && [ -z "$_miss" ] && [ "$HAS_PROOF" = 1 ] && [ "$HAS_UNPROVEN" = 0 ]; then exit 0; fi

# BLOCK: name exactly what is missing (structure and/or proof).
_parts="$_broken"
[ -n "$_miss" ] && _parts="missing required SSDLC section(s): ${_miss}"
if [ -n "$_notes_unread" ]; then _parts="${_parts}${_parts:+ ; }its notes could not be read (${_notes_unread}), so its Proof note could not be checked: retry once they can be read, before changing the proof"
elif [ "$HAS_UNPROVEN" = 1 ]; then _parts="${_parts}${_parts:+ ; }the Proof note has an UNPROVEN Quality Dimension"
elif [ "$HAS_PROOF" = 0 ]; then _parts="${_parts}${_parts:+ ; }no canonical Proof note (a note starting with the kyklos:story-proof marker)"; fi
[ -z "$_label_unread" ] || _parts="${_parts}${_parts:+ ; }the $_PO_LABEL label did not count, because who applied it could not be read (${_label_unread}): retry"
why="you are closing issue #$IID (project $PROJECT) as done, but it is NOT a conforming, proven SSDLC story (${_parts}). EVERY dev-work close must be a structured + proven story. RESTRUCTURE it (add the sections \`story structure $IID\` lists, fill every row \`story proof $IID\` generates, render the Proof table) and close via \`story close $IID\`; OR - if this is genuinely NOT development work - close it with its reason through the tool (\`story set $IID status=wontfix|duplicate|invalid\`), or, for a coordination issue, through \`agent-msg close\`; OR for a deliberate override ask the USER to apply the \`$_PO_LABEL\` label to the issue (there is no agent-touchable bypass - a close cannot be self-authorized)."
why="$(kyklos_json_escape "$why")"
printf '{"decision":"block","reason":"BLOCKED (story-close-guard): %s%s"}' "$why" "$(kyklos_help_json_suffix story-close-blocked)"
exit 0
