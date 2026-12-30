#!/usr/bin/env bash
# stop-count.sh - the ONE writer of the counts the end-of-turn (Stop) guards keep between stops: a repeat limit of a
# refusal, the stuck-breaker's streak, the free-stop budget of a quiet wait. Each of them lets a stop through after a
# number of stops, so a guard can never hold the agent for ever. That promise holds only if the count advances: a count
# written with its error discarded stays at 1 when the state folder cannot be written (a folder left owned by another
# user after a hook ran as root, a full disk), and the refusal then repeats for ever.
#
# Contract - source this file, then:
#   kyklos_count_record <file> <content> <guard>
#       writes <content> and a newline to <file>. When the write fails, the stop is let through: one line on stderr
#       and one systemMessage to the person, naming <guard>, the file and the cause to fix, then exit 0. A count that
#       cannot be recorded cannot release the stop later, so it releases it now.
#   kyklos_state_write <file> <content>
#       writes <content> and a newline to <file>; rc 0 when written, rc 1 when not, with no output. For a record that is
#       not a count (a once-per-session marker, for example): the caller decides how the stop is let through, and must
#       let it through when the write fails, since a refusal that cannot be remembered repeats at every stop.
#
# [CySec] CWE-636 "Not Failing Securely": the safe failure of a repeat limit is the release, never a refusal that can
# no longer end; it is loud, never a silent pass.

[ -n "${_KYKLOS_STOP_COUNT_LOADED:-}" ] && return 0
_KYKLOS_STOP_COUNT_LOADED=1
# kyklos_json_escape: the one escaper for text inside a JSON answer.
_KYKLOS_LOAD_PROBLEM_STOP_COUNT=""
declare -F require_lib_into >/dev/null || . "$(dirname "${BASH_SOURCE[0]}")/require-lib.sh" 2>/dev/null   # sibling-load-ok: without it the next load fails and names require-lib.sh
require_lib_into _KYKLOS_LOAD_PROBLEM_STOP_COUNT "$(dirname "${BASH_SOURCE[0]}")/json-escape.sh" kyklos_json_escape 2>/dev/null || { unset _KYKLOS_STOP_COUNT_LOADED; REQUIRE_LIB_PROBLEM="${_KYKLOS_LOAD_PROBLEM_STOP_COUNT:-cannot load $(dirname "${BASH_SOURCE[0]}")/require-lib.sh: the file is missing or failed to load}"; return 1; }   # sibling-load-stops: the guards that load it test kyklos_count_record and let the stop through, naming the missing file

kyklos_state_write() {
    { printf '%s\n' "$2" > "$1"; } 2>/dev/null
}

kyklos_count_record() {
    local file="$1" content="$2" guard="$3" msg
    kyklos_state_write "$file" "$content" && return 0
    msg="${guard}: could not record the refusal count in ${file} (the state folder cannot be written: check its owner and its free space), so this stop is let through. What the guard would have refused is NOT checked."
    printf '[kyklos] %s\n' "$msg" >&2
    printf '{"systemMessage":"%s"}\n' "$(kyklos_json_escape "[kyklos] $msg")"
    exit 0
}
