#!/usr/bin/env bash
# hook-input.sh - the one reader that decides whether a hook's input can be read at all. Source it; it defines
# functions only.
#
# Why: Claude Code hands every hook a JSON object on standard input. A guard that falls back to reading the raw text
# when that object cannot be parsed (truncated, malformed, or no jq to parse it) judges a string that is not the
# command: an rm or a push inside a broken envelope reads as one word and passes. A guard that cannot read its input
# cannot judge it, so it refuses and says why (fails closed). Empty input is not refused: there is no command in it.
#
#   hook_input_unreadable <input>   rc 0 when <input> is not empty and is not a JSON object (HOOK_INPUT_REASON says
#                                   why); rc 1 when it can be read (or is empty).
#   hook_input_refuse_json <input>  rc 0 after printing the hook's JSON refusal when the input is unreadable; rc 1 and
#                                   nothing printed otherwise. A guard calls `hook_input_refuse_json "$INPUT" && exit 0`.

HOOK_INPUT_REASON=""
# The escaper of the refusal text. A failed load is remembered and reported when this file ends (below), after the
# functions are defined, so a guard loading through guard_load / require_lib refuses naming the missing file, and a
# guard that still loads this file bare keeps the functions it calls.
_HOOK_INPUT_LOAD_PROBLEM=""
# shellcheck source=json-escape.sh
declare -F require_lib_into >/dev/null || . "$(dirname "${BASH_SOURCE[0]}")/require-lib.sh" 2>/dev/null   # sibling-load-ok: without it the next load fails and names require-lib.sh
require_lib_into _HOOK_INPUT_LOAD_PROBLEM "$(dirname "${BASH_SOURCE[0]}")/json-escape.sh" kyklos_json_escape 2>/dev/null \
  || _HOOK_INPUT_LOAD_PROBLEM="${_HOOK_INPUT_LOAD_PROBLEM:-cannot load $(dirname "${BASH_SOURCE[0]}")/require-lib.sh: the file is missing or failed to load}"

# [CySec] CWE-636 (not failing securely), CWE-20 (improper input validation): an unreadable hook input is refused,
# never judged from its raw text.
hook_input_unreadable() {
    HOOK_INPUT_REASON=""
    [ -n "${1:-}" ] || return 1
    if ! command -v jq >/dev/null 2>&1; then
        HOOK_INPUT_REASON="jq is missing, so the hook input (a JSON object) cannot be read; install jq"
        return 0
    fi
    # Read strictly (exactly one value, an object) and compare the printed answer, not an exit status.
    [ "$(printf '%s' "$1" | jq -n '[inputs] | (length == 1 and (.[0] | type == "object"))' 2>/dev/null)" = "true" ] && return 1
    HOOK_INPUT_REASON="the hook input is not a valid JSON object (truncated or malformed), so the command it carries cannot be read"
    return 0
}

hook_input_refuse_json() {
    hook_input_unreadable "${1:-}" || return 1
    local guard reason
    guard="$(basename "${0:-hook}")"
    reason="BLOCKED (${guard}): ${HOOK_INPUT_REASON}. A guard that cannot read its input does not let it through. Run the command again; if this repeats, the hook input is damaged before it reaches the guard (report it with this text)."
    if declare -F kyklos_json_escape >/dev/null; then reason="$(kyklos_json_escape "$reason")"
    else reason="$(printf '%s' "$reason" | tr -d '\000-\037' | sed 's/\\/\\\\/g; s/"/\\"/g')"; fi   # the escaper did not load
    printf '{"decision":"block","reason":"%s"}\n' "$reason"
    return 0
}

# A library this file needs did not load: report it to the loader (require_lib quotes REQUIRE_LIB_PROBLEM).
if [ -n "$_HOOK_INPUT_LOAD_PROBLEM" ]; then
    # shellcheck disable=SC2034  # read by the loader (lib/require-lib.sh), which quotes it in its refusal
    REQUIRE_LIB_PROBLEM="$_HOOK_INPUT_LOAD_PROBLEM"
    return 1
fi
