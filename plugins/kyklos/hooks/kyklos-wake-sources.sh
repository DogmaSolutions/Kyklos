#!/usr/bin/env bash
# kyklos-wake-sources.sh (Kyklos) - the wake-source registry's two hooks (Quiet Wait; the reader is the continue-guard).
#
#   register  (PostToolUse on Bash, Monitor, Agent, Task, SendMessage) - records the wake source the tool call started:
#             a background command (the result's backgroundTaskId, also when a foreground command was moved to the
#             background after its timeout), a Monitor watch (taskId, timeoutMs), a background helper agent
#             (status async_launched with agentId and outputFile) or a resumed one (resumedAgentId). Any other call
#             records nothing. It never blocks the tool call: a failed registration only means that wait is not
#             counted, and the continue-guard then blocks the stop as before (the safe side).
#   prompt    (UserPromptSubmit) - names, once, every registered source of this session that died or expired without
#             its end notification reaching the agent ("your watch X ended without notifying you; check its result
#             now"), so a stop that passed for another reason (no open work, a question to the person) never leaves
#             the agent believing a dead watch is alive (F3). Sources that ended normally are dropped quietly.
#
# The liveness rules, the ceilings and the record format are in lib/wake-sources.sh. Off only with the continue-guard's
# own switch (CONTINUE_GUARD=off). Configuration: WAKE_CAP_MINUTES (60), WAKE_END_MARGIN_SECONDS (120),
# WAKE_AGENT_WINDOW_MINUTES (15).
# [json-answer-required] The registry reads every payload and record through the JSON reader; without it a check would
# exit 127, so the hook refuses by name instead (a broken install). [CySec] CWE-636
. "$(dirname "${BASH_SOURCE[0]}")/lib/json-answer.sh" 2>/dev/null
if ! command -v json_test >/dev/null 2>&1; then
    printf '{"decision":"block","reason":"BLOCKED (%s): the JSON reader hooks/lib/json-answer.sh did not load (broken install), so the wake-source registry cannot run and no wait will let a stop through. Reinstall or repin the kyklos plugin.%s"}\n' "$(basename "$0")" "$(. "$(dirname "${BASH_SOURCE[0]}")/lib/help-link.sh" 2>/dev/null && kyklos_help_json_suffix broken-install)"
    exit 0
fi
set +e -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/control-switch.sh
. "$HERE/lib/control-switch.sh" 2>/dev/null || true
# shellcheck source=lib/standards-env.sh
. "$HERE/lib/standards-env.sh" 2>/dev/null && load_standards_env "${CLAUDE_PROJECT_DIR:-$(pwd)}/.claude/standards.env"
kyklos_control_off "${CONTINUE_GUARD:-}" && exit 0
STATE_DIR="${KYKLOS_STATE_DIR:-/tmp/kyklos-state}"; mkdir -p "$STATE_DIR" 2>/dev/null || true
log() { printf '[kyklos] wake-sources: %s\n' "$1" >&2; }
# shellcheck source=lib/wake-sources.sh
. "$HERE/lib/wake-sources.sh" 2>/dev/null || { log "the registry library lib/wake-sources.sh did not load; waits are not counted (the continue-guard blocks as before)."; exit 0; }

case "${1:-register}" in
    register)
        wake_register_payload; rc=$?
        [ "$rc" = 2 ] && log "could not record a wake source (registry or payload unreadable); this wait will not let a stop through."
        exit 0 ;;
    prompt)
        command -v jq >/dev/null 2>&1 || exit 0
        input="$(cat)"
        session="$(printf '%s' "$input" | jq -r '.session_id // "" | tostring' 2>/dev/null)"
        transcript="$(printf '%s' "$input" | jq -r '.transcript_path // ""' 2>/dev/null)"
        eval_out="$(wake_evaluate "$session" "$transcript")"
        if [ "$?" = 2 ]; then
            wake_quarantine
            msg="[kyklos] Quiet Wait: the wake-source registry could not be read, so none of your waits is known to be alive; re-check each background command, Monitor and helper agent you are relying on."
            jq -nc --arg m "$msg" '{hookSpecificOutput:{hookEventName:"UserPromptSubmit",additionalContext:$m}}'
            exit 0
        fi
        alarm="$(wake_settle "$session" "$eval_out")"
        [ -n "$alarm" ] || exit 0
        # Written out first; the sources are flagged as alarmed only when the write succeeded (F8).
        jq -nc --arg m "[kyklos] Quiet Wait: $alarm" '{hookSpecificOutput:{hookEventName:"UserPromptSubmit",additionalContext:$m}}' \
            && wake_mark_new_alarms "$session" "$eval_out"
        exit 0 ;;
    *) log "unknown mode '${1:-}'"; exit 0 ;;
esac
