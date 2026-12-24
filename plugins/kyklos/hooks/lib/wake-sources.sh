#!/usr/bin/env bash
# wake-sources.sh (Kyklos hook lib) - the wake-source registry the continue-guard reads at Stop (Quiet Wait).
#
# A wake source is something the agent started that will re-invoke it when it ends: a background command (Bash with
# run_in_background, or a foreground command the harness moved to the background after its timeout), a Monitor watch,
# or a background helper agent (launched or resumed). The PostToolUse hook (kyklos-wake-sources.sh register) records
# each one from the harness payload; the continue-guard asks, at every Stop, which of them are VERIFIABLY alive now.
#
# The record is never trusted on its own (F1): a source counts as alive only while a real check passes at the moment
# of the Stop:
#   command - one of the processes that held its output file open at registration is still alive with the same kernel
#             start time (a reused process id never reads as alive); with none recorded, a process holds the output
#             file open now;
#   monitor - its own timeout (plus a margin) has not passed;
#   agent   - its output (transcript) file changed within WAKE_AGENT_WINDOW_MINUTES (default 15).
# Every source is also capped (F2): never past its declared end plus WAKE_END_MARGIN_SECONDS (default 120), never more
# than WAKE_CAP_MINUTES (default 60) after its start or its last observed progress (an output file change, a Monitor
# event). A source whose harness end notification is in the transcript has ENDED normally (removed quietly); a source
# whose check fails with no such notification is DEAD (or EXPIRED past a cap) and is named to the agent once (F3); its
# record leaves once it is SPENT (named, and past the continue-guard's own transcript bound for such a worker).
#
# Records are JSON lines in "$STATE_DIR/continue-guard.wake-sources.jsonl":
#   {"v":1,"session":"<session id>","owner":"<agent id or empty>","kind":"command|monitor|agent","id":"<harness id>",
#    "started":<epoch>,"end":<epoch or 0>,"output":"<path or empty>","pids":[{"pid":<n>,"start":"<ticks>"}],
#    "desc":"<at most 80 characters of the tool's own description>"}
# The tool input (a command line, a prompt) is never stored: it may carry a secret reference.
# [RiskMitigation RA-01] Only harness ids, paths, process ids and a cut description are written.
#
# Fail closed (F5): wake_evaluate returns rc 2 on ANY doubt (an unreadable, linked, oversized or malformed registry,
# no clock, no jq), and the caller then counts no source as alive. Registration failures only mean a wait is not
# counted (the stop then blocks as before).
# [CySec] CWE-636 (Not Failing Securely): an unverifiable wait never opens the gate.
#
# A GUARANTEED WAKE (the condition for a quiet stop, and for the live-worker hold, enforced by the continue-guard): an
# alive Monitor whose harness result carried an explicit timeoutMs above 0, that is not persistent, and whose end is at
# most WAKE_CAP_MINUTES after its start. The harness is bound to report it within that bound: an event, its end, or its expiry
# notice. Nothing else qualifies: a background command notifies only when it exits, and one that hangs (a stuck process,
# a wait loop that never ends) would never wake the agent; a helper agent's notice has no deadline either. With a
# bounded Monitor armed, the silent death or hang of any other source is caught at the stop that Monitor triggers, by
# its timeout at the latest.
#
# Test seams: CONTINUE_GUARD_TEST_NOW (epoch seconds; the guard's clock seam) and KYKLOS_WAKE_TEST_PROC_ROOT (a fake
# process table), both only in a sealed test shell (lib/seal-rule.sh, kyklos_test_seam): a value left in a live
# session would freeze the clock (no Monitor would ever expire) or fake the process table.

_WAKE_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd)"
# The one JSON reader (json_test): an empty, cut or multi-value answer is never read as a valid one. When it did not
# load, every check below fails (127) and the registry counts nothing alive (fail closed); the hooks that load this
# library refuse by name first ([json-answer-required]).
# shellcheck source=json-answer.sh
. "$_WAKE_LIB_DIR/json-answer.sh" 2>/dev/null
readonly _WAKE_REGISTRY_MAX_BYTES=262144
readonly _WAKE_RECORD_MAX_AGE_SECONDS=86400

