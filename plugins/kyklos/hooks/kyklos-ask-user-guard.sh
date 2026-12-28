#!/usr/bin/env bash
# kyklos-ask-user-guard.sh (Kyklos) — PreToolUse(AskUserQuestion). A question to the owner is asked on GitLab first,
# on the story it concerns (`story ask` posts the note and blocks the story on it); the terminal question tool carries
# only the owner-blocker line ("Blocked on you: ... <the asking note's link>?"), and only once every story it names is
# blocked on that note. Every other question is refused with that route, an always-stop decision (a publish,
# destructive GitLab administration, a public-bound push, a new blocking gate) included, so no decision exists only in
# a terminal. It also closes the loophole where the agent DEFERS by asking instead of deciding: a prioritization or
# preference question is refused with its own reason.
#
# FAIL-OPEN on any parse error (never wedge). Escape (one-shot): `bash hooks/lib/override-marker.sh set ask-user-ok <your-working-folder>`
# in a SEPARATE prior step to allow the next single question. Disable entirely with KYKLOS_ASK_USER_GUARD=0.
# Wired: PreToolUse, matcher AskUserQuestion.
# [json-answer-required] Every answer this hook reads goes through the JSON reader; without it a check would exit 127
# and fall into a fail-open path, so the hook refuses by name instead (a broken install). [CySec] CWE-636
# The one route every refusal ends on (round-2 design note of the ask-on-GitLab change): the story ask command and
# nothing else, so no refusal can name an override or invite a re-ask here. Every refusal below appends it.
ASK_ROUTE="Ask it on its story: story ask <id> --file <file> --searched \"<what you looked at>\" posts the note and blocks the story on it."
. "$(dirname "${BASH_SOURCE[0]}")/lib/json-escape.sh" 2>/dev/null || true   # kyklos_json_escape: the one escaper for text inside a JSON answer
. "$(dirname "${BASH_SOURCE[0]}")/lib/json-answer.sh" 2>/dev/null
if ! command -v json_test >/dev/null 2>&1; then
    printf '{"decision":"block","reason":"BLOCKED (%s): the JSON reader hooks/lib/json-answer.sh did not load (broken install), so this check cannot run. Reinstall or repin the kyklos plugin.%s"}\n' "$(basename "$0")" "$(. "$(dirname "${BASH_SOURCE[0]}")/lib/help-link.sh" 2>/dev/null && kyklos_help_json_suffix broken-install)"
    exit 0
fi
# [RiskMitigation RA-01] A broken rulebook (missing, empty or cut short) refuses by name. [CySec] CWE-636
# The refusal is asked whatever the load answered: an empty or missing reader defines nothing, so the guard names the
# file on stderr and exits 2, which refuses the tool (the one form every guard uses, lib/rulebook.sh).
. "$(dirname "${BASH_SOURCE[0]}")/lib/rulebook.sh" 2>/dev/null || :; declare -F kyklos_rulebook_or_refuse >/dev/null || { echo "kyklos: hooks/lib/rulebook.sh is missing or cut short; reinstall the plugin" >&2; exit 2; }; kyklos_rulebook_or_refuse || exit 2
set +e -uo pipefail

# shellcheck source=lib/control-switch.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib/control-switch.sh" 2>/dev/null || true   # kyklos_control_off: the one control-switch reader
kyklos_control_off "${KYKLOS_ASK_USER_GUARD:-}" && exit 0
INPUT="$(cat || true)"
command -v jq >/dev/null 2>&1 || exit 0
# SHARED prohibited-prioritization detector — the SAME one the continue-guard applies to plain-prose questions
# at Stop; its phrases (and the ones this guard asks through it, from rulebook.sh) come from the catalogs of the shared
# rulebook. A detector that does not load refuses every question below, naming the file (fail closed).
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/ask-detect.sh" 2>/dev/null || true

. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/override-marker.sh"   # override_take: the scoped, expiring one-shot override
# One-shot override, spent only when this guard would block (a question that passes leaves it in place).
ask_block() {
  override_take ask-user-ok "$(override_hook_scope "$INPUT")" "$INPUT" && { echo "[kyklos] ask-user gate: OVERRIDDEN once (ask-user-ok spent)." >&2; exit 0; }
  printf '{"decision":"block","reason":"BLOCKED (ask-user-guard): %s"}' "$(kyklos_json_escape "$1")"
  exit 0
}

# The concatenated question + option text, lowercased, so a tell ANYWHERE in the prompt (question or option) is read.
Q="$(printf '%s' "$INPUT" | jq -r '[(.tool_input.questions[]? | .question, (.options[]?.label // empty), (.options[]?.description // empty))] | join(" ")' 2>/dev/null | tr '[:upper:]' '[:lower:]' || true)"
[ -n "$Q" ] || exit 0   # cannot parse the questions -> fail-open (never block on uncertainty)

# OWNER-WAITING CLAIMS: a question whose text says something waits on the owner, in any wording ("still waits on you",
# "your decision is still open", "needs your agreement", the owner-blocker line), is asked only when the claim is true
# now. The one shared claim check the continue guard applies at Stop (owner_claim_verify, lib/owner-block-check.sh):
# every item it names is blocked on the user (read live, in its own project, on its asking note), the text carries the
# full link of each asking note, and a bare note number or a claim with no item is refused with the owner's live blocked
# items and their links. Fail closed: a check that does not load refuses a question that reads as a claim.
_ask_here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/standards-env.sh
. "$_ask_here/lib/standards-env.sh" 2>/dev/null && load_standards_env "${CLAUDE_PROJECT_DIR:-$(pwd)}/.claude/standards.env"   # PARSE, never source (CWE-829)
# The question as written (case kept, so links and project paths read as they are), one line per part.
_ask_raw="$(printf '%s' "$INPUT" | jq -r '[(.tool_input.questions[]? | .question, (.options[]?.label // empty), (.options[]?.description // empty))] | join("\n")' 2>/dev/null || true)"
if ! { . "$_ask_here/lib/require-lib.sh" && require_lib "$_ask_here/lib/owner-block-check.sh" owner_claim_verify owner_block_verify; } 2>/dev/null; then
  # A question that reads as addressed to the owner (or that cannot be read, the phrase reader missing too) is refused.
  _ask_hint=0
  if command -v kyklos_phrase_match >/dev/null 2>&1; then kyklos_phrase_match owner-claim-hint "$_ask_raw"; _ask_hint=$?; fi
  if [ "$_ask_hint" -ne 1 ]; then
    ask_block "your question says something waits on you, but the shared owner-block check did not load (${REQUIRE_LIB_PROBLEM:-lib/require-lib.sh missing}), so the claim cannot be checked (a broken install: reinstall or repin the kyklos plugin)."
  fi
elif ! { command -v ask_names_owner_blocker >/dev/null 2>&1 && ask_names_owner_blocker "$Q"; } && ! owner_claim_verify "$_ask_raw"; then
  # (the owner-blocker form is judged below by owner_block_verify, which applies this same claim check)
  ask_block "your question says something waits on the owner, and that claim does not hold now:${OWNER_CLAIM_REFUSAL} A claim is true only when each item it names is blocked on the owner on its asking note and the question links each asking note in full. ${ASK_ROUTE}"
fi

# [circumvention closed] A PRIORITIZATION / PREFERENCE question is a DISGUISED stop — "which should I do next", "in
# what order", "your preference", "keep rolling through X or Y", "continue autonomous work or…". The standing
# directive is that the AGENT decides the SEQUENCE (by dependency + efficiency) and keeps rolling; the user does not
# rank the agent's queue. A prioritization question
# that merely NAMES an always-stop task (…publish… as one option) is a deferral, refused with its own reason. An
# always-stop authorization passes here neither: it is asked on its story first, like every other question (below).
if ! command -v ask_prohibited_prioritization >/dev/null 2>&1; then
  ask_block "the question detector (hooks/lib/ask-detect.sh) did not load, so no question can be judged (a broken install: reinstall or repin the kyklos plugin)."
