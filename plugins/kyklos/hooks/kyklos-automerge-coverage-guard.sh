#!/usr/bin/env bash
# kyklos-automerge-coverage-guard.sh (Kyklos) — PreToolUse Bash. Refuses ARMING AUTO-MERGE on a change that touches
# C# or shell unless the bridge's one Test Discipline verdict (verify_proof_token, answered by the content ledger from
# every source of evidence: host runs, CI pipelines, imported receipts) is "authentic" for the armed commit.
#
# Why: arming auto-merge lets a change merge itself as soon as CI is green, so it is the last point where the agent
# still decides. This guard asks for the same evidence the story close asks for, at the moment the merge is delegated.
# It judges nothing itself: the floor and what counts as production code are the bridge's call.
#
# What counts as arming:
#   - git push with the push option merge_request.merge_when_pipeline_succeeds or merge_request.auto_merge (bare,
#     quoted or held in a variable; git started bare, escaped, by full path, by a variable or behind a runner prefix);
#   - a GitLab API call on a merge request that sets merge_when_pipeline_succeeds / auto_merge to true (any client);
#   - glab mr merge (it arms auto-merge by default) unless --auto-merge=false;
#   - any of the above written inside a local script file the command runs (bash|sh|python3 <file>, ./<file>);
#   - the bridge tool mr_auto_merge with action arm (the bridge itself applies the merged-result rule to a merge request
#     behind its target, so this guard adds the coverage check and the same-repository check).
# Plain pushes, and changes with no C# or shell file, are never touched. Neither is text that only QUOTES an arm (a
# commit message, an echo or printf, a grep pattern, a heredoc written to a file, a script that is staged but not run):
# lib/mr-hands-off.sh decides text versus call for this guard and the hands-off guard alike.
#
# Change set: the working tree vs HEAD plus the WHOLE branch since it forked from its trunk
# (proof_tool_changed_files). A repository that contains C# but whose trunk base cannot be resolved (no
# origin/develop|main|master, a shallow clone that does not reach the fork point, or a wrong KYKLOS_CHANGE_BASE_REF) is
# REFUSED: the change set cannot be known, so arming cannot be judged.
#
# Default ON. The only off switches: KYKLOS_AUTOMERGE_COVERAGE=off (the whole check, parsed by kyklos_control_off;
# audited) and KYKLOS_AUTOMERGE_LEDGER=off (which refuses every arm the check covers: it never admits).
# One-shot override of the COVERAGE verdict only (never of the merged-result check): a marker set in a separate
# command, bound to one repository and to the agent that sets it, spent by the first arm it admits, expiring
# (override-marker.sh), audited, and only on a story that names the cause of its gap (Named Cause). Once spent it holds
# for that agent's retry of the same story's arm in that repository while the covered content is unchanged
# (override_hold_admits), so a retry never needs the owner again:
#   bash hooks/lib/override-marker.sh set automerge-coverage-ok <repo-dir>
# Wired: PreToolUse, matcher Bash, and matcher mcp__KyklosBridge__mr_auto_merge.
# [json-answer-required] Every answer this hook reads goes through the JSON reader; without it a check would exit 127
# and fall into a fail-open path, so the hook refuses by name instead (a broken install). [CySec] CWE-636
. "$(dirname "${BASH_SOURCE[0]}")/lib/json-escape.sh" 2>/dev/null || true   # kyklos_json_escape: the one escaper for text inside a JSON answer
. "$(dirname "${BASH_SOURCE[0]}")/lib/json-answer.sh" 2>/dev/null
if ! command -v json_test >/dev/null 2>&1; then
    printf '{"decision":"block","reason":"BLOCKED (%s): the JSON reader hooks/lib/json-answer.sh did not load (broken install), so this check cannot run. Reinstall or repin the kyklos plugin.%s"}\n' "$(basename "$0")" "$(. "$(dirname "${BASH_SOURCE[0]}")/lib/help-link.sh" 2>/dev/null && kyklos_help_json_suffix broken-install)"
    exit 0
fi
# [RiskMitigation RA-01] A broken rulebook (missing, empty or cut short) refuses by name. [CySec] CWE-636
. "$(dirname "${BASH_SOURCE[0]}")/lib/rulebook.sh" 2>/dev/null || :; declare -F kyklos_rulebook_or_refuse >/dev/null || { echo "kyklos: hooks/lib/rulebook.sh is missing or cut short; reinstall the plugin" >&2; exit 2; }; kyklos_rulebook_or_refuse || exit 2
. "$(dirname "${BASH_SOURCE[0]}")/lib/help-link.sh" 2>/dev/null   # kyklos_help_*: the help line naming the troubleshooting guide's section
set +e -uo pipefail

_AC_HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$_AC_HERE/lib/git-cmd-detect.sh"   # git_cmd_invokes / git_target_repo_dir / cmd_strip
. "$_AC_HERE/lib/proof-tool-gate.sh"  # proof_tool_verify / proof_tool_recorded_files / story derivation; also
                                      # sources the shared control-switch reader (kyklos_control_off) and the shell rule
# [CySec] CWE-636 "Not Failing Securely": which changed files the ledger judges is the shared rule's answer
# (shell-script-rule.sh); without it every file would read as unjudged and the arm would pass unchecked, so the hook
# refuses by name instead (a broken install).
if ! command -v proof_tool_is_judged_code >/dev/null 2>&1; then
    printf '{"decision":"block","reason":"BLOCKED (%s): the shell-script rule hooks/lib/shell-script-rule.sh did not load (broken install), so the files the Test Discipline verdict judges cannot be told. Reinstall or repin the kyklos plugin.%s"}\n' "$(basename "$0")" "$(kyklos_help_json_suffix broken-install 2>/dev/null)"
    exit 0
fi
. "$_AC_HERE/lib/escape-audit.sh" 2>/dev/null || true   # escape_audit: durable trail of an opt-out
. "$_AC_HERE/lib/override-marker.sh"   # override_take: the scoped, expiring one-shot override
. "$_AC_HERE/lib/override-cause.sh"    # override_cause_named: the bridge's Named Cause answer
. "$_AC_HERE/lib/json-answer.sh"   # json_test: an empty or cut answer is never a readable one
. "$_AC_HERE/lib/mr-hands-off.sh"     # the text-or-call matcher (mr_push_arms, mr_only_text_commands) + mr_hand_merge_explain, shared with the hands-off guard
. "$_AC_HERE/lib/merged-result.sh"    # merged_result_git_verdict: the one rule for a branch behind its target
. "$_AC_HERE/lib/push-refspec.sh"     # push_positionals / push_refspec_src: the commit a push actually sends
. "$_AC_HERE/lib/story-mr-target.sh"  # story_mr_target_refusal: a story branch's request lands on develop
. "$_AC_HERE/lib/script-reader.sh"    # script_reader_files / script_reader_text: the scripts the agent wrote and a command runs

PROJECT_DIR="${CLAUDE_PROJECT_DIR:-$(pwd)}"
INPUT="$(cat || true)"
# [CySec] CWE-636: an input that is not a JSON object is refused naming the cause, never judged from its raw text.
. "$(dirname "${BASH_SOURCE[0]}")/lib/hook-input.sh"   # hook_input_refuse_json: the one hook-input reader
hook_input_refuse_json "$INPUT" && exit 0
TOOL_NAME="$(printf '%s' "$INPUT" | jq -r '.tool_name // empty' 2>/dev/null || true)"
CMD_REAL="$(printf '%s' "$INPUT" | jq -r '.tool_input.command // empty' 2>/dev/null || true)"
# Shell comments are dropped before anything below reads the command (the one step shared with the hands-off guard and
# the push parser): a trailing note is neither an arm, an option nor an extra refspec for the merged-result check.
# [CySec] [RiskMitigation RA-01] CWE-184: words the shell never runs do not change the verdict.
CMD_REAL="$(cmd_drop_comments "$CMD_REAL")"
# A backslash-newline splice inside a word is joined first, as bash joins it (lib/push-refspec.sh cmd_join_splices).
CMD_REAL="$(cmd_join_splices "$CMD_REAL")"
HOOK_CWD="$(printf '%s' "$INPUT" | jq -r '.cwd // empty' 2>/dev/null || true)"
[ -n "$HOOK_CWD" ] || HOOK_CWD="$PROJECT_DIR"

readonly DIM="Test Discipline"
# Probe mode (KYKLOS_AUTOMERGE_PROBE=1): the hands-off guard asks "would this arm be admitted?" before it refuses an
# unarmed merge request create. A probe judges exactly like a real arm but never spends a one-shot override and never
# writes the opt-out audit line (the real arm that follows does both), so it can never admit more than the real guard.
_AC_PROBE=0; [ "${KYKLOS_AUTOMERGE_PROBE:-0}" = 1 ] && _AC_PROBE=1
readonly API_TRUE_RE='(merge_when_pipeline_succeeds|auto_merge)["'"'"']?[[:space:]]*[:=,][[:space:]]*["'"'"']?(true|True|TRUE|1)([^0-9A-Za-z_]|$)'

# ---- 1. Is this command arming auto-merge? ------------------------------------------------------------------
# arming_mode TEXT -> print push|api|apimerge|glab when TEXT arms auto-merge (or merges through the API), else nothing.
# ONE test, applied both to the command itself and to the body of any local script it runs, so the two can never drift
# apart. Which words are a call and which are only text is decided by the matcher shared with the hands-off guard
# (lib/mr-hands-off.sh): the arm option, the merge endpoint or `glab mr merge` quoted in a commit message, an echo, a
# grep pattern or a heredoc written to a file is text; the same words in any command that may run (whatever its
# prefix, path, escape or variable name) are a call.
# [CySec] Allow-list of text-only commands; everything else is judged as a call (CWE-184).
# [RiskMitigation RA-01] A command substitution inside double quotes ("$(...)", "`...`") or in an unquoted heredoc body
# is run by the shell, so the push-option and merge-command checks read it as a call too: the shared strip
# (lib/cmd-strip.sh) appends those substitutions as command text before the segments are judged.
arming_mode() {
    local t="$1" seg api_call=1
    mr_only_text_commands "$t" && api_call=0
    if mr_push_arms "$t"; then
        echo push
    elif [ "$api_call" = 1 ] && printf '%s' "$t" | grep -c 'merge_requests' >/dev/null && printf '%s' "$t" | grep -cE "$API_TRUE_RE" >/dev/null; then
        echo api
    elif [ "$api_call" = 1 ] && printf '%s' "$t" | grep -cE 'merge_requests/[^/[:space:]"'"'"']+/merge([?"'"'"'[:space:]]|$)' >/dev/null \
         && printf '%s' "$t" | grep -cE '(-X|--request)[[:space:]]*["'"'"']?PUT|--method[=[:space:]]*["'"'"']?PUT|method[[:space:]]*=[[:space:]]*["'"'"']PUT|requests\.put|"PUT"' >/dev/null; then
        echo apimerge   # a merge through the API without auto-merge: judged by the merged-result check only
    else
        while IFS= read -r seg; do
            mr_segment_may_run "$seg" || continue
            # glab by any name: bare, escaped, a full path, after a runner prefix, or a variable/substitution as the command
            printf '%s' "$seg" | grep -cE '(^|[[:space:]/\\])glab[[:space:]]+mr[[:space:]]+merge([[:space:]]|$)|^[[:space:]]*(\$[^[:space:]]*[[:space:]]+)?mr[[:space:]]+merge([[:space:]]|$)' >/dev/null || continue
            printf '%s' "$seg" | grep -cE -- '--auto-merge=false' >/dev/null && continue
            echo glab; return 0
        done < <(mr_command_segments "$t"; mr_heredocs_fed_to_calls "$t")
    fi
}
_mode="$(arming_mode "$CMD_REAL")"
_arm_text="$CMD_REAL"
# Arming through the bridge: the tool call names the merge request and, optionally, its project.
if [ "$TOOL_NAME" = "mcp__KyklosBridge__mr_auto_merge" ]; then
    [ "$(printf '%s' "$INPUT" | jq -r '.tool_input.action // empty' 2>/dev/null)" = "arm" ] || exit 0
    _mode=bridge
    _bridge_proj="$(printf '%s' "$INPUT" | jq -r '.tool_input.project // empty' 2>/dev/null || true)"
fi
# Creating, editing or merging a request through the bridge: only the merge-request target rule (section 1a) applies;
# the coverage and merged-result rules judge the arm and the bridge's own merge.
case "$TOOL_NAME" in
    mcp__KyklosBridge__mr_create|mcp__KyklosBridge__mr_update|mcp__KyklosBridge__mr_merge)
        _mode=bridge-target
        _bridge_proj="$(printf '%s' "$INPUT" | jq -r '.tool_input.project // empty' 2>/dev/null || true)" ;;