# wake_int <value> <default> -> the value when it is a whole number, else the default.
wake_int() { case "${1:-}" in ''|*[!0-9]*) printf '%s' "$2" ;; *) printf '%s' "$((10#$1))" ;; esac; }

wake_registry_path() { printf '%s/continue-guard.wake-sources.jsonl' "${STATE_DIR:-${KYKLOS_STATE_DIR:-/tmp/kyklos-state}}"; }

# wake_now -> epoch seconds (the guard's settable clock), rc 1 when no clock answers.
wake_now() {
    local n=""
    command -v kyklos_test_seam >/dev/null 2>&1 || . "$_WAKE_LIB_DIR/seal-rule.sh" 2>/dev/null
    command -v kyklos_test_seam >/dev/null 2>&1 && n="$(kyklos_test_seam wake-sources CONTINUE_GUARD_TEST_NOW)"
    [ -n "$n" ] || n="$(date -u +%s 2>/dev/null)"
    case "$n" in ''|*[!0-9]*) return 1 ;; esac
    printf '%s' "$n"
}

wake_proc_root() {
    local r=""
    command -v kyklos_test_seam >/dev/null 2>&1 || . "$_WAKE_LIB_DIR/seal-rule.sh" 2>/dev/null
    command -v kyklos_test_seam >/dev/null 2>&1 && r="$(kyklos_test_seam wake-sources KYKLOS_WAKE_TEST_PROC_ROOT)"
    printf '%s' "${r:-/proc}"
}

# wake_pid_start <proc root> <pid> -> the process's kernel start time (field 22 of stat), rc 1 when it is gone.
wake_pid_start() {
    local stat rest
    stat="$(cat -- "$1/$2/stat" 2>/dev/null)" || return 1
    [ -n "$stat" ] || return 1
    rest="${stat##*) }"   # the command name may hold spaces and parentheses: cut after the LAST ") "
    # shellcheck disable=SC2086
    set -- $rest
    [ "$#" -ge 20 ] || return 1
    printf '%s' "${20}"
}

# wake_file_mtime <path> -> epoch seconds of the file's last change (a link is followed), rc 1 when it is missing.
wake_file_mtime() {
    local m; m="$(stat -L -c %Y -- "$1" 2>/dev/null)" || return 1
    case "$m" in ''|*[!0-9]*) return 1 ;; esac
    printf '%s' "$m"
}

# wake_holders <proc root> <match> -> "<pid> <start> <path>" lines for every process whose standard output or error is
# a file whose path is <match> (an exact path) or ends with "/<match>" when <match> starts with "*/".
wake_holders() {
    local root="$1" want="$2" p fd link pid start
    for p in "$root"/[0-9]*; do
        [ -d "$p" ] || continue
        pid="${p##*/}"
        for fd in 1 2; do
            link="$(readlink -- "$p/fd/$fd" 2>/dev/null)" || continue
            case "$want" in
                '*/'*) case "$link" in *"/${want#\*/}") : ;; *) continue ;; esac ;;
                *)     [ "$link" = "$want" ] || continue ;;
            esac
            start="$(wake_pid_start "$root" "$pid")" || continue
            printf '%s %s %s\n' "$pid" "$start" "$link"
            break
        done
    done
}