fi
_ask_hit=1
ask_prohibited_prioritization "$Q" && _ask_hit=0
if [ "$_ask_hit" = 0 ]; then
  reason="this reads as a PRIORITIZATION / PREFERENCE question (which task next · in what order · your preference · keep-rolling-or · continue-autonomous-or-pause) — a DISGUISED stop. Naming an always-stop task as one of the options does NOT make it an always-stop question. The standing directive: YOU decide the sequence by DEPENDENCY + EFFICIENCY and KEEP ROLLING; the user does not rank your queue and intervenes proactively. If you genuinely must have the owner AUTHORIZE a SINGLE always-stop ACTION: ${ASK_ROUTE}"
  reason="$(kyklos_json_escape "$reason")"
  ask_block "$reason"
fi

# A PERMISSION question about ordinary work ("should I open one?", "may I start the work?") is a deferral too: opening
# a story, starting or fixing in-scope work is the agent's to decide. It is refused before the owner-blocker form is
# judged, so that form does not let it through; a question about one always-stop action carries no ordinary-work verb
# and goes on below. A detector that does not load was refused above.
if command -v ask_permission_question >/dev/null 2>&1 && ask_permission_question "$Q"; then
  ask_block "this asks permission for ordinary work (open a story, start, do, work on or fix something in scope). That is yours to decide: open the story and do the work, without asking. Only an action on the always-stop list (a publish, destructive GitLab administration, a public-bound push, a new blocking gate) goes to the owner, alone in its own question. ${ASK_ROUTE}"
fi

# The OWNER-BLOCKER question (lib/ask-detect.sh: a line "Blocked on you: <what only the person can do, and why> ...?")
# -> ALLOW with no override, once it is VERIFIED by the one shared check the continue-guard applies at Stop
# (lib/owner-block-check.sh, owner_block_verify): it names the item and its asking note, every item is blocked on the
# user in its own project (or, for a wait with no story, is an open issue carrying the linked asking note), the turn so
# far holds a read that shows each asking note (story_read issue_notes) with no ticked box, and the same set of items
# and notes did not end another turn within CONTINUE_GUARD_OWNER_REMINDER_HOURS. The two enforcement points agree, and
# the agent always has an allowed way to ask once the block is real (an override marker command may itself be
# refused, for example in auto mode). Fail closed: a shared check that does not load refuses the question.
if command -v ask_names_owner_blocker >/dev/null 2>&1 && ask_names_owner_blocker "$Q"; then
  # The shared check was loaded above, for the claim check (owner_block_verify is one of the functions it requires); a
  # check that did not load has already refused this question there, because the owner-blocker form ("Blocked on you:")
  # always reads as a claim. The question as written is _ask_raw, read there.
  _ask_tx="$(printf '%s' "$INPUT" | jq -r '.transcript_path // empty' 2>/dev/null || true)"
  _ask_sid="$(printf '%s' "$INPUT" | jq -r '.session_id // empty' 2>/dev/null || true)"
  if owner_block_verify "$_ask_raw" "$_ask_tx" "$_ask_sid" "${KYKLOS_STATE_DIR:-/tmp/kyklos-state}"; then
    exit 0
  fi
  ask_block "your 'Blocked on you:' question was not accepted:${OWNER_BLOCK_REFUSAL} ${ASK_ROUTE}"
fi

# Every other question is refused: a question to the owner is asked on GitLab first, on the story it concerns, with
# `story ask`, which posts the note and blocks the story on it. An always-stop decision (a publish, destructive GitLab
# administration, a public-bound push, a new blocking gate for every project) is no exception: it is asked the same
# way, and the agent that must then stop asks here with the owner-blocker line above, which passes once its story is
# blocked on that note. So no decision exists only in a terminal. [RiskMitigation RA-01]
reason="a question to the owner is asked on GitLab first, never only here. ${ASK_ROUTE} An always-stop decision, such as a publish or a destructive GitLab change, is asked the same way. If you must then stop, end your turn, or ask here, with the line 'Blocked on you: <what only the owner can do, and why> <the full link of the asking note>?', which passes once the story is blocked on that note."
ask_block "$reason"
