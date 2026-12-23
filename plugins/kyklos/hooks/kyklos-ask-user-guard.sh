#!/usr/bin/env bash
# kyklos-ask-user-guard.sh (Kyklos) — PreToolUse(AskUserQuestion). Closes the loophole where the agent DEFERS to the
# user by ASKING a question instead of deciding + acting — the Stop-hook continue-guard forbids an unmotivated pause,
# but an AskUserQuestion bypasses it entirely. The standing directive is "prioritize autonomously, keep rolling", so
# a question to the user is sanctioned ONLY for a genuine ALWAYS-STOP decision (external/public publish · destructive
# GitLab admin · a push to a public-bound repo · a NEW blocking gate that applies to every project) or a hard blocker the agent truly
# cannot self-resolve. Otherwise this BLOCKS the question and tells the agent to decide + keep working: the USER
# intervenes proactively, the agent does not defer via questions.
#
# FAIL-OPEN on any parse error (never wedge). Escape (one-shot): `bash hooks/lib/override-marker.sh set ask-user-ok <your-working-folder>`
# in a SEPARATE prior step to allow the next single question. Disable entirely with KYKLOS_ASK_USER_GUARD=0.
# Wired: PreToolUse, matcher AskUserQuestion.
# [json-answer-required] Every answer this hook reads goes through the JSON reader; without it a check would exit 127
# and fall into a fail-open path, so the hook refuses by name instead (a broken install). [CySec] CWE-636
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

# The concatenated question + option text, lowercased — so an always-stop signal ANYWHERE in the prompt allows it.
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
  ask_block "your question says something waits on the owner, and that claim does not hold now:${OWNER_CLAIM_REFUSAL} A claim is true only when each item it names is blocked on the owner on its asking note (story ask <id> --file <file> --searched \"<what you looked at>\" posts the note and sets that block in one step) and the question links each asking note in full. Fix that, or remove the claim, then ask again."
fi

# [circumvention closed] A PRIORITIZATION / PREFERENCE question is a DISGUISED stop — "which should I do next", "in
# what order", "your preference", "keep rolling through X or Y", "continue autonomous work or…". The standing
# directive is that the AGENT decides the SEQUENCE (by dependency + efficiency) and keeps rolling; the user does not
# rank the agent's queue. This is checked BEFORE (and OVERRIDES) the always-stop allow, because a prioritization
# question that merely NAMES an always-stop task (…publish… as one option) is still a deferral, not an always-stop
# AUTHORIZATION — that was the exact hole a real user hit. A genuine authorization is a DIRECT yes/no on ONE action
# ("Should I publish X to nuget.org?" / "How should I proceed?" + a destructive option) and carries none of these
# preference tells, so it still passes. Escape for a true edge case: the one-shot ask-user-ok marker above.
if ! command -v ask_prohibited_prioritization >/dev/null 2>&1; then
  ask_block "the question detector (hooks/lib/ask-detect.sh) did not load, so no question can be judged (a broken install: reinstall or repin the kyklos plugin)."
fi
_ask_hit=1
ask_prohibited_prioritization "$Q" && _ask_hit=0
if [ "$_ask_hit" = 0 ]; then
  reason="this reads as a PRIORITIZATION / PREFERENCE question (which task next · in what order · your preference · keep-rolling-or · continue-autonomous-or-pause) — a DISGUISED stop. Naming an always-stop task as one of the options does NOT make it an always-stop question. The standing directive: YOU decide the sequence by DEPENDENCY + EFFICIENCY and KEEP ROLLING; the user does not rank your queue and intervenes proactively. If you genuinely must AUTHORIZE a SINGLE always-stop ACTION, ask a DIRECT yes/no on THAT action (never a which/prefer/next/order choice), or bash ${OVERRIDE_MARKER_CLI} set ask-user-ok <your-working-folder> in a SEPARATE prior step."
  reason="$(kyklos_json_escape "$reason")"
  ask_block "$reason"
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
  ask_block "your 'Blocked on you:' question was not accepted:${OWNER_BLOCK_REFUSAL} Fix that, then ask again."
fi

# Genuine ALWAYS-STOP / hard-blocker signals -> ALLOW the question.
# (A phrase table that cannot be read allows none: the question is refused below, the stricter answer.)
if kyklos_phrase_match always-stop-action "$Q"; then
  exit 0
fi

reason="you are asking the user, but nothing here reads as a genuine ALWAYS-STOP decision (external/public publish, destructive GitLab admin, a public-bound push, or a NEW blocking gate that applies to every project) or an unresolvable hard blocker. The standing directive is PRIORITIZE AUTONOMOUSLY and KEEP ROLLING: decide it yourself and act — the user intervenes proactively, you do NOT defer via questions. If it TRULY is a blocker only the person can resolve, ask it in the owner-blocker form, which passes with no override: start the question with '${ASK_OWNER_BLOCKER_MARKER:-Blocked on you:} <what only the person can do, and why>' and end it with the question mark. For an always-stop decision you can also run: bash ${OVERRIDE_MARKER_CLI} set ask-user-ok <your-working-folder> in a SEPARATE prior step, then re-ask."
# 3-step JSON escape (backslash, quote, flatten newlines) — same as the sibling guards.
reason="$(kyklos_json_escape "$reason")"
ask_block "$reason"