esac
# Arming written inside a local script the agent wrote and the command runs (bash|sh|python3 <file>, ./<file>, through
# timeout/env/sudo, after a cd, `bash < f`, `cat f | bash`): the same test on its text (lib/script-reader.sh, shared with
# the raw-note guard; committed, unchanged code is not read). A command running more scripts than the reader reads is
# refused: it would not judge them all.
if [ -z "$_mode" ] && [ -n "$CMD_REAL" ]; then
    command -v script_reader_files >/dev/null 2>&1 || { printf '{"decision":"block","reason":"BLOCKED (%s): the script reader hooks/lib/script-reader.sh did not load (broken install), so a script this command runs cannot be checked. Reinstall or repin the kyklos plugin.%s"}\n' "$(basename "$0")" "$(. "$(dirname "${BASH_SOURCE[0]}")/lib/help-link.sh" 2>/dev/null && kyklos_help_json_suffix broken-install)"; exit 0; }
    if ! _sfiles="$(script_reader_files mr_command_segments any "$CMD_REAL" "$HOOK_CWD")"; then
        printf '{"decision":"block","reason":"Auto-merge check BLOCKED: this command runs more than %s local scripts, so the guard cannot read them all for an auto-merge arm. Run them in separate commands.%s"}' "$(kyklos_json_escape "$SCRIPT_READER_MAX_FILES")" "$(kyklos_help_json_suffix merge-or-arming-blocked-branch-behind-its-target)"
        exit 0
    fi
    while IFS= read -r _sf; do
        [ -n "$_sf" ] || continue
        _sbody="$(cmd_drop_comments "$(script_reader_text "$_sf")")"   # a script's comments are not run either
        _mode="$(arming_mode "$_sbody")"
        [ -n "$_mode" ] && { _arm_text="$_sbody"; break; }
    done <<< "$_sfiles"
fi
[ -n "$_mode" ] || exit 0

block() {
    local reason="$1" help
    reason="$(kyklos_json_escape "$reason")"
    help="$(kyklos_help_json_suffix "$(_ac_help_anchor "$1")")"
    if [ -n "${_AC_REFUSAL:-}" ]; then printf '{"decision":"block","reason":"%s%s","refusal":"%s"}' "$reason" "$help" "$(kyklos_json_escape "$_AC_REFUSAL")"
    else printf '{"decision":"block","reason":"%s%s"}' "$reason" "$help"; fi
    exit 0
}
# _ac_help_anchor MESSAGE -> the troubleshooting guide's section for a refusal: the coverage evidence (coverage, the
# Test Discipline verdict: also every refusal of refuse_coverage); otherwise the merged-result check (a branch behind
# its target, its head, a shallow clone, a target that cannot be read). A broken install never reaches block: the
# missing libraries are refused at the top of the hook, each naming the broken-install section itself.
_ac_help_anchor() {
    case "$1" in
        *[Cc]overage*|*"Test Discipline"*|*ledger*) printf 'auto-merge-arming-blocked-coverage' ;;
        *) printf 'merge-or-arming-blocked-branch-behind-its-target' ;;
    esac
}
# block_state MESSAGE -> a refusal over the STATE of the change (its coverage, its merged result, the target or GitLab
# not readable right now), marked "refusal":"state". The mr-hands-off probe lets an unarmed create through with a note
# only for such a refusal; every other refusal is over the SHAPE of the command (several branches, a glob, no work
# tree), which the create shares, so there the create is refused too. [CySec] Fail closed: an unmarked refusal is a
# shape refusal (CWE-636).
block_state() { _AC_REFUSAL=state; block "$1"; }

# ---- 1a. Story merge-request target (default ON) -----------------------------------------------------------------
# story_target_check <repo> <source-branch> <choice> -> returns when the request may land where <choice> says; else
# blocks. Only in a repository that declares its integration trunk (lib/story-mr-target.sh): a feature/* branch lands
# there; aimed at main (or anywhere else), or with a target that cannot be read, its arm or create is refused (a SHAPE
# refusal, so the hands-off probe refuses the unarmed create as well). In a repository that declares none, the whole
# section is inert (_story_check_off): the guard behaves exactly as it did before the rule existed.
# Off switch KYKLOS_STORY_MR_TARGET=off and the one-shot override
# story-mr-target-ok, both audited; the probe never spends the override.
# [CySec] [RiskMitigation RA-01] Integrity of the release trunk (CWE-841): a story cannot skip the full CI tier by
# merging straight into main.
story_target_check() {
    local why
    why="$(story_mr_target_refusal "$1" "$2" "$3")" || return 0
    if kyklos_control_off "${KYKLOS_STORY_MR_TARGET:-}"; then
        [ "$_AC_PROBE" = 1 ] && return 0
        command -v escape_audit >/dev/null 2>&1 && escape_audit "story-mr-target-off" "mode=$_mode branch=$2" 2>/dev/null || true
        echo "[kyklos] story merge-request target check: OFF (KYKLOS_STORY_MR_TARGET=off). Refusal it replaced: $why" >&2
        return 0
    fi
    if [ "$_AC_PROBE" != 1 ] && override_take "$STORY_MR_TARGET_OK_NAME" "$(override_scope_of "$1")" "$INPUT"; then
        command -v escape_audit >/dev/null 2>&1 && escape_audit "$STORY_MR_TARGET_OK_NAME" "mode=$_mode branch=$2 repo=$1" 2>/dev/null || true
        echo "[kyklos] story merge-request target check: OVERRIDDEN once ($STORY_MR_TARGET_OK_NAME spent) for $2. Refusal it replaced: $why" >&2
        return 0
    fi
    block "$why One-shot override, only when the owner decides so: bash $OVERRIDE_MARKER_CLI set $STORY_MR_TARGET_OK_NAME <repo-dir> (a separate command). Off switch: KYKLOS_STORY_MR_TARGET=off (audited)."
}
# The repository a merge request named by its API address belongs to, for the develop check: the work tree the call
# runs in (its origin is the project in every agent setup); empty outside a work tree, which the check reads as unknown.
# _story_check_off -> rc 0 when the check does not apply, and the request is then not even read: the work tree's
# repository declares no integration trunk (the rule is opt-in by that declaration; silent, nothing to audit), or the
# check is switched off (audited once here).
_story_check_off() {
    branch_trunk_integration "$(_story_repo_of_cwd)" >/dev/null || return 0
    kyklos_control_off "${KYKLOS_STORY_MR_TARGET:-}" || return 1
    [ "$_AC_PROBE" = 1 ] || { command -v escape_audit >/dev/null 2>&1 && escape_audit "story-mr-target-off" "mode=$_mode not read" 2>/dev/null || true; }
    return 0
}
_story_repo_of_cwd() { git -C "$HOOK_CWD" rev-parse --show-toplevel 2>/dev/null || printf '%s' "$HOOK_CWD"; }
# _story_project_path <origin url | request url | project path> -> the project path, lower case, without scheme, host,
# user, '.git', the '/-/...' tail of a request address or surrounding slashes ('%2F' read as '/').
_story_project_path() {
    printf '%s' "$1" | sed -E 's#%2[Ff]#/#g; s#^[A-Za-z]+://[^/]+/##; s#^[^@/]+@[^:]+:##; s#/-/.*$##; s#/+$##; s#\.git$##; s#^/+##' | tr '[:upper:]' '[:lower:]'
}
# story_target_check_named <named project> <request url> <source-branch> <choice> -> the target rule for a request a call
# names by its project (a bridge verb, an API address). The rule judges with the repository model of the work tree the
# call runs in, which is the right model only for that work tree's own project. When the call is KNOWN to concern
# another project (the request's address, or a project named by path, differs from the work tree's origin), that
# project's model is not known here: the rule is skipped with a notice instead of judging with the wrong model. A
# project named only by number, with no address to compare, is judged as before.
story_target_check_named() {
    local named="$1" url="$2" wd other=""
    wd="$(_story_project_path "$(git -C "$(_story_repo_of_cwd)" remote get-url origin 2>/dev/null)")"
    if [ -n "$url" ]; then
        other="$(_story_project_path "$url")"
    elif [ -n "$named" ] && ! [[ "$named" =~ ^[0-9]+$ ]]; then
        other="$(_story_project_path "$named")"
    fi
    if [ -n "$wd" ] && [ -n "$other" ] && [ "$other" != "$wd" ]; then
        echo "[kyklos] story merge-request target check: skipped for '$3' of project '$other': this work tree is '$wd', so the repository model of that project is not known here and judging with this one could refuse or admit wrongly." >&2
        return 0
    fi
    story_target_check "$(_story_repo_of_cwd)" "$3" "$4"
}