# wake_registry_read -> the registry's lines on stdout. rc 0 (possibly empty), rc 2 when the file is not a regular,
# unlinked file of bounded size or a line is not a well-formed record.
wake_registry_read() {
    local reg; reg="$(wake_registry_path)"
    [ -e "$reg" ] || [ -L "$reg" ] || return 0
    [ -f "$reg" ] && [ ! -L "$reg" ] || return 2
    [ "$(wc -c < "$reg" 2>/dev/null || echo 999999999)" -le "$_WAKE_REGISTRY_MAX_BYTES" ] || return 2
    local text; text="$(cat -- "$reg" 2>/dev/null)" || return 2
    [ -n "$text" ] || return 0
    # The JSON lines are gathered into ONE array (a line that is not JSON leaves no array) and judged by json_test.
    printf '%s\n' "$text" | jq -c -s '.' 2>/dev/null | json_test 'type == "array" and all(.[]; type == "object" and .v == 1 and (.id | type == "string" and test("^[A-Za-z0-9_-]{1,64}$"))
        and (.kind | IN("command", "monitor", "agent")) and (.started | type == "number") and (.end | type == "number")
        and (.session | type == "string") and (.output | type == "string") and (.pids | type == "array")
        and all(.pids[]; type == "object" and (.pid | type == "number" and . >= 1 and . == floor)
                and (.start | type == "string" and test("^[0-9]{1,20}$"))))' || return 2
    printf '%s\n' "$text"
}

# wake_registry_write (records as JSON lines on stdin) -> replaces the registry through a temporary file and a rename.
wake_registry_write() {
    local reg tmp; reg="$(wake_registry_path)"; tmp="$reg.$$.tmp"
    mkdir -p "$(dirname "$reg")" 2>/dev/null
    cat > "$tmp" 2>/dev/null && mv -fT -- "$tmp" "$reg" 2>/dev/null && return 0
    rm -f -- "${tmp:?}" 2>/dev/null
    return 1
}

# wake_locked <function> [args...] -> runs the function while holding the registry lock (flock, 5 s); without flock the
# function runs unlocked (the write is still a whole-file rename).
wake_locked() {
    local lock; lock="$(wake_registry_path).lock"
    if command -v flock >/dev/null 2>&1; then
        ( flock -w 5 9 || exit 1; "$@" ) 9>"$lock"
    else
        "$@"
    fi
}

# _wake_register_record <record JSON> -> upserts the record (same session and id) and drops records older than a day.
_wake_register_record() {
    local rec="$1" now old
    now="$(wake_now)" || return 1
    old="$(wake_registry_read)"
    if [ "$?" = 2 ]; then
        mv -fT -- "$(wake_registry_path)" "$(wake_registry_path).corrupt" 2>/dev/null || return 1
        old=""
    fi
    local kept
    kept="$(printf '%s\n' "$old" | jq -c --argjson r "$rec" --argjson now "$now" --argjson age "$_WAKE_RECORD_MAX_AGE_SECONDS" \
          'select(type == "object") | select(.session != $r.session or .id != $r.id) | select(($now - .started) < $age)' 2>/dev/null)" || return 1
    printf '%s\n%s\n' "$kept" "$rec" | sed '/^$/d' | wake_registry_write
}

# wake_resume_output <session> <agent id> <transcript> -> the output file of a resumed helper agent: the one its earlier
# record named, else <id>.output in the tasks folder of another source of this session, else the helper's transcript
# beside the session's transcript; the first that exists. Nothing when none exists (unknown: judged dead at the stop).
wake_resume_output() {
    local session="$1" id="$2" transcript="$3" text cand
    text="$(wake_registry_read 2>/dev/null)" || text=""
    {
        printf '%s\n' "$text" | jq -r --arg s "$session" --arg i "$id" 'select(.session == $s and .id == $i and .output != "") | .output' 2>/dev/null
        printf '%s\n' "$text" | jq -r --arg s "$session" 'select(.session == $s and .output != "") | .output' 2>/dev/null \
            | while IFS= read -r cand; do printf '%s/%s.output\n' "${cand%/*}" "$id"; done
        [ -n "$transcript" ] && printf '%s\n' "${transcript%.jsonl}/subagents/agent-$id.jsonl"
    } | while IFS= read -r cand; do
        [ -n "$cand" ] && [ -e "$cand" ] && { printf '%s' "$cand"; break; }
    done
}

