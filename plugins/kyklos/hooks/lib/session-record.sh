#!/usr/bin/env bash
# session-record.sh -- the ONE reader of the session record (the harness's transcript, one JSON entry per line). Source
# it; it defines functions only. Every hook that reads the record reads it through here, and
# hooks/tests/test-continue-guard.sh fails when a hook or library reads a transcript path any other way.
#
#   session_record_read <transcript> [lines|bytes|first <n>]
#       -> the record's raw bytes: all of it, its last n lines (default 800) or bytes (default 4000000), or its first n
#          lines (default 1); rc 1 when there is no such file. The read runs under LC_ALL=C, and so must every filter
#          of its output (grep -a, awk), so a line holding an invalid byte (a multi-byte character cut off mid-write) or a NUL is never dropped or
#          turned into "binary file matches" by the session's locale. LC_ALL=C covers only the reads of the record: a
#          message read from it is judged in the session's own locale.
#   session_record_entries <transcript> [lines|bytes|first <n>]
#       -> the record's entries as a stream of JSON objects, one per line, each read on its own: a line that is not one
#          complete JSON object (cut off by a crashed write, holding a NUL, blank) is skipped, so it never hides the
#          entries around it. Pipe it into `jq -s` for an array, or `jq -c` for a stream. rc 1 when there is no such
#          file. In bytes mode the window starts inside a line: that cut first line is skipped like any other, on
#          purpose. A line in the middle is skipped; whether the LAST line could be read is judged only by
#          session_record_tail_unreadable, and nothing else decides readability.
#   session_record_tail_unreadable <transcript>
#       -> rc 0 iff the record's last non-blank line is not one complete JSON object: a line cut off mid-write (in
#          ASCII, inside a multi-byte character, or holding NUL bytes, even only NUL bytes), a scalar, two values,
#          garbage. The line is picked and judged inside one jq call over the raw lines, never through a shell variable
#          or a grep, which drop NUL bytes and lines the locale takes for binary data. Without jq nothing is judged
#          here (rc 1): a caller's own reader refuses without jq, so no block names a cause it did not see. A caller
#          that judges the closing turn asks this first, so a cut closing message is never replaced by an older entry.
#
# [CySec] CWE-176 (Improper Handling of Unicode Encoding): no line of the record is skipped because of its bytes.
# [CySec] CWE-636 (Not Failing Securely): one unreadable line never turns a whole read into "nothing seen", which made
# a check that slurped the record judge an honest stop as if nothing had been read in the turn.

session_record_read() {
    local t="${1:-}"; [ -n "$t" ] && [ -f "$t" ] || return 1
    case "${2:-}" in
        lines) LC_ALL=C tail -n "${3:-800}" -- "$t" 2>/dev/null ;;
        bytes) LC_ALL=C tail -c "${3:-4000000}" -- "$t" 2>/dev/null ;;
        first) LC_ALL=C head -n "${3:-1}" -- "$t" 2>/dev/null ;;
        *) LC_ALL=C cat -- "$t" 2>/dev/null ;;
    esac
}

session_record_entries() {
    local t="${1:-}"; [ -n "$t" ] && [ -f "$t" ] || return 1
    command -v jq >/dev/null 2>&1 || return 1
    session_record_read "$@" | jq -Rc 'fromjson? // empty | objects' 2>/dev/null
}

session_record_tail_unreadable() {
    local verdict
    command -v jq >/dev/null 2>&1 || return 1
    verdict="$(session_record_read "${1:-}" lines 50 | jq -Rn '[inputs | select(test("^\\s*$") | not)] | last
        | if . == null then empty else (fromjson? // null | type == "object") end' 2>/dev/null)"
    [ -n "$verdict" ] && [ "$verdict" != true ]
}