# _mr_ref_args <merge request> -> the mr_get arguments that name the SAME merge request as the checked bridge call: its
# project, repository and tree, exactly as the call gave them (a companion's nested source is named by repository or
# tree, not by the session's own project). Every bridge read of this guard builds its arguments here, so no path asks
# the bridge a narrower question than the call it checks.
_mr_ref_args() {
    printf '%s' "$INPUT" | jq -c --arg n "${1:-}" --arg p "${_bridge_proj:-}" '
        (.tool_input // {}) as $t
        | {merge_request: $n}
        + (if $p != "" then {project: $p} else {} end)
        + (if (($t.repository // "") | tostring) != "" then {repository: ($t.repository | tostring)} else {} end)
        + (if (($t.tree // "") | tostring) != "" then {tree: ($t.tree | tostring)} else {} end)' 2>/dev/null \
        || jq -cn --arg n "${1:-}" '{merge_request: $n}'
}

# _bridge_named_project -> the bridge's answer (JSON, with .project.id and .project.path) to which project the checked
# call names, by its project, its repository or its folder (tree); empty when the bridge cannot say.
_bridge_named_project() {
    . "$_AC_HERE/lib/coordination-read.sh" 2>/dev/null || true
    command -v coordination_read >/dev/null 2>&1 || return 0
    coordination_read project_resolve "$(_mr_ref_args "" | jq -c 'del(.merge_request)')" 2>/dev/null || true
}

# _bridge_reason -> " The bridge said: <its refusal>." when the last bridge read failed with a reason, else nothing.
_bridge_reason() {
    local r; r="$(command -v coordination_read_reason >/dev/null 2>&1 && coordination_read_reason)"
    [ -n "$r" ] && printf ' The bridge said: %s.' "$r"
}

# _access_reason -> the shared sentence naming the token setting (STORY_GITLAB_TOKEN_ENV) and how to set it, for a
# refusal made because neither the bridge nor a token reached GitLab. [CySec] CWE-636: such a refusal says how to fix it.
_access_reason() {
    # The sentence lives once, in the library; a library that fails to load leaves the refusal without it, never lifts it.
    . "$_AC_HERE/lib/gitlab-curl.sh" 2>/dev/null && gitlab_access_missing_reason
}

# _ac_bridge_session -> rc 0 in a session with a bridge: GitLab is read only through bridge verbs, and every local weaker
# answer (the trunk as last fetched, origin/HEAD, no project path) is replaced by the bridge's answer or a refusal.
_ac_bridge_session() { [ -n "${KYKLOS_BRIDGE_AUTH_TOKEN:-}" ]; }

# _ac_origin <repo-dir> -> the origin address without credentials, query or fragment, as data for the bridge.
# [CySec] CWE-522: a token embedded in an origin never reaches the bridge or a log.
_ac_origin() { git -C "$1" remote get-url origin 2>/dev/null | sed -E 's#^([a-z+]+://)[^/@]*@#\1#; s/[?#].*$//'; }

# _ac_story_project <repo-dir> <story> -> the project that holds <story> for work in <repo-dir>: the bridge's one
# repository resolver names the repository's project (item_story_project_of), and item_story_home_of moves the question
# to the session's story project only when GitLab confirms the story is a story there (an issue carrying the story
# label) and not in the repository's, whose issue of that number is missing or no story (a
# repository cloned inside a workspace that keeps its stories in its own project). Every other answer keeps the
# repository's project, so the verdict and the override's Named Cause are asked as before and refuse as before; nothing
# when the resolver names no project.
_ac_story_project() {
    local project="" home
    [ -f "$_AC_HERE/lib/item-project.sh" ] || return 0
    # shellcheck source=lib/item-project.sh
    command -v item_story_home_of >/dev/null 2>&1 || . "$_AC_HERE/lib/item-project.sh"
    project="$(item_story_project_of "$1" 2>/dev/null)" || return 0
    # One 30-second budget for both issue reads of the lookup, never 30 seconds per read.
    [ -n "$2" ] && home="$(ITEM_LOOKUP_DEADLINE=$(( $(date +%s) + 30 )) item_story_home_of "$1" "$project" "$2" 2>/dev/null)" && project="$home"
    printf '%s' "$project"
}

# _ac_resolve <arguments-json> -> sets _AC_RESOLVED to the bridge's project_resolve answer (JSON) for a resolved project;
# blocks naming the bridge's reason when it cannot answer or names no project. Called directly, never in a command
# substitution (a block there would not stop the guard). [CySec] CWE-636: never a local guess instead.
_ac_resolve() {
    local text
    . "$_AC_HERE/lib/coordination-read.sh" 2>/dev/null || true
    text="$(coordination_read project_resolve "$1" 2>/dev/null)" \
        || block_state "Merge BLOCKED: the bridge could not resolve the project of this merge request (project_resolve), so the guard cannot read its target's real head or default branch, and it never uses a local ref instead.$(_bridge_reason) Retry once the bridge answers."
    printf '%s' "$text" | json_test '(.project.id // "") != ""' \
        || block_state "Merge BLOCKED: the bridge named no project for this merge request ($(printf '%s' "$text" | jq -r '.message // "no answer"' 2>/dev/null)), so the guard cannot read its target's real head or default branch. Run it from a work tree whose origin is a project the bridge serves."
    _AC_RESOLVED="$text"
}

# _story_bridge_check -> the target rule on the merge request a bridge call names, as the bridge's own mr_get describes
# it (an older bridge without mr_get: the container token reads it). Blocks when it cannot be described (fail closed).
_story_bridge_check() {
    . "$_AC_HERE/lib/coordination-read.sh" 2>/dev/null || true
    _b_mr="$(printf '%s' "$INPUT" | jq -r '.tool_input.merge_request // empty' 2>/dev/null)"
    _b_repo="$(printf '%s' "$INPUT" | jq -r '.tool_input.repository // empty' 2>/dev/null)"
    _b_args="$(_mr_ref_args "$_b_mr")"
    _b_text=""; _b_rc=3
    command -v coordination_read >/dev/null 2>&1 && { _b_text="$(coordination_read mr_get "$_b_args" 2>/dev/null)"; _b_rc=$?; }
    # An older bridge without mr_get: the container token reads the request of the work tree's project (transition path).
    if [ "$_b_rc" -eq 4 ] && [[ "$_b_mr" =~ ^[0-9]+$ ]]; then
        . "$_AC_HERE/lib/gitlab-api-base.sh" 2>/dev/null || true
        . "$_AC_HERE/lib/gitlab-curl.sh" 2>/dev/null || true
        _api="$(gitlab_api_base STORY_GITLAB_API 2>/dev/null || true)"
        _tok=""; command -v gitlab_pick_token >/dev/null 2>&1 && gitlab_pick_token _tok "${KYKLOS_STORY_TOKEN_ENV:-}" "${STORY_GITLAB_TOKEN_ENV:-}" "${KYKLOS_ISSUES_TOKEN_ENV:-}" GITLAB_TOKEN KYKLOS_ISSUES_TOKEN || true
        _b_proj="$(git -C "$(_story_repo_of_cwd)" remote get-url origin 2>/dev/null | sed -E 's#^[a-z]+://[^/]+/##; s#^[^@]+@[^:]+:##; s#\.git$##; s#/#%2F#g')"
        [ -n "$_b_proj" ] || _b_proj="${STORY_GITLAB_PROJECT:-}"
        if [ -n "$_api" ] && [ -n "$_tok" ] && [ -n "$_b_proj" ]; then
            command -v coordination_read_fallback >/dev/null 2>&1 && coordination_read_fallback automerge-guard "the bridge has no mr_get verb"
            _b_text="$(gitlab_curl "$_tok" -s --max-time 12 "$_api/projects/$_b_proj/merge_requests/$_b_mr" 2>/dev/null || true)"
            _b_rc=0
        fi
    fi
    _b_src="$(printf '%s' "$_b_text" | jq -r 'select(type == "object") | .source_branch // empty' 2>/dev/null)"
    _b_url="$(printf '%s' "$_b_text" | jq -r 'select(type == "object") | (.url // .web_url) // empty' 2>/dev/null)"
    _b_tgt="$(printf '%s' "$_b_text" | jq -r 'select(type == "object") | .target_branch // empty' 2>/dev/null)"
    { [ "$_b_rc" -eq 0 ] && [ -n "$_b_src" ] && [ -n "$_b_tgt" ]; } \
        || block "Merge BLOCKED: the bridge could not describe merge request !${_b_mr:-?} (its source and target branch), so the guard cannot tell whether it is a story branch that must land on develop.$(_bridge_reason) Retry once the bridge answers.$([ "$_b_rc" -eq 4 ] && printf ' %s' "$(_access_reason)")"
    story_target_check_named "${_bridge_proj:-$_b_repo}" "$_b_url" "$_b_src" "$(printf 'decided\n%s' "$_b_tgt")"
}

# Creating, editing or merging a request through the bridge (mr_create, mr_update, mr_merge): the target rule only.
# mr_create names its branches; the other two name a request, read through the bridge.
if [ "$_mode" = "bridge-target" ]; then
    _story_check_off && exit 0
    if [ "$TOOL_NAME" = "mcp__KyklosBridge__mr_create" ]; then
        _c_src="$(printf '%s' "$INPUT" | jq -r '.tool_input.source_branch // empty' 2>/dev/null)"
        _c_tgt="$(printf '%s' "$INPUT" | jq -r '.tool_input.target_branch // empty' 2>/dev/null)"
        { [ -n "$_c_src" ] && [ -n "$_c_tgt" ]; } \
            || block "Merge request BLOCKED: the merge request to create names no source or target branch, so the guard cannot tell whether it lands on the trunk its branch merges into."
        _c_named="${_bridge_proj:-$(printf '%s' "$INPUT" | jq -r '.tool_input.repository // empty' 2>/dev/null)}"
        # A call that names only a folder: the bridge says which project the folder is bound to.
        [ -n "$_c_named" ] || [ -z "$(printf '%s' "$INPUT" | jq -r '.tool_input.tree // empty' 2>/dev/null)" ] \
            || _c_named="$(_bridge_named_project | jq -r '.project.path // empty' 2>/dev/null)"
        story_target_check_named "$_c_named" "" "$_c_src" "$(printf 'decided\n%s' "$_c_tgt")"
    else
        _story_bridge_check
    fi
    exit 0
fi

# [CySec] [RiskMitigation RA-01] [RiskMitigation RA-02] Bounds the only per-arm way past the coverage verdict (CWE-863):
# one arm, one repository, expiring, audited; it never lifts the merged-result check (RA-03).
readonly OK_NAME=automerge-coverage-ok
# refuse_coverage REPO STORY MESSAGE [CONTENT] -> the coverage verdict for REPO is a refusal: spend a one-shot override
# set for exactly that repository (audited, admits this one arm), else block with MESSAGE and the override's name.
# CONTENT is the fingerprint of the code the verdict judged (covered_content). An owner's override excuses that code, not
# one attempt: once spent, it keeps admitting a retry of the same agent's arm of the same story in the same repository for
# as long as that content is unchanged (a refused push, a trunk merge that changed none of those files), each use audited
# and still checked against the Named Cause; any change to the covered code needs the owner again (override_hold_admits).
refuse_coverage() {
    local repo="$1" story="$2" msg="$3" content="${4:-}"
    [ "$_AC_PROBE" = 1 ] && block_state "$msg"
    # Named Cause: the one-shot override is spent only on a story that names the cause of its gap (an open item that
    # removes it, or an accepted figure); the bridge decides it, and without its answer the marker stays unspent.
    # 784-P6-interim (delete with this guard when story 741 ports it): the bridge is asked about the story in ITS project,
    # as the one repository resolver names it for the armed repository, never the session's STORY_GITLAB_PROJECT (empty
    # in a session of another project, so the override was never spent there).
    local _ocp
    _ocp="$(_ac_story_project "$repo" "$story")"
    if ls "$(override_state_dir)/$OK_NAME".* >/dev/null 2>&1 \
       && ! override_cause_named "$_ocp" "$story" "$OK_NAME"; then
        block_state "$msg The one-shot $OK_NAME override is set but was NOT spent: $OVERRIDE_CAUSE_WHY."
    fi
    if override_take "$OK_NAME" "$(override_scope_of "$repo")" "$INPUT"; then
        command -v escape_audit >/dev/null 2>&1 && escape_audit "$OK_NAME" "mode=$_mode story=$story repo=$repo arm=$(printf '%s' "$_arm_text" | grep -oE 'merge_requests/[0-9]+' | head -1)" 2>/dev/null || true
        override_hold_keep "$OK_NAME" "$(override_scope_of "$repo")" "$INPUT" "$story" "$content" 2>/dev/null || true
        echo "[kyklos] auto-merge coverage guard: OVERRIDDEN ($OK_NAME spent) for story ${story:-?} in $repo: this arm passes WITHOUT an authentic Test Discipline verdict, and a retry passes too while the covered code stays as it is. Refusal it replaced: $msg" >&2
        return 0
    fi
    if override_hold_admits "$OK_NAME" "$(override_scope_of "$repo")" "$INPUT" "$story" "$content"; then
        override_cause_named "$_ocp" "$story" "$OK_NAME" \
            || block_state "$msg The $OK_NAME override spent on story ${story:-?} would still hold for this unchanged code, but $OVERRIDE_CAUSE_WHY."
        command -v escape_audit >/dev/null 2>&1 && escape_audit "$OK_NAME-held" "mode=$_mode story=$story repo=$repo spent=$OVERRIDE_HOLD_SET" 2>/dev/null || true
        echo "[kyklos] auto-merge coverage guard: the owner's $OK_NAME override for story ${story:-?} (spent $OVERRIDE_HOLD_SET) still holds: the code it covered is unchanged, so this arm passes again WITHOUT an authentic Test Discipline verdict. Refusal it replaced: $msg" >&2
        return 0
    fi
    block "$msg One-shot override, only when the user decides so and the verdict cannot be settled by a reasonable run (the story names the cause of the gap): the user's one-shot approval is the path. It is spent by the first arm it admits and audited, and then holds for a retry while the covered code is unchanged: bash $OVERRIDE_MARKER_CLI set $OK_NAME <repo-dir>, in a separate command."
}
# defer_refusal REPO STORY MESSAGE -> note a coverage refusal; the verdict is given once every repository is judged, so a
# marker is never spent on an arm that another repository refuses anyway.
# The fingerprint of the code being judged rides along (_covered), set per repository before each refusal.
_ref_repo=(); _ref_story=(); _ref_msg=(); _ref_content=(); _covered=""
defer_refusal() { _ref_repo+=("$1"); _ref_story+=("$2"); _ref_msg+=("$3"); _ref_content+=("$_covered"); }
# covered_content REPO JUDGED HERE FILE... -> one fingerprint of the files' content at the judged head (the work tree's
# content when the judged head is the checkout): what an override of this verdict excuses. A file that cannot be read
# counts as "missing", so its later appearance changes the fingerprint.
covered_content() {
    local repo="$1" judged="$2" here="$3" f id; shift 3
    for f in "$@"; do
        if [ "$judged" = "$here" ]; then id="$(git -C "$repo" hash-object -- "$repo/$f" 2>/dev/null)"
        else id="$(git -C "$repo" rev-parse -q --verify "$judged:$f" 2>/dev/null)"; fi
        printf '%s\t%s\n' "$f" "${id:-missing}"
    done | LC_ALL=C sort | sha256sum | cut -c1-64
}

# ---- 1b. Merged-result check (owner-approved blocking rule, independent of the coverage opt-out) ----------------
# GitLab CE has no merged-results pipelines: a merge request pipeline tests the branch head, not the merge into the
# current target. Two branches green on their own can make a red trunk. So an arm (or an API merge) is refused unless
# the branch already contains the target's current head (the commit CI tested is then what lands), OR the target's new
# commits change none of the files the branch changes and no build-wide file changed on either side
# (lib/merged-result.sh; for an API arm or merge the bridge's mr_get answers that comparison). Unknown is refused.
# [CySec] Integrity of the shared trunk (CWE-841, improper enforcement of a behavioural workflow).
if [ "$_mode" = "api" ] || [ "$_mode" = "apimerge" ]; then
    _mr_projs="$(printf '%s' "$_arm_text" | grep -oE 'projects/[^/[:space:]"'"'"'?]+/merge_requests/[0-9]+' | sort -u)"
    [ "$(printf '%s' "$_mr_projs" | grep -c .)" -eq 1 ] || block "Merge BLOCKED: the call must name exactly one merge request as .../projects/<id or url-encoded path>/merge_requests/<n>/..., so the guard can check that the branch contains the target's current head."
    _mr_proj="$(printf '%s' "$_mr_projs" | sed -E 's#^projects/##; s#/merge_requests/.*##')"
    _mr_iid="${_mr_projs##*/}"
    . "$_AC_HERE/lib/gitlab-api-base.sh" 2>/dev/null || true
    . "$_AC_HERE/lib/gitlab-curl.sh" 2>/dev/null || true
    . "$_AC_HERE/lib/coordination-read.sh" 2>/dev/null || true
    _api="$(gitlab_api_base STORY_GITLAB_API 2>/dev/null || true)"
    _tok=""; command -v gitlab_pick_token >/dev/null 2>&1 && gitlab_pick_token _tok "${KYKLOS_STORY_TOKEN_ENV:-}" "${STORY_GITLAB_TOKEN_ENV:-}" "${KYKLOS_ISSUES_TOKEN_ENV:-}" GITLAB_TOKEN KYKLOS_ISSUES_TOKEN || true
    # The bridge answers first (mr_get, with its own token); the container token is the transition path only.
    _mr_json=""; _mrrc=4
    if command -v coordination_read >/dev/null 2>&1; then
        _mr_text="$(coordination_read mr_get "$(jq -cn --arg p "$(printf '%s' "$_mr_proj" | sed 's/%2[Ff]/\//g')" --arg n "$_mr_iid" '{project:$p, merge_request:$n}')" 2>/dev/null)"; _mrrc=$?
        # The project goes as the API address names it (a numeric id or a path); the bridge resolves either to the
        # configured project it is, and refuses one it does not serve. The request's state, arm and the project's CI
        # state travel along, so the hand-merge and no-CI rules below judge the bridge's answer as they judge GitLab's.
        [ "$_mrrc" -eq 0 ] && _mr_json="$(printf '%s' "$_mr_text" | jq -c '{diverged_commits_count: .behind_target, target_branch: .target_branch, merged_result_ok: .merged_result_ok, overlap_files: .overlap_files, merged_result_refusal: .merged_result_refusal, state: .state, auto_merge: .auto_merge, merge_request: .merge_request, sha: .sha, project_ci: .project_ci, source_branch: .source_branch, url: .url, head_pipeline_status: .head_pipeline_status}' 2>/dev/null || true)"
        [ "$_mrrc" -eq 3 ] && block_state "Merge BLOCKED: the bridge could not read merge request !$_mr_iid, so the guard cannot check that it contains its target's current head.$(_bridge_reason) It never lets a merge through unchecked; retry once the bridge answers."
    fi
    if [ "$_mrrc" -ne 0 ]; then
        [ -n "$_api" ] && [ -n "$_tok" ] || block_state "Merge BLOCKED: the guard cannot reach GitLab (the bridge has no mr_get, and no API address or token is configured), so it cannot check that merge request !$_mr_iid contains its target's current head. It never lets a merge through unchecked. $(_access_reason)"
        command -v coordination_read_fallback >/dev/null 2>&1 && coordination_read_fallback automerge-guard "the bridge has no mr_get verb"
        _mr_json="$(gitlab_curl "$_tok" -s --max-time 12 "$_api/projects/$_mr_proj/merge_requests/$_mr_iid?include_diverged_commits_count=true" 2>/dev/null || true)"
    fi
    _behind="$(printf '%s' "$_mr_json" | jq -r '.diverged_commits_count // empty' 2>/dev/null || true)"
    _target="$(printf '%s' "$_mr_json" | jq -r '.target_branch // "its target"' 2>/dev/null || echo 'its target')"
    # The story target rule, on the request as GitLab (or the bridge) describes it. A request whose target is read but
    # whose source branch is not cannot be told apart from a story's, so it is refused.
    if ! _story_check_off && printf '%s' "$_mr_json" | json_test 'type == "object" and (.target_branch | type) == "string"'; then
        _mr_src="$(printf '%s' "$_mr_json" | jq -r '.source_branch // empty' 2>/dev/null)"
        [ -n "$_mr_src" ] || block "Merge BLOCKED: the source branch of merge request !$_mr_iid could not be read, so the guard cannot tell whether it is a story branch that must land on develop. Retry once GitLab answers."
        story_target_check_named "$_mr_proj" "$(printf '%s' "$_mr_json" | jq -r '(.url // .web_url) // empty' 2>/dev/null)" "$_mr_src" "$(printf 'decided\n%s' "$(printf '%s' "$_mr_json" | jq -r '.target_branch')")"
    fi
    # A hand merge (or an arm) of a merge request GitLab already merged, closed, or (for a hand merge) will merge on its
    # own is refused with the reason, before any other check: there is nothing for the agent to merge.
    _mr_row="$(mr_row_of "$_mr_json")"
    if [ -n "$_mr_row" ]; then
        IFS=$'\t' read -r _mr_state _mr_armed _ _mr_tgt <<< "$_mr_row"
        # No CI: an armed request of a project without a pipeline never merges itself, so its API merge is the agent's
        # to do (the merged-result check below still applies). The bridge's project_ci answers first ("none" only when
        # GitLab confirmed it); without one (an older bridge, the token read) the guard asks GitLab with its token.
        # [CySec] Fail closed (CWE-636): "configured", "unknown" or an unreadable answer keeps the request's CI rule.
        _no_ci_merge=0
        if [ "$_mode" = apimerge ] && [ "$_mr_state" = opened ] && [ "$_mr_armed" = true ]; then
            _mr_pci="$(printf '%s' "$_mr_json" | jq -r '.project_ci // empty | tostring' 2>/dev/null)"
            if [ "$_mr_pci" = none ]; then
                _no_ci_merge=1
            elif [ -z "$_mr_pci" ]; then
                _mr_ref="$(printf '%s' "$_mr_json" | jq -r '.sha // .source_branch // empty' 2>/dev/null)"
                mr_project_has_no_ci "$_api" "$_tok" "$_mr_proj" "$_mr_ref" && _no_ci_merge=1
            fi
        fi
        if { [ "$_mr_state" != opened ] || [ "$_mode" = apimerge ]; } && [ "$_no_ci_merge" = 0 ]; then
            _why="$(mr_hand_merge_explain "$_mr_state" "$_mr_armed" "$_mr_iid" "$_mr_tgt")" && block_state "$_why"
        fi
    fi
    [[ "$_behind" =~ ^[0-9]+$ ]] || block_state "Merge BLOCKED: GitLab did not say whether merge request !$_mr_iid contains the current head of $_target, so the merge stays refused. Retry once GitLab answers."
    if [ "$_behind" -gt 0 ]; then
        # [RiskMitigation RA-03] Behind: admitted only on the bridge's file comparison saying exactly true (an older bridge, or the direct token
        # read, carries none, so the branch must contain the target's head as before).
        if [ "$(printf '%s' "$_mr_json" | jq -r '.merged_result_ok == true' 2>/dev/null)" != true ]; then
            _ovl="$(printf '%s' "$_mr_json" | jq -r '(.overlap_files // []) | if type == "array" then map(tostring) | join(", ") else "" end' 2>/dev/null)"
            _mrw="$(printf '%s' "$_mr_json" | jq -r '.merged_result_refusal // empty | tostring' 2>/dev/null)"
            if [ -n "$_ovl" ]; then _why=" The target's new commits change files this branch also changes, or a build-wide file: ${_ovl}."
            elif [ -n "$_mrw" ]; then _why=" ${_mrw}"
            else _why=" Whether the target's new commits touch the branch's files was not answered (the bridge's mr_get gives that comparison), so it is not assumed."
            fi
            block_state "Merge BLOCKED: merge request !$_mr_iid is $_behind commit(s) behind $_target. Its pipeline tested the branch without them, so the result that would land was never tested.${_why} Merge $_target into the branch (git fetch origin && git merge origin/$_target), push, wait for the new pipeline, then arm again."
        fi
    fi
elif [ "$_mode" = "bridge" ]; then
    # mr_auto_merge applies the merged-result rule (lib/merged-result.sh's twin) in the bridge itself; the story target
    # rule is read here from the bridge's own mr_get. An unreadable request is refused (fail closed).
    _story_check_off || _story_bridge_check
else
    if [ "$_mode" = "push" ]; then _mrr="$(git_target_repo_dir "$CMD_REAL" "$HOOK_CWD" "$PROJECT_DIR" push)"
    else
        # glab: judge the repository the command runs in, following a `cd` before the call (as the API path does).
        # Cut the text at the glab command itself (not at the first "glab" anywhere: a folder may be named so).
        _gpre="$(printf '%s' "$_arm_text" | sed -E 's/(^|[;&|({[:space:]\/\\])glab[[:space:]]+mr[[:space:]]+merge([[:space:]].*)?$/\1/')"
        _gcd="$(cmd_last_cd_dir "$_gpre")"
        case "$_gcd" in *'$('*|*'`'*|*'${'*) block "Merge BLOCKED: the folder this glab merge runs in is computed by the shell (a substitution feeds the cd), so the guard cannot check that the branch contains its target's current head. Run it from the branch's work tree." ;; esac
        if [ -n "$_gcd" ]; then case "$_gcd" in /*) : ;; *) _gcd="$HOOK_CWD/$_gcd" ;; esac; else _gcd="$HOOK_CWD"; fi
        _mrr="$(git -C "$_gcd" rev-parse --show-toplevel 2>/dev/null || true)"
        # glab merges the merge request of the checked-out branch unless told otherwise. A named merge request (an id
        # or another branch) or another repository (-R/--repo) is not what this work tree holds, so it cannot be judged.
        _gargs="$(printf '%s' "$_arm_text" | sed -nE 's/.*(^|[;&|({[:space:]\/\\])glab[[:space:]]+mr[[:space:]]+merge([[:space:]]+|$)//p' | head -1 \
            | sed -E 's/[;&|].*//' | awk '{ for (i = 1; i <= NF; i++) {
                if ($i ~ /^(-R|--repo)(=|$)/) { print "--repo"; exit }
                if ($i ~ /^(-m|--message|--squash-message|--sha)$/) { i++; continue }
                if ($i ~ /^-/) continue
                print $i; exit } }')"
        if [ -n "$_gargs" ] && [ -n "$_mrr" ]; then
            _gcur="$(git -C "$_mrr" rev-parse --abbrev-ref HEAD 2>/dev/null)"
            [ "$_gargs" = "$_gcur" ] || block "Merge BLOCKED: this glab merge names '$_gargs', not the merge request of the branch checked out in '$_mrr', so the guard cannot check what it would land. Run 'glab mr merge' with no merge request named, from the branch's work tree."
        fi
    fi
    [ -n "$_mrr" ] || block "Merge BLOCKED: this merge does not run inside a git work tree, so the guard cannot check that the branch contains its target's current head. Run it from the branch's work tree."
    [ "$_mrr" = "__UNDECIDABLE__" ] && block "Merge BLOCKED: the repository of this push cannot be determined (a command substitution feeds it), so the guard cannot check that the branch contains its target's current head."
    # The commit judged is the one the push sends: the source of its refspec, not the checked-out HEAD (a push of
    # another branch arms that branch). More than one refspec, or a source that does not resolve, cannot be judged.
    _mrhead=HEAD; _mrbr=""
    if [ "$_mode" = "push" ]; then
        [ "$(push_positionals "$CMD_REAL" | grep -c .)" -le 2 ] || block "Merge BLOCKED: this push names more than one refspec, so the guard cannot tell which branch it arms. Push the one branch to arm on its own."
        push_options "$CMD_REAL" | grep -cxE -e '--all|--branches|--mirror' >/dev/null \
            && block "Merge BLOCKED: this push sends every branch (--all, --branches or --mirror), so the guard cannot tell which branch it arms. Push the one branch to arm on its own (git push ... origin <branch>)."
        _psrc="$(push_refspec_src "$CMD_REAL")"
        # Without a refspec, git's configuration decides what is pushed (remote.<name>.push, push.default=matching,
        # or the same set for one command with -c or GIT_CONFIG_*): the checked-out HEAD is then not known to be it.
        if [ -z "$_psrc" ]; then
            if printf '%s' "$CMD_REAL" | grep -ciE 'push\.default|\.push[[:space:]]*=|GIT_CONFIG' >/dev/null \
               || [ -n "$(git -C "$_mrr" config --get-regexp '^remote\..*\.push$' 2>/dev/null)" ] \
               || [ "$(git -C "$_mrr" config --get push.default 2>/dev/null)" = matching ]; then
                block "Merge BLOCKED: this push names no branch and git's configuration (a push refspec or push.default) decides what it sends, so the guard cannot tell which branch it arms. Name the branch: git push ... origin <branch>."
            fi
        fi
        if [ -n "$_psrc" ]; then
            _mrhead="$(git -C "$_mrr" rev-parse --verify -q "$_psrc^{commit}" 2>/dev/null)" \
                || block "Merge BLOCKED: the branch this push sends ('$_psrc') does not resolve to a commit in '$_mrr', so the guard cannot check that it contains its target's current head."
        fi
        _mrbr="$(push_refspec_dest "$CMD_REAL")"; [ "$_mrbr" = HEAD ] && _mrbr=""
    fi
    [ -n "$_mrbr" ] || _mrbr="$(git -C "$_mrr" symbolic-ref -q --short HEAD 2>/dev/null || true)"

    # Which trunk the merge request lands on. A push-option arm or a glab merge does not carry it, and guessing it from
    # the nearest history is wrong whenever two trunks tie (after a release develop holds all of main, so a hotfix
    # forked from main ties): the change would be judged against a trunk it never lands on. The known target decides
    # (the push's merge_request.target option, the branch's open merge request), then GitFlow naming; when it still
    # cannot be told apart, the branch must contain the head of every candidate (lib/merged-result.sh).
    . "$_AC_HERE/lib/gitlab-api-base.sh" 2>/dev/null || true
    . "$_AC_HERE/lib/gitlab-curl.sh" 2>/dev/null || true
    . "$_AC_HERE/lib/coordination-read.sh" 2>/dev/null || true
    _api="$(gitlab_api_base STORY_GITLAB_API 2>/dev/null || true)"
    _tok=""; command -v gitlab_pick_token >/dev/null 2>&1 && gitlab_pick_token _tok "${KYKLOS_STORY_TOKEN_ENV:-}" "${STORY_GITLAB_TOKEN_ENV:-}" "${KYKLOS_ISSUES_TOKEN_ENV:-}" GITLAB_TOKEN KYKLOS_ISSUES_TOKEN || true
    _oproj="$(git -C "$_mrr" remote get-url origin 2>/dev/null | sed -E 's#^[a-z]+://[^/]+/##; s#^[^@]+@[^:]+:##; s#\.git$##; s#/#%2F#g')"
    _known=""; _amb=0; _creating=0; _def=""
    if [ "$_mode" = "push" ]; then
        # The target option as git sends it: only the push's OWN options count (push_option_values), so an option-like
        # word of another command in the line (`echo -o merge_request.target=x; git push ...`) never names the target.
        # A value the shell computes, a target mentioned anywhere else in the line, or one set in the repository's
        # push.pushOption configuration makes the target unknown, and an unknown target is judged by the strict rule.
        # [CySec] Mitigates CWE-693: the merged-result check cannot be steered to a trunk the request does not land on.
        _topts="$(push_option_values "$CMD_REAL" | grep -E '^merge_request\.target=' || true)"
        _known="$(printf '%s\n' "$_topts" | sed -nE 's/^merge_request\.target=//p')"
        printf '%s\n' "$_known" | grep -cE '[$`"'"'"'\\]' >/dev/null && _amb=1
        [ "$(printf '%s' "$CMD_REAL" | grep -oE 'merge_request\.target=' | grep -c .)" -gt "$(printf '%s' "$_topts" | grep -c .)" ] && _amb=1
        git -C "$_mrr" config --get-all push.pushOption 2>/dev/null | grep -cE 'merge_request\.target=' >/dev/null && _amb=1
        # An option the shell may rewrite (a quote, a variable, a backtick or a backslash in it), or a merge_request option
        # name this guard does not know, could still be the target once the shell expands it: the target is unknown.
        push_option_values "$CMD_REAL" | grep -cE '[$`"'"'"'\\]' >/dev/null && _amb=1
        # An option source the shared reader cannot show (a GIT_CONFIG_* variable, -c include.path, an alias,
        # --config-env) may set another target: the named one does not decide alone.
        push_options_unknown "$CMD_REAL" >/dev/null && _amb=1
        push_option_values "$CMD_REAL" | grep -E '^merge_request\.' \
            | grep -cvE '^merge_request\.(create|target|merge_when_pipeline_succeeds|auto_merge|remove_source_branch|title|description|label|unlabel|assign|unassign|draft|milestone|squash)(=|$)' >/dev/null && _amb=1
        # Only one push per command may arm or create a request: a second push in the same line would not be judged.
        # (Not in the mr-hands-off probe: there a refusal would let the create through unarmed with a note, while
        # mr-hands-off itself refuses an unarmed create of a story branch.)
        [ "${KYKLOS_AUTOMERGE_PROBE:-}" != 1 ] && [ "$(mr_command_segments "$CMD_REAL" | grep -cE '(^|[[:space:]/(`])git([[:space:]]+-[^[:space:]]+([[:space:]]+[^-[:space:]][^[:space:]]*)?)*[[:space:]]+push([[:space:]]|$)')" -gt 1 ] \
            && block "Merge BLOCKED: this command holds more than one git push and one of them arms or creates a merge request, so the guard could not judge each of them. Run the push that arms (or creates) the merge request as a command of its own."
        mr_push_creates "$CMD_REAL" && _creating=1
    fi
    # The target of the branch's open merge request: the bridge first, the container token as the transition path.
    _mrread=0; _mrasked=0
    if [ -n "$_mrbr" ] && [ -n "$_oproj" ]; then
        _mrl=""; _mrlrc=4; _mrasked=1
        if command -v coordination_read >/dev/null 2>&1; then
            _mrl="$(coordination_read mr_list "$(jq -cn --arg p "$(printf '%s' "$_oproj" | sed 's/%2[Ff]/\//g')" --arg b "$_mrbr" '{project:$p, source_branch:$b, state:"opened"}')" 2>/dev/null)"; _mrlrc=$?
            [ "$_mrlrc" -eq 0 ] && _mrl="$(printf '%s' "$_mrl" | jq -c '.merge_requests | select(type == "array")' 2>/dev/null || true)"
        fi
        if [ "$_mrlrc" -eq 4 ] && [ -n "$_api" ] && [ -n "$_tok" ]; then
            _mrl="$(gitlab_curl "$_tok" -s --max-time 12 "$_api/projects/$_oproj/merge_requests?state=opened&per_page=20&source_branch=$(jq -rn --arg b "$_mrbr" '$b|@uri')" 2>/dev/null \
                | jq -c 'select(type == "array")' 2>/dev/null || true)"
        fi
        # Read only when an answer came back and it is a list (json_test refuses an empty or cut answer). The reader is
        # loaded: the hook refused at its top without it. [CySec] CWE-636
        printf '%s' "$_mrl" | json_test 'type == "array"' && _mrread=1
        _known="$(printf '%s\n%s\n' "$_known" "$(printf '%s' "$_mrl" | jq -r '.[]? | .target_branch // empty' 2>/dev/null)")"
        if [ "$_creating" = 1 ] && _ac_bridge_session; then
            # The default branch as GitLab names it, through the bridge; never origin/HEAD as last fetched.
            _ac_resolve "$(jq -cn --arg r "$(_ac_origin "$_mrr")" '{repository:$r, trunk:true}')"
            _def="$(printf '%s' "$_AC_RESOLVED" | jq -r '.trunk.default_branch // empty' 2>/dev/null)"
            [ -n "$_def" ] || block_state "Merge BLOCKED: the bridge did not name the default branch of this repository's project, so the guard cannot tell which trunk the new merge request lands on, and it never takes origin/HEAD as last fetched instead. Retry once the bridge answers."
        elif [ "$_creating" = 1 ] && [ -n "$_api" ] && [ -n "$_tok" ]; then
            _def="$(gitlab_curl "$_tok" -s --max-time 12 "$_api/projects/$_oproj" 2>/dev/null | jq -r '.default_branch // empty' 2>/dev/null || true)"
        fi
    fi
    if [ "$_creating" = 1 ] && [ -z "$_def" ] && ! _ac_bridge_session; then
        _def="$(git -C "$_mrr" symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null || true)"; _def="${_def#origin/}"
    fi
    # The open merge request's target could not be read and the push neither creates the request nor names the target:
    # the branch name must not decide (the request may land elsewhere), so the strict rule judges it.
    if [ "$_mrread" = 0 ] && [ "$_creating" = 0 ] && [ -z "$(printf '%s' "$_known" | tr -d '[:space:]')" ]; then _amb=1; fi
    _choice="$(merged_result_target_choice "$_mrr" "$_mrbr" "$_known" "$_amb" "$_creating" "$_def")"
    if [ -z "$_choice" ]; then
        [ "$(git -C "$_mrr" rev-parse --is-shallow-repository 2>/dev/null)" = "true" ] \
            && block_state "Merge BLOCKED: '$_mrr' is a shallow clone whose history does not reach the point where this branch forked from its target, so the guard cannot check that the branch contains the target's current head. Run 'git fetch --unshallow' (or deepen the fetch), then arm again."
        block_state "Merge BLOCKED: the target this branch forked from cannot be resolved in '$_mrr' (no origin/develop, origin/main or origin/master, or KYKLOS_CHANGE_BASE_REF='${KYKLOS_CHANGE_BASE_REF:-}' does not exist), so the guard cannot check that the branch contains the target's current head. Fetch it ('git fetch origin'), or set KYKLOS_CHANGE_BASE_REF to the branch's target (e.g. origin/develop), then arm again."
    fi
    story_target_check "$_mrr" "$_mrbr" "$_choice"
    # _target_head <ref> -> sets _tsha, _rsha and _where for the target <ref>. The local trunk ref may be stale (last
    # fetched before the target moved); when GitLab can be asked, its answer about the branch's real head decides.
    _target_head() {
        _tref="$1"; _rsha=""; _tbr="${1#origin/}"
        if [ "$_tbr" != "$_tref" ] && _ac_bridge_session; then
            # The target's real head through the bridge (project_resolve's branch field); a bridge that cannot read it
            # refuses, the local ref as last fetched never stands in.
            _ac_resolve "$(jq -cn --arg r "$(_ac_origin "$_mrr")" --arg b "$_tbr" '{repository:$r, branch:$b}')"
            local _bt="$_AC_RESOLVED"
            _rsha="$(printf '%s' "$_bt" | jq -r '.branch.head // empty' 2>/dev/null)"
            [[ "$_rsha" =~ ^[0-9a-f]{40}$ ]] || block_state "Merge BLOCKED: the bridge could not read the head of $_tbr on GitLab ($(printf '%s' "$_bt" | jq -r '.branch.error // "the branch does not exist there"' 2>/dev/null)), so the guard cannot check that the branch contains the target's current head, and it never uses the local $_tref as last fetched instead. Retry once the bridge answers."
        elif [ "$_tbr" != "$_tref" ] && [ -n "$_oproj" ] && [ -n "$_api" ] && [ -n "$_tok" ]; then
            _rsha="$(gitlab_curl "$_tok" -s --max-time 12 "$_api/projects/$_oproj/repository/branches/$(jq -rn --arg b "$_tbr" '$b|@uri')" 2>/dev/null | jq -r '.commit.id // empty' 2>/dev/null || true)"
        fi
        if [[ "$_rsha" =~ ^[0-9a-f]{40}$ ]]; then
            _tsha="$_rsha"; _where="$_tbr on GitLab (${_rsha:0:8}); the local $_tref may be stale"
        else
            _rsha=""; _tsha="$(git -C "$_mrr" rev-parse --verify -q "$_tref^{commit}" 2>/dev/null || true)"; _where="$_tref (as last fetched)"
        fi
    }
    if [ "$(printf '%s\n' "$_choice" | head -1)" = strict ]; then
        # The target cannot be told apart: no file comparison, the branch must contain the head of every candidate.
        _cands="$(printf '%s\n' "$_choice" | sed '1d' | paste -sd, - | sed 's/,/, /g')"
        while IFS= read -r _c; do
            [ -n "$_c" ] || continue
            _target_head "$_c"
            if [ -z "$_tsha" ] || ! git -C "$_mrr" merge-base --is-ancestor "$_tsha" "$_mrhead" 2>/dev/null; then
                block_state "Merge BLOCKED: the target of this merge request cannot be told apart among $_cands (no merge_request.target option, no open merge request read, no GitFlow branch name that decides it), so the branch must contain the current head of each, and it does not contain $_where. Name the target in the push (git push -o merge_request.target=<branch> ...), or merge that target in first (git fetch origin && git merge $_tref), push, then arm again."
            fi
        done <<< "$(printf '%s\n' "$_choice" | sed '1d')"
    else
        _target_head "$(printf '%s\n' "$_choice" | sed -n 2p)"
        [ -n "$_tsha" ] || _tsha="$_tref"
        # [RiskMitigation RA-03] Every push-option and glab arm is judged by the one shared rule.
        _mrv="$(merged_result_git_verdict "$_mrr" "$_tsha" "$_mrhead")"
        _mrrc=$?
        # A branch admitted only because its files are disjoint from the target's new commits must be judged against the
        # target's real head: when GitLab could not be asked, the local ref may be stale and newer target commits unseen.
        if [ "$_mrrc" -eq 0 ] && ! [[ "$_rsha" =~ ^[0-9a-f]{40}$ ]] && ! git -C "$_mrr" merge-base --is-ancestor "$_tsha" "$_mrhead" 2>/dev/null; then
            _mrrc=2; _mrv="the current head of the target could not be read from GitLab, and the local $_tref may be stale"
        fi
        case $_mrrc in
            0) : ;;
            1) block_state "Merge BLOCKED: this branch does not contain the current head of $_where, and the target's new commits change files this branch also changes, or a build-wide file: $(printf '%s' "$_mrv" | paste -sd, - | sed 's/,/, /g'). Its pipeline would test a branch without those commits. Merge it in first (git fetch origin && git merge $_tref), push, then arm again." ;;
            *) block_state "Merge BLOCKED: this branch does not contain the current head of $_where, and whether the target's new commits touch the branch's files cannot be checked: $_mrv. Its pipeline would test a branch without those commits. Merge it in first (git fetch origin && git merge $_tref), push, then arm again." ;;
        esac
    fi
fi
[ "$_mode" = "apimerge" ] && exit 0   # a plain API merge is judged by the merged-result check only

# ---- 1c. The merge request being armed names the story and the head that are judged ---------------------------------
# (784-arm-mr: kept with the guard until story 741 ports it.) An arm of a merge request is judged for THAT request: its
# story is the one its source branch names and its head is the request's head commit, never the branch or commit the
# work tree happens to have checked out (arming one story's request while the checkout is on another story's branch
# was judged with the other story's facts). A push judges the branch it pushes.
# [CySec] Prevents CWE-863 "Incorrect Authorization": the coverage verdict is given for the change being merged.
_arm_branch=""; _arm_sha=""; _arm_unreadable=""
# An answer that names no head or branch is refused by step 1d below, in every repository: the commit an arm would merge
# must be known before anything is judged.
case "$_mode" in
    api) _arm_branch="$(printf '%s' "${_mr_json:-}" | jq -r '.source_branch // empty' 2>/dev/null || true)"
         _arm_sha="$(printf '%s' "${_mr_json:-}" | jq -r '.sha // empty' 2>/dev/null || true)"
         # The request's head commit is what is merged; a local branch of the same name may be behind it, so an answer
         # without the head is refused rather than judged by the local tip.
         [ -n "$_arm_sha" ] || _arm_unreadable="Auto-merge arming BLOCKED: the merge request's answer names no head commit, so the commit this arm would merge cannot be checked; it is never judged by a local branch tip instead. Retry once GitLab (or the bridge's mr_get) answers with it." ;;
    bridge)
        _bmr="$(printf '%s' "$INPUT" | jq -r '.tool_input.merge_request // empty | tostring' 2>/dev/null || true)"
        . "$_AC_HERE/lib/coordination-read.sh" 2>/dev/null || true
        if [ -n "$_bmr" ] && command -v coordination_read >/dev/null 2>&1; then
            _bmr_text="$(coordination_read mr_get "$(_mr_ref_args "$_bmr")" 2>/dev/null)" \
                && { _arm_branch="$(printf '%s' "$_bmr_text" | jq -r '.source_branch // empty' 2>/dev/null || true)"
                     _arm_sha="$(printf '%s' "$_bmr_text" | jq -r '.sha // empty' 2>/dev/null || true)"; }
        fi
        # An answer that came back without the branch or the head is said so (with the start of what it said): a read that
        # failed and a read that answered too little are different problems.
        _bmr_said=""
        [ -n "${_bmr_text:-}" ] && { [ -z "$_arm_branch" ] || [ -z "$_arm_sha" ]; } && _bmr_said=" The bridge answered, but its answer names no source branch or head commit: $(printf '%s' "$_bmr_text" | tr '\n' ' ' | cut -c1-200)."
        [ -n "$_arm_branch" ] && [ -n "$_arm_sha" ] || _arm_unreadable="Auto-merge arming BLOCKED: merge request !${_bmr:-?} could not be read through the bridge (mr_get), so the story and the commit this arm would merge cannot be told; it is never judged by the work tree's checkout instead.$(_bridge_reason)${_bmr_said:-} Retry once the bridge answers." ;;
    push) _arm_branch="${_mrbr:-}" ;;