# wake_register_payload (a PostToolUse payload on stdin) -> records the wake source it started, if any. rc 0 when a
# source was recorded, 1 when the payload starts none, 2 on a failure.
wake_register_payload() {
    command -v jq >/dev/null 2>&1 || return 2
    local payload now tool resp session owner desc kind="" id="" end=0 output="" pids='[]' root holders transcript
    payload="$(cat)"
    # Most tool calls start no wake source: leave before any parsing (this hook runs after every Bash call).
    case "$payload" in *backgroundTaskId*|*'"taskId"'*|*async_launched*|*resumedAgentId*) : ;; *) return 1 ;; esac
    printf '%s' "$payload" | json_test 'type == "object"' || return 2   # empty or not one object: no wake source
    now="$(wake_now)" || return 2
    tool="$(printf '%s' "$payload" | jq -r '.tool_name // ""')"
    resp="$(printf '%s' "$payload" | jq -c '.tool_response // {} | if type == "object" then . else {} end')"
    session="$(printf '%s' "$payload" | jq -r '.session_id // "" | tostring')"
    owner="$(printf '%s' "$payload" | jq -r '.agent_id // "" | tostring')"
    transcript="$(printf '%s' "$payload" | jq -r '.transcript_path // ""')"
    desc="$(printf '%s' "$payload" | jq -r '(.tool_input.description // "") | tostring | gsub("[[:cntrl:]]"; " ") | .[0:80]')"
    case "$tool" in
        Bash)
            id="$(printf '%s' "$resp" | jq -r '.backgroundTaskId // ""')"
            [ -n "$id" ] && kind=command ;;
        Monitor)
            id="$(printf '%s' "$resp" | jq -r '.taskId // ""')"
            if [ -n "$id" ]; then
                kind=monitor
                # A declared end only from the harness's own explicit time limit (timeoutMs above 0) on a watch that
                # is not persistent; anything else has no end (0) and is never a guaranteed wake. No default is invented.
                local ms
                ms="$(printf '%s' "$resp" | jq -r 'if (.persistent == true) then "" elif ((.timeoutMs | type) == "number" and .timeoutMs > 0) then (.timeoutMs | ceil | tostring) else "" end')"
                ms="$(wake_int "$ms" 0)"
                [ "$ms" -gt 0 ] && end=$((now + (ms + 999) / 1000))
                output="$(printf '%s' "$resp" | jq -r '.outputFile // ""')"
            fi ;;
        Agent|Task|SendMessage)
            id="$(printf '%s' "$resp" | jq -r 'if .status == "async_launched" then (.agentId // "") else (.resumedAgentId // "") end')"
            if [ -n "$id" ]; then
                kind=agent
                output="$(printf '%s' "$resp" | jq -r '.outputFile // ""')"
                # A resume carries no output path: resolve the real one (wake_resume_output); one that cannot be found
                # stays unknown, which the stop judges as dead, never alive.
                [ -n "$output" ] || output="$(wake_resume_output "$session" "$id" "$transcript")"
            fi ;;
    esac
    [ -n "$kind" ] || return 1
    [[ "$id" =~ ^[A-Za-z0-9_-]{1,64}$ ]] || return 2
    if [ "$kind" = command ]; then
        root="$(wake_proc_root)"
        holders="$(wake_holders "$root" "*/$id.output")"
        if [ -n "$holders" ]; then
            output="$(printf '%s\n' "$holders" | head -n1 | cut -d' ' -f3-)"
            pids="$(printf '%s\n' "$holders" | awk 'NF >= 2 { printf "%s{\"pid\":%d,\"start\":\"%s\"}", (n++ ? "," : "["), $1, $2 } END { printf "%s", (n ? "]" : "[]") }')"
        fi
    fi
    local rec
    rec="$(jq -cn --arg s "$session" --arg o "$owner" --arg k "$kind" --arg i "$id" --argjson t "$now" --argjson e "$end" \
        --arg out "$output" --argjson p "$pids" --arg d "$desc" \
        '{v:1, session:$s, owner:$o, kind:$k, id:$i, started:$t, end:$e, output:$out, pids:$p, desc:$d}' 2>/dev/null)" || return 2
    wake_locked _wake_register_record "$rec" || return 2
    return 0
}