esac
case "$_arm_branch$_arm_sha" in *[!A-Za-z0-9._/-]*) block_state "Auto-merge arming BLOCKED: the merge request's source branch or head ($_arm_branch $_arm_sha) is not a plain git name." ;; esac

# ---- 1d. The head pipeline of the merge request being armed has not already failed ----------------------------------
# A project that does not require a green pipeline (only_allow_merge_if_pipeline_succeeds off) merges an armed request at
# once when its head pipeline has already finished, whatever its result: arming after a red run lands the red head. So an
# arm of an existing request (the API, the bridge, a glab merge of the branch's open request) is refused while its head
# pipeline has failed, was canceled or was skipped, as GitLab (or the bridge) reports it. An answer that names the head
# pipeline only by its number is asked for that pipeline's status (ci_pipeline_get); a status that cannot be read then is
# refused. No head pipeline yet, a running or pending one (what auto-merge waits for), and a push that arms (it starts a
# new pipeline) are not refused here. Independent of the coverage opt-out.
# [CySec] Enforces CWE-841 "Improper Enforcement of Behavioral Workflow": auto-merge never lands a head whose pipeline is red.
_head_pipeline_check() {   # <merge request JSON object> <arguments naming its project or repository, JSON>
    local mr="$1" where="${2:-}" hps hpid got
    [ -n "$where" ] || where='{}'
    [ -n "$mr" ] || return 0
    hps="$(printf '%s' "$mr" | jq -r 'select(type == "object") | (.head_pipeline_status // (.head_pipeline | objects | .status) // empty) | tostring' 2>/dev/null || true)"
    if [ -z "$hps" ]; then
        hpid="$(printf '%s' "$mr" | jq -r 'select(type == "object") | ((.head_pipeline | numbers) // (.head_pipeline | objects | .id) // empty) | tostring' 2>/dev/null || true)"
        if [[ "$hpid" =~ ^[0-9]+$ ]]; then
            . "$_AC_HERE/lib/coordination-read.sh" 2>/dev/null || true
            got=""; command -v coordination_read >/dev/null 2>&1 \
                && got="$(coordination_read ci_pipeline_get "$(printf '%s' "$where" | jq -c --arg p "$hpid" '. + {pipeline:$p}')" 2>/dev/null)"
            hps="$(printf '%s' "$got" | jq -r 'select(type == "object") | (.status // .pipeline.status // empty) | tostring' 2>/dev/null || true)"
            # [RiskMitigation RA-01] A head pipeline whose status cannot be read is refused, never taken as not failed.
            [ -n "$hps" ] || block_state "Auto-merge arming BLOCKED: merge request !${_mr_iid:-${_bmr:-?}} has head pipeline $hpid, but its status could not be read, so the guard cannot tell whether it already failed (GitLab would then merge a red head at once).$(_bridge_reason) Retry once the bridge answers."
        fi
    fi
    case "$hps" in
        failed|canceled|cancelled|canceling|skipped)
            block_state "Auto-merge arming BLOCKED: the head pipeline of merge request !${_mr_iid:-${_bmr:-?}} has status '$hps'. On a project that does not require a green pipeline, GitLab merges an armed request at once when its pipeline has already finished, so arming now would land a head whose pipeline is not green. Fix the failure and push (or retry the pipeline when the failure was not the change's), then arm while the new pipeline runs or once it passed." ;;
    esac
    return 0
}
# A request the guard could not read is never taken as "nothing to check": the check would then pass a red head on
# exactly the read that failed. A glab merge whose list was read and is empty arms nothing, and passes; one in a
# repository without an origin was never asked (glab itself has no request to merge there). An api or bridge arm whose
# request was not read, or was read without its head commit, is refused at this step in every repository; the
# per-repository check further down applies only to a repository holding code the ledger judges, so it cannot be the
# only refusal.
# [CySec] Fail closed (CWE-636): an unread merge request is refused, in every repository, with or without C#.
# [RiskMitigation RA-01] A red head is never merged because the read of its merge request failed.
_unread_request() {   # <what could not be read>
    block_state "Auto-merge arming BLOCKED: $1 could not be read, so the guard cannot tell whether its head pipeline already failed (on a project that does not require a green pipeline, GitLab would then merge a red head at once). Arm again once GitLab answers."
}
# A merge request as read: an object that names its head commit. An error text, an empty answer or an error object
# (a 404 names no head) is not one.
_is_request() { printf '%s' "$1" | json_test 'type == "object" and (.sha | type) == "string" and .sha != ""'; }
# glab merges the open merge request of the branch it runs on. A list element names the request but not its head
# pipeline (the bridge's list carries no pipeline fields), so every listed request is read in full, through the
# bridge's mr_get first and the container token as the transition path, and each one is checked. A request that
# cannot be read, or an element that names no number, is refused.
# [CySec] Fail closed (CWE-636): a list element is never judged as a whole request.
_glab_requests_check() {
    local where n got
    where="$(jq -cn --arg p "$(printf '%s' "${_oproj:-}" | sed 's/%2[Ff]/\//g')" '{project:$p}')"
    . "$_AC_HERE/lib/coordination-read.sh" 2>/dev/null || true
    while IFS= read -r n; do
        [[ "$n" =~ ^[0-9]+$ ]] || _unread_request "an open merge request of branch '${_mrbr:-?}' (the list names no number for it)"
        got=""
        command -v coordination_read >/dev/null 2>&1 \
            && got="$(coordination_read mr_get "$(printf '%s' "$where" | jq -c --arg n "$n" '. + {merge_request:$n}')" 2>/dev/null)"
        if ! _is_request "$got" && [ -n "${_api:-}" ] && [ -n "${_tok:-}" ]; then
            got="$(gitlab_curl "$_tok" -s --max-time 12 "$_api/projects/$_oproj/merge_requests/$n" 2>/dev/null || true)"
        fi
        _is_request "$got" || _unread_request "merge request !$n of branch '${_mrbr:-?}'"
        _mr_iid="$n" _head_pipeline_check "$got" "$where"
    # An element that is not an object is read as "none" and refused above, so one odd element never stops the read
    # of the elements after it. An empty list prints no line, so a blank line is an element with an empty number: refused
    # too, never skipped.
    done < <(printf '%s' "${_mrl:-}" | jq -r 'if type == "array" then .[] | (if type == "object" then ((.merge_request // .iid // "none") | tostring) else "none" end) else empty end' 2>/dev/null)
}
# [RiskMitigation RA-01] Every route refuses an unread merge request before its head pipeline is judged: the api and
# bridge arms through _arm_unreadable, the glab merge through _unread_request.
case "$_mode" in
    api) [ -z "${_arm_unreadable:-}" ] || block_state "$_arm_unreadable"
         _head_pipeline_check "${_mr_json:-}" "$(jq -cn --arg p "$(printf '%s' "${_mr_proj:-}" | sed 's/%2[Ff]/\//g')" '{project:$p}')" ;;
    bridge) [ -z "${_arm_unreadable:-}" ] || block_state "$_arm_unreadable"
            _head_pipeline_check "${_bmr_text:-}" "$(_mr_ref_args "" | jq -c 'del(.merge_request)')" ;;
    glab) [ "${_mrasked:-0}" = 0 ] || [ "${_mrread:-0}" = 1 ] || _unread_request "the list of open merge requests of branch '${_mrbr:-?}'"
          _glab_requests_check ;;
esac

# ---- 2. Opt-out (explicit, greppable, audited) -----------------------------------------------------------------
if kyklos_control_off "${KYKLOS_AUTOMERGE_COVERAGE:-}"; then
    [ "$_AC_PROBE" = 1 ] && exit 0
    command -v escape_audit >/dev/null 2>&1 && escape_audit "automerge-coverage-off" "mode=$_mode" 2>/dev/null || true
    echo "[kyklos] auto-merge coverage guard: OFF (KYKLOS_AUTOMERGE_COVERAGE=off) — arming allowed without a Test Discipline verdict." >&2
    exit 0
fi

# _ac_repos_of_project <id> <path> -> sets _match to the repositories of _repos that ARE the project: the one their
# settings declare (by id or path) or the one their origin names.
# [RiskMitigation RA-04] Match by exact id or by the full path GitLab itself reports, never a partial name (CWE-639).
_ac_repos_of_project() {
    local id="$1" path repo declared origin
    path="$(_story_project_path "$2")"
    _match=()
    for repo in "${_repos[@]}"; do
        declared="$(sed -n 's/^[[:space:]]*STORY_GITLAB_PROJECT=//p' "$repo/.claude/standards.env" 2>/dev/null | tail -1 | tr -d '"'"'"' \r')"
        origin="$(_story_project_path "$(git -C "$repo" remote get-url origin 2>/dev/null)")"
        if [ -n "$declared" ] && { [ "$declared" = "$id" ] || { [ -n "$path" ] && [ "$(_story_project_path "$declared")" = "$path" ]; }; }; then _match+=("$repo")
        elif [ -n "$origin" ] && [ -n "$path" ] && [ "$origin" = "$path" ]; then _match+=("$repo")
        fi
    done
}