# wake_notices <transcript> <ids...> -> "<id><TAB><ended 0|1><TAB><last event epoch>" for every id with a harness
# notification in the transcript tail. Only a line the harness wrote AS a notification counts (the structured
# "origin":{"kind":"task-notification"} or a "type":"queue-operation" entry), the same rule as the live-worker hold; a
# notification with a <status> ends the source unless it says the agent still has background work of its own running.
# One awk pass for every id: the harness time is turned into epoch seconds in the same pass (UTC calendar arithmetic),
# and a time that is not a real date reads as 0 (no progress), so the work never grows with the number of sources.
# [RiskMitigation RA-01] A fixed number of processes per call, so the hook answers within its time limit.
# The seconds are printed with %.0f: an awk such as mawk caps %d at 2^31 - 1 (a time after January 2038).
wake_notices() {
    local t="$1"; shift
    [ -n "$t" ] && [ -f "$t" ] && [ "$#" -gt 0 ] || return 0
    local win; win="$(wake_int "${CONTINUE_GUARD_WATCH_WINDOW:-}" 4000000)"
    tail -c "$win" -- "$t" 2>/dev/null | awk -v ids=" $* " '
        function epoch(s,    y, mo, d, h, mi, se, dim, era, yoe, doy, doe) {
            y = substr(s, 1, 4) + 0; mo = substr(s, 6, 2) + 0; d = substr(s, 9, 2) + 0
            h = substr(s, 12, 2) + 0; mi = substr(s, 15, 2) + 0; se = substr(s, 18, 2) + 0
            if (mo < 1 || mo > 12 || d < 1 || h > 23 || mi > 59 || se > 60) return 0
            dim = substr("312831303130313130313031", mo * 2 - 1, 2) + 0
            if (mo == 2 && ((y % 4 == 0 && y % 100 != 0) || y % 400 == 0)) dim = 29
            if (d > dim) return 0
            if (mo <= 2) y--
            era = int(y / 400); yoe = y - era * 400
            doy = int((153 * (mo + (mo > 2 ? -3 : 9)) + 2) / 5) + d - 1
            doe = yoe * 365 + int(yoe / 4) - int(yoe / 100) + doy
            return (era * 146097 + doe - 719468) * 86400 + h * 3600 + mi * 60 + se
        }
        {
            if ($0 !~ /"origin":\{"kind":"task-notification"/ && $0 !~ /"type":"queue-operation"/) next
            ts = ""
            if (match($0, /"timestamp":"[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]/)) ts = substr($0, RSTART + 13, 19)
            n = split($0, seg, "<task-notification>")
            for (i = 2; i <= n; i++) {
                x = seg[i]
                if (!match(x, /<task-id>[A-Za-z0-9_-]+<\/task-id>/)) continue
                id = substr(x, RSTART + 9, RLENGTH - 19)
                if (index(ids, " " id " ") == 0) continue
                if (!(id in seen)) { order[++m] = id; seen[id] = 1; ended[id] = 0 }
                if (x ~ /<status>[a-z_]+<\/status>/ && x !~ /background work of its own still running/) ended[id] = 1
                else if (x ~ /background work of its own still running/) ended[id] = 0
                if (ts != "") last[id] = ts
            }
        }
        END { for (k = 1; k <= m; k++) { id = order[k]; printf "%s\t%d\t%.0f\n", id, ended[id], (last[id] == "" ? 0 : epoch(last[id])) } }
    ' 2>/dev/null
}

# wake_evaluate <session> <transcript> -> one line per registered source of this session (records of a helper agent's
# own tools are skipped): "<state><TAB><kind><TAB><id><TAB><alarmed 0|1><TAB><guaranteed 0|1><TAB><detail>", state =
# alive | ended | dead | expired | unverified | spent; alarmed = the agent was already told this source ended without
# notifying it; guaranteed = the source is a guaranteed wake (see the header).
# A progress time later than now (a file or notice from a clock that runs ahead) counts as no progress.
# A helper agent whose output file is missing is never alive: within WAKE_START_GRACE_SECONDS (default 60) of its start
# it is unverified (the harness may not have created the file yet), after that it is dead.
# SPENT: a dead or expired source the agent was already told about, whose last progress is older than the bound for
# which the continue-guard's transcript reading still counts such a worker as live (CONTINUE_GUARD_WATCH_TTL_MINUTES,
# default 30, for a command or a watch; CONTINUE_GUARD_AGENT_TTL_MINUTES, default 480, for a helper agent) plus
# WAKE_END_MARGIN_SECONDS. wake_settle drops it: kept any shorter, the guard subtracts it from the transcript's live
# workers; dropped earlier, a dead worker would read as live there again.
# The work is fixed per evaluation: the records are read in ONE jq pass and the notices in ONE awk pass; no jq, awk or
# date runs per record (a long session holds hundreds of records, and the prompt hook has a time limit).
# [RiskMitigation RA-01] Fixed work per evaluation, so a long session's wait check still answers in time.
# rc 2 on any doubt (fail closed), rc 0 otherwise. [RiskMitigation RA-02] The registry is still read through
# wake_registry_read's validation; a faster reader never skips it.
wake_evaluate() {
    command -v jq >/dev/null 2>&1 || return 2
    local session="$1" transcript="$2" now text root cap margin win
    now="$(wake_now)" || return 2
    text="$(wake_registry_read)" || return 2
    [ -n "$text" ] || return 0
    root="$(wake_proc_root)"
    cap=$(( $(wake_int "${WAKE_CAP_MINUTES:-}" 60) * 60 ))
    margin="$(wake_int "${WAKE_END_MARGIN_SECONDS:-}" 120)"
    win=$(( $(wake_int "${WAKE_AGENT_WINDOW_MINUTES:-}" 15) * 60 ))
    local grace; grace="$(wake_int "${WAKE_START_GRACE_SECONDS:-}" 60)"
    local watch_ttl agent_ttl
    watch_ttl=$(( $(wake_int "${CONTINUE_GUARD_WATCH_TTL_MINUTES:-}" 30) * 60 + margin ))
    agent_ttl=$(( $(wake_int "${CONTINUE_GUARD_AGENT_TTL_MINUTES:-}" 480) * 60 + margin ))
    # One line per record of the session, its fields parted by the unit separator 0x1F (a tab is a blank to `read`,
    # and two in a row would merge an empty field away): kind, id, started, end, alarmed, the processes as "pid start"
    # pairs joined by commas, the description (tabs and line breaks as spaces), and the output path LAST (read as the
    # rest of the line; a line break in it is written as \n, a path that is then never found: never alive).
    local mine
    mine="$(printf '%s\n' "$text" | jq -r --arg s "$session" 'select(.session == $s and ((.owner // "") == ""))
        | [.kind, .id, (.started | floor | tostring), (.end | floor | tostring), (if .alarmed == true then "1" else "0" end),
           ([.pids[] | "\(.pid) \(.start)"] | join(",")), (.desc // "" | tostring | gsub("[\t\n]"; " ")),
           (.output | gsub("\n"; "\\n"))] | join("\u001f")' 2>/dev/null)" || return 2
    [ -n "$mine" ] || return 0
    local -a ids=()
    local kind id started end alarmed pids desc output
    while IFS=$'\x1f' read -r kind id _; do ids+=("$id"); done <<< "$mine"
    local -A ended_of=() last_of=()
    local n_id n_ended n_last
    while IFS=$'\t' read -r n_id n_ended n_last; do
        [ -n "$n_id" ] || continue
        ended_of[$n_id]="$n_ended"; last_of[$n_id]="$n_last"
    done < <(wake_notices "$transcript" "${ids[@]}")
    local ended last progress mt pid start live state detail guaranteed ttl
    while IFS=$'\x1f' read -r kind id started end alarmed pids desc output; do
        [ -n "$id" ] || continue
        ended="${ended_of[$id]:-0}"; last="${last_of[$id]:-}"; [ "$last" = 0 ] && last=""
        detail="${desc:-no description}${output:+; output: $output}"
        guaranteed=0
        if [ "$ended" = 1 ]; then printf 'ended\t%s\t%s\t%s\t0\t%s\n' "$kind" "$id" "$alarmed" "$detail"; continue; fi
        progress="$started"
        # A time later than now is no progress (F3): it would hold the window and the cap open with no limit.
        [ -n "$last" ] && [ "$last" -gt "$progress" ] && [ "$last" -le "$now" ] && progress="$last"
        mt=""; [ -n "$output" ] && mt="$(wake_file_mtime "$output")"
        [ -n "$mt" ] && [ "$mt" -gt "$progress" ] && [ "$mt" -le "$now" ] && progress="$mt"
        state=""
        case "$kind" in
            command)
                live=0
                if [ -n "$pids" ]; then
                    local cur
                    while IFS=' ' read -r pid start; do
                        # Compared only when both sides read: an empty start never matches a missing process (F4).
                        [ -n "$start" ] || continue
                        cur="$(wake_pid_start "$root" "$pid" 2>/dev/null)" || continue
                        [ -n "$cur" ] && [ "$cur" = "$start" ] && { live=1; break; }
                    done <<< "${pids//,/$'\n'}"
                elif [ -n "$output" ]; then
                    [ -n "$(wake_holders "$root" "$output")" ] && live=1
                else
                    state=unverified; detail="$detail; no process or output file was found when it started"
                fi
                if [ -z "$state" ]; then
                    if [ "$live" = 0 ]; then state=dead; detail="$detail; its process is gone"
                    elif [ $((now - progress)) -gt "$cap" ]; then state=expired; detail="$detail; no progress for more than $((cap / 60)) minutes"
                    else state=alive; fi
                fi ;;
            monitor)
                # end 0: no explicit time limit (or a persistent watch): bounded only by the cap, never guaranteed.
                if [ "$end" -gt 0 ] && [ "$now" -gt $((end + margin)) ]; then state=expired; detail="$detail; past its own timeout"
                elif [ $((now - progress)) -gt "$cap" ]; then state=expired; detail="$detail; no event for more than $((cap / 60)) minutes"
                else state=alive; [ "$end" -gt "$started" ] && [ $((end - started)) -le "$cap" ] && guaranteed=1; fi ;;
            agent)
                if [ -z "$output" ] || [ -z "$mt" ]; then
                    # No readable output file: nothing verifies the helper is running (F1): never alive.
                    if [ $((now - started)) -le "$grace" ]; then state=unverified; detail="$detail; its output file does not exist yet"
                    else state=dead; detail="$detail; its output file cannot be found"; fi
                elif [ $((now - progress)) -gt "$win" ]; then state=expired; detail="$detail; its output has not changed for more than $((win / 60)) minutes"
                else state=alive; fi ;;
        esac
        # [RiskMitigation RA-02] Spent only once reported and past the transcript's own liveness bound, never earlier.
        if [ "$alarmed" = 1 ] && { [ "$state" = dead ] || [ "$state" = expired ]; }; then
            ttl="$watch_ttl"; [ "$kind" = agent ] && ttl="$agent_ttl"
            [ $((now - progress)) -gt "$ttl" ] && { state=spent; detail="$detail; reported, and past the transcript's liveness bound"; }
        fi
        printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$state" "$kind" "$id" "$alarmed" "$guaranteed" "$detail"
    done <<< "$mine"
    return 0
}

# _wake_remove <session> <ids...> -> drops those records of the session (the ones that ended normally).
_wake_remove() {
    local session="$1"; shift
    local text new; text="$(wake_registry_read)" || return 1
    # A failed filter never replaces the registry (an empty answer from an error would erase every record).
    new="$(printf '%s\n' "$text" | jq -c --arg s "$session" --arg ids " $* " \
        'select(type == "object") | . as $r | select($r.session != $s or (($ids | contains(" " + $r.id + " ")) | not))' 2>/dev/null)" || return 1
    printf '%s\n' "$new" | sed '/^$/d' | wake_registry_write
}
wake_remove() { [ "$#" -gt 1 ] || return 0; wake_locked _wake_remove "$@"; }

# _wake_mark_alarmed <session> <ids...> -> flags those records as alarmed: the agent was told once; the record stays
# (judged dead at every stop, so the live-worker hold keeps ignoring it) until its end notification arrives, it is
# spent (wake_evaluate: past the transcript's own liveness bound) or it ages out after a day.
_wake_mark_alarmed() {
    local session="$1"; shift
    local text new; text="$(wake_registry_read)" || return 1
    new="$(printf '%s\n' "$text" | jq -c --arg s "$session" --arg ids " $* " \
        'select(type == "object") | . as $r | if $r.session == $s and ($ids | contains(" " + $r.id + " ")) then .alarmed = true else . end' 2>/dev/null)" || return 1
    printf '%s\n' "$new" | sed '/^$/d' | wake_registry_write
}
wake_mark_alarmed() { [ "$#" -gt 1 ] || return 0; wake_locked _wake_mark_alarmed "$@"; }

# wake_settle <session> <evaluation lines> -> drops the ended and the spent records and prints the alarm text (empty
# when nothing new died). The newly dead sources are NOT flagged here: the caller flags them with wake_mark_new_alarms
# only after the alarm was written out (F8), so an alarm lost to a timeout or a dropped output is given again. A source
# is never dropped before it was named (only an alarmed one is spent), so no death goes unreported.
wake_settle() {
    local session="$1" evals="$2" ended
    ended="$(printf '%s\n' "$evals" | awk -F'\t' '$1 == "ended" || $1 == "spent" { printf "%s ", $3 }')"
    # shellcheck disable=SC2086
    [ -n "$ended" ] && wake_remove "$session" $ended
    wake_alarm_text "$evals"
}
# wake_mark_new_alarms <session> <evaluation lines> -> flags every dead or expired source not yet alarmed.
wake_mark_new_alarms() {
    local newly
    newly="$(printf '%s\n' "$2" | awk -F'\t' '($1 == "dead" || $1 == "expired") && $4 == "0" { printf "%s ", $3 }')"
    # shellcheck disable=SC2086
    [ -n "$newly" ] && wake_mark_alarmed "$1" $newly
    return 0
}

# wake_quarantine -> moves a registry that failed to read aside (".corrupt"), so later registrations start clean.
wake_quarantine() {
    local reg; reg="$(wake_registry_path)"
    { [ -e "$reg" ] || [ -L "$reg" ]; } || return 0
    mv -fT -- "$reg" "$reg.corrupt" 2>/dev/null
}

# wake_alarm_text <evaluation lines> -> the F3 alarm naming every dead or expired source, or nothing.
wake_alarm_text() {
    local state kind id alarmed guaranteed detail out=""
    while IFS=$'\t' read -r state kind id alarmed guaranteed detail; do
        [ "$alarmed" = 0 ] || continue
        case "$state" in
            dead|expired)
                local what="watch"; case "$kind" in command) what="background command" ;; agent) what="helper agent" ;; esac
                out="$out Your $what $id ($detail) ended without notifying you; check its result now." ;;
        esac
    done <<< "$1"
    printf '%s' "${out# }"
}