# _ac_workspace_clones -> the top folder of each repository cloned inside the session's workspace, one per line.
_ac_workspace_clones() {
    local marker
    find "$PROJECT_DIR" -maxdepth 5 -name node_modules -prune -o -name .git -prune -print 2>/dev/null \
        | while IFS= read -r marker; do git -C "$(dirname "$marker")" rev-parse --show-toplevel 2>/dev/null; done | sort -u
}

# ---- 3. Which repositories does the change live in? ------------------------------------------------------------
_repos=()
if [ "$_mode" = "push" ]; then
    _t="$(git_target_repo_dir "$CMD_REAL" "$HOOK_CWD" "$PROJECT_DIR" push)"
    _repos+=("$_t")
else
    _t="$(git -C "$HOOK_CWD" rev-parse --show-toplevel 2>/dev/null || true)"
    [ -n "$_t" ] || _t="$(git -C "$PROJECT_DIR" rev-parse --show-toplevel 2>/dev/null || true)"
    [ -n "$_t" ] && _repos+=("$_t")
    # Companion workspace: the C# lives in the nested source repo, while the API call runs from the companion root.
    for _base in "$HOOK_CWD" "$PROJECT_DIR"; do
        [ -n "$_base" ] && git -C "$_base/Repo" rev-parse --is-inside-work-tree >/dev/null 2>&1 && _repos+=("$(git -C "$_base/Repo" rev-parse --show-toplevel)")
    done
    # An API call names the merge request's project in its URL. Judge only a repository that IS that project: a
    # command run from another repository must not borrow that repository's (clean, C#-free) change set.
    # [CySec] Closes the wrong-repository bypass of the coverage gate (CWE-863, incorrect authorization).
    _bridge_origin=""; _bridge_tree=""
    if [ "$_mode" = "bridge" ]; then
        _bridge_origin="$(printf '%s' "$INPUT" | jq -r '.tool_input.repository // empty' 2>/dev/null || true)"
        _bridge_tree="$(printf '%s' "$INPUT" | jq -r '.tool_input.tree // empty' 2>/dev/null || true)"
    fi
    if [ "$_mode" = "bridge" ] && [ -n "${_bridge_proj:-}$_bridge_origin$_bridge_tree" ]; then
        # The tool call names its project, its repository's origin or its folder (a host path, which only the bridge can
        # read): judge only a repository that IS that project (the same rule as the API path).
        _proj_id=""; _proj_path=""
        case "${_bridge_proj:-}" in *[!0-9]*) _proj_path="$_bridge_proj" ;; *) _proj_id="${_bridge_proj:-}" ;; esac
        [ -n "${_bridge_proj:-}" ] || _proj_path="$(_story_project_path "$_bridge_origin")"
        _ac_repos_of_project "$_proj_id" "$_proj_path"
        if [ "${#_match[@]}" -eq 0 ]; then
            # The project can be another repository cloned inside the workspace, and the call may name it by its id, its
            # configured name or its folder while the clone knows only its origin: the bridge says the id and the path. When it does not
            # answer, only what the call said is compared; nothing is matched on a guess.
            _named="$(_bridge_named_project)"
            _named_id="$(printf '%s' "$_named" | jq -r '.project.id // empty' 2>/dev/null || true)"
            _named_path="$(printf '%s' "$_named" | jq -r '.project.path // empty' 2>/dev/null || true)"
            [ -z "$_named_id" ] || _proj_id="$_named_id"
            [ -z "$_named_path" ] || _proj_path="$_named_path"
            while IFS= read -r _r; do [ -n "$_r" ] && _repos+=("$_r"); done <<< "$(_ac_workspace_clones)"
            _ac_repos_of_project "$_proj_id" "$_proj_path"
        fi
        # No repository here is the one the call names, however it names it: refused, and never judged in the session's own
        # repository, which may hold nothing to judge. A backstop: a request that could not be read was already refused at
        # step 1d, with the bridge's words saying why; this line refuses it again should step 1d ever be skipped.
        # [CySec] Prevents CWE-636 "Not Failing Securely": an unknown repository never passes as one without changed code.
        [ "${#_match[@]}" -gt 0 ] || [ -z "$_arm_unreadable" ] || block_state "$_arm_unreadable"
        [ "${#_match[@]}" -gt 0 ] || block "Auto-merge arming BLOCKED: mr_auto_merge arms a merge request of project '${_bridge_proj:-${_bridge_origin:-$_bridge_tree}}', but the session works in a repository that is not that project and no repository cloned inside its workspace is, so the guard would check the wrong change set. Arm it from a session working in that project's work tree."
        _repos=("${_match[@]}")
    fi
    if [ "$_mode" = "api" ]; then
        # The call may run from another folder than the shell started in: `cd <tree> && curl ...` or
        # `git -C <tree> ...` before it. Add that folder's repository to the candidates.
        _pre="${_arm_text%%merge_requests*}"
        _cd="$(cmd_last_cd_dir "$_pre")"
        case "$_cd" in *'$('*|*'`'*|*'${'*) _cd="" ;; esac
        if [ -n "$_cd" ]; then
            case "$_cd" in /*) : ;; *) _cd="$HOOK_CWD/$_cd" ;; esac
            _t="$(git -C "$_cd" rev-parse --show-toplevel 2>/dev/null || true)"
            [ -n "$_t" ] && _repos+=("$_t")
        fi
        # Every project the command names. More than one is refused: a read of a clean project's merge request
        # beside the arm of another project's would otherwise be judged against the clean one.
        _url_projs="$(printf '%s' "$_arm_text" | grep -oE 'projects/[^/[:space:]"'"'"'?]+/merge_requests' | sed -E 's#^projects/##; s#/merge_requests$##; s/%2[Ff]/\//g' | sort -u)"
        [ "$(printf '%s' "$_url_projs" | grep -c .)" -le 1 ] || block "Auto-merge arming BLOCKED: this command names merge requests of more than one project ($(printf '%s' "$_url_projs" | tr '\n' ' ')), so the guard cannot tell which repository's C# change the arm concerns. Arm one merge request per command, run from that branch's work tree."
        _url_proj="$_url_projs"
        [ -n "$_url_proj" ] || block "Auto-merge arming BLOCKED: the merge request's project cannot be read from the API call, so the guard cannot tell which repository's C# change it must check. Write the call with an explicit .../projects/<id or url-encoded path>/merge_requests/<n>/merge URL."
        # The URL may name the project by numeric id or by path; a repository declares one or the other. Know both:
        # the merge request answer (already read above) carries the id, and GitLab maps an id to its path.
        _proj_id=""; _proj_path=""
        case "$_url_proj" in
            *[!0-9]*) _proj_path="$_url_proj" ;;
            *) _proj_id="$_url_proj" ;;
        esac
        [ -n "$_proj_id" ] || _proj_id="$(printf '%s' "${_mr_json:-}" | jq -r '.project_id // empty' 2>/dev/null || true)"
        if [ -z "$_proj_path" ] && [ -n "$_proj_id" ] && _ac_bridge_session; then
            # The path GitLab reports for the id, through the bridge; an empty path is never assumed.
            _ac_resolve "$(jq -cn --arg p "$_proj_id" '{project:$p}')"
            _proj_path="$(printf '%s' "$_AC_RESOLVED" | jq -r '.project.path // empty' 2>/dev/null)"
        elif [ -z "$_proj_path" ] && [ -n "$_proj_id" ] && [ -n "${_api:-}" ] && [ -n "${_tok:-}" ]; then
            _proj_path="$(gitlab_curl "$_tok" -s --max-time 12 "$_api/projects/$_proj_id" 2>/dev/null | jq -r '.path_with_namespace // empty' 2>/dev/null || true)"
        fi
        _ac_repos_of_project "$_proj_id" "$_proj_path"
        [ "${#_match[@]}" -gt 0 ] || block "Auto-merge arming BLOCKED: this call arms a merge request of project '$_url_proj', but it runs from a repository that is not that project, so the guard would check the wrong change set. Run it from a work tree of the branch being merged (cd into it, or git -C), where the change can be judged by the Test Discipline verdict."
        _repos=("${_match[@]}")
    fi
fi
[ "${#_repos[@]}" -gt 0 ] || block "Auto-merge arming BLOCKED: this command arms auto-merge, but it does not run inside a git work tree, so its changed C# and shell files cannot be judged by the Test Discipline verdict. Run it from the repository whose branch is being merged. (Opt-out, if the user decides so: KYKLOS_AUTOMERGE_COVERAGE=off.)"

# is_test_code PATH -> rc 0 for test code: a path segment that IS test/tests or ends in Test/Tests after a
# separator or as a capitalised word (Foo.Tests, UnitTests, tests), or a *Test.cs / *Tests.cs file. Case matters, so
# a production folder or file that merely ends in lowercase "test" (Latest/, Contest.cs) is NOT exempted.
is_test_code() { printf '%s' "$1" | grep -cE '(^|/)([Tt]ests?|[^/]*[._-][Tt]ests?|[^/]*Tests?)(/|$)|(Tests?|[._-][Tt]ests?)\.cs$' >/dev/null; }

# _ac_quoted_judged NAME -> rc 0 for a name in git's quoted form (a line break in it: it cannot be opened) whose ending
# makes it a file the ledger judges; such a file is judged (fail closed), never skipped.
_ac_quoted_judged() { case "$1" in \"*.cs\"|\"*.CS\"|\"*.sh\"|\"*.bash\") return 0 ;; esac; return 1; }

# _ac_dirty_judged REPO -> print each uncommitted (or untracked) path of REPO's work tree that the content ledger judges
# (proof_tool_is_judged_code, the first line read from the work tree), one per line: a C# file, or a shell script by its
# name or its shebang. Names are read as git stores them (`git status -z`: a space or a non-ASCII letter is never quoted),
# a name with a line break printed in git's quoted form. A renamed or copied entry is judged by its new name; a deleted
# file by its name alone. rc 1 when git status fails: the work tree's state is then unknown, never read as clean.
# [CySec] Prevents CWE-636 "Not Failing Securely": a failed git status never reads as "no uncommitted change", and a
# name git would quote is never read as a file that does not exist. [RiskMitigation RA-05]
_ac_dirty_judged() {
    local entry path skip=0 listing rc=0
    listing="$(mktemp 2>/dev/null)" && [ -n "$listing" ] || return 1
    git -C "$1" status --porcelain=v1 -z --untracked-files=all > "$listing" 2>/dev/null || rc=1
    if [ "$rc" = 0 ]; then
        while IFS= read -r -d '' entry; do
            # a rename or copy entry is followed by its source name, which names no file of the work tree
            if [ "$skip" = 1 ]; then skip=0; continue; fi
            [ "${#entry}" -gt 3 ] || continue
            case "${entry:0:2}" in R?|C?|?R|?C) skip=1 ;; esac
            path="${entry:3}"
            proof_tool_is_judged_code "$path" "$(proof_tool_first_line "$1/$path")" || continue
            case "$path" in *$'\n'*) path="\"${path//$'\n'/\\n}\"" ;; esac
            printf '%s\n' "$path"
        done < "$listing"
    fi
    rm -f "${listing:?}"
    return "$rc"
}

# _ac_holds_judged REPO [COMMIT] -> rc 0 when the files of COMMIT (the commit being armed; REPO's HEAD when none is named)
# hold anything the content ledger judges: a C# file, or a shell script by its name or its shebang (a file without an
# extension is judged by its first line as the commit holds it). The commit is asked, never the index or the work tree, so
# a file removed from the index only still counts. Names are read unquoted (-z). A commit or listing that cannot be read
# answers rc 0 too: what the repository holds is then unknown, so the arm is judged, never skipped.
# [CySec] Prevents CWE-636 "Not Failing Securely": a git failure never reads as "nothing to judge", and the checkout
# never answers for a commit it is not (the armed head may add the repository's first code). [RiskMitigation RA-05]
_ac_holds_judged() {
    local repo="$1" commit="${2:-}" listing path
    [ -n "$commit" ] || commit="$(git -C "$repo" rev-parse -q --verify HEAD 2>/dev/null)" || return 0
    listing="$(git -C "$repo" ls-tree -r -z --name-only "$commit" 2>/dev/null | _proof_tool_raw_names; exit "${PIPESTATUS[0]}")" || return 0
    while IFS= read -r path; do
        case "$path" in *.cs|*.CS|*.sh|*.bash) return 0 ;; esac
        _ac_quoted_judged "$path" && return 0
    done <<< "$listing"
    while IFS= read -r path; do
        [ -n "$path" ] || continue
        case "${path##*/}" in *.*) continue ;; esac
        proof_tool_is_shell_script "$path" "$(proof_tool_first_line_at "$repo" "$commit" "$path")" && return 0
    done <<< "$listing"
    return 1
}

# ledger_answers_story REPO STORY [JUDGED] -> rc 0 when the bridge's one Test Discipline verdict (verify_proof_token,
# answered by the content ledger from every source of evidence) is "authentic" for STORY and the head it judged is the
# commit being armed (JUDGED, the checkout when not given). The floor and what counts as production code are the
# bridge's call, never this hook's. Anything else (no bridge, a refusal, gaps, unavailable, another head) answers rc 1
# with LEDGER_REASON naming why. The only off switch, KYKLOS_AUTOMERGE_LEDGER=off, refuses: it never admits.
# [CySec] CWE-636: fails closed; only an "authentic" answer for the armed head admits.
LEDGER_REASON=""
ledger_answers_story() {
    local repo="$1" story="$2" judged="${3:-}" here project="" text answered verdict dirty
    LEDGER_REASON=""
    if kyklos_control_off "${KYKLOS_AUTOMERGE_LEDGER:-}"; then LEDGER_REASON="the ledger check is off (KYKLOS_AUTOMERGE_LEDGER=off)"; return 1; fi
    # JUDGED is the commit being armed (784-arm-mr); the checkout when none is named.
    here="$(git -C "$repo" rev-parse HEAD 2>/dev/null)"; [ -n "$judged" ] || judged="$here"
    # The verdict reads committed content only: an uncommitted C# or shell edit of the checkout is refused first.
    if [ "$judged" = "$here" ]; then
        dirty="$(_ac_dirty_judged "$repo")" || { LEDGER_REASON="the work tree's state cannot be read (git status failed)"; return 1; }
        dirty="$(printf '%s\n' "$dirty" | sed '/^$/d' | head -3 | tr '\n' ' ')"
        if [ -n "$dirty" ]; then LEDGER_REASON="the work tree holds uncommitted C# or shell changes (${dirty% }), which the verdict cannot answer for: commit them"; return 1; fi
    fi
    # The story's project, as the bridge's one repository resolver names it for this repository (a bridge serving several
    # projects answers each story in its own project's tree), or the session's story project when only that one holds the
    # story (_ac_story_project); without an answer the question names none, as before.
    project="$(_ac_story_project "$repo" "$story")"
    # The one Test Discipline answer: the bridge's verdict (the content ledger, composed from every source of evidence),
    # asked through the library's one bridge call, which shares the hook run's wait budget (a companion and its nested
    # source are two calls; their waits together stay under the hook's own time limit).
    # The commit being armed is named to the bridge (head), so the verdict judges exactly it against its own merge base,
    # whatever other open branches the story has; a bridge that predates the argument refuses it, and the answer's head is
    # still compared with it below.
    text="$(_PTG_CALL_WHOLE=1 proof_receipt_call verify_proof_token "$(jq -cn --arg s "$story" --arg p "$project" --arg h "$judged" '{dimension:"Test Discipline", story:$s, purpose:"arm"} + (if $p == "" then {} else {project:$p} end) + (if ($h | test("^[0-9a-f]{40}$")) then {head:$h} else {} end)')")" \
        || { LEDGER_REASON="${text:-the bridge could not be asked}${project:+ (project $project)}"; return 1; }
    verdict="$(printf '%s\n' "$text" | head -1 | tr -d '\r')"
    # A pending answer is no verdict yet: the story head's CI evidence is still being read into the ledger.
    if proof_tool_is_pending "$verdict"; then LEDGER_PENDING=1; else LEDGER_PENDING=0; fi
    if [ "$verdict" != "authentic" ]; then LEDGER_REASON="$(printf '%s' "$text" | head -4 | tr '\n' ' ' | cut -c1-400)"; return 1; fi
    answered="$(printf '%s\n' "$text" | sed -n "s/.*story ${story} at \([0-9a-f]\{7,40\}\).*/\1/p" | head -1)"
    [ -n "$answered" ] || { LEDGER_REASON="the verdict names no head for story ${story}"; return 1; }
    case "$judged" in
        "$answered"*) return 0 ;;
        *) LEDGER_REASON="the verdict judged ${answered}, not the commit being armed (${judged:0:12}): push the branch so the bridge reads it"; return 1 ;;
    esac
}

# ---- 4. Judge each repository's change set ---------------------------------------------------------------------
# (784-arm-mr) The repositories that hold the armed head: a companion and its nested source are both candidates, and the
# armed head lives in one of them; a repository that lacks it is skipped while another holds it, and the arm is refused
# only when none does (fetch it first).
_arm_holders=0
if [ -n "$_arm_sha" ]; then
    for _r in "${_repos[@]}"; do
        git -C "$_r" rev-parse --verify -q "${_arm_sha}^{commit}" >/dev/null 2>&1 && _arm_holders=$((_arm_holders + 1))
    done
fi
_seen=""
for _r in "${_repos[@]}"; do
    case " $_seen " in *" $_r "*) continue ;; esac; _seen="$_seen $_r"
    git -C "$_r" rev-parse --is-inside-work-tree >/dev/null 2>&1 || block "Auto-merge arming BLOCKED: '$_r' is not a git work tree, so its changed C# and shell files cannot be judged by the Test Discipline verdict."
    # The head judged (784-arm-mr): the armed merge request's head commit, or the pushed branch's tip; the checkout only
    # when it is that commit (or nothing names one). Another head is judged from git alone: its own change since its trunk.
    _here="$(git -C "$_r" rev-parse HEAD 2>/dev/null || true)"; _judged="$_here"
    if [ -n "$_arm_sha" ]; then
        if ! _judged="$(git -C "$_r" rev-parse --verify -q "${_arm_sha}^{commit}" 2>/dev/null)"; then
            [ "$_arm_holders" -gt 0 ] && continue   # another candidate repository holds the armed head: the change is judged there
            # No repository holds it, so what it holds is unknown: refused, never skipped as "no code".
            block_state "Auto-merge arming BLOCKED: the head ${_arm_sha} of the merge request being armed (branch ${_arm_branch:-?}) is not in '$_r', so its change cannot be checked. Fetch it (git -C $_r fetch origin ${_arm_branch:-<its branch>}), then arm again."
        fi
    elif [ -n "$_arm_branch" ] && _t="$(git -C "$_r" rev-parse --verify -q "refs/heads/${_arm_branch}^{commit}" 2>/dev/null)"; then
        _judged="$_t"
    fi
    # Only where it matters: a repository whose judged commit holds no code the ledger judges has nothing this guard judges.
    # The commit is asked, never the checkout (R11): the armed head may add the repository's first code.
    _ac_holds_judged "$_r" "$_judged" || continue
    # Fail closed when the branch's change set cannot be known.
    if ! proof_tool_change_base "$_r" >/dev/null 2>&1; then
        if [ "$(git -C "$_r" rev-parse --is-shallow-repository 2>/dev/null)" = "true" ]; then
            block_state "Auto-merge arming BLOCKED: '$_r' is a shallow clone whose history does not reach the point where this branch forked from its trunk, so the branch's changed C# files cannot be determined. Run 'git fetch --unshallow' (or deepen the fetch), then arm auto-merge again."
        fi
        block_state "Auto-merge arming BLOCKED: the trunk this branch forked from cannot be resolved in '$_r' (no origin/develop, origin/main or origin/master, or KYKLOS_CHANGE_BASE_REF='${KYKLOS_CHANGE_BASE_REF:-}' does not exist), so the branch's changed C# files cannot be determined. Fetch the trunk ('git fetch origin'), or set KYKLOS_CHANGE_BASE_REF to the branch's target (e.g. origin/develop), then arm auto-merge again."
    fi
    # A backstop: step 1d has already refused an api or bridge arm whose request names no head or branch, in every
    # repository; this refuses it again where the repository holds code the ledger judges.
    if [ -n "$_arm_unreadable" ]; then
        block_state "$_arm_unreadable"
    fi
    # The change set: a git diff that fails is refused, never read as "nothing changed" (R11).
    # [CySec] Prevents CWE-636 "Not Failing Securely": every read of the change set reports its exit status.
    # [RiskMitigation RA-05]
    if [ "$_judged" = "$_here" ]; then
        _changed="$(proof_tool_changed_files "$_r")" \
            || block_state "Auto-merge arming BLOCKED: the change set of '$_r' cannot be read (a git diff of the working tree or of the branch since its trunk failed), so its changed C# and shell files cannot be judged. Check the repository ('git -C $_r status', 'git -C $_r diff HEAD'), then arm again."
    else
        _jbase="$(proof_tool_change_base_ref "$_r" "$_judged" 2>/dev/null)" \
            || block_state "Auto-merge arming BLOCKED: the trunk the armed branch ${_arm_branch:-?} forked from cannot be resolved in '$_r', so its changed C# files cannot be determined. Fetch the trunk ('git fetch origin'), then arm again."
        _changed="$(git -C "$_r" diff -z --name-only "${_jbase#* }" "$_judged" 2>/dev/null | _proof_tool_raw_names; exit "${PIPESTATUS[0]}")" \
            || block_state "Auto-merge arming BLOCKED: the change set of the armed head ${_judged:0:12} cannot be read in '$_r' (git diff failed), so its changed C# and shell files cannot be judged. Check the repository ('git -C $_r diff ${_jbase#* } ${_judged:0:12}'), then arm again."
    fi
    # The files the content ledger judges (C#, and a shell script by its name or its shebang, as the bridge's rule decides:
    # proof_tool_is_judged_code); which of them is production code is the bridge's call. The first line is read where the
    # judged head holds the file: the work tree when it is the checkout, else the commit.
    _judged_files=()
    while IFS= read -r _f; do
        [ -n "$_f" ] || continue
        # A name with a line break arrives in git's quoted form and cannot be opened: it is judged (fail closed), not skipped.
        if _ac_quoted_judged "$_f"; then _judged_files+=("$_f"); continue; fi
        if [ "$_judged" = "$_here" ]; then
            [ -f "$_r/$_f" ] || continue
            proof_tool_is_judged_code "$_f" "$(proof_tool_first_line "$_r/$_f")" || continue
        else
            git -C "$_r" cat-file -e "$_judged:$_f" 2>/dev/null || continue
            proof_tool_is_judged_code "$_f" "$(proof_tool_first_line_at "$_r" "$_judged" "$_f")" || continue
        fi
        _judged_files+=("$_f")
    done <<< "$_changed"
    [ "${#_judged_files[@]}" -gt 0 ] || continue

    # The story (784-arm-mr): the one the armed request's (or pushed) branch names, else the checkout's when it is the
    # judged head; another head's story is never read from the checkout.
    _story=""
    [ -n "$_arm_branch" ] && _story="$(_proof_tool_story_key "$(story_num_from_branch "$_arm_branch")")"
    [ -n "$_story" ] || [ "$_judged" != "$_here" ] || _story="$(_proof_tool_detect_story "$_r")"
    # The refusal names the files that look like production code (the bridge decides; this is only for the message).
    _named=(); for _f in "${_judged_files[@]}"; do is_test_code "$_f" || _named+=("$_f"); done
    [ "${#_named[@]}" -gt 0 ] || _named=("${_judged_files[@]}")
    _list="$(printf '%s, ' "${_named[@]}")"; _list="${_list%, }"
    _covered="$(covered_content "$_r" "$_judged" "$_here" "${_judged_files[@]}")"
    if [ -z "$_story" ]; then
        _only_tests=1
        for _f in "${_judged_files[@]}"; do is_test_code "$_f" || _only_tests=0; done
        [ "$_only_tests" = 1 ] && continue
        block_state "Auto-merge arming BLOCKED: this change touches C# or shell (${_list}) but no story can be derived from the branch or the last commit in '$_r', so the bridge cannot be asked for its Test Discipline verdict. Put the work on a feature/story-<N>-... branch (or add 'Refs: #<N>' to the commit), then arm auto-merge. A plain push without auto-merge is still allowed."
    fi
    # The one Test Discipline answer is the bridge's verdict, composed from every source of evidence (host runs, CI
    # pipelines, imported receipts). This hook judges nothing itself.
    LEDGER_PENDING=0
    if ledger_answers_story "$_r" "$_story" "$_judged"; then continue; fi
    # [CySec] Prevents CWE-636 "Not Failing Securely": a pending answer still refuses the arm, but it is not a gap: no host
    # run settles it and no override is offered for it, only a wait for the CI read.
    if [ "${LEDGER_PENDING:-0}" = 1 ]; then
        block_state "Auto-merge arming WAITS: the bridge's Test Discipline answer for story ${_story} at ${_judged:0:12} is pending (${LEDGER_REASON}): $(proof_tool_pending_wait_step). Arm again then. A plain push without auto-merge is still allowed."
    fi
    defer_refusal "$_r" "$_story" "Auto-merge arming BLOCKED: this change touches C# or shell (${_list}) and the bridge's Test Discipline verdict for story ${_story} at ${_judged:0:12} is not authentic: ${LEDGER_REASON}. $(proof_tool_coverage_next_step "$_story") Every passing run, on the host or in CI, adds to the ledger; then arm again. A plain push without auto-merge is still allowed." && continue
done
case "${#_ref_repo[@]}" in
    0) : ;;
    1) refuse_coverage "${_ref_repo[0]}" "${_ref_story[0]}" "${_ref_msg[0]}" "${_ref_content[0]}" ;;
    *) block_state "$(printf '%s ' "${_ref_msg[@]}")This arm is refused in ${#_ref_repo[@]} repositories (${_ref_repo[*]}); a one-shot override names one repository, so it is not used here: settle each with runs the ledger records." ;;
esac
exit 0
