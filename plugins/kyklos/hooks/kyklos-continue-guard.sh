#!/usr/bin/env bash
# kyklos-continue-guard.sh (Kyklos)  -  Stop hook: forbid an UNMOTIVATED pause.
#
# PROBLEM (a recurring failure mode): agents self-pause with formulaic phrases ("this has been a long session", "pause
# here") while assigned work remains, no blocker exists, and nothing is needed from the user. A PROMPT that says
# "continue autonomously" is LOST after context compaction. A Stop hook is not: it is re-evaluated deterministically
# at EVERY turn boundary, reading the filesystem/GitLab  -  zero dependence on what is in context. So the fix is a
# hook + a DURABLE directive marker, never a prompt.
#
# WHAT IT DOES  -  at Stop, BLOCK the stop while open in-scope work remains, unless a VALID motivation holds:
#   * work-complete    -  no open in-scope work item (verified against GitLab; cannot be gamed).
#   * awaiting-user    -  the last assistant turn poses a question / used AskUserQuestion. An owner-blocker question
#                         ("Blocked on you: ... ?") with open work counts only when it is verified (see OWNER-BLOCKER
#                         STOP below): nothing the agent started still runs, it names at least one item, every item it
#                         names is blocked on the user in its own project (lib/owner-block-check.sh, the one check the
#                         story-ask guard shares, fail closed), each asking note's body was read in the turn that ends
#                         with no tick found, and the same items and notes did not end another turn within
#                         CONTINUE_GUARD_OWNER_REMINDER_HOURS; otherwise the refusal
#                         names the cause first, with the `story block <id> --kind user --on <note link>` command.
# There is DELIBERATELY no agent-usable stop marker at all (neither the old silent "stop-ok" NOR a "continue-blocked"
# reason file): ANY file the agent can touch, it will eventually abuse to self-pause - including declaring a "CI wait"
# a blocker when it has OTHER open stories to work. So the ONLY ways to stop are the two the agent CANNOT self-author:
# work-complete (no open work item, GitLab-verified) and awaiting-user (a real question in the transcript). A genuine
# "I cannot proceed" that needs a human => ASK the user (awaiting-user). A transient outage that makes open-work
# unverifiable => fail-open (below). A genuine wedge => the refusal bound releases it. A CI wait is NOT a stop:
# work another open story; and if nothing else is open, the agent must ARM ITS OWN watch (the Monitor tool or a
# backgrounded until-loop) to be notified when the pipeline lands  -  there is NO external poller that wakes it.
# A BLOCK returns {"decision":"block","reason":...}  -  Claude Code then CONTINUES the agent (does not stop); the
# agent works and stops again; the hook re-runs. The loop ends when work is complete or a motivation holds.
#
# TWO MODES:
#   * directive (DEFAULT)  -  block on any open in-scope work item: stories AND unlabelled/non-story issues
#                              (routed, parked, status::blocked and disposition-labelled issues are excluded, see
#                              _cg_classify; an explicit CONTINUE_GUARD_LABEL narrows the query instead). The agent
#                              auto-pulls the NEXT item ("keep rolling"). On by default for ALL containers. An optional
#                              `milestone=E0N` line in the $STATE_DIR/continue-directive marker narrows scope to one epic.
#   * default ("finish what you STARTED")  -  OPT-IN via CONTINUE_GUARD_DIRECTIVE=off: block only if an in-progress
#                              story you started (story + status::doing) is open. Narrow; a marker file overrides back to directive.
#
# LIVE-WORKER HOLD: while a background command or background agent is live AND a guaranteed wake (a bounded Monitor) is
# live, status::doing items are owned by it; any other open item is workable and blocks every stop (see the hold section
# below); with no bounded Monitor the hold never lets a stop through.
#
# QUIET WAIT: a stop passes (one short line) while a GUARANTEED wake the agent started (a Monitor whose timeout is at most
# WAKE_CAP_MINUTES) is VERIFIABLY alive now AND every open item is the running work (status::doing): a wait is never a
# stop while other work is open. A background command or a helper agent alone never lets a stop through (neither is
# bound to wake the agent by a deadline). The PostToolUse hook kyklos-wake-sources.sh records each source (a background command, a Monitor, a background
# helper agent) from the harness payload; lib/wake-sources.sh judges it at every stop. Fail-safes, all default-on with
# no switch but CONTINUE_GUARD=off: F1 liveness is checked, never trusted (process alive with the same start time, a
# Monitor before its timeout, an agent's output changed within WAKE_AGENT_WINDOW_MINUTES); F2 ceilings (end plus
# WAKE_END_MARGIN_SECONDS, WAKE_CAP_MINUTES since start or progress); F3 a source that ended without notifying the agent
# is named once (here, or at the next prompt); F4 a free-stop budget (CONTINUE_GUARD_FREE_STOPS, CONTINUE_GUARD_FREE_MINUTES)
# ends in one "re-verify your waits" block; F5 any doubt about the registry blocks as before. A block whose open set and
# wake state are unchanged since the last block is the short form.
#
# REFUSAL BOUND (mandatory safety, so the guard can never WEDGE the agent): no state of the guard refuses the same
# stop more than K times in a row (CONTINUE_GUARD_STUCK_TURNS, default 3, at least 1), whether or not the agent made
# tool calls in between; the next stop passes LOUDLY, naming the item still believed workable. Fail-SAFE = allow the
# stop, never silent. Any allowed stop starts the count again. An agent that finds the named item cannot be worked
# says so on a closing line "Not workable: <project>#<id> - <cause>": the stop passes, the line is posted on the
# item, and the item stays out of the refusals for the rest of the session.
#
# FAIL-OPEN on an unverifiable open-work query (GitLab unreachable / not configured): a guard that FORCES work must
# allow the stop when it cannot prove work remains  -  else an outage would wedge the agent forever. Logged, never silent.
#
# CONFIG (standards.env / env; all optional): CONTINUE_GUARD=on|off (default on) ; CONTINUE_GUARD_STUCK_TURNS (3) ;
# CONTINUE_GUARD_CLAIM_REPEATS (3, at least 2), the refusals of one owner-waiting claim before its stop passes ;
# CONTINUE_GUARD_WATCH_TTL_MINUTES (30) and CONTINUE_GUARD_AGENT_TTL_MINUTES (480), the live-worker bounds ;
# CONTINUE_GUARD_STALE_NUDGE=on|off (default on), CONTINUE_GUARD_NUDGE_READ_MAX (20), CONTINUE_GUARD_NUDGE_TIME_BUDGET (15) ;
# CONTINUE_GUARD_OWNER_REMINDER_HOURS (4), the window within which the same owner-blocker is accepted once ;
# SCOPE - a cross-project agent sets CONTINUE_GUARD_PROJECTS (comma project ids) and/or CONTINUE_GUARD_GROUPS (comma
# group ids) to span its whole backlog; unset => the single CONTINUE_GUARD_PROJECT (defaults to KYKLOS_ISSUES_PROJECT);
# none of them set => the story project (STORY_GITLAB_PROJECT, else the one the bridge serves), the default scope of
# every agent. A configuration that names no scope and no story project blocks once per session naming the setting to
# add (a configuration error is never a silent pass); an outage stays fail-open (see _cg_scope_resolve).
# CONTINUE_GUARD_DIRECTIVE: directive (keep-rolling) is the DEFAULT for every container; set =off to opt out to the
# narrow "finish what you started" mode. Open work is the deduped union across all sources (known work blocks; a flaked source
# never hides it; fail-open only when nothing is known open AND a source errored). The open-work lists come from the
# bridge (coordination_issues via lib/coordination-read.sh); KYKLOS_ISSUES_API + KYKLOS_ISSUES_TOKEN_ENV are only
# the logged fallback for a bridge without that verb (the token referenced by env-var NAME, dereferenced in-place  -
# [CySec] CWE-522, never on argv/log/disk). Wired in hooks.json under "Stop".
# _cg_pass_broken_install <what did not load> [detail] -> a broken install never holds the agent: the stop
# passes, with one loud line (stderr and a systemMessage to the person) naming the missing file and the help link.
# Never a silent pass. Defined before the first library is read, so it needs none: the help link and the escaper are
# read here; without the escaper the person is still told, in a fixed sentence, and stderr names the file.
# [CySec] CWE-636
_cg_pass_broken_install() {
    local msg="continue-guard: $1 did not load${2:+ ($2)} (broken install), so this stop was not checked and passes. Reinstall the plugin or relaunch the container." help
    help="$(. "$(dirname "${BASH_SOURCE[0]}")/lib/help-link.sh" 2>/dev/null && kyklos_help_line broken-install)"   # sibling-load-ok: without it the help link is left out, and the message still names the file
    msg="$msg${help:+ $help}"
    printf '[kyklos] %s\n' "$msg" >&2
    . "$(dirname "${BASH_SOURCE[0]}")/lib/json-escape.sh" 2>/dev/null   # sibling-load-ok: the next line falls back to a fixed sentence when it did not load
    if command -v kyklos_json_escape >/dev/null 2>&1; then
        printf '{"systemMessage":"%s"}\n' "$(kyklos_json_escape "[kyklos] $msg")"
    else
        printf '{"systemMessage":"[kyklos] a library of this guard did not load (broken install), so this stop was not checked and passes. Reinstall the plugin or relaunch the container."}\n'
    fi
    exit 0
}
# [json-answer-required] Every answer this hook reads goes through the JSON reader; without it a check would exit 127
# and fall into a fail-open path unseen, so without it the hook names the missing file and lets the stop through
# loudly (a broken install never holds the agent; it is never a silent pass). [CySec] CWE-636
. "$(dirname "${BASH_SOURCE[0]}")/lib/json-answer.sh" 2>/dev/null   # sibling-load-ok: the next line lets the stop through as a broken install, naming the file, when it did not load
if ! command -v json_test >/dev/null 2>&1; then
    _cg_pass_broken_install "the JSON reader hooks/lib/json-answer.sh"
fi
# The one reader of the session record (lib/session-record.sh): without it no check could read the closing turn, so the
# hook never judges a record it cannot read: it names the missing file and lets the stop through loudly (a broken
# install never holds the agent). [CySec] CWE-636
. "$(dirname "${BASH_SOURCE[0]}")/lib/session-record.sh" 2>/dev/null   # sibling-load-ok: the next line lets the stop through as a broken install, naming the file, when it did not load
if ! command -v session_record_read >/dev/null 2>&1 || ! command -v session_record_entries >/dev/null 2>&1 \
    || ! command -v session_record_tail_unreadable >/dev/null 2>&1; then
    _cg_pass_broken_install "the session-record reader hooks/lib/session-record.sh"
fi
# The one writer of the counts this guard keeps between stops (lib/stop-count.sh: the refusal bound, the claim repeat
# limit, the free-stop budget): without it no count could release a refusal, so the stop passes loudly (a broken
# install never holds the agent). [CySec] CWE-636
. "$(dirname "${BASH_SOURCE[0]}")/lib/stop-count.sh" 2>/dev/null   # sibling-load-ok: the next line lets the stop through as a broken install, naming the file, when it did not load
if ! command -v kyklos_count_record >/dev/null 2>&1; then
    _cg_pass_broken_install "the repeat-count writer hooks/lib/stop-count.sh"
fi
set +e -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/control-switch.sh
. "$HERE/lib/control-switch.sh" 2>/dev/null || true   # kyklos_control_off: the one control-switch reader
# shellcheck source=lib/standards-env.sh
. "$HERE/lib/standards-env.sh"; load_standards_env "${CLAUDE_PROJECT_DIR:-$(pwd)}/.claude/standards.env"   # PARSE, never source (CWE-829)
# shellcheck source=lib/user-applied-label.sh
. "$HERE/lib/user-applied-label.sh"   # label_user_applied / label_present — shared label checks (also used by the proof guard)
. "$HERE/lib/session-health.sh"   # kyklos_doctor_record_path: this session's red doctor record (the doctor hook writes it)
. "$HERE/lib/coordination-read.sh"   # coordination_read: the bridge reads the issue lists (no container token)
. "$HERE/lib/gitlab-curl.sh"   # gitlab_curl / gitlab_token_present: the token never leaves the helper
. "$HERE/lib/json-escape.sh" 2>/dev/null || true   # kyklos_json_escape: the one escaper for text inside a JSON answer
. "$HERE/lib/json-answer.sh"   # json_read: an empty or cut answer is never a readable one
. "$HERE/lib/own-lane.sh"   # own_lane_verdict: the Own Lane rule, shared with the story tool
. "$HERE/lib/gitlab-paged.sh"   # gitlab_paged_walk: the one rule for reading a whole list
. "$HERE/lib/next-item.sh" 2>/dev/null || true   # sibling-load-ok: checked where it is used (command -v cg_next_item). cg_next_item: the next item next_work offers among the open work (missing = today's text)
. "$HERE/lib/wake-sources.sh" 2>/dev/null   # wake_evaluate: Quiet Wait's wake-source registry (missing = fail closed, F5)

STATE_DIR="${KYKLOS_STATE_DIR:-/tmp/kyklos-state}"; mkdir -p "$STATE_DIR" 2>/dev/null || true
# Why a bridge read failed, kept across the subshells the reads run in (one line per failure), so a "could not verify"
# note names what the bridge said instead of a generic outage. _cg_why_keep records the last read's reason
# (coordination_read_reason); _cg_why prints " The bridge said: <first reason>." or nothing.
_CG_WHY_FILE="$(mktemp 2>/dev/null || true)"
trap '[ -n "${_CG_WHY_FILE:-}" ] && rm -f -- "${_CG_WHY_FILE:?}"' EXIT   # widened below once the other temp files exist
_cg_why_keep() {
    local r; r="$(command -v coordination_read_reason >/dev/null 2>&1 && coordination_read_reason)"
    [ -n "$r" ] && [ -n "${_CG_WHY_FILE:-}" ] && printf '%s\n' "$r" >> "$_CG_WHY_FILE" 2>/dev/null
    return 0
}
_cg_why() {
    local r; [ -n "${_CG_WHY_FILE:-}" ] && r="$(head -n1 -- "$_CG_WHY_FILE" 2>/dev/null | tr -d '"\\' | cut -c1-300)"
    [ -n "${r:-}" ] && printf ' The bridge said: %s.' "$r"
    return 0
}
# First-class "parked / awaiting-user" story state. An issue carrying the canonical scoped `status::parked`
# (whose definition is "not forced by the continue-guard") or the legacy bare `parked` is subtracted from the
# open-scope set, so the user can defer a story WITHOUT the agent being forced to pick it up. The park is honored
# REGARDLESS of who applied the label (the usual workflow is the user telling the agent to park, and the agent
# applying it) — every exclusion is AUDITED (logged) so an agent-applied park is visible + reversible, not a silent
# escape. Set CONTINUE_GUARD_PARKED_STRICT=1 to require a non-self GitLab user as the author (it can only tighten).
# The OUTWARD/irreversible leniencies keep the strict check unchanged.
# [CySec] CWE-863 "Incorrect Authorization": the label name is FIXED, never read from a setting. A configurable name
# let the agent point it at a label every story already carries (e.g. `story`) and excuse ALL open work in one move.
readonly _cg_parked_label="parked"
DIRECTIVE="$STATE_DIR/continue-directive"
SIG_FILE="$STATE_DIR/continue-guard.sig"
CNT_FILE="$STATE_DIR/continue-guard.count"
WAKE_SIG_FILE="$STATE_DIR/continue-guard.wake-sig"   # the wake-state signature at the last block (no identical repeat)
FREE_FILE="$STATE_DIR/continue-guard.free-stops"     # the run of stops let through on a wait: "<count> <since> <fingerprint>"
CLAIM_FILE="$STATE_DIR/continue-guard.claim-refusal"  # the run of refused claims: "<message digest> <tool calls> <count>"

# _cg_session_record <folder name> <session id> -> the path of this session's own record in that folder of the state
# folder: one file per session, named by a digest of the session id, so sessions sharing a state folder never overwrite
# each other's. Records older than a week are dropped, so the folder stays small.
_cg_session_record() {
    local dir="$STATE_DIR/$1" name
    name="$(printf '%s' "$2" | sha256sum 2>/dev/null | cut -c1-32)"
    [ -n "$name" ] || name="$(printf '%s' "$2" | tr -c 'A-Za-z0-9._-' '_' | cut -c1-96)"   # no digest tool: the id itself, made a file name
    mkdir -p "$dir" 2>/dev/null || true
    find "$dir" -maxdepth 1 -type f -mtime +7 -delete 2>/dev/null || true
    printf '%s/%s' "$dir" "$name"
}

log() { printf '[kyklos] continue-guard: %s\n' "$1" >&2; }
# ALLOW resets the refusal bound (this stop is legitimate, not part of a spin).
# STALE-STORY NUDGE (see _cg_stale_nudge): the stories whose newest delivery is newer than their newest note, worded for
# the agent. It never changes a decision: an allowed stop shows it to the person as a systemMessage, a block appends it.
_CG_NUDGE_TEXT=""
# ARM-IT-YOURSELF HINT (see _cg_arm_hint): the same advice channel, kept apart because the nudge is judged again later.
_CG_ARM_HINT_TEXT=""
_cg_advice() { printf '%s' "${_CG_NUDGE_TEXT:-}${_CG_NUDGE_TEXT:+${_CG_ARM_HINT_TEXT:+ }}${_CG_ARM_HINT_TEXT:-}"; }
_cg_end_allowed() {   # end the hook with the stop allowed; the advice, when there is any, travels as a systemMessage
    local advice; advice="$(_cg_advice)"
    if [ -n "$advice" ]; then
        log "$advice"
        jq -nc --arg m "$advice" '{systemMessage:$m}' 2>/dev/null || true
    fi
    exit 0
}
allow() { [ -n "${1:-}" ] && log "$1"; rm -f "$CNT_FILE" "$SIG_FILE" "$WAKE_SIG_FILE" "$FREE_FILE" "$CLAIM_FILE" 2>/dev/null || true; _cg_end_allowed; }
# _cg_block_json <reason> -> prints the block decision (rc of the write) without ending the hook; emit_block ends it.
_cg_block_json() {
    rm -f "$FREE_FILE" 2>/dev/null || true   # a block ends a run of stops let through on a wait (F4)
    local r="$1" advice; advice="$(_cg_advice)"; [ -n "$advice" ] && r="$r $advice"
    # An owner-blocker stop that was not accepted says why FIRST (the cause and the remedy), before the general doctrine.
    [ -n "${_CG_OWNER_BLOCK_PENDING:-}" ] && r="${_CG_OWNER_BLOCK_PENDING} $r"
    # A record whose last line cannot be read had no closing message to judge: say so, so the agent knows why.
    [ -n "${_CG_RECORD_UNREADABLE:-}" ] && r="$r ${_CG_RECORD_UNREADABLE}"
    r="$(kyklos_json_escape "$(printf '%s' "$r" | tr '\n' ' ')")"   # a reason stays one line; the shared escaper covers the rest
    printf '{"decision":"block","reason":"%s"}' "$r"
}
emit_block() { _cg_block_json "$1"; exit 0; }

# FREE-STOP BUDGET (F4, Quiet Wait). Every stop let through on a wait (Quiet Wait, and both branches of the live-worker
# hold) counts; the run resets only on a new tool call or a new prompt from the person in the transcript. After
# CONTINUE_GUARD_FREE_STOPS (default 10) such stops, or CONTINUE_GUARD_FREE_MINUTES (default 90) since the run began,
# with no wake event, ONE stop is blocked with a "re-verify your waits" instruction and the run starts again.
# A notification turn alone is NOT a wake event here: every stop that follows a let-through stop was started by a
# notification or a prompt, so counting notifications would reset the run at every stop and leave the budget inert. A
# watch that wakes the agent only for it to reply and stop again is exactly the run this budget bounds.
# No clock means fail closed (F5): the stop is blocked with the same instruction.
# _cg_wake_fingerprint -> "<tool calls>:<prompts from the person>" read from the transcript.
_cg_wake_fingerprint() {
    local t="${_trans:-}" calls=0 prompts=0
    if [ -n "$t" ] && [ -f "$t" ]; then
        calls="$(session_record_read "$t" | LC_ALL=C grep -ac '"type":"tool_use"')"
        prompts="$(session_record_read "$t" | LC_ALL=C grep -a '"type":"user"' | LC_ALL=C grep -av '"tool_use_id"' \
            | LC_ALL=C grep -av '"origin":{"kind":"task-notification"' | LC_ALL=C grep -avc '"isMeta":true')"
    fi
    printf '%s:%s' "$(wake_int "$calls" 0)" "$(wake_int "$prompts" 0)"
}
# _cg_free_stop_or_block <sources> -> returns when this stop may pass on the wait; blocks (and ends the hook) when the
# budget is spent.
_cg_free_stop_or_block() {
    local srcs="$1" max mins now fp count=0 since prevfp
    max="$(wake_int "${CONTINUE_GUARD_FREE_STOPS:-}" 10)"; [ "$max" -ge 1 ] || max=1
    mins="$(wake_int "${CONTINUE_GUARD_FREE_MINUTES:-}" 90)"; [ "$mins" -ge 1 ] || mins=1
    local reverify="BLOCKED (continue-guard, Quiet Wait): re-verify your waits. Stops have been let through while you waited on [${srcs}] with no new tool call and no prompt from the person"
    if ! command -v wake_now >/dev/null 2>&1 || ! now="$(wake_now 2>/dev/null)"; then
        emit_block "$reverify (the clock could not be read, so the wait budget cannot be judged). For each wait, check that it is still running and will notify you (its process, its output file, its pipeline), re-arm or stop the ones you no longer need, and go on with the ${_count} open item(s) [${_sig}] meanwhile."
    fi
    fp="$(_cg_wake_fingerprint)"
    if [ -f "$FREE_FILE" ] && [ ! -L "$FREE_FILE" ]; then
        read -r count since prevfp < "$FREE_FILE" 2>/dev/null
        count="$(wake_int "${count:-}" 0)"; since="$(wake_int "${since:-}" "$now")"
    fi
    if [ "${prevfp:-}" != "$fp" ]; then count=0; since="$now"; fi
    count=$((count + 1))
    if [ "$count" -gt "$max" ] || [ $((now - since)) -ge $((mins * 60)) ]; then
        emit_block "$reverify ($((count - 1)) stop(s) over $(((now - since) / 60)) minute(s); the budget is ${max} stops or ${mins} minutes). For each wait, check that it is still running and will notify you (its process, its output file, its pipeline), re-arm or stop the ones you no longer need, and go on with the ${_count} open item(s) [${_sig}] meanwhile."
    fi
    # A budget that cannot be recorded can never be spent, so a refusal here would repeat at every stop with no release.
    # This was a fail-closed block (F5); under the owner's no-wedge rule the stop is let through loudly instead, by the
    # one writer of the Stop guards' counts (lib/stop-count.sh), which tells the person what to fix.
    kyklos_count_record "$FREE_FILE" "$count $since $fp" "continue-guard (Quiet Wait free-stop budget)"
    return 0
}

# Bridge-health override: the KyklosBridge MCP is this container's build/test hands. If it is CONFIGURED but
# UNREACHABLE, forcing "keep rolling" makes the agent grind through work it cannot actually build/verify - and
# silently paper over the outage (the exact failure this guards). So when the bridge is DOWN, direct the agent to
# FIX it or STOP + surface it, instead of "keep rolling". Default-ON; opt out with KYKLOS_BRIDGE_HEALTH_CHECK=off.
# FAIL-SAFE: any uncertainty (no .mcp.json, no http MCP server, no curl/jq, OR a real HTTP response) is treated as
# NOT-down, so the normal guard is never weakened. CONTINUE_GUARD_BRIDGE_TEST is a hermetic seam (down|up) for tests.
#
# A slow connection is not a down bridge: on a loaded machine opening the connection can take several seconds (a
# dropped connection request is sent again after 1, 3 and 7 s), while the bridge answers in milliseconds once
# connected. So the probe keeps trying for a retry window (KYKLOS_BRIDGE_PROBE_WINDOW_SECONDS, default 10) before it
# reads the bridge as down, and an answer that took a second or more reads as SLOW, reported apart from down with the
# connect and answer times. _cg_bridge_probe sets _CG_BRIDGE_STATE (up | slow | down | unjudged) and _CG_BRIDGE_DETAIL.
_CG_BRIDGE_STATE=unjudged
_CG_BRIDGE_DETAIL=""
readonly _CG_BRIDGE_SLOW_MS=1000
# The shortest attempt worth making: with less of the window left, the probe stops instead of asking curl for a
# time limit that rounds to 0.00 s (which curl reads as "no limit").
readonly _CG_BRIDGE_MIN_ATTEMPT_MS=100
# _cg_now_ms -> milliseconds of a monotonic-enough clock. CONTINUE_GUARD_TEST_CLOCK_FILE is a test seam, read once by
# the probe and only in a sealed test shell (lib/seal-rule.sh, kyklos_test_seam): each call takes the next line of that
# file as the time.
_CG_TEST_CLOCK=""
_cg_now_ms() {
    if [ -n "$_CG_TEST_CLOCK" ] && [ -s "$_CG_TEST_CLOCK" ]; then
        head -n 1 "$_CG_TEST_CLOCK"; sed -i 1d "$_CG_TEST_CLOCK"; return 0
    fi
    local t="${EPOCHREALTIME:-}"
    if [ -n "$t" ]; then t="${t/[.,]/}"; printf '%s' "$((10#$t / 1000))"; else date +%s%3N; fi
}
_cg_seconds() { printf '%d.%02d' "$(($1 / 1000))" "$((($1 % 1000) / 10))"; }
_cg_bridge_probe() {
    _CG_BRIDGE_STATE=unjudged; _CG_BRIDGE_DETAIL=""
    kyklos_control_off "${KYKLOS_BRIDGE_HEALTH_CHECK:-}" && return 0
    case "${CONTINUE_GUARD_BRIDGE_TEST:-}" in down) _CG_BRIDGE_STATE=down; _CG_BRIDGE_DETAIL="test seam"; return 0 ;; up) _CG_BRIDGE_STATE=up; return 0 ;; esac
    command -v curl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1 || return 0
    # The bridge's own address, found the one way every hook finds it (the KyklosBridge entry by name): the first http
    # server in .mcp.json can be another tool (a stopped test runner), which must never read as a down bridge.
    # [RiskMitigation RA-03] Only the KyklosBridge entry is probed; no entry, or a client library that cannot load,
    # means "not judged", never "down".
    command -v bridge_mcp_endpoint >/dev/null 2>&1 || . "$HERE/lib/bridge-mcp.sh" 2>/dev/null
    command -v bridge_mcp_endpoint >/dev/null 2>&1 || return 0
    local url; url="$(bridge_mcp_endpoint 2>/dev/null)" || return 0
    [ -n "$url" ] || return 0
    local base; base="$(printf '%s' "$url" | sed -E 's#^(https?://[^/]+).*#\1#')"
    [ -n "$base" ] || return 0
    local window="${KYKLOS_BRIDGE_PROBE_WINDOW_SECONDS:-10}"
    case "$window" in ''|*[!0-9]*|0) window=10 ;; esac
    local LC_ALL=C start now left attempts=0 out code connect total
    command -v kyklos_test_seam >/dev/null 2>&1 || . "$HERE/lib/seal-rule.sh" 2>/dev/null
    _CG_TEST_CLOCK="$(kyklos_test_seam continue-guard CONTINUE_GUARD_TEST_CLOCK_FILE)"
    start="$(_cg_now_ms)"
    while :; do
        now="$(_cg_now_ms)"; left=$((window * 1000 - (now - start)))
        [ "$left" -ge "$_CG_BRIDGE_MIN_ATTEMPT_MS" ] || break
        attempts=$((attempts + 1))
        # One attempt may use the whole time left: the system itself repeats a dropped connection request meanwhile.
        out="$(curl -s -o /dev/null -w '%{http_code} %{time_connect} %{time_total}' --connect-timeout "$(_cg_seconds "$left")" \
            --max-time "$(_cg_seconds "$left")" "$base/api/status" 2>/dev/null)"
        read -r code connect total <<< "$out"
        case "${code:-000}" in
            000) now="$(_cg_now_ms)"; [ $((window * 1000 - (now - start))) -gt 500 ] && sleep 0.5 ;;   # refused or no answer: try again
            *)   # any HTTP code: something is listening and answered
                now="$(_cg_now_ms)"
                _CG_BRIDGE_DETAIL="answered after $(_cg_seconds $((now - start))) s over ${attempts} attempt(s); the answering attempt: connect $(printf '%.2f' "${connect:-0}") s, answer $(printf '%.2f' "${total:-0}") s"
                if [ $((now - start)) -ge "$_CG_BRIDGE_SLOW_MS" ]; then _CG_BRIDGE_STATE=slow; else _CG_BRIDGE_STATE=up; fi
                return 0 ;;
        esac
    done
    _CG_BRIDGE_STATE=down
    _CG_BRIDGE_DETAIL="no answer within the ${window} s retry window over ${attempts} attempt(s) to $base/api/status (last attempt: connect $(printf '%.2f' "${connect:-0}") s, answer $(printf '%.2f' "${total:-0}") s)"
    return 0
}
_cg_bridge_down() {
    _cg_bridge_probe
    [ "$_CG_BRIDGE_STATE" = down ]
}
INPUT="$(cat || true)"

# Shared prohibited-prioritization detector — the SAME one the ask-user-guard uses, so a prohibited
# "which next / your preference / defer-to-user" question is caught whether asked via the AskUserQuestion tool OR
# (the loophole this closes) as plain prose at Stop. Fail-open: if the lib is unavailable the guard behaves as before.
_CG_HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$_CG_HERE/lib/ask-detect.sh" 2>/dev/null || true
# [Blocked needs a recorded blocker — DEFAULT-ON; opt out KYKLOS_BLOCKER_CHECK=off] A story is Blocked only through the
# bridge's story_block verb (the story tool: `story block`), which records what it waits on as a `Blocked-On:` header
# bullet. This guard only checks that bullet; the bridge alone reads the reference and lifts the block.
_cg_blocker_check_enabled() { ! kyklos_control_off "${KYKLOS_BLOCKER_CHECK:-}"; }
# _cg_story_rules -> rc 0 when the rulebook (a story's text patterns and links are in it) loaded whole; loaded here only
# when it was not yet, and judged by its flags, never by the status of the load: an empty reader loads with status 0.
_cg_story_rules() {
    [ "${_kyklos_rulebook_whole:-}" = 1 ] && return 0
    . "$_CG_HERE/lib/rulebook.sh" 2>/dev/null || return 1
    [ "${_kyklos_rulebook_whole:-}" = 1 ] && [ "${_kyklos_rulebook_reader_whole:-}" = 1 ]
}
# _cg_blocker_recorded (an issue description on stdin) -> rc 0 when its header records a blocker: the bullet's value
# starts with a reference the bridge writes (#<n>, !<n>, <project>#<n>, <project>!<n>, or an issue / merge request web
# link), or is a user or external blocker as the bridge writes it (`user since <yyyy-MM-dd>: <link to the question>`,
# `external since <yyyy-MM-dd>: <who or what>`). A hand-edited bullet that names neither is not a recorded blocker (the
# story then counts as open work). The bullet and the web links are read by the one rulebook
# (KYKLOS_RULE_BLOCKED_ON_BULLET, KYKLOS_RULE_ITEM_LINK_WORDS: every form GitLab serves); a rulebook that cannot be
# loaded leaves no recorded blocker, so the story counts as open work (fail closed).
_cg_blocker_recorded() {
    _cg_story_rules || return 1
    local w="$KYKLOS_RULE_ITEM_LINK_WORDS" since="$KYKLOS_RULE_BLOCKED_SINCE"
    tr -d '\r' | grep -Ec "${KYKLOS_RULE_BLOCKED_ON_BULLET}[[:space:]]*(([A-Za-z0-9._/-]*[#!][0-9]+|https?://[^[:space:]]+/-/($w)/[0-9]+)([[:space:]]|\$)|user ${since}https?://[^[:space:]]+/-/($w)/[0-9]+#note_[0-9]+|external ${since}[^[:space:]])" >/dev/null
}

# Default ON.
kyklos_control_off "${CONTINUE_GUARD:-}" && exit 0

# (1)+(2) [REMOVED] both agent-touchable stop escapes - the silent 'stop-ok' AND the 'continue-blocked' reason file.
#     Either one let the agent self-authorize a pause (the "blocker" was abused for a CI wait during which OTHER open
#     stories were workable). ANY marker the agent can touch, it will abuse. The only stops left are the two the agent
#     CANNOT self-author: work-complete + awaiting-user (below). Outage => fail-open; genuine wedge => refusal bound.
#     A CI wait is not a stop: work another story; if none is open, arm your OWN watch (Monitor) - nothing else wakes you.

# _cg_last_assistant_entry <transcript> -> the last assistant entry among the record's last 800 lines, as one JSON line
# (nothing, rc 1, with no record or no such entry). Each line is read on its own, so a line that is not JSON is skipped:
# read as one stream, jq stops at the first bad line, and an older entry (an earlier question-tool call) would pass for
# the closing turn. A record whose LAST line cannot be read (a closing message cut off mid-line) has no readable closing
# turn at all: the reader then answers nothing, so no older entry stands in for it, and the block names that line.
# [CySec] CWE-636 (Not Failing Securely): a corrupt line, before the closing turn or in its place, never makes an older
# entry stand in for the closing turn.
_cg_last_assistant_entry() {
    local t="${1:-}"; [ -n "$t" ] && [ -f "$t" ] || return 1
    command -v jq >/dev/null 2>&1 || return 1
    session_record_tail_unreadable "$t" && return 1
    session_record_read "$t" lines 800 | jq -Rc 'fromjson? // empty | objects | select(.type == "assistant"
        or ((.message | type) == "object" and .message.role == "assistant") or .role == "assistant")' 2>/dev/null | tail -n 1
}
# _cg_entry_text <entry> -> the entry's own text blocks, line breaks kept (a tool input or result is no text).
_cg_entry_text() {
    printf '%s' "${1:-}" | jq -r '[(.message.content // .content) | if type == "string" then . else (.[]? | select(type == "object" and .type == "text") | .text // empty) end] | join("\n")' 2>/dev/null || true
}
# _cg_asked_with_tool <entry> -> 0 iff the transcript entry holds a real tool call (a tool_use block) of the question
# tool. Only the harness-written block counts: the agent's own prose naming the tool ("I could not use AskUserQuestion")
# is text, never a call. Read through the shared reader (json_test, lib/json-answer.sh). Fail closed: no jq, no reader,
# or an entry that is not exactly one readable JSON value is no call.
# [CySec] CWE-636 (Not Failing Securely): a word in the closing message never stands in for the question tool's call.
_cg_asked_with_tool() {
    command -v jq >/dev/null 2>&1 && command -v json_test >/dev/null 2>&1 || return 1
    printf '%s' "${1:-}" | json_test '[(.message.content // .content) | if type == "array" then .[] else empty end
        | select(type == "object" and .type == "tool_use" and .name == "AskUserQuestion")] | length > 0'
}

# (3) awaiting the user (a question was posed this turn) -> allow.
# _cg_arm_hint <closing message> -> sets the hint when the owner-blocker line asks the owner to merge or arm a merge
# request and this session may push. Advice only: it never changes a decision, and anything it cannot read gives no hint.
# The guard does not know whose merge request it is, so the hint says "if it is yours".
_cg_arm_hint() {
    local marker line ref
    _CG_ARM_HINT_TEXT=""
    command -v kyklos_push_possible >/dev/null 2>&1 && kyklos_push_possible || return 0
    marker="$(kyklos_phrase_pattern owner-blocker-marker)" || return 0
    # The owner-blocker paragraph alone, on one line: from the marker to the next blank line.
    line="$(printf '%s\n' "$1" | kyklos_phrase_normalize | awk -v marker="$marker" '
        { text = tolower($0) }
        !on { if (!match(text, marker)) next; on = 1; text = substr(text, RSTART) }
        text ~ /^[[:space:]]*$/ { exit }
        { printf "%s ", text }')"
    kyklos_phrase_match merge-arm-request "$line" || return 0
    ref="$(grep -oE '![0-9]+' <<<"$line" | head -n 1)"
    _CG_ARM_HINT_TEXT="Hint (advice only, it refuses nothing): if $ref is yours, you can arm it yourself; ask the owner only for what only they can do."
}
# The fixed first words of the handover skills' closing message (skills/handover-*/SKILL.md; the skill tests hold them).
_CG_HANDOVER_CLOSING='**Safe to stop.**'
# The words that ask to end the session: an allow-list of request shapes, matched against the WHOLE of the person's own
# message, lower-cased and trimmed, with a final full stop or exclamation mark and at most one trailing thanks left out.
# The message asks for the handover only when it is exactly one of these shapes: an imperative to hand over or to end,
# close, stop or wrap up the session ("hand over", "please end the session when convenient", "we stop now, hand over"),
# "the session must or should end", or the Italian and Spanish imperatives ("chiudiamo la sessione", "cierra la
# sesion"), each with an optional please and a word of when. Any other text in the message (another sentence, a list, a
# code fence, a quote, a negation, a take-back) makes it ask for nothing, so there is nothing to negate and no sentence
# to guess at. It fails closed: a request the list misses blocks the stop, and the person's slash command always works.
_CG_HANDOVER_WHEN='(\s+(now|soon|very\s+soon|when\s+convenient|when\s+you\s+can|as\s+soon\s+as\s+possible|asap))?(,?\s+please)?'
_CG_HANDOVER_WORDS='^((please,?\s+)?(hand\s+over|wrap\s+up)(\s+(the|this|our)\s+session)?'"$_CG_HANDOVER_WHEN"'|(please,?\s+)?(end|close|stop|finish|shut\s+down)\s+(the|this|our)\s+session'"$_CG_HANDOVER_WHEN"'|(we\s+)?stop\s+now,?\s+(and\s+)?hand\s+over'"$_CG_HANDOVER_WHEN"'|(the\s+)?session\s+(must|should|has\s+to|needs\s+to)\s+(end|stop|close)'"$_CG_HANDOVER_WHEN"'|(per\s+favore,?\s+)?((chiudi|chiudiamo|termina|terminiamo)\s+(la|questa)\s+sessione|(fai|facciamo)\s+il\s+passaggio\s+di\s+consegne)(\s+(ora|adesso|appena\s+puoi))?(,?\s+per\s+favore)?|(por\s+favor,?\s+)?(cierra|cerremos|termina|terminemos)\s+(la|esta)\s+sesi.n(\s+(ahora|cuando\s+puedas))?(,?\s+por\s+favor)?)$'
# A trailing thanks the whole-message match leaves out, with the final full stop or exclamation mark.
_CG_HANDOVER_TRAILER='([,.!]?\s+(thanks|thank\s+you|grazie|gracias))?[.!]?$'
# The longest the handover check may read the session record, in seconds: one streamed pass of jq, well inside the
# hook's own timeout (hooks.json). A read that does not finish in time finds no handover (fail closed).
_CG_HANDOVER_READ_SECONDS=30
# _cg_handover_closing <transcript> <closing text> -> 0 iff a line of the closing message starts with a handover's own
# closing words and the person asked for the handover in their last message. Only the harness's own mark says an entry
# is the person's: a user entry with "origin":{"kind":"human"}, or a reply they queued while tools ran (an attachment of
# type queued_command whose attachment.origin.kind is "human"). No other entry counts, whatever its shape or text. The
# last such entry is looked for over the whole record in one streamed pass, so a long turn never pushes it out of reach.
# That message asks for the handover in one of two ways:
#   - it is the skill's slash command (/kyklos:handover-gracefully or /kyklos:handover-aggressively): it runs the skill;
#   - it asks in words to end the session, as the skills' descriptions name it (hand over, end or close the session, the
#     session must or should end), and a handover skill ran after it (the agent's Skill call, or the skill's
#     command-name tag in a user entry the harness writes; the same tag in the agent's own text is no run).
# A handover skill the agent called on its own, after a message that asked for nothing of the kind, is no request.
# A record with no such mark, a line after it that cannot be read (it may be a newer message of the person's), or a
# record that cannot be read in time holds no request: the closing words are then no stop.
# [CySec] CWE-636 (Not Failing Securely): the agent's own words and its own Skill calls never end a turn without the
# person's marked request.
_cg_handover_closing() {
    [[ $'\n'"$2" == *$'\n'"$_CG_HANDOVER_CLOSING"* ]] || return 1
    printf '%s' "$2" | tr '\r\n' '  ' | grep -cE '[?？][[:space:]*_")]*$' >/dev/null || return 1
    command -v jq >/dev/null 2>&1 && command -v timeout >/dev/null 2>&1 && [ -f "$1" ] || return 1
    [ "$(timeout "$_CG_HANDOVER_READ_SECONDS" jq -nR --arg ends "$_CG_HANDOVER_WORDS" --arg trailer "$_CG_HANDOVER_TRAILER" '
        def handover: test("^/?kyklos:handover-(gracefully|aggressively)$");
        def content: if (.message | type) == "object" then .message.content else null end;
        def text: content | if type == "string" then . elif type == "array"
            then [.[] | select(type == "object" and .type == "text") | .text | strings] | join(" ") else "" end;
        def marked_human: (.origin | type) == "object" and .origin.kind == "human";
        def persons: (.type == "user" and marked_human)
            or (.type == "attachment" and (.attachment | type) == "object" and .attachment.type == "queued_command"
                and (.attachment | marked_human));
        def said: if .type == "attachment" then (.attachment.prompt | if type == "string" then . else "" end) else text end;
        def command_name: test("<command-name>/?kyklos:handover-(gracefully|aggressively)</command-name>");
        def slash_command: (text | command_name)
            or (said | test("^\\s*/kyklos:handover-(gracefully|aggressively)(\\s|$)"));
        def asks_to_end: ascii_downcase | gsub("^\\s+|\\s+$"; "") | sub($trailer; "") | test($ends);
        def runs_handover: any((content | if type == "array" then .[] else empty end);
                type == "object" and .type == "tool_use" and .name == "Skill"
                and ((.input | if type == "object" then .skill else null end) | strings | handover))
            or (.type == "user" and (text | command_name));
        reduce (inputs | select(test("\\S")) | (fromjson? // "unreadable")) as $e (null;
            if ($e | type) != "object" then (if . == null then null else false end)
            elif ($e | persons) then
                (if ($e | slash_command) then true elif ($e | said | asks_to_end) then "asked" else false end)
            elif . == "asked" and ($e | runs_handover) then true
            else . end)
        | . == true' < <(session_record_read "$1") 2>/dev/null)" = true ]
}

_cg_awaiting_user() {   # $1 = transcript path; return 0 iff the last assistant turn poses a question
    local t="${1:-}"; [ -n "$t" ] && [ -f "$t" ] || return 1
    command -v jq >/dev/null 2>&1 || return 1
    local last
    last="$(_cg_last_assistant_entry "$t")"
    [ -n "$last" ] || return 1
    # Only the assistant's own text blocks, line breaks kept: a tool input or result is never read as the closing message.
    local text; text="$(_cg_entry_text "$last")"
    # A question is a VALID (awaiting-user) stop ONLY if it is a genuine blocker/decision the user MUST
    # answer — NOT a prohibited prioritization/permission-to-CONTINUE question ("keep rolling?", "which next?",
    # "should I continue/proceed?", "or review first?", "want me to keep going?"). Those violate the
    # prioritize-autonomously directive and MUST NOT self-authorize a stop. Match the CLOSING part of the turn
    # (last 320 bytes, lower-cased) so an in-prose mention doesn't false-trip a genuine trailing question.
    local _tail; _tail="$(printf '%s' "$text" | tail -c 320)"
    # Prohibited prioritization/preference/defer question -> NOT a valid self-authorized stop. The SHARED detector
    # (lib/ask-detect.sh, also used by the ask-user-guard) owns the phrases, from the catalogs of the shared rulebook.
    # A detector that did not load leaves no question to judge, so no question is a valid stop (fail closed, named).
    if ! command -v ask_prohibited_prioritization >/dev/null 2>&1; then
        log "the question detector (lib/ask-detect.sh) did not load; no question counts as an awaiting-user stop"
        return 1
    fi
    ask_prohibited_prioritization "$_tail" && return 1
    # The OWNER-BLOCKER question (lib/ask-detect.sh, the same form the ask-user guard accepts with no override): a line
    # starting "Blocked on you: <what only the person can do, and why> ... ?" in the final message (never a mention inside
    # a sentence, a quote or code). It need not be the last sentence (a short note may follow it). The whole message is
    # checked again for a prioritization question, so the marker never turns "which next?" into a blocker. This is the allowed way to end a turn on a
    # blocker only the person can resolve, when the AskUserQuestion path would need an override marker.
    # A block on the owner is real before the agent says so, and it is never a way to wait. The owner-blocker stop is
    # therefore not judged here but DEFERRED (_CG_OB_TEXT) until the open work and the waits are known: with no open work
    # the stop passes as always; while a guaranteed wake is live the quiet wait answers and the line is neither needed
    # nor counted; while work the agent started still runs with no guaranteed wake, the refusal leads with the
    # arm-a-Monitor remedy; otherwise _cg_owner_blocker_decide (below) applies the one shared check
    # (lib/owner-block-check.sh, which fails closed), the same-turn re-read of each asking note and the reminder window.
    # A refused owner-blocker stop is no awaiting-user stop at all (no bare closing question counts either).
    if command -v ask_names_owner_blocker >/dev/null 2>&1 && ask_names_owner_blocker "$text"; then
        # The whole closing message is checked for a prioritization question, so none can sit before or after the marker.
        if ! ask_prohibited_prioritization "$(printf '%s' "$text" | tr '\r\n' '  ' | tr 'A-Z' 'a-z')"; then
            _cg_asked_with_tool "$last" && return 0
            _CG_OB_TEXT="$text"
            _cg_arm_hint "$text"
            return 1
        fi
    fi
    _cg_asked_with_tool "$last" && return 0                                                                   # asked via the tool
    # A handover the person asked for ends on the skill's own closing question ("**Safe to stop.** ... May I consider
    # this session closed?"): it asks the person about the session, not about a story, so it stays a stop. It counts only
    # when a handover skill ran since the person's last message, so the words alone never end a turn.
    _cg_handover_closing "$t" "$text" && return 0
    # A question written at the end of the message ("Your decision: should I fix X?") is no stop on its own: a question
    # to the owner is asked on its story with story ask, and the owner-blocker line above ends the turn once the story
    # is blocked on that note. The question is kept so the block below can quote it and name the route.
    # [RiskMitigation RA-01]
    # The question need not end the message: "Your decision: should I fix X? Otherwise it stays a gap." asks too.
    _CG_BARE_QUESTION="$(printf '%s' "$text" | tail -c 600 | tr '\r\n' '  ' | grep -oE '[^.!?:]{3,300}\?' | tail -n 1 | sed 's/^ *//')"
    return 1
}
_trans="$(printf '%s' "$INPUT" | jq -r '.transcript_path // empty' 2>/dev/null || true)"
_CG_OWNER_BLOCK_PENDING=""; _CG_OB_TEXT=""; _CG_BARE_QUESTION=""

# (2b) OWNER-WAITING CLAIMS, with or without open work: a closing message that says something waits on the owner, in
# any wording ("still wait on you", "your two decisions are still open", "needs your agreement", ...), is a stop only
# when the claim is true now. The one shared claim check (owner_claim_verify, lib/owner-block-check.sh) requires that
# the claim names each item, that every item is blocked on the user now (read live, in its own project, with its asking
# note as the recorded blocker) and that the message carries the full link of each asking note; a bare note number or a
# claim with no item is refused with the owner's live blocked items and their links. A refused claim blocks the stop
# with the cause; the agent fixes the block or drops the claim. A message in the owner-blocker form ("Blocked on you:
# ... ?") is judged where that form is judged: with open work by the owner-blocker verification, which applies this same
# claim check (owner_block_verify); with no open work or a red doctor result, by _cg_owner_blocker_claims before the
# stop is allowed; while a guaranteed wake is live the quiet wait answers and the line is not judged.
# Fail closed: a check that does not load or cannot read refuses a message that reads as a claim.
# [CySec] CWE-636 (Not Failing Securely): an owner-waiting claim that cannot be verified never ends a turn.
# _cg_claim_repeat <text> <refusal> -> the repeat limit of a refused claim, so the check can never wedge the agent (a
# tracker that is down, a claim the agent cannot reword): when the same closing message is refused for the K-th stop in a
# row (CONTINUE_GUARD_CLAIM_REPEATS, default 3, never below 2, so the first refusal always reaches the agent; its own
# setting, never the refusal bound's) with no tool call in between, the stop passes loudly: a systemMessage to
# the person names the refusal, and the claim stays unverified. Any tool call, or another message, starts the count
# again. Otherwise it returns with _CG_CLAIM_REPEAT set to "<count>/<K>" for the refusal text.
_CG_CLAIM_REPEAT=""
_cg_claim_repeat() {
    local k="${CONTINUE_GUARD_CLAIM_REPEATS:-3}" digest work pdig="" pwork=0 pn=0 n=1 msg
    case "$k" in ''|*[!0-9]*) k=3 ;; esac; [ "$k" -lt 2 ] && k=2
    digest="$(printf '%s' "$1" | cksum 2>/dev/null | cut -d' ' -f1)"
    work=0; [ -n "${_trans:-}" ] && [ -f "$_trans" ] && work="$(session_record_read "$_trans" | LC_ALL=C grep -ac '"type":"tool_use"')"
    case "$work" in ''|*[!0-9]*) work=0 ;; esac
    [ -f "$CLAIM_FILE" ] && read -r pdig pwork pn < "$CLAIM_FILE" 2>/dev/null
    case "$pwork" in ''|*[!0-9]*) pwork=0 ;; esac; case "$pn" in ''|*[!0-9]*) pn=0 ;; esac
    [ -n "$digest" ] && [ "$digest" = "$pdig" ] && [ "$work" -le "$pwork" ] && n=$((pn + 1))
    if [ "$n" -ge "$k" ]; then
        rm -f "$CLAIM_FILE" 2>/dev/null || true
        msg="continue-guard: the same owner-waiting claim was refused for ${k} stops in a row with no tool call in between, so this stop passes (the check never wedges the agent). The claim is NOT verified:${2}"
        log "$msg"
        jq -nc --arg m "[kyklos] $msg" '{systemMessage:$m}' 2>/dev/null || true
        exit 0
    fi
    kyklos_count_record "$CLAIM_FILE" "$digest $work $n" "continue-guard (owner-waiting claim)"
    _CG_CLAIM_REPEAT="${n}/${k}"
}
# _cg_owner_claim_gate <text> <lead> -> returns when the text holds no claim or every claim holds; else blocks the stop.
_cg_owner_claim_gate() {
    local text="$1" lead="$2"
    [ -n "$text" ] || return 0
    if ! command -v owner_claim_verify >/dev/null 2>&1; then
        if ! { . "$_CG_HERE/lib/require-lib.sh" && require_lib "$_CG_HERE/lib/owner-block-check.sh" owner_claim_verify owner_block_verify owner_block_judge owner_block_command; } 2>/dev/null; then
            # Without the check, a message that reads as addressed to the owner (or that cannot be read at all, the
            # phrase reader missing too) passes loudly, naming the missing file (a broken install never holds the agent);
            # any other passes on.
            if command -v kyklos_phrase_match >/dev/null 2>&1; then
                kyklos_phrase_match owner-claim-hint "$text"
                [ "$?" -eq 1 ] && return 0
            fi
            _cg_pass_broken_install "the shared owner-block check" "hooks/lib/owner-block-check.sh: ${REQUIRE_LIB_PROBLEM:-lib/require-lib.sh missing}"
        fi
    fi
    owner_claim_verify "$text" && return 0
    log "owner-waiting claim NOT accepted:${OWNER_CLAIM_REFUSAL}"
    _cg_claim_repeat "$text" "${OWNER_CLAIM_REFUSAL}"
    emit_block "$lead${OWNER_CLAIM_REFUSAL} The owner sees what waits on them as the items blocked on them in the tracker, so a claim is true only when each item it names is blocked on the owner on its asking note (story ask <id> --file <file> --searched \"<what you looked at>\" posts the note and sets that block in one step) and the message links each asking note in full. Fix that, or remove the claim from the message, then end the turn again. (repeat ${_CG_CLAIM_REPEAT}: the same message with no tool call in between passes at the last one, unverified, and the person is told.)"
}
# A stop with no transcript, or none with an assistant entry, has no closing message to read, so there is no claim to
# check and the check passes. It does not fail closed there: every stop of a harness that gives no transcript would then
# be refused with nothing the agent could change, a wedge for the whole guard; the open-work checks below still run.
_cg_owner_claim_check() {
    local t="${1:-}" last text
    [ -n "$t" ] && [ -f "$t" ] || return 0
    last="$(_cg_last_assistant_entry "$t")"
    [ -n "$last" ] || return 0
    text="$(_cg_entry_text "$last")"
    command -v ask_names_owner_blocker >/dev/null 2>&1 && ask_names_owner_blocker "$text" && return 0   # judged with that form
    _cg_owner_claim_gate "$text" "BLOCKED (continue-guard): your closing message says something waits on the owner, and that claim does not hold now:"
}
# _cg_owner_blocker_claims -> before a stop with an owner-blocker line is allowed for another reason (no open work, a red
# doctor result), the line's claims are checked as every other claim.
_cg_owner_blocker_claims() {
    [ -n "${_CG_OB_TEXT:-}" ] || return 0
    _cg_owner_claim_gate "$_CG_OB_TEXT" "Your 'Blocked on you:' stop was not accepted:"
}
# (2a) BROKEN RULEBOOK (its data missing, empty or cut short, or its reader missing): no closing message can be judged, and
# every command and edit is refused as well, so the agent could change nothing. The stop passes, with one loud line
# naming the missing file (a broken install never holds the agent).
_cg_broken_rulebook_once() {
    _cg_pass_broken_install "the rulebook reader (hooks/lib/rulebook.sh)"
}
# Judged by the reader's end flag, never by the status of the load: an empty reader loads with status 0.
_kyklos_rulebook_reader_whole=0
. "$_CG_HERE/lib/rulebook.sh" 2>/dev/null || :
[ "$_kyklos_rulebook_reader_whole" = 1 ] || _cg_broken_rulebook_once

_CG_RECORD_UNREADABLE=""
session_record_tail_unreadable "$_trans" \
    && _CG_RECORD_UNREADABLE="The last line of the session record cannot be read (cut off or not JSON), so your closing message could not be read from it; end the turn again with a complete message."
_cg_owner_claim_check "$_trans"
if _cg_awaiting_user "$_trans"; then allow "awaiting-user (a question was posed this turn)  -  allowing this stop."; fi

# (3b) a red doctor result THIS session, reported to the person -> allow. The doctor hook (SessionStart) writes, per session, the
# checks that answered "no" (lib/session-health.sh); the record is the one this session's id names, never another session's, and
# only a real "no" answer writes it (a doctor that could not run leaves none, so it never allows a stop). The agent cannot
# author it: the hook writes it. Two more conditions: the live doctor still says "no" for at least one of those checks (a green
# re-run clears the record; a bridge that cannot answer leaves the record as the session started with it), and the agent's
# closing message names at least one of them, so the person was told.
_cg_last_assistant_text() {   # $1 = transcript path -> the text blocks of the last assistant turn
    local last; last="$(_cg_last_assistant_entry "${1:-}")" && [ -n "$last" ] || return 1
    _cg_entry_text "$last"
}
_cg_doctor_red_reds=""
# _cg_names_red <closing message> <check ids> -> rc 0 and sets _cg_doctor_red_reds when a sentence of the message that is not a
# prioritization question names one of the checks, and the message as a whole poses no prioritization question (the same
# detector the awaiting-user stop applies), so "<check> is red. Keep rolling?" ends nothing.
_cg_names_red() {
    local text="$1" checks="$2" flat sentence check low
    flat="$(printf '%s' "$text" | tr '\r\n' '  ' | tr 'A-Z' 'a-z')"
    if command -v ask_prohibited_prioritization >/dev/null 2>&1; then
        ask_prohibited_prioritization "$flat" && return 1
    fi
    while IFS= read -r sentence; do
        low="$(printf '%s' "$sentence" | tr 'A-Z' 'a-z')"
        command -v ask_prohibited_prioritization >/dev/null 2>&1 && ask_prohibited_prioritization "$low" && continue
        while IFS= read -r check; do
            [ -n "$check" ] || continue
            case "$low" in *"$(printf '%s' "$check" | tr 'A-Z' 'a-z')"*) _cg_doctor_red_reds="$(printf '%s' "$checks" | tr '\n' ' ')"; return 0 ;; esac
        done <<< "$checks"
    done < <(printf '%s' "$text" | sed -E 's/([.!?])([[:space:]]|$)/\1\n/g')
    return 1
}
_cg_doctor_red_allows() {   # $1 = transcript path; return 0 iff a red doctor result of this session stands and was reported
    command -v jq >/dev/null 2>&1 || return 1
    local sid rec checks live reply rc text
    sid="$(printf '%s' "$INPUT" | jq -r '.session_id // empty' 2>/dev/null || true)"; [ -n "$sid" ] || return 1
    rec="$(kyklos_doctor_record_path "$sid")"; [ -n "$rec" ] && [ -s "$rec" ] || return 1
    checks="$(cat "$rec" 2>/dev/null)"
    # The closing message must name a red check BEFORE the bridge is asked: a stop that names none is blocked without the wait.
    text="$(_cg_last_assistant_text "$1")"; [ -n "$text" ] || return 1
    _cg_names_red "$text" "$checks" || return 1
    command -v bridge_mcp_call >/dev/null 2>&1 || . "$HERE/lib/bridge-mcp.sh" 2>/dev/null
    if command -v bridge_mcp_call >/dev/null 2>&1; then
        reply="$(bridge_mcp_call doctor '{}' 10 2>/dev/null)"; rc=$?
        if [ "$rc" -eq 0 ] && ! bridge_mcp_is_error "$reply" && printf '%s' "$reply" | json_test '.result.findings | type == "array"'; then
            live="$(printf '%s' "$reply" | json_read '[.result.findings[] | select(.verdict == "No") | .check] | join("\n")')"
            if [ -z "$live" ]; then kyklos_doctor_record_clear "$sid"; return 1; fi   # a green re-run clears it
            checks="$live"; kyklos_doctor_record_write "$sid" "$checks"
            _cg_names_red "$text" "$checks" || return 1   # the message must name one that is still red
        fi
    fi
    return 0
}
if _cg_doctor_red_allows "$_trans"; then _cg_owner_blocker_claims; allow "doctor-red (the session's doctor result has a no: ${_cg_doctor_red_reds}, reported to the person)  -  allowing this stop."; fi

# (4) mode + open in-scope work. Echo a space-separated list of open story iids, or the literal ERR (fail-open).
# directive mode = block on ANY open scope story ("keep rolling"). This is the DEFAULT: on by default for
# every container - keep working the whole backlog, don't idle. Opt OUT
# with CONTINUE_GUARD_DIRECTIVE=off (then: the narrow "finish what you STARTED" default, unless a /tmp marker forces
# directive for one session). Env on|1|true is the explicit (now redundant) form. Marker still forces it (back-compat).
if kyklos_control_off "${CONTINUE_GUARD_DIRECTIVE:-}"; then
  if [ -f "$DIRECTIVE" ]; then _mode=directive; else _mode=default; fi
else
  _mode=directive
fi
# Open in-scope stories across a configurable SET of sources (for a cross-project agent). Echoes
# the deduped list of project-qualified tokens `<project_id>#<iid>`, or the literal ERR (fail-open), or empty.
#   scope: CONTINUE_GUARD_PROJECTS (comma project ids) + CONTINUE_GUARD_GROUPS (comma group ids); if BOTH unset it
#          falls back to the single CONTINUE_GUARD_PROJECT|KYKLOS_ISSUES_PROJECT (back-compat, unchanged).
#   reduce: KNOWN work in ANY source => emit it (=> BLOCK) even if a sibling source flaked; union empty AND >=1
#           source errored => ERR (=> fail-open); union empty AND all sources clear => empty (=> work-complete).
# An issue is "parked out" of the keep-rolling set when its parked label is CURRENTLY applied. By DEFAULT
# the author does NOT matter (label_present): the common workflow is "user says park → agent applies the label", and
# refusing to honor that agent-applied park left genuinely-deferred stories resurfacing forever.
# Parking one story is bounded, visible + reversible, so honoring it is proportionate — and every exclusion is AUDITED
# (logged) so a dodging/injected agent's self-park is loud, not a silent escape. A high-assurance deployment can set
# CONTINUE_GUARD_PARKED_STRICT=1 to restore the strict USER-authored rule. Fail-CLOSED (rc 1 = stays in scope) on any
# uncertainty. The OUTWARD/irreversible leniencies (proof-override, push/merge) are UNCHANGED — they keep label_user_applied.
_cg_is_parked() {   # $1 = "project#iid"
    # dual-read: the canonical scoped `status::parked` parks an issue exactly like the (legacy /
    # fixed) bare label, during and after the unified-status migration.
    case "${CONTINUE_GUARD_PARKED_STRICT:-}" in
        on|1|true|yes|ON|TRUE|YES) label_user_applied "${1%%#*}" "${1##*#}" "$_cg_parked_label" \
                                   || label_user_applied "${1%%#*}" "${1##*#}" "status::parked" ;;
        *)                         label_present      "${1%%#*}" "${1##*#}" "$_cg_parked_label" \
                                   || label_present      "${1%%#*}" "${1##*#}" "status::parked" ;;
    esac
}

# The label-query entry that stands for "every Blocked story" (see _cg_open_stories); never a real label list.
_CG_BLOCKED_QUERY='@blocked'
# _cg_keep_blocked (query lines on stdin) -> only the lines of Blocked issues: status::blocked-on-<any kind>, or the
# legacy status::blocked, status:blocked, S:blocked; the failure marker line is kept, so a failed list is never "none".
_cg_keep_blocked() {
    grep -E '^__CG_QUERY_FAILED__$|\|(.*,)?(status::blocked(-on-[^,]+)?|status:blocked|S:blocked)(,|$)' || true
}

_cg_open_stories() {   # $1 = mode
    [ -n "${CONTINUE_GUARD_TEST_OPEN+x}" ] && { printf '%s' "$CONTINUE_GUARD_TEST_OPEN"; return 0; }   # hermetic seam (final output)
    local api="${KYKLOS_ISSUES_API:-}" tenv="${KYKLOS_ISSUES_TOKEN_ENV:-}"
    { command -v curl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; } || { printf 'ERR'; return 0; }
    # The lists come from the bridge (coordination_issues); a direct token is only the transition path for a bridge
    # without that verb, so it is no longer required up front.
    # The scope was decided once, before this call, by _cg_scope_resolve (explicit settings, else the story project).
    local projects="${_CG_SCOPE_PROJECTS:-}"
    local groups="${_CG_SCOPE_GROUPS:-}" scope_all="${_CG_SCOPE_ALL:-}"
    { [ -n "$projects" ] || [ -n "$groups" ] || [ -n "$scope_all" ]; } || { printf 'ERR'; return 0; }
    # Label filter: CONTINUE_GUARD_LABEL (if SET, even to empty) overrides the story default. A cross-project agent
    # whose backlog is label-scoped (e.g. a legacy for:<agent> routing label) sets it; empty => NO label filter (count EVERY open issue in
    # scope, per an "all issues in these groups/projects regardless of label" backlog). Unset keeps the story default.
    # Build the label-filter fragment(s). GitLab's labels= filter is exact-match AND, so matching the
    # in-progress story across BOTH the new scoped `status::doing` and the legacy single-colon `status:doing` (the
    # rename window) needs ONE query per scheme, unioned by the project#iid dedup below. Directive mode (the usual
    # default) filters only on `story` and is unaffected by the status rename.
    # Dual-read a multi-level routing label (e.g. for:<agent>) across BOTH schemes during the rename
    # window: the configured single-colon `for:<agent>` AND the scoped `for::<agent>`, so the guard keeps seeing the
    # backlog whether an issue is relabelled or not. Mirrors the status:: dual-read below.
    _cg_label_schemes() {   # <label> -> the label + its sibling-scheme variant (single<->double colon), one per line
        printf '%s\n' "$1"
        case "$1" in *::*) printf '%s\n' "${1/::/:}" ;; *:*) printf '%s\n' "${1/:/::}" ;; esac
    }
    # Each entry is the RAW comma label list of one query ("" = no label filter); the bridge and the direct path
    # each encode it their own way.
    local -a _label_qs=()
    if [ -n "${CONTINUE_GUARD_LABEL+x}" ]; then
        if [ -n "$CONTINUE_GUARD_LABEL" ]; then
            local _lbl
            while IFS= read -r _lbl; do _label_qs+=("$_lbl"); done < <(_cg_label_schemes "$CONTINUE_GUARD_LABEL")
        else _label_qs=(""); fi
    elif [ "$1" = default ]; then
        _label_qs=('story,status::doing' 'story,status:doing')
        # A Blocked story is checked for its recorded blocker (below), so setting a started story Blocked is not a way out.
        # Every Blocked value: the kinds (status::blocked-on-<kind>, a kind this version does not know included) and the
        # legacy bare forms. A GitLab label filter matches one exact name and cannot match a prefix, so the open stories
        # are listed once and the Blocked ones kept here (_cg_keep_blocked): no kind is missed by name.
        _cg_blocker_check_enabled && _label_qs+=("$_CG_BLOCKED_QUERY")
    else
        # directive mode with NO explicit label scope: the query is UNFILTERED — "work to do" is not
        # necessarily a story (a real blind spot: an unlabeled issue sat invisible because this filter said
        # labels=story). Each returned issue is CLASSIFIED from the labels the list response already carries
        # (_cg_partition below; zero extra API calls): stories and unlabeled/plain issues FORCE work; routed
        # coordination (kind::communication, legacy for:*/for::*), parked, status::blocked (a declared, reason-gated state) and the
        # disposition labels (wontfix/duplicate/invalid) are excluded — each exclusion audited.
        _label_qs=("")
    fi
    local ms="" ms_enc=""
    if [ "$1" = directive ]; then
        ms="$(grep -oE 'milestone=[^[:space:]]+' "$DIRECTIVE" 2>/dev/null | head -1 | cut -d= -f2 || true)"
        [ -n "$ms" ] && ms_enc="&milestone=$(printf '%s' "$ms" | jq -sRr @uri)"
    fi
    local any_err=0 acc=""
    # _cg_query <scope> <id> <raw-labels> -> prints "project_id#iid|label,label" lines; sets any_err on any failure.
    # The bridge answers first (no token in the container); only a bridge WITHOUT the verb falls back to the direct
    # token, announced on the fallback ledger. A bridge that cannot answer is "cannot check" (any_err), never "none".
    # _cg_query runs inside $( ), so a variable it sets is lost: a failure is reported as a marker LINE instead and
    # counted after the loop (a variable set here once made every failed query read as "no work").
    _cg_err() { _cg_why_keep; printf '%s\n' '__CG_QUERY_FAILED__'; }
    # _cg_page_get <path> -> one page through the direct token; rc 1 unless GitLab answered 200.
    _cg_page_get() {
        local r; r="$(gitlab_curl "$_CG_TENV" -s --max-time 12 -w $'\n%{http_code}' "$_CG_API/$1" 2>/dev/null || true)"
        printf '%s' "$r" | sed '$d'; [ "$(printf '%s' "$r" | tail -n1)" = 200 ]
    }
    _cg_query() {
        local scope="$1" id="$2" lbls="$3" args out rc u resp code body
        args="$(jq -cn --arg s "$scope" --arg i "$id" --arg l "$lbls" --arg m "$ms" \
            '{scope:$s} + (if $i != "" then {id:$i} else {} end) + (if $l != "" then {labels:$l} else {} end) + (if $m != "" then {milestone:$m} else {} end)')"
        out="$(coordination_read coordination_issues "$args" 2>/dev/null)"; rc=$?
        if [ "$rc" = 0 ]; then
            printf '%s' "$out" | jq -r '.[] | "\(.project_id)#\(.iid)|\((.labels // []) | join(","))"' 2>/dev/null || _cg_err
            [ -n "${_CG_UPD_FILE:-}" ] && printf '%s' "$out" | jq -r '.[] | "\(.project_id)#\(.iid)\t\(.updated_at // "")"' >> "$_CG_UPD_FILE" 2>/dev/null
            _cg_record_assignees "$out"
            return 0
        fi
        if [ "$rc" != 4 ] || [ -z "$api" ] || [ -z "$tenv" ] || ! gitlab_token_present "$tenv"; then _cg_err; return 0; fi
        coordination_read_fallback continue-guard "no bridge is configured for this session"
        case "$scope" in
            # A project named by its path (group/name) is one URL segment: encoded, never split. [RiskMitigation RA-01]
            project)  u="projects/$(printf '%s' "$id" | jq -sRr @uri)/issues?state=opened" ;;
            group)    u="groups/$id/issues?state=opened" ;;
            *)        u="issues?scope=all&state=opened" ;;
        esac
        [ -n "$lbls" ] && u="$u&labels=$(printf '%s' "$lbls" | jq -sRr @uri)"
        u="$u$ms_enc"
        # Every page (the shared reader): with more than 100 open issues, the first page alone can hold only skipped
        # (parked, routed) issues while the work sits on page 2. An unreadable page or a list past the page cap is a
        # failed query, never "no work". [RiskMitigation RA-01]
        body="$(_CG_API="$api" _CG_TENV="$tenv" gitlab_paged_walk _cg_page_get "$u" 2>/dev/null)" || { _cg_err; return 0; }
        # carry the LABELS in the token (comma-joined; labels never contain '|' or whitespace in our
        # registry) so the classifier + parked/blocked subtraction read them with ZERO extra API calls (the
        # N+1 finding: the old parked check re-fetched per-issue label events every Stop).
        printf '%s' "$body" | jq -r '.[] | "\(.project_id)#\(.iid)|\((.labels // []) | join(","))"' 2>/dev/null
        [ -n "${_CG_UPD_FILE:-}" ] && printf '%s' "$body" | jq -r '.[] | "\(.project_id)#\(.iid)\t\(.updated_at // "")"' >> "$_CG_UPD_FILE" 2>/dev/null
        _cg_record_assignees "$body"
    }
    # _cg_query_entry <scope> <id> <label query> -> _cg_query, except the Blocked entry: the open stories, of which only
    # the Blocked ones are kept (a failure marker passes through).
    _cg_query_entry() {
        if [ "$3" = "$_CG_BLOCKED_QUERY" ]; then _cg_query "$1" "$2" story | _cg_keep_blocked; else _cg_query "$1" "$2" "$3"; fi
    }
    local oldIFS="$IFS" tok
    IFS=','
    local lq
    for tok in $projects; do
        tok="$(printf '%s' "$tok" | tr -d '[:space:]')"; [ -n "$tok" ] || continue
        for lq in "${_label_qs[@]}"; do
            acc="$acc$(_cg_query_entry project "$tok" "$lq")
"
        done
    done
    for tok in $groups; do
        tok="$(printf '%s' "$tok" | tr -d '[:space:]')"; [ -n "$tok" ] || continue
        for lq in "${_label_qs[@]}"; do
            acc="$acc$(_cg_query_entry group "$tok" "$lq")
"
        done
    done
    # Instance-wide label scope (CONTINUE_GUARD_SCOPE_ALL=<label>): ALSO count every matching issue across the WHOLE
    # instance (GET /issues?scope=all&labels=<label>) - for a cross-project agent whose backlog is "every <label>
    # issue in ANY project" (e.g. for:<agent>). Unioned with the per-project/group results.
    if [ -n "$scope_all" ]; then
        # dual-read the instance-wide routing label across both schemes (for:<agent> + for::<agent>).
        while IFS= read -r _lbl; do
            acc="$acc$(_cg_query instance "" "$_lbl")
"
        done < <(_cg_label_schemes "$scope_all")
    fi
    IFS="$oldIFS"
    printf '%s' "$acc" | grep -c '^__CG_QUERY_FAILED__$' >/dev/null && any_err=1
    # Dedup on the ISSUE id (the token's part before '|'); keep the first-seen labels for it.
    local uniq; uniq="$(printf '%s\n' "$acc" | grep -E '^[0-9]+#[0-9]+(\|.*)?$' | sort -t'|' -k1,1 -u | tr '\n' ' ' | sed 's/ *$//')"
    [ -n "$uniq" ] && { printf '%s' "$uniq"; return 0; }   # known work anywhere -> block (a flaked sibling never hides it)
    [ "$any_err" = 1 ] && { printf 'ERR'; return 0; }      # no known work + a flake -> fail-open (cannot prove complete)
    printf ''                                              # all sources clear -> work-complete
}

# --- Own Lane: an agent's work is only the issues assigned to its own GitLab user or to nobody ----------------------
# The rule is hooks/lib/own-lane.sh, the same one the story tool applies to its writes. Each list query records every
# issue's assignees ("<project>#<iid><TAB><assignees json>", from the list answer itself: zero extra calls); the
# caller's own identity is read once (the bridge's coordination_whoami). An issue owned by another user is not work:
# it is listed as "owned by <user>". An issue whose ownership cannot be told (no identity, an unreadable assignee)
# stays work, the safe side for this gate. Default-on; opt-out STORY_OWN_LANE=off (the story tool's own setting).
# Hermetic seams: CONTINUE_GUARD_TEST_ASSIGNEES="<p>#<i>=<user>,<user> <p>#<i>= ..." (empty = no assignee) and
# CONTINUE_GUARD_TEST_SELF='{"id":5,"username":"me"}' (the identity answer; "none" = unreadable).
_CG_OWN_FILE="$(mktemp "${TMPDIR:-/tmp}/cg-owners.XXXXXX" 2>/dev/null || true)"
_cg_record_assignees() {   # $1 = a JSON array of issues
    [ -n "${_CG_OWN_FILE:-}" ] || return 0
    printf '%s' "$1" | jq -r '.[] | "\(.project_id)#\(.iid)\t\((.assignees // []) | map(if type == "object" then {id, username} else . end) | tojson)"' \
        >> "$_CG_OWN_FILE" 2>/dev/null || true
}
_CG_SELF=""
_cg_self_json() {   # the caller's own GitLab identity as {id, username}, or null when it cannot be read
    if [ -n "$_CG_SELF" ]; then printf '%s' "$_CG_SELF"; return 0; fi
    local out rc api="${KYKLOS_ISSUES_API:-}" tenv="${KYKLOS_ISSUES_TOKEN_ENV:-}"
    if [ -n "${CONTINUE_GUARD_TEST_SELF+x}" ]; then
        out="$CONTINUE_GUARD_TEST_SELF"; [ "$out" = none ] && out=""
    else
        out="$(coordination_read coordination_whoami '{}' 2>/dev/null)"; rc=$?
        if [ "$rc" = 4 ] && [ -n "$api" ] && [ -n "$tenv" ] && gitlab_token_present "$tenv"; then
            coordination_read_fallback continue-guard "no bridge is configured for this session"
            out="$(gitlab_curl "$tenv" -sf --max-time 12 "$api/user" 2>/dev/null)" || out=""
        elif [ "$rc" != 0 ]; then out=""; fi
    fi
    _CG_SELF="$(printf '%s' "$out" | jq -c 'if type == "object" then {id, username} else null end' 2>/dev/null)"
    [ -n "$_CG_SELF" ] || _CG_SELF="null"
    printf '%s' "$_CG_SELF"
}
# _cg_owner_elsewhere <project#iid> -> prints the other owner(s) and returns 0 when the issue is assigned only to other
# users; rc 1 when it is the caller's own, nobody's, unknown, or not recorded.
_cg_owner_elsewhere() {
    own_lane_enabled || return 1
    [ -n "${_CG_OWN_FILE:-}" ] && [ -s "$_CG_OWN_FILE" ] || return 1
    local a v
    a="$(awk -F'\t' -v k="$1" '$1 == k { print $2; exit }' "$_CG_OWN_FILE" 2>/dev/null)"
    [ -n "$a" ] || return 1
    v="$(own_lane_verdict "$a" "$(_cg_self_json)")"
    case "$v" in other:*) own_lane_owner "$v"; return 0 ;; esac
    return 1
}

# _cg_classify <labels-csv> -> the work class of one issue, from its labels alone (pure, seam-testable):
#   skip:disposition (wontfix/duplicate/invalid — an open+dropped issue is incoherent: CLOSE it, don't work it)
#   skip:parked      (the parked label — the user-deferred state, honored as before)
# skip:blocked (status::blocked-on-<kind>, or the legacy bare status::blocked, dual-scheme — a DECLARED, reason-gated,
# phase-frozen state; an unknown future kind still counts as Blocked;
# forcing work on it was the keystone hole)
#   skip:routed      (kind::communication, or a legacy for:*/for::* — coordination; the inbound-issues guard owns
#                     its ball-in-court state)
#   story            (the story label — today's work class)
#   nonstory         (anything else, INCLUDING no labels at all — work by default: silence must never be invisible)
_cg_classify() {
    local csv=",${1:-},"
    # dual-read the scoped status:: terminal forms alongside the legacy bare names; an OPEN issue
    # carrying status::archived is the same incoherence as an open disposition (a terminal state on open work).
    case "$csv" in *,wontfix,*|*,duplicate,*|*,invalid,*|*,status::wontfix,*|*,status::duplicate,*|*,status::invalid,*|*,status::archived,*) printf 'skip:disposition'; return ;; esac
    case "$csv" in *,status::parked,*) printf 'skip:parked'; return ;; esac
    case "$csv" in *",$_cg_parked_label,"*) printf 'skip:parked'; return ;; esac
    case "$csv" in *,status::blocked,*|*,status::blocked-on-*|*,status:blocked,*|*,S:blocked,*) printf 'skip:blocked'; return ;; esac
    case "$csv" in *,kind::communication,*|*,for::*|*,for:*) printf 'skip:routed'; return ;; esac
    case "$csv" in *,story,*) printf 'story'; return ;; esac
    printf 'nonstory'
}

# _cg_blocked_checkable <labels-csv> -> rc 0 when a Blocked issue goes to the Blocked-task check: it classifies as
# skip:blocked (so parked and disposition labels keep their exclusion) and it is not a routed coordination issue
# (kind::communication, for:*/for::*; the inbound-issues guard owns those), in both modes.
_cg_blocked_checkable() {
    [ "$(_cg_classify "${1:-}")" = skip:blocked ] || return 1
    case ",${1:-}," in *,kind::communication,*|*,for::*|*,for:*) return 1 ;; esac
    return 0
}

# _cg_partition <raw token list> — split the (possibly label-enriched) open set into the FORCING work
# set and its non-story subset; audit every excluded class. Sets globals _CG_WORK / _CG_NONSTORY (bare proj#iid
# tokens). Classification applies ONLY in directive mode with no explicit label scope ($_CG_CLASSIFY=1): a
# label-scoped agent's backlog is label-defined (its every issue carries the routing label — classifying would
# empty it), and the narrow default mode keeps its story+doing contract. A bare token (no '|') is WORK unchanged —
# the hermetic seam's existing fixtures keep their meaning. An issue with an unparseable labels field classifies
# as nonstory WORK (fail-strict: never silently invisible).
_cg_partition() {
    _CG_WORK=""; _CG_NONSTORY=""; _CG_BARE=""; _CG_ACTIVE=""; _CG_UNADOPTED=""; _CG_BLOCKED=""; _CG_ELSEWHERE=""; _CG_USERWAIT=""
    _CG_NUDGE_SCOPE=""
    local tok id labels cls _sk_route="" _sk_park="" _sk_block="" _sk_disp="" _owner
    for tok in $1; do
        id="${tok%%|*}"
        # Own Lane: an issue assigned only to other users is their work, never this agent's (in every mode and class).
        if _owner="$(_cg_owner_elsewhere "$id")"; then
            _CG_ELSEWHERE="$_CG_ELSEWHERE $id (owned by $_owner);"
            continue
        fi
        # The stale-story nudge reads every open story of this agent, Blocked ones included (never parked, dropped or
        # routed ones); a bare token carries no labels, so it is never known to be a story.
        if [ "$tok" != "$id" ]; then
            case "$(_cg_classify "${tok#*|}")" in story|skip:blocked) _CG_NUDGE_SCOPE="$_CG_NUDGE_SCOPE $id" ;; esac
        fi
        # [adoption coherence] EVIDENCE-GATED + MODE-INDEPENDENT: a story cannot be worked (status::doing) without
        # being adopted — adoption stamps an ssdlc:phase:: label. If the list labels show status::doing WITHOUT any
        # ssdlc:phase:: label, this story went doing OUT OF BAND (a raw label write bypassed the 'story adopt'/'set'
        # CLI gate, which normally refuses it). Detect it from the labels the list already carries (zero extra calls),
        # independent of the work-classification short-circuit below, so it holds for EVERY label-writer.
        if [ "$tok" != "$id" ]; then
            case ",${tok#*|}," in
                *,status::doing,*|*,status:doing,*|*,S:doing,*)
                    case ",${tok#*|}," in *",ssdlc:phase::"*) : ;; *) _CG_UNADOPTED="$_CG_UNADOPTED $id" ;; esac ;;
            esac
        fi
        # The narrow default mode lists Blocked stories too: they go to the workable-task check, not straight to work.
        # Classified first, as in the directive mode: a Blocked story that is also parked, disposition-labelled or a
        # routed coordination issue keeps that exclusion and is never checked.
        if [ "$tok" != "$id" ] && [ "${_CG_BLOCKED_SPLIT:-0}" = 1 ]; then
            case ",${tok#*|}," in
                *,status::blocked,*|*,status::blocked-on-*|*,status:blocked,*|*,S:blocked,*)
                    _cg_blocked_checkable "${tok#*|}" && _CG_BLOCKED="$_CG_BLOCKED $id"
                    continue ;;
            esac
        fi
        if [ "$tok" = "$id" ] || [ "${_CG_CLASSIFY:-0}" != 1 ]; then
            # a BARE token carries no labels — it stays in the legacy per-issue parked path below
            _CG_WORK="$_CG_WORK $id"; _CG_BARE="$_CG_BARE $id"; continue
        fi
        labels="${tok#*|}"
        cls="$(_cg_classify "$labels")"
        case ",${labels}," in *,status::doing,*|*,status:doing,*|*,S:doing,*) _CG_ACTIVE="$_CG_ACTIVE $id" ;; esac
        case "$cls" in
            story)            _CG_WORK="$_CG_WORK $id" ;;
            nonstory)         _CG_WORK="$_CG_WORK $id"; _CG_NONSTORY="$_CG_NONSTORY $id" ;;
            skip:routed)      _sk_route="$_sk_route $id" ;;
            skip:parked)      _sk_park="$_sk_park $id" ;;
            skip:blocked)     _sk_block="$_sk_block $id"; _cg_blocked_checkable "$labels" && _CG_BLOCKED="$_CG_BLOCKED $id"
                              _cg_story_rules && case ",${labels}," in *,"$KYKLOS_RULE_BLOCKED_ON_USER_LABEL",*) _CG_USERWAIT="$_CG_USERWAIT $id" ;; esac ;;
            skip:disposition) _sk_disp="$_sk_disp $id" ;;
        esac
    done
    [ -n "$_CG_ELSEWHERE" ] && log "not counted as work, assigned to another user:${_CG_ELSEWHERE%;} — an agent works only on issues assigned to it or to nobody."
    [ -n "$_sk_route" ] && log "excluded ROUTED coordination issue(s) from the keep-rolling set:$_sk_route (kind::communication / for:* — the inbound-issues guard owns their ball-in-court state)."
    [ -n "$_sk_park" ]  && log "excluded parked story(ies) from the keep-rolling set:$_sk_park (label '$_cg_parked_label') — remove the label to put any back in scope."
    [ -n "$_sk_block" ] && log "excluded BLOCKED issue(s) from the keep-rolling set:$_sk_block (status::blocked — a declared, reason-gated state; unblock to resume forcing)."
    [ -n "$_sk_disp" ]  && log "excluded DISPOSITION-labeled issue(s):$_sk_disp (wontfix/duplicate/invalid) — an OPEN dropped issue is incoherent: CLOSE it."
    _CG_WORK="$(printf '%s' "$_CG_WORK" | sed 's/^ *//')"
    _CG_NONSTORY="$(printf '%s' "$_CG_NONSTORY" | sed 's/^ *//')"
    _CG_ACTIVE="$(printf '%s' "$_CG_ACTIVE" | sed 's/^ *//')"
    _CG_UNADOPTED="$(printf '%s' "$_CG_UNADOPTED" | sed 's/^ *//')"
    _CG_BLOCKED="$(printf '%s' "$_CG_BLOCKED" | sed 's/^ *//')"
    _CG_USERWAIT="$(printf '%s' "$_CG_USERWAIT" | sed 's/^ *//')"
}
# _cg_waiting_note -> " Waiting on the person: <ids> (each blocked on a recorded question)." or nothing, so an allowed
# stop says which asks the agent is waiting on, next to the agents it named.
_cg_waiting_note() {
    [ -n "${_CG_USERWAIT:-}" ] && printf ' Waiting on the person: %s (each blocked on a recorded question).' "$_CG_USERWAIT"
    return 0
}

# STALE-STORY NUDGE (default-on; CONTINUE_GUARD_STALE_NUDGE=off to disable). A story whose newest delivery (a commit or a
# merge request that names it, recorded by GitLab as a "mentioned in commit|merge request" system note, or a release
# that GitLab records the same way) is newer than its newest written note carries no record of what was delivered: the
# story looks idle or unfinished to the person although work landed. At every stop that reaches the open list, the guard
# names each such story of this agent (Blocked stories included) and what to post. It NEVER blocks and never allows: it
# only adds the names to the decision already taken (a block's reason, or a systemMessage on an allowed stop).
# Reads are bounded: at most CONTINUE_GUARD_NUDGE_READ_MAX (default 20) notes reads and CONTINUE_GUARD_NUDGE_TIME_BUDGET
# (default 15) seconds per stop; each verdict is cached by the whole issue id and its updated_at (a new note, including
# GitLab's own "mentioned in" note, changes updated_at), so a later stop reads only new or changed stories. A story whose
# notes cannot be read is named as unchecked in the audit line, never as stale. The bridge's own signed records (the
# Proof Discipline record) are not notes a person wrote, so they never count as the story's newest note.
# Hermetic seam: CONTINUE_GUARD_TEST_NOTES_DIR/<project>-<iid> holds the notes answer (a JSON array, newest first or not).
_cg_story_notes() {   # <project#iid> -> the notes JSON array on stdout; rc 1 when it cannot be read
    local proj="${1%%#*}" iid="${1##*#}" out rc
    if [ -n "${CONTINUE_GUARD_TEST_NOTES_DIR:-}" ]; then
        [ -f "$CONTINUE_GUARD_TEST_NOTES_DIR/$proj-$iid" ] || return 1
        cat "$CONTINUE_GUARD_TEST_NOTES_DIR/$proj-$iid"; return 0
    fi
    out="$(coordination_read coordination_notes "$(jq -cn --arg p "$proj" --arg i "$iid" '{project:$p, iid:$i, sort:"desc"}')" 2>/dev/null)"; rc=$?
    [ "$rc" = 0 ] || return 1
    printf '%s' "$out" | json_test 'type == "array"' || return 1
    printf '%s' "$out"
}
# _cg_stale_verdict (notes JSON on stdin) -> "fresh", or "stale<TAB><what was delivered>" where the delivery is the
# newest "mentioned in commit <sha>" / "mentioned in merge request <ref>" system note that is newer than every note a
# person or agent wrote.
_cg_stale_verdict() {
    jq -r '
        def delivery: (.system == true) and ((.body // "") | test("^mentioned in (commit|merge request) "));
        def record: (.system != true) and (((.body // "") | startswith("<!-- kyklos:proof-discipline")) | not);
        ([.[] | select(delivery)] | max_by(.created_at)) as $d
        | ([.[] | select(record)] | max_by(.created_at)) as $n
        | if $d == null then "fresh"
          elif $n == null or ($d.created_at > $n.created_at) then
              "stale\t" + ($d.body | capture("^mentioned in (?<w>commit|merge request) (?<r>[A-Za-z0-9_./!#@-]{1,120})") | "\(.w) \(.r)") + " (" + ($d.created_at | .[0:16]) + ")"
          else "fresh" end' 2>/dev/null
}
_cg_stale_nudge() {
    _CG_NUDGE_TEXT=""
    kyklos_control_off "${CONTINUE_GUARD_STALE_NUDGE:-}" && return 0
    [ -n "${_CG_NUDGE_SCOPE:-}" ] || return 0
    local max="${CONTINUE_GUARD_NUDGE_READ_MAX:-20}" budget="${CONTINUE_GUARD_NUDGE_TIME_BUDGET:-15}"
    case "$max" in ''|*[!0-9]*) max=20 ;; esac
    case "$budget" in ''|*[!0-9]*) budget=15 ;; esac
    local cache="$STATE_DIR/continue-guard.stale-verdicts" cachetext="" newcache="" reads=0 start=$SECONDS
    local id upd cached verdict notes stale="" unchecked=""
    if [ -f "$cache" ] && [ ! -L "$cache" ] && [ "$(wc -c < "$cache" 2>/dev/null || echo 0)" -le "$_CG_VERDICT_CACHE_MAX_BYTES" ]; then
        cachetext="$(cat -- "$cache" 2>/dev/null)"
    fi
    for id in $_CG_NUDGE_SCOPE; do
        upd="$(awk -F'\t' -v id="$id" '$1 == id { print $2; exit }' "$_CG_UPD_FILE" 2>/dev/null)"
        cached=""
        [ -n "$upd" ] && cached="$(printf '%s\n' "$cachetext" | awk -F'\t' -v id="$id" -v u="$upd" '$1 == id && $2 == u { $1 = ""; $2 = ""; sub(/^\t\t/, ""); print; exit }' OFS='\t')"
        if [ -n "$cached" ]; then
            verdict="$cached"
        elif [ "$reads" -ge "$max" ] || [ $((SECONDS - start)) -ge "$budget" ]; then
            unchecked="$unchecked $id"; continue
        else
            reads=$((reads + 1))
            if ! notes="$(_cg_story_notes "$id")"; then unchecked="$unchecked $id"; continue; fi
            verdict="$(printf '%s' "$notes" | _cg_stale_verdict)"
            case "$verdict" in fresh|stale*) : ;; *) unchecked="$unchecked $id"; continue ;; esac
        fi
        [ -n "$upd" ] && newcache="$newcache$id"$'\t'"$upd"$'\t'"$verdict"$'\n'
        case "$verdict" in stale*) stale="$stale ${id} (${verdict#stale$'\t'});" ;; esac
    done
    { printf '%s' "$newcache" > "$cache.$$" && mv -fT -- "$cache.$$" "$cache"; } 2>/dev/null || rm -f -- "${cache:?}.$$" 2>/dev/null || true
    [ -n "$unchecked" ] && log "stale-story nudge: not checked this stop (notes unreadable, or past the read cap of $max / ${budget}s):$unchecked."
    [ -n "$stale" ] || return 0
    _CG_NUDGE_TEXT="Stories with delivered work and no note about it:${stale%;}. Post one note on each saying what that commit or merge delivered (the requirements it covers, and whether it is on a branch, merged or released), with the bridge's story_note verb or 'story note <id> --file <note>'; this is a reminder and does not decide whether you may stop."
    return 0
}

# _cg_issue_description <project#iid> -> the issue description on stdout; rc != 0 when it cannot be read. The bridge
# reads it (coordination_show); a bridge without that verb falls back to the direct token, announced on the ledger.
# Hermetic seam: CONTINUE_GUARD_TEST_DESC_DIR holds one file per issue, named <project>-<iid> (no file = unreadable).
_cg_issue_description() {
    local proj="${1%%#*}" iid="${1##*#}" out rc api="${KYKLOS_ISSUES_API:-}" tenv="${KYKLOS_ISSUES_TOKEN_ENV:-}"
    if [ -n "${CONTINUE_GUARD_TEST_DESC_DIR+x}" ]; then
        printf '%s\n' "$1" >> "$CONTINUE_GUARD_TEST_DESC_DIR/_reads.log"
        [ -f "$CONTINUE_GUARD_TEST_DESC_DIR/$proj-$iid" ] || return 1
        cat "$CONTINUE_GUARD_TEST_DESC_DIR/$proj-$iid"; return 0
    fi
    out="$(coordination_read coordination_show "$(jq -cn --arg p "$proj" --arg i "$iid" '{project:$p, iid:$i}')" 2>/dev/null)"; rc=$?
    if [ "$rc" = 4 ] && [ -n "$api" ] && [ -n "$tenv" ] && gitlab_token_present "$tenv"; then
        coordination_read_fallback continue-guard "no bridge is configured for this session"
        out="$(gitlab_curl "$tenv" -sf --max-time 12 "$api/projects/$proj/issues/$iid" 2>/dev/null)"; rc=$?
    fi
    [ "$rc" = 0 ] || { _cg_why_keep; return 1; }
    printf '%s' "$out" | json_read '.description // ""'
}

# _cg_live_watch <transcript> -> prints the LIVE background worker id(s) from the transcript tail, empty when
# none/unreadable. A worker is a background shell command OR a background agent (a fork / subagent). The evidence is
# HARNESS-WRITTEN, never agent-touchable (the structured forms must be UNESCAPED JSON: a tool output that merely
# quotes a transcript line carries escaped quotes and never counts):
#   start  - a background command's structured result ("backgroundTaskId":"<id>"), an agent launch's structured
#            result ("status":"async_launched","agentId":"<id>"), or a resume ("resumedAgentId":"<id>");
#   end    - a task-notification carrying "<task-id><id></task-id>", UNLESS that notification says the agent stopped
#            with background work of its own still running (it will notify again, so it stays live).
#            A notification counts ONLY on a line the harness wrote AS a notification: one carrying the structured
#            "origin":{"kind":"task-notification"} or a "type":"queue-operation" entry. The same text quoted inside a
#            tool result or an assistant message (a pasted report, a printed fixture) is never an event.
# Events are replayed in transcript order; the last event per id wins. Bounded scan (CONTINUE_GUARD_WATCH_WINDOW
# bytes of the tail, default 4000000): a worker started before the window is not counted (fail-strict).
# LIVENESS EXPIRES: a worker is live only while its LAST event is younger than CONTINUE_GUARD_WATCH_TTL_MINUTES
# (default 30), judged by the transcript line's own harness "timestamp". A "still running" notification is often a
# leftover timer that never notifies again; without the bound such a worker stayed live for hours and the hold let the
# agent idle. An event whose line carries no readable timestamp is too old by definition (fail-strict).
# A background AGENT whose last event is its launch or resume has not notified at all yet: it is live until its
# notification arrives, because a builder agent works for hours without a word and a 30-minute bound let the hold lapse
# while it still ran (the coordinator was then re-run at every stop, holding the person's messages behind the Stop
# hook). Its bound is CONTINUE_GUARD_AGENT_TTL_MINUTES (default 480), a ceiling for an agent that died without a
# notification (a session restarted around it), never the normal end of a running one.
# CONTINUE_GUARD_TEST_NOW (epoch seconds) pins "now" for tests, only in a sealed test shell.
_cg_live_watch() {
    local t="${1:-}" win="${CONTINUE_GUARD_WATCH_WINDOW:-4000000}" ttl="${CONTINUE_GUARD_WATCH_TTL_MINUTES:-30}" now cutoff
    local attl="${CONTINUE_GUARD_AGENT_TTL_MINUTES:-480}" acutoff
    [ -n "$t" ] && [ -f "$t" ] || return 0
    case "$win" in ''|*[!0-9]*) win=4000000 ;; esac
    case "$ttl" in ''|*[!0-9]*) ttl=30 ;; esac
    case "$attl" in ''|*[!0-9]*) attl=480 ;; esac
    # The clock seam acts only in a sealed test shell (lib/seal-rule.sh): a value left in a live session would freeze it.
    command -v kyklos_test_seam >/dev/null 2>&1 || . "$HERE/lib/seal-rule.sh" 2>/dev/null
    now="$(command -v kyklos_test_seam >/dev/null 2>&1 && kyklos_test_seam continue-guard CONTINUE_GUARD_TEST_NOW)"
    [ -n "$now" ] || now="$(date -u +%s 2>/dev/null)"
    case "$now" in ''|*[!0-9]*) return 0 ;; esac
    cutoff="$(date -u -d "@$((now - ttl * 60))" +%Y-%m-%dT%H:%M:%S 2>/dev/null)" || return 0
    acutoff="$(date -u -d "@$((now - attl * 60))" +%Y-%m-%dT%H:%M:%S 2>/dev/null)" || return 0
    [ -n "$cutoff" ] && [ -n "$acutoff" ] || return 0
    session_record_read "$t" bytes "$win" | LC_ALL=C awk -v cutoff="$cutoff" -v acutoff="$acutoff" '
        function mark(id, v, k) { if (!(id in st)) order[++n] = id; st[id] = v; at[id] = ts; kind[id] = k }
        {
            ts = ""
            if (match($0, /"timestamp":"[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]/)) ts = substr($0, RSTART + 13, 19)
            notice = ($0 ~ /"origin":\{"kind":"task-notification"/ || $0 ~ /"type":"queue-operation"/)
            nseg = split($0, seg, "<task-notification>")
            for (i = 1; i <= nseg; i++) {
                x = seg[i]
                if (i > 1 && notice && match(x, /<task-id>[a-z0-9]+<\/task-id>/)) {
                    id = substr(x, RSTART + 9, RLENGTH - 19)
                    if (x ~ /background work of its own still running/) mark(id, 1, "t"); else mark(id, 0, "t")
                    continue
                }
                y = x
                while (match(y, /"backgroundTaskId":"[a-z0-9]+"/)) { mark(substr(y, RSTART + 20, RLENGTH - 21), 1, "t"); y = substr(y, RSTART + RLENGTH) }
                y = x
                while (match(y, /"status":"async_launched","agentId":"[a-z0-9]+"/)) { mark(substr(y, RSTART + 37, RLENGTH - 38), 1, "a"); y = substr(y, RSTART + RLENGTH) }
                y = x
                while (match(y, /"resumedAgentId":"[a-z0-9]+"/)) { mark(substr(y, RSTART + 18, RLENGTH - 19), 1, "a"); y = substr(y, RSTART + RLENGTH) }
            }
        }
        END { out = ""; for (k = 1; k <= n; k++) { id = order[k]; if (st[id] == 1 && at[id] != "" && at[id] >= (kind[id] == "a" ? acutoff : cutoff)) out = out (out == "" ? "" : " ") id }; printf "%s", out }
    ' 2>/dev/null
}
# classification is armed ONLY for directive mode with no explicit label scope (see _cg_partition).
# Each listed issue's updated_at, written by the list query (one "<project>#<iid><TAB><updated_at>" line per issue):
# the Blocked-task check caches its verdicts by it. Seam: CONTINUE_GUARD_TEST_UPDATED_AT="<p>#<i>=<stamp> ...".
_CG_UPD_FILE="$(mktemp "${TMPDIR:-/tmp}/cg-updated.XXXXXX" 2>/dev/null || true)"
trap '[ -n "${_CG_UPD_FILE:-}" ] && rm -f -- "${_CG_UPD_FILE:?}"; [ -n "${_CG_OWN_FILE:-}" ] && rm -f -- "${_CG_OWN_FILE:?}"; [ -n "${_CG_WHY_FILE:-}" ] && rm -f -- "${_CG_WHY_FILE:?}"' EXIT
if [ -n "${CONTINUE_GUARD_TEST_ASSIGNEES:-}" ] && [ -n "${_CG_OWN_FILE:-}" ]; then
    for _u in $CONTINUE_GUARD_TEST_ASSIGNEES; do
        printf '%s\t%s\n' "${_u%%=*}" "$(printf '%s' "${_u#*=}" | jq -Rc 'split(",") | map(select(length > 0))')" >> "$_CG_OWN_FILE"
    done
fi
if [ -n "${CONTINUE_GUARD_TEST_UPDATED_AT:-}" ] && [ -n "$_CG_UPD_FILE" ]; then
    for _u in $CONTINUE_GUARD_TEST_UPDATED_AT; do printf '%s	%s
' "${_u%%=*}" "${_u#*=}" >> "$_CG_UPD_FILE"; done
fi
_CG_CLASSIFY=0
{ [ "$_mode" = directive ] && [ -z "${CONTINUE_GUARD_LABEL+x}" ]; } && _CG_CLASSIFY=1
_CG_BLOCKED_SPLIT=0
{ [ "$_mode" = default ] && [ -z "${CONTINUE_GUARD_LABEL+x}" ]; } && _CG_BLOCKED_SPLIT=1
# --- Default Scope: which issues count as this agent's work ---------------------------------------------------------
# The scope is decided here, once per Stop, in this order: the explicit continue-guard settings (CONTINUE_GUARD_PROJECTS,
# CONTINUE_GUARD_PROJECT, CONTINUE_GUARD_GROUPS, CONTINUE_GUARD_SCOPE_ALL), then KYKLOS_ISSUES_PROJECT, then the story
# project: STORY_GITLAB_PROJECT (environment or the project's standards.env, loaded above), else the one story project
# the bridge serves (project_resolve, purpose item: the bridge's one project resolver). A default-on guard must never
# switch itself off because no scope setting was written, so every agent with a story project is in scope by default.
# Outcome (_CG_SCOPE_STATE):
#   scope   -> _CG_SCOPE_PROJECTS holds the projects (possibly empty when only groups or SCOPE_ALL name the scope);
#   config  -> no scope can be derived from the configuration, a DEFINITE answer: no setting names one, and either no
#              bridge is configured for the session (bridge client exit 2) or the bridge ANSWERED that it serves no single
#              story project (PROJECT-REQUIRED, PROJECT-NOT-SERVED, PROJECT-AMBIGUOUS, PROJECT-LIST-MISSING for a bridge
#              that serves no project list, or a project that holds no stories); a setting whose value is neither a GitLab id nor a path is one too;
#   none    -> the stories are kept as files (STORY_BACKEND=fs|filesystem) and nothing names a tracker scope: the guard
#              has no issue list to read, so it does not apply (logged; the doctor says the same);
#   outage  -> the bridge could not be asked (unreachable, a timeout, an unreadable answer, another session's bridge, a
#              bridge without the verb), or it answered PROJECT-UNKNOWN (GitLab could not tell) or a code this guard does
#              not know: nothing definite answered, so nothing is known about the configuration.
# Every value is read trimmed; a blank value counts as unset, exactly as the doctor reads it.
# _CG_SCOPE_SOURCE names where the scope came from (explicit | story-project | bridge-story-project); _CG_SCOPE_WHY says
# why there is none. [CySec] CWE-636 Not Failing Securely: a configuration error is no longer an allowed stop.
_CG_SCOPE_STATE=scope; _CG_SCOPE_PROJECTS=""; _CG_SCOPE_GROUPS=""; _CG_SCOPE_ALL=""; _CG_SCOPE_SOURCE=explicit; _CG_SCOPE_WHY=""
# _cg_trim <value> -> the value without leading or trailing white space.
_cg_trim() { local v="$1"; v="${v#"${v%%[![:space:]]*}"}"; printf '%s' "${v%"${v##*[![:space:]]}"}"; }
# _cg_list <value> -> a comma list with every white space and every empty element removed ("" when nothing is left).
_cg_list() { printf '%s' "$1" | tr -d '[:space:]' | tr -s ',' | sed 's/^,//; s/,$//'; }
# _cg_bad_reference <setting> <comma list> -> rc 0 (and _CG_SCOPE_WHY set) when an element is neither a GitLab id nor a
# group/name path: such a value can name no project, so it is a configuration error, never a query that fails open.
# [CySec] CWE-20 Improper Input Validation: a setting enters a request only in the shape of a project reference.
_cg_bad_reference() {
    local setting="$1" item oldifs="$IFS"
    IFS=','
    for item in $2; do
        if ! printf '%s' "$item" | grep -Ec '^([0-9]+|[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)+)$' >/dev/null; then
            IFS="$oldifs"
            _CG_SCOPE_WHY="$setting holds '$(printf '%s' "$item" | tr -cd 'A-Za-z0-9._/:@ -' | cut -c1-80)', which is neither a GitLab project id nor a group/name path"
            return 0
        fi
    done
    IFS="$oldifs"; return 1
}
_cg_scope_resolve() {
    local setting value
    _CG_SCOPE_PROJECTS=""
    for setting in CONTINUE_GUARD_PROJECTS CONTINUE_GUARD_PROJECT KYKLOS_ISSUES_PROJECT; do
        value="$(_cg_list "${!setting:-}")"
        [ -n "$value" ] || continue
        _cg_bad_reference "$setting" "$value" && { _CG_SCOPE_STATE=config; return 0; }
        _CG_SCOPE_PROJECTS="$value"; break
    done
    _CG_SCOPE_GROUPS="$(_cg_list "${CONTINUE_GUARD_GROUPS:-}")"
    [ -n "$_CG_SCOPE_GROUPS" ] && _cg_bad_reference CONTINUE_GUARD_GROUPS "$_CG_SCOPE_GROUPS" && { _CG_SCOPE_STATE=config; return 0; }
    _CG_SCOPE_ALL="$(_cg_trim "${CONTINUE_GUARD_SCOPE_ALL:-}")"
    { [ -n "$_CG_SCOPE_PROJECTS" ] || [ -n "$_CG_SCOPE_GROUPS" ] || [ -n "$_CG_SCOPE_ALL" ]; } && return 0
    value="$(_cg_trim "${STORY_GITLAB_PROJECT:-}")"
    if [ -n "$value" ]; then
        case "$value" in *,*) _CG_SCOPE_STATE=config; _CG_SCOPE_WHY="STORY_GITLAB_PROJECT names more than one project"; return 0 ;; esac
        _cg_bad_reference STORY_GITLAB_PROJECT "$value" && { _CG_SCOPE_STATE=config; return 0; }
        _CG_SCOPE_PROJECTS="$value"; _CG_SCOPE_SOURCE=story-project; return 0
    fi
    # Stories kept as files have no tracker to read: the guard does not apply (said in the log), and the doctor says the
    # same. A tracker scope can still be named with the explicit settings above.
    value="$(_cg_trim "${STORY_BACKEND:-}")"
    case "$value" in
        fs|filesystem) _CG_SCOPE_STATE=none; _CG_SCOPE_WHY="the stories are kept as files (STORY_BACKEND=${value}) and no continue-guard scope names a tracker project"; return 0 ;;
    esac
    local reply brc=0 text code id stories
    reply="$(bridge_mcp_call project_resolve '{"purpose":"item"}' 30 2>/dev/null)" || brc=$?
    case "$brc" in
        0) ;;
        2) _CG_SCOPE_STATE=config
           _CG_SCOPE_WHY="no story project is set (STORY_GITLAB_PROJECT) and no bridge is configured for this session to name one"
           return 0 ;;
        *) _CG_SCOPE_STATE=outage
           _CG_SCOPE_WHY="the bridge could not be asked which story project it serves (bridge client exit $brc)"
           return 0 ;;
    esac
    text="$(bridge_mcp_text "$reply")"
    if bridge_mcp_is_error "$reply"; then
        _CG_SCOPE_STATE=outage
        _CG_SCOPE_WHY="the bridge did not answer which story project it serves: $(printf '%s' "${text:-refused}" | tr '\n"\\' '   ' | cut -c1-200)"
        return 0
    fi
    code="$(printf '%s' "$text" | jq -r 'objects | .code // empty' 2>/dev/null)"
    id="$(printf '%s' "$text" | jq -r 'objects | .project.id // empty | tostring' 2>/dev/null)"
    stories="$(printf '%s' "$text" | jq -r 'objects | .project.stories // false | tostring' 2>/dev/null)"
    if [ -n "$code" ]; then
        local message
        message="$(printf '%s' "$text" | jq -r '.message // ""' 2>/dev/null | tr '\n"\\' '   ' | cut -c1-200)"
        # The codes are the bridge's ProjectResolutionCodes. PROJECT-UNKNOWN means GitLab could not tell (an outage);
        # PROJECT-LIST-MISSING is a bridge that serves no project list at all, which is its configuration. An older bridge
        # answered that case with PROJECT-UNKNOWN and the words below, so they still count as configuration. A code this
        # guard does not know says nothing definite about the configuration, so it is never reported as a configuration error.
        case "$code" in
            PROJECT-REQUIRED|PROJECT-NOT-SERVED|PROJECT-AMBIGUOUS|PROJECT-NOT-JUDGEABLE|PROJECT-LIST-MISSING) _CG_SCOPE_STATE=config ;;
            PROJECT-UNKNOWN)
                case "$message" in
                    *"serves no project list"*) _CG_SCOPE_STATE=config ;;
                    *) _CG_SCOPE_STATE=outage
                       _CG_SCOPE_WHY="the bridge could not tell which story project it serves: $code $message"
                       return 0 ;;
                esac ;;
            *) _CG_SCOPE_STATE=outage
               _CG_SCOPE_WHY="the bridge answered a code this guard does not know about its story project: $code $message"
               return 0 ;;
        esac
        _CG_SCOPE_WHY="no story project is set (STORY_GITLAB_PROJECT) and the bridge names none: $code $message"
        return 0
    fi
    case "$id" in
        ''|*[!0-9]*) _CG_SCOPE_STATE=outage; _CG_SCOPE_WHY="the bridge's answer about its story project could not be read"; return 0 ;;
    esac
    if [ "$stories" != true ]; then
        _CG_SCOPE_STATE=config
        _CG_SCOPE_WHY="no story project is set (STORY_GITLAB_PROJECT) and the bridge's project $id holds no stories"
        return 0
    fi
    _CG_SCOPE_PROJECTS="$id"; _CG_SCOPE_SOURCE=bridge-story-project
}
# _cg_no_scope -> a configuration with no derivable scope: block ONCE per session with the setting to add, then allow the
# later stops of the same session with the same explanation shown (a misconfigured agent is told, never trapped).
# The marker is the session's own record (_cg_session_record). A hook input with no session id has no session to remember: it is told every time as a
# system message and never blocked, so it neither traps that agent nor stands for any other session.
_cg_no_scope() {
    local sid marker msg
    sid="$(printf '%s' "$INPUT" | jq -r '.session_id // "" | tostring' 2>/dev/null || true)"; sid="$(_cg_trim "$sid")"
    msg="the continue guard cannot tell which issues are this agent's work: ${_CG_SCOPE_WHY}. Add the story project to the agent's launcher configuration: STORY_GITLAB_PROJECT=<id of the project that holds its stories> (the guard's default scope), or name another scope with CONTINUE_GUARD_PROJECT=<id>, CONTINUE_GUARD_PROJECTS=<ids>, CONTINUE_GUARD_GROUPS=<ids> or CONTINUE_GUARD_SCOPE_ALL=<label>; narrow it to an area with CONTINUE_GUARD_LABEL=<label>. Then launch the agent again."
    if [ -z "$sid" ]; then
        _CG_NUDGE_TEXT="[kyklos] continue-guard configuration error (stop allowed: the hook input names no session to report it once in): $msg${_CG_NUDGE_TEXT:+ $_CG_NUDGE_TEXT}"
        allow "configuration error, no session id to report it once in: ${_CG_SCOPE_WHY}"
    fi
    marker="$(_cg_session_record continue-guard-no-scope "$sid")"
    if [ -e "$marker" ]; then
        _CG_NUDGE_TEXT="[kyklos] continue-guard configuration error (stop allowed, reported once as a block this session): $msg${_CG_NUDGE_TEXT:+ $_CG_NUDGE_TEXT}"
        allow "configuration error, already reported this session: ${_CG_SCOPE_WHY}"
    fi
    # The block is remembered only through this record: when it cannot be written, a block would repeat at every stop of
    # the session, so every stop is let through instead, with the error and the cause of the failed write shown.
    if ! kyklos_state_write "$marker" ""; then
        _CG_NUDGE_TEXT="[kyklos] continue-guard configuration error (stop allowed: its once-per-session record ${marker} cannot be written; check the state folder's owner and free space, or this error is shown at every stop): $msg${_CG_NUDGE_TEXT:+ $_CG_NUDGE_TEXT}"
        allow "configuration error, its once-per-session record ${marker} cannot be written (check the state folder's owner and free space): ${_CG_SCOPE_WHY}"
    fi
    emit_block "BLOCKED (continue-guard): CONFIGURATION ERROR - $msg This block appears once per session; your next stop is allowed. Tell the person who configures this agent what to add (opt out of the guard entirely: CONTINUE_GUARD=off)."
}
if [ -z "${CONTINUE_GUARD_TEST_OPEN+x}" ]; then
    _cg_scope_resolve
    case "$_CG_SCOPE_STATE" in
        config) _cg_no_scope ;;
        outage) allow "could not determine the scope of open work (${_CG_SCOPE_WHY})  -  allowing stop (fail-open); re-check when reachable." ;;
        none)   allow "no tracker scope: ${_CG_SCOPE_WHY}  -  the guard does not apply; allowing stop." ;;
    esac
    [ "$_CG_SCOPE_SOURCE" = explicit ] || log "scope: the story project ${_CG_SCOPE_PROJECTS} (${_CG_SCOPE_SOURCE}; no continue-guard scope is set, so the story project is the default)"
fi
_open="$(_cg_open_stories "$_mode")"
[ "$_open" = ERR ] && allow "could not verify open work (GitLab unreachable / not configured)$(_cg_why)  -  allowing stop (fail-open); re-check when reachable."
# partition the (label-enriched) set: stories + NON-STORY issues force work; routed/parked/blocked/
# disposition classes are excluded with an audit each (labels come from the list response — zero extra calls).
# The own identity is read once here, in this shell, so the per-issue Own Lane checks below reuse it.
[ -n "${_CG_OWN_FILE:-}" ] && [ -s "$_CG_OWN_FILE" ] && own_lane_enabled && _cg_self_json >/dev/null
_cg_partition "$_open"
# [adoption coherence — DEFAULT-ON; opt out KYKLOS_ADOPTION_COHERENCE_CHECK=off] A story cannot be status::doing
# without being adopted (adoption stamps an ssdlc:phase:: label). The 'story set status=doing' CLI already refuses
# an unadopted story, but a RAW label write bypasses it — leaving the incoherent doing-but-no-phase state unnoticed.
# This is the universal, write-path-independent catch: refuse the stop and direct the agent to HEAL it. Evidence-
# gated (only fires when the list labels PROVE the incoherence), so it can never false-block a coherent backlog.
case "$(kyklos_control_off "${KYKLOS_ADOPTION_COHERENCE_CHECK:-}" && echo off)" in
    off) : ;;
    *) if [ -n "${_CG_UNADOPTED:-}" ]; then
           emit_block "BLOCKED (continue-guard): INCOHERENT story state — issue(s) [${_CG_UNADOPTED}] are status::doing but NOT adopted (no ssdlc:phase:: label). A story cannot be worked with no phase; this happens when status::doing is applied OUT OF BAND (a raw label write) instead of via 'story adopt'. HEAL each before proceeding: 'story adopt <iid> --type <t> --epic <E0N>' (sets the initial Requirements phase), OR 'story phase <iid> Requirements' if it is already typed + epic'd, OR move it out of status::doing. (opt out: KYKLOS_ADOPTION_COHERENCE_CHECK=off)"
       fi ;;
esac
_open="$_CG_WORK"
# [Blocked needs a recorded blocker — DEFAULT-ON; opt out KYKLOS_BLOCKER_CHECK=off] Blocked means the story waits on
# something recorded: the `Blocked-On:` bullet the bridge's story_block verb writes (with the reason, once). A Blocked
# story with no recorded blocker goes back into the keep-rolling set (block it with `story block`, or work it), so a
# status label alone is never a way to stop. For a story that does record one, the bridge is asked to re-check it
# (story_block with the id alone): when the reference has closed or merged the bridge lifts the block (status back,
# note posted) and the story counts as work again. The guard decides nothing about the reference itself.
# A Stop gate must never become impossible to pass, so a story this check CANNOT judge keeps the plain Blocked
# exclusion and is NAMED in an audit line, never counted as work:
#   - its description could not be read (bridge or GitLab down): after the first failed read none is read this Stop;
#   - it is past the read cap (CONTINUE_GUARD_BLOCKED_READ_MAX, default 30 reads per Stop) or the time budget
#     (CONTINUE_GUARD_BLOCKED_TIME_BUDGET, default 45 seconds of reads per Stop).
# Each verdict (work, wait, or fail for a read that failed) is cached by the WHOLE issue id + updated_at in the state
# dir, so only new or changed stories are read again, the stories past the cap are read on later Stops, and a story
# whose read failed is read LAST, so one story that never answers cannot hide the others. The cache is only read when
# it is a regular file (not a link, a pipe or a device) of at most 1 MiB; anything else is ignored, said so, and
# replaced. The re-check of a recorded blocker is never cached (the reference changes without the story changing); it
# has its own cap of the same size (so re-checks never starve the description reads) and shares the time budget. The hook's own timeout in hooks.json is a last resort: Claude Code treats a
# hook that times out as a non-blocking error, so the Stop passes.
# [RiskMitigation RA-01] [RiskMitigation RA-03] A Blocked story this pass cannot judge stays excluded and is named, reads
# are capped and time-budgeted, and parked, dropped and routed stories keep their exclusion: the Stop never wedges.
# [RiskMitigation RA-04] The verdict cache is read only as a regular, non-linked file of bounded size, matched on the
# whole issue id.
_CG_VERDICT_CACHE_MAX_BYTES=1048576
# _cg_blocker_lifted <project#iid> -> rc 0 when the bridge lifted the story's block on this re-check (its answer starts
# with "lifted"). Any other answer, or no bridge, keeps the block. Hermetic seam: CONTINUE_GUARD_TEST_LIFT_FILE lists
# one <project>#<iid> per line that the bridge would lift (every call is appended to <file>.calls).
_cg_blocker_lifted() {
    local proj="${1%%#*}" iid="${1##*#}" resp
    if [ -n "${CONTINUE_GUARD_TEST_LIFT_FILE+x}" ]; then
        printf '%s\n' "$1" >> "$CONTINUE_GUARD_TEST_LIFT_FILE.calls"
        grep -qxF -- "$1" "$CONTINUE_GUARD_TEST_LIFT_FILE" 2>/dev/null; return $?
    fi
    command -v bridge_mcp_call >/dev/null 2>&1 || return 1
    resp="$(bridge_mcp_call story_block "$(jq -cn --arg p "$proj" --arg i "$iid" '{project:$p, id:$i}')" 20 2>/dev/null)" || return 1
    bridge_mcp_is_error "$resp" && return 1
    case "$(bridge_mcp_text "$resp")" in lifted*) return 0 ;; *) return 1 ;; esac
}
if _cg_blocker_check_enabled && [ -n "${_CG_BLOCKED:-}" ]; then
    _bk_max="${CONTINUE_GUARD_BLOCKED_READ_MAX:-30}"; case "$_bk_max" in ''|*[!0-9]*) _bk_max=30 ;; esac
    _bk_budget="${CONTINUE_GUARD_BLOCKED_TIME_BUDGET:-45}"; case "$_bk_budget" in ''|*[!0-9]*) _bk_budget=45 ;; esac
    _bk_cache="$STATE_DIR/continue-guard.blocked-verdicts"; _bk_cachetext=""; _bk_newcache=""
    if [ -f "$_bk_cache" ] && [ ! -L "$_bk_cache" ] \
       && [ "$(wc -c < "$_bk_cache" 2>/dev/null || echo 0)" -le "$_CG_VERDICT_CACHE_MAX_BYTES" ]; then
        _bk_cachetext="$(cat -- "$_bk_cache" 2>/dev/null)"
    elif [ -e "$_bk_cache" ] || [ -L "$_bk_cache" ]; then
        log "WARNING: ignored the Blocked-story verdict cache $_bk_cache: not a regular file of at most $_CG_VERDICT_CACHE_MAX_BYTES bytes; every Blocked story is judged afresh and the cache is rewritten."
    fi
    _bk_reads=0; _bk_lifts=0; _bk_failed=0; _bk_start=$SECONDS; _bk_work=""; _bk_lifted=""; _bk_unreadable=""; _bk_unchecked=""; _bk_later=""
    _bk_budget_left() { [ "$_bk_reads" -lt "$_bk_max" ] && [ $((SECONDS - _bk_start)) -lt "$_bk_budget" ]; }
    # _bk_judge <id> <pass> — pass 1 judges every story whose cached verdict is not "fail" and defers the others to
    # pass 2, so a story whose read failed last time is read after all the rest.
    _bk_judge() {
        local id="$1" pass="$2" upd cached verdict="" text
        upd="$(awk -F'\t' -v id="$id" '$1 == id { print $2; exit }' "$_CG_UPD_FILE" 2>/dev/null)"
        cached=""
        [ -n "$upd" ] && cached="$(printf '%s\n' "$_bk_cachetext" | awk -F'\t' -v id="$id" -v u="$upd" '$1 == id && $2 == u { print $3; exit }')"
        if [ "$pass" = 1 ] && [ "$cached" = fail ]; then _bk_later="$_bk_later $id"; return 0; fi
        case "$cached" in work|wait) verdict="$cached" ;; esac
        if [ -z "$verdict" ]; then
            if [ "$_bk_failed" = 1 ]; then
                _bk_unreadable="$_bk_unreadable $id"
                [ "$cached" = fail ] && _bk_newcache="$_bk_newcache$id"$'\t'"$upd"$'\t'fail$'\n'
                return 0
            fi
            if ! _bk_budget_left; then _bk_unchecked="$_bk_unchecked $id"; return 0; fi
            _bk_reads=$((_bk_reads + 1))
            if ! text="$(_cg_issue_description "$id")"; then
                _bk_failed=1; _bk_unreadable="$_bk_unreadable $id"
                [ -n "$upd" ] && _bk_newcache="$_bk_newcache$id"$'\t'"$upd"$'\t'fail$'\n'
                return 0
            fi
            if printf '%s\n' "$text" | _cg_blocker_recorded; then verdict=wait; else verdict=work; fi
        fi
        [ -n "$upd" ] && _bk_newcache="$_bk_newcache$id"$'\t'"$upd"$'\t'"$verdict"$'\n'
        if [ "$verdict" = work ]; then _bk_work="$_bk_work $id"; return 0; fi
        # A recorded blocker: the bridge re-checks the reference (never cached; its own cap of the same size, so the
        # re-checks never starve the description reads, and the same time budget).
        if [ "$_bk_lifts" -lt "$_bk_max" ] && [ $((SECONDS - _bk_start)) -lt "$_bk_budget" ]; then
            _bk_lifts=$((_bk_lifts + 1))
            _cg_blocker_lifted "$id" && { _bk_lifted="$_bk_lifted $id"; _bk_work="$_bk_work $id"; }
        fi
        return 0
    }
    for _bk in $_CG_BLOCKED; do _bk_judge "$_bk" 1; done
    for _bk in $_bk_later; do _bk_judge "$_bk" 2; done
    # keep only the stories still Blocked (the cache never grows past the current Blocked set); best effort, and the
    # rename replaces whatever stood at the cache path (a link or a pipe is replaced, never followed).
    { printf '%s' "$_bk_newcache" > "$_bk_cache.$$" && mv -fT -- "$_bk_cache.$$" "$_bk_cache"; } 2>/dev/null \
        || rm -f -- "${_bk_cache:?}.$$" 2>/dev/null || true
    [ -n "$_bk_lifted" ] && log "the bridge lifted the block of:$_bk_lifted (what they waited on has closed or merged); they are open work again."
    _bk_norecord="$(for _bk in $_bk_work; do case " $_bk_lifted " in *" $_bk "*) : ;; *) printf ' %s' "$_bk" ;; esac; done)"
    [ -n "$_bk_norecord" ] && log "Blocked story(ies) with no recorded blocker count as open work:$_bk_norecord (block each with 'story block <id> --kind <issue|user|external> --on <target> --reason \"<why>\"', where a user block's reason also holds a line 'searched: <what you looked at first>', or work it)."
    [ -n "$_bk_unreadable" ] && log "WARNING: Blocked story(ies) NOT VERIFIED, their description could not be read (the bridge or GitLab did not answer); they stay excluded as Blocked, unchecked:$_bk_unreadable.$(_cg_why)"
    [ -n "$_bk_unchecked" ] && log "WARNING: Blocked story(ies) NOT CHECKED this Stop, past the read cap of $_bk_max (CONTINUE_GUARD_BLOCKED_READ_MAX) or the time budget of ${_bk_budget}s (CONTINUE_GUARD_BLOCKED_TIME_BUDGET); they stay excluded as Blocked and are read on a later Stop:$_bk_unchecked."
    _open="$_open$_bk_work"
fi
# The parked STRICT mode (require a non-self label AUTHOR) still verifies via label events per issue;
# the default author-agnostic park is already honored by the classifier above at ZERO extra calls, so this
# per-issue event-fetch loop runs ONLY under the strict flag or when classification was off (label-scoped /
# default-mode / bare-token inputs). Fail-closed per-issue.
# The loop's SCOPE: everything under the strict flag; otherwise only the BARE (label-less) tokens — an enriched
# token was already classified from its labels at zero cost.
_cg_parked_scope=""
case "${CONTINUE_GUARD_PARKED_STRICT:-}" in on|1|true|yes|ON|TRUE|YES) _cg_parked_scope="$_open" ;; *) _cg_parked_scope="${_CG_BARE:-}" ;; esac
if [ -n "$_cg_parked_scope" ] && [ -n "$_open" ]; then
    _kept=""; _parked_out=""
    for _iss in $_open; do
        case " $_cg_parked_scope " in
            *" $_iss "*) if _cg_is_parked "$_iss"; then _parked_out="$_parked_out $_iss"; else _kept="$_kept $_iss"; fi ;;
            *) _kept="$_kept $_iss" ;;
        esac
    done
    if [ -n "$_parked_out" ]; then
        log "excluded parked story(ies) from the keep-rolling set:$_parked_out (label '$_cg_parked_label') — remove the label to put any back in scope."
    fi
    _open="$_kept"
fi
_open="$(printf '%s' "$_open" | tr -s ' ' | sed 's/^ *//; s/ *$//')"
_cg_stale_nudge
[ -z "$_open" ] && _cg_owner_blocker_claims && allow "no open in-scope work  -  work-complete, allowing stop.$(_cg_waiting_note)"

_count="$(printf '%s\n' $_open | grep -c .)"
_sig="$(printf '%s\n' $_open | sort | tr '\n' ' ' | sed 's/ *$//')"

# DEFERRAL STOP: with open work, a closing message whose closing part leaves the work to the owner's go ("On your go I'll
# start story 14.", "Ready when you are.", "Let me know and I'll take the next one.") is refused before any wait or hold
# can let it through: it asks nothing, so nothing is awaited from the owner, and the decision it hands back is the
# agent's. The one detector is lib/ask-detect.sh (catalog key deferral-statement). An owner-blocker stop is judged by its
# own check below; a stop without the deferral wording is judged as before, so the way out is to work or to ask a real
# owner-blocker question.
if [ -z "$_CG_OB_TEXT" ] && command -v ask_deferral_statement >/dev/null 2>&1 \
   && ask_deferral_statement "$(_cg_last_assistant_text "$_trans")"; then
    log "DEFERRAL STOP refused: the closing message leaves open work [${_sig}] to the owner's go."
    emit_block "BLOCKED (continue-guard, deferral stop): your closing message leaves open work to the owner's go (\"on your go\", \"ready when you are\", \"let me know and I'll ...\"), with ${_count} open in-scope work item(s) [${_sig}]. That is not a question and nothing is awaited from the owner: deciding what to do next is yours. Decide and keep working (the bridge's next_work tool names the next item). Ask the owner only when an item is truly blocked on them, with a real question in the owner-blocker form: a line starting '${ASK_OWNER_BLOCKER_MARKER:-Blocked on you:} <what only the owner can do, and why>' that ends with a question mark, on an item blocked on its asking note (story ask <id> --file <file> --searched \"<what you looked at>\")."
fi

# QUIET WAIT (default-on; off only with CONTINUE_GUARD=off). The wake sources the agent started (lib/wake-sources.sh,
# recorded by the PostToolUse hook kyklos-wake-sources.sh) are judged NOW, never trusted from the record (F1, F2):
#   _QW_ALIVE  - "kind:id" of every source verifiably alive (it lets the stop through below, within the budget F4);
#   _QW_GONE   - ids that ended, died or expired (an ended record is dropped, a dead one kept and flagged once alarmed;
#                the live-worker hold no longer counts any of them);
#   _QW_ALARM  - the F3 alarm naming each source that died or expired without its end notification;
#   _QW_WAKE   - the alive sources that are GUARANTEED wakes (lib/wake-sources.sh: a Monitor whose timeout is at most
#                the cap). Only these let a stop through: a background command (it may hang and never exit) or a
#                helper agent (its notice has no deadline) never does alone. With a bounded Monitor armed, the silent
#                death or hang of any other source is caught at the stop that Monitor triggers;
#   _QW_STATE  - the wake-state signature (the alive set, or "error"), part of the no-identical-repeat check.
# Any doubt (unreadable registry, malformed record, no clock) is F5: no source is alive, the stop is judged as before,
# and the unreadable registry is moved aside so later registrations start clean.
# [CySec] CWE-636 (Not Failing Securely): an unverifiable wait never opens the gate.
_QW_ALIVE=""; _QW_WAKE=""; _QW_GONE=""; _QW_ALARM=""; _QW_STATE="none"; _qw_note=""
_qw_session="$(printf '%s' "$INPUT" | jq -r '.session_id // "" | tostring' 2>/dev/null || true)"
if command -v wake_evaluate >/dev/null 2>&1; then
    _qw_eval="$(wake_evaluate "$_qw_session" "$_trans")"; _qw_rc=$?
else
    _qw_eval=""; _qw_rc=2
fi
if [ "$_qw_rc" = 2 ]; then
    _QW_STATE="error"
    log "QUIET WAIT: the wake-source registry could not be judged (unreadable, malformed, or the library or clock is missing); no wait counts as alive this stop (fail closed)."
    command -v wake_quarantine >/dev/null 2>&1 && wake_quarantine
else
    _QW_ALIVE="$(printf '%s\n' "$_qw_eval" | awk -F'\t' '$1 == "alive" { printf "%s%s:%s", (n++ ? " " : ""), $2, $3 }')"
    _QW_GONE="$(printf '%s\n' "$_qw_eval" | awk -F'\t' '$1 == "ended" || $1 == "dead" || $1 == "expired" { printf "%s%s", (n++ ? " " : ""), $3 }')"
    _QW_WAKE="$(printf '%s\n' "$_qw_eval" | awk -F'\t' '$1 == "alive" && $5 == "1" { printf "%s%s:%s", (n++ ? " " : ""), $2, $3 }')"
    [ -n "$_QW_ALIVE" ] && _QW_STATE="$_QW_ALIVE"
    _QW_ALARM="$(wake_settle "$_qw_session" "$_qw_eval")"   # ended records dropped; new deaths flagged after the alarm is out
    if [ -n "$_QW_ALIVE" ] && [ -z "$_QW_WAKE" ]; then
        _qw_note=" Note: your live wait(s) [${_QW_ALIVE}] are not a guaranteed wake (a background command that hangs never exits, and a helper agent's notice has no deadline), so they do not let you stop; to wait quietly, also arm a Monitor with a timeout of at most ${WAKE_CAP_MINUTES:-60} minutes (for example one that watches that command or its output)."
        log "QUIET WAIT: live source(s) [${_QW_ALIVE}] but none is a guaranteed wake (a Monitor with a timeout of at most the cap); not a quiet stop."
    fi
fi
# F3: a source that died or expired without notifying the agent is named before anything else, once (its record was
# just flagged as alarmed), even when another source is still alive: the agent must never believe a dead watch is alive.
# The alarm is written out first and the sources are flagged only when that write succeeded (F8): an alarm lost on the
# way is given again at the next stop or prompt.
if [ -n "$_QW_ALARM" ]; then
    if _cg_block_json "BLOCKED (continue-guard, Quiet Wait): ${_QW_ALARM} You stopped with ${_count} open in-scope work item(s) [${_sig}]: read that result, then go on with the work, or arm a new watch if you still need to wait."; then
        wake_mark_new_alarms "$_qw_session" "$_qw_eval"
    fi
    exit 0
fi

# LIVE-WORKER HOLD (default-on; CONTINUE_GUARD_WATCH_HOLD=off to disable). When the transcript shows LIVE background
# workers (a background command or a background agent, see _cg_live_watch), the harness RE-INVOKES this agent the
# moment any of them finishes, so forcing extra turns only burns tokens. Two evidence-gated relaxations:
#   (a) a status::doing story is owned by a live worker, so it is subtracted from the ACTIONABLE set; when nothing
#       actionable remains (everything open is owned, parked or blocked) the stop is allowed;
#   (b) otherwise every stop is blocked, naming the actionable set: a wait is never a stop while other work is open
#       (an earlier "told once, then allowed" pass let an agent idle through workable stories for hours). Without live
#       workers nothing changes: every open item forces work, as before.
# There is no agent-touchable hold marker: the evidence is the harness-written transcript + the GitLab labels, and a
# label-less token is never known-active (fail-strict).
case "$(kyklos_control_off "${CONTINUE_GUARD_WATCH_HOLD:-}" && echo off)" in
  off) : ;;
  *)
    _live="$(_cg_live_watch "$_trans")"
    # F1 for the hold too: a worker whose wake-source record was just judged ended, dead or expired is not live,
    # whatever the transcript last said about it.
    if [ -n "$_live" ] && [ -n "$_QW_GONE" ]; then
        _live="$(for _w in $_live; do case " $_QW_GONE " in *" $_w "*) : ;; *) printf '%s ' "$_w" ;; esac; done | sed 's/ *$//')"
    fi
    # The hold obeys the Quiet Wait rule: a transcript worker (a background command, a helper agent) is not bound to wake
    # the agent by a deadline, so the hold lets a stop through only while a GUARANTEED wake (a bounded Monitor) is live.
    if [ -n "$_live" ] && [ -n "$_open" ] && [ -z "$_QW_WAKE" ]; then
        log "LIVE-WORKER HOLD: live worker(s) [$_live] but no guaranteed wake (a Monitor with a timeout of at most the cap); not held."
        [ -n "$_qw_note" ] || _qw_note=" Note: your live worker(s) [${_live}] are not a guaranteed wake (a background command that hangs never exits, and a helper agent's notice has no deadline), so they do not let you stop; to wait quietly, also arm a Monitor with a timeout of at most ${WAKE_CAP_MINUTES:-60} minutes (for example one that watches that command or its output)."
    fi
    if [ -n "$_live" ] && [ -n "$_open" ] && [ -n "$_QW_WAKE" ]; then
        _actionable=""; _owned=""
        for _iss in $_open; do
            case " ${_CG_ACTIVE:-} " in *" $_iss "*) _owned="$_owned $_iss" ;; *) _actionable="$_actionable $_iss" ;; esac
        done
        _actionable="$(printf '%s' "$_actionable" | sed 's/^ *//')"
        [ -n "$_owned" ] && log "live worker(s) [$_live] own the status::doing item(s):$_owned - not counted as actionable."
        if [ -z "$_actionable" ]; then
            _cg_free_stop_or_block "$_live"
            # Not allow(): that resets the free-stop budget, which every let-through stop on a wait must count (F4).
            log "WATCH-ARMED HOLD: all open work [$_sig] is owned by live workers ($_live), parked or blocked - a finishing worker re-invokes the agent; allowing this stop. Waiting on the agents: $_live.$(_cg_waiting_note)"
            rm -f "$CNT_FILE" "$SIG_FILE" "$WAKE_SIG_FILE" 2>/dev/null || true
            _cg_end_allowed
        fi
        # Work no live worker owns is workable now: a wait is never a stop while it is open (no "told once" pass).
        _open="$_actionable"
        _count="$(printf '%s\n' $_open | grep -c .)"
        _sig="$(printf '%s\n' $_open | sort | tr '\n' ' ' | sed 's/ *$//')"
    fi
    ;;
esac

# QUIET WAIT: open work, but at least one GUARANTEED wake the agent started is verifiably alive NOW (F1, F2): a bounded
# Monitor, whose event, end or expiry notice the harness delivers by the cap at the latest, so the stop passes with one
# short line, within the free-stop budget (F4).
_qw_workable=""
for _iss in $_open; do
    case " ${_CG_ACTIVE:-} " in *" $_iss "*) : ;; *) _qw_workable="$_qw_workable $_iss" ;; esac
done
_qw_workable="$(printf '%s' "$_qw_workable" | sed 's/^ *//')"
if [ -n "$_QW_WAKE" ] && [ -n "$_qw_workable" ]; then
    log "QUIET WAIT: a guaranteed wake is live [${_QW_WAKE}], but open item(s) [${_qw_workable}] are not the running work (status::doing); a wait is never a stop while other work is open - not a quiet stop."
    _qw_note=" A wait is not a stop: your watch [${_QW_WAKE}] wakes you when it ends, so work the open item(s) [${_qw_workable}] meanwhile (only status::doing items count as the running work)."
fi
if [ -n "$_QW_WAKE" ] && [ -z "$_qw_workable" ]; then
    _cg_free_stop_or_block "$_QW_ALIVE"
    log "QUIET WAIT: ${_count} open item(s) [${_sig}], waiting on live wake source(s) [${_QW_ALIVE}] (verified now; guaranteed wake: ${_QW_WAKE}); allowing this stop."
    rm -f "$CNT_FILE" "$SIG_FILE" "$WAKE_SIG_FILE" 2>/dev/null || true
    _cg_end_allowed
fi

# OWNER-BLOCKER STOP (deferred from step 3; reached only with open work and no quiet wait). The stop is accepted only
# when all of these hold, else _CG_OWNER_BLOCK_PENDING names the cause first in the block:
#   - no work the agent started is still running (a live wake source that is not a guaranteed wake, or a live
#     background worker of the transcript): a 'Blocked on you:' line is never a way to wait, the remedy is a bounded
#     Monitor, and the quiet wait then answers;
#   - every item the message names resolves in its own project and is blocked on the user with its asking note as the
#     recorded blocker (lib/owner-block-check.sh, strict, fail closed);
#   - it names at least one item: an owner-blocker that names none cannot be verified and is refused ("name the item and
#     its asking note");
#   - the turn that ends holds a read that shows each asking note's current body (owner_block_fresh_reads: the bridge's
#     story_read issue_notes answer holding that note), and that read shows no ticked box;
#   - the same owner-blocker (the same set of items and notes, no new written answer) did not END another turn within
#     CONTINUE_GUARD_OWNER_REMINDER_HOURS (default 4); after that window a reminder carries the asking note's link. The
#     key is the set of items and notes, never the wording. An accepted stop is recorded as pending and counts only once
#     the transcript shows that turn really ended (a prompt or a notification followed it); a stop another Stop hook
#     refused (its "Stop hook feedback" follows) is dropped, so the agent's retry of the same line is no repeat.
# [CySec] CWE-636 (Not Failing Securely): every doubt (a lib that did not load, no clock, an unwritable record) refuses.
_cg_owner_blocker_decide() {
    local text="$_CG_OB_TEXT" live running w lead="Your 'Blocked on you:' stop was not accepted:"
    if [ -n "${_live+x}" ]; then live="$_live"; else live="$(_cg_live_watch "$_trans")"; fi
    running="$(printf '%s\n' ${_QW_ALIVE:-} | sed 's/^[a-z]*://' ; printf '%s\n' $live)"
    running="$(for w in $running; do case " ${_QW_GONE:-} " in *" $w "*) : ;; *) printf '%s\n' "$w" ;; esac; done | sort -u | tr '\n' ' ' | sed 's/ *$//')"
    if [ -n "$running" ]; then
        _CG_OWNER_BLOCK_PENDING="$lead work you started is still running [${running}] and no guaranteed wake is armed, and an owner-blocker line is never a way to wait for it. Arm a Monitor with a timeout of at most ${WAKE_CAP_MINUTES:-60} minutes that watches that work (its output file, its pipeline); while it is live your stop passes quietly (Quiet Wait) and needs no 'Blocked on you:' line. Use the owner-blocker form only when nothing you started is running and only the owner can unblock you."
        log "owner-blocker stop NOT accepted: work is still running [${running}] with no guaranteed wake."
        return 0
    fi
    if ! command -v owner_block_verify >/dev/null 2>&1; then
        if ! { . "$_CG_HERE/lib/require-lib.sh" && require_lib "$_CG_HERE/lib/owner-block-check.sh" owner_block_verify owner_block_judge owner_block_command; } 2>/dev/null; then
            _cg_pass_broken_install "the shared owner-block check" "hooks/lib/owner-block-check.sh: ${REQUIRE_LIB_PROBLEM:-lib/require-lib.sh missing}"
        fi
    fi
    # The one shared verification (lib/owner-block-check.sh): an item named, each blocked on the user in its own project,
    # each asking note re-read this turn with no tick, and the reminder window (recorded as pending on acceptance).
    if ! owner_block_verify "$text" "$_trans" "${_qw_session:-}" "$STATE_DIR"; then
        _CG_OWNER_BLOCK_PENDING="$lead${OWNER_BLOCK_REFUSAL}"
        log "owner-blocker stop NOT accepted:${OWNER_BLOCK_REFUSAL}"
        return 0
    fi
    allow "awaiting-user (an owner-blocker stop: every item it names is blocked on the user and its asking note was re-read this turn)  -  allowing this stop."
}

[ -n "$_CG_OB_TEXT" ] && _cg_owner_blocker_decide

# (5) THE NEXT ITEM, THE REASONED EXIT AND THE BOUND (Named Next).
# The guard names the item next_work offers first among the open work (lib/next-item.sh), so an agent that believes
# everything waits is told which item does not. An agent that finds the named item cannot be worked says so on one
# closing line, "Not workable: <project>#<id> - <cause>": for an open item with a cause it is accepted, posted as a note
# on the item (where the owner sees it) and kept out of the named set for the session. Idling earns nothing: the
# release no longer reads tool calls. No state refuses the same stop more than K times in a row
# (CONTINUE_GUARD_STUCK_TURNS, default 3, at least 1); the next stop passes naming the item still believed workable.
# Any allow resets the run (allow() deletes the count). [CySec] CWE-636: every refusal below has an exit the agent can
# take by working, by reasoning or by the bound; a read the guard cannot make never refuses on its own.
K="${CONTINUE_GUARD_STUCK_TURNS:-3}"; case "$K" in ''|*[!0-9]*) K=3 ;; esac; [ "$K" -lt 1 ] && K=1
_cg_sid="$(printf '%s' "$INPUT" | jq -r '.session_id // "" | tostring' 2>/dev/null || true)"; _cg_sid="$(_cg_trim "$_cg_sid")"
DECL_FILE="$(_cg_session_record continue-guard-declared "${_cg_sid:-no-session}")"
_cg_declared="$(tr '\n' ' ' 2>/dev/null < "$DECL_FILE")"
_cg_projects="${_CG_SCOPE_PROJECTS:-${CONTINUE_GUARD_PROJECTS:-${CONTINUE_GUARD_PROJECT:-${STORY_GITLAB_PROJECT:-${KYKLOS_ISSUES_PROJECT:-}}}}}"
_cg_projects="$(printf '%s' "$_cg_projects" | tr ',' ' ')"; _cg_home="${_cg_projects%% *}"
# _cg_in_open <project#id> -> rc 0 when the item is in the open in-scope set (as "<project>#<id>" or, for the home
# project, a bare "<id>").
_cg_in_open() {
    local p="${1%%#*}" id="${1#*#}"
    case " $_open " in *" $1 "*) return 0 ;; esac
    [ "$p" = "$_cg_home" ] && case " $_open " in *" $id "*) return 0 ;; esac
    return 1
}
# _cg_name_next -> sets _CG_NEXT ("<project>#<id>"), _CG_NEXT_TITLE, or _CG_NEXT_WHY when no item can be named.
# [RiskMitigation RA-01] Merged-but-unproven work and open breaks are not left idle: the refused stop names the item
# next_work offers among the open work, so the agent starts it; a reader that cannot load or a bridge that cannot answer
# names no item and keeps today's bounded block, so the naming never wedges a session.
_cg_name_next() {
    local line rc=0
    _CG_NEXT=""; _CG_NEXT_TITLE=""; _CG_NEXT_WHY=""
    if ! command -v cg_next_item >/dev/null 2>&1; then _CG_NEXT_WHY="the next-item reader (hooks/lib/next-item.sh) did not load"; return 0; fi
    line="$(cg_next_item "$_open" "$_cg_declared" "$_cg_projects")" || rc=$?
    if [ "$rc" -eq 0 ] && [ -n "$line" ]; then _CG_NEXT="${line%%$'\t'*}"; _CG_NEXT_TITLE="${line#*$'\t'}"; return 0; fi
    if [ "$rc" -eq 1 ]; then _CG_NEXT_WHY="next_work offers none of the open items"; else _CG_NEXT_WHY="${NEXT_ITEM_WHY:-next_work could not be read}"; fi
    log "no next item named: ${_CG_NEXT_WHY}."
}
# R5: the closing message's "Not workable" lines. The marker is the catalog phrase not-workable-marker (every active
# language); the reference is "<project>#<id>", or "#<id>" for the home project; the cause is the rest of the line.
_cg_not_workable_lines() {
    local text marker
    text="$(_cg_last_assistant_text "$_trans" 2>/dev/null)" || return 0
    [ -n "$text" ] || return 0
    command -v kyklos_phrase_pattern >/dev/null 2>&1 || return 0
    marker="$(kyklos_phrase_pattern not-workable-marker 2>/dev/null)" || return 0
    printf '%s\n' "$text" | kyklos_phrase_normalize 2>/dev/null | LC_ALL=C awk -v marker="$marker" -v home="$_cg_home" '
        {
            line = $0
            # Markdown decoration an agent writes around the line: a bold marker, a reference in backticks or in a link.
            gsub(/[`*]/, "", line)
            while (match(line, /\[[^]]*\]\([^)]*\)/)) {
                label = substr(line, RSTART + 1, RLENGTH - 2); sub(/\]\(.*$/, "", label)
                line = substr(line, 1, RSTART - 1) label substr(line, RSTART + RLENGTH)
            }
            low = tolower(line)
            if (!match(low, "(" marker ")[[:space:]]*")) next
            rest = substr(line, RSTART + RLENGTH)
            if (!match(rest, /^([A-Za-z0-9_.\/-]+)?#[0-9]+/)) next
            ref = substr(rest, 1, RLENGTH); cause = substr(rest, RLENGTH + 1)
            sub(/^[^A-Za-z0-9#]+/, "", cause); sub(/[[:space:]]+$/, "", cause)
            if (length(cause) < 3 || cause == "<cause>" || cause ~ /^<cause>/) next
            if (substr(ref, 1, 1) == "#") ref = home ref
            printf "%s\t%s\n", ref, cause
        }'
}
_cg_post_declaration() {   # <project#id> <cause> -> rc 0 when the note was posted
    local p="${1%%#*}" id="${1#*#}" body reply rc=0
    command -v bridge_mcp_call >/dev/null 2>&1 || return 1
    body="Not workable: $1 — $2"$'\n\n'"(posted by the continue guard from the agent's closing message: the agent found this item cannot be worked now, so the guard stopped naming it for this session)"
    reply="$(bridge_mcp_call story_note "$(jq -cn --arg p "$p" --arg i "$id" --arg b "$body" '{project:$p, id:$i, body:$b}')" 15 2>/dev/null)" || rc=$?
    [ "$rc" -eq 0 ] && ! bridge_mcp_is_error "$reply"
}
_cg_declared_now=""; _cg_decl_unposted=""; _cg_decl_cause=""
while IFS=$'\t' read -r _nw_ref _nw_cause; do
    [ -n "$_nw_ref" ] || continue
    _cg_in_open "$_nw_ref" || { log "a 'Not workable' line names $_nw_ref, which is not open in-scope work: not accepted."; continue; }
    case " $_cg_declared " in *" $_nw_ref "*) continue ;; esac
    _cg_declared="$_cg_declared $_nw_ref"; _cg_declared_now="$_cg_declared_now $_nw_ref"; _cg_decl_cause="$_nw_cause"
    kyklos_count_record "$DECL_FILE" "$(printf '%s' "$_cg_declared" | tr -s ' ' '\n' | sed '/^$/d')" "continue-guard (not workable)"
    if _cg_post_declaration "$_nw_ref" "$_nw_cause"; then log "accepted 'Not workable: $_nw_ref' and posted it as a note on the item."
    else _cg_decl_unposted="$_cg_decl_unposted $_nw_ref"; log "accepted 'Not workable: $_nw_ref', but the note was not posted (the bridge or GitLab did not answer)."; fi
done < <(_cg_not_workable_lines)
# A declared item stays out of the work the guard refuses on for the rest of the session: the agent said why it cannot
# be worked, and that reason is on the item where the owner reads it. With every open item declared, the stop passes.
if [ -n "${_cg_declared// /}" ]; then
    _cg_left=""
    for _iss in $_open; do
        _ref="$_iss"; case "$_iss" in *'#'*) ;; *) _ref="${_cg_home}#${_iss}" ;; esac
        case " $_cg_declared " in *" $_ref "*) continue ;; esac
        _cg_left="$_cg_left $_iss"
    done
    if [ -z "${_cg_left// /}" ] && [ -z "$_cg_declared_now" ]; then
        allow "every open in-scope item [${_sig}] was found not workable by the agent this session, each with its reason posted on the item  -  allowing this stop."
    fi
    if [ -n "${_cg_left// /}" ]; then
        _open="$(printf '%s' "$_cg_left" | sed 's/^ *//')"
        _count="$(printf '%s\n' $_open | grep -c .)"
        _sig="$(printf '%s\n' $_open | sort | tr '\n' ' ' | sed 's/ *$//')"
    fi
fi
_cg_name_next
if [ -n "$_cg_declared_now" ] && [ -z "$_CG_NEXT" ]; then
    _nw_msg="the agent found${_cg_declared_now} not workable (${_cg_decl_cause}) and no other open item is named"
    [ -n "$_cg_decl_unposted" ] && _nw_msg="$_nw_msg; the note was not posted on${_cg_decl_unposted} (the bridge or GitLab did not answer)"
    allow "$_nw_msg  -  allowing this stop."
fi
_cnt="$(cat "$CNT_FILE" 2>/dev/null || echo 0)"; case "$_cnt" in ''|*[!0-9]*) _cnt=0 ;; esac
if [ "$_cnt" -ge "$K" ]; then
    _bound_msg="the stop was refused ${_cnt} times in a row (CONTINUE_GUARD_STUCK_TURNS=${K}), so this one passes"
    if [ -n "$_CG_NEXT" ]; then _bound_msg="$_bound_msg; the guard still finds ${_CG_NEXT} ${_CG_NEXT_TITLE} workable, and no reason was given why it is not"
    else _bound_msg="$_bound_msg; open in-scope work remains [${_sig}]"; fi
    allow "${_bound_msg}  -  allowing this stop. The owner sees the disagreement here."
fi
kyklos_count_record "$CNT_FILE" "$((_cnt + 1))" "continue-guard (refusal bound)"
_cnt=$((_cnt + 1))
# The repeat block is the short form only while the open set and the named item are both unchanged.
_prev="$(cat "$SIG_FILE" 2>/dev/null || echo)"
_sigrec="$_sig ${_CG_NEXT}"
kyklos_count_record "$SIG_FILE" "$_sigrec" "continue-guard (repeat block)"

# Bridge-health override (before forcing "keep rolling"): we only reach here with open work + no motivation, i.e.
# about to force continuation. If the bridge is DOWN, that takes precedence over the backlog - the agent must fix
# it or stop, never grind through unverifiable work.
if _cg_bridge_down; then
    emit_block "BLOCKED (continue-guard): the KyklosBridge MCP is NOT RESPONDING - the host-side bridge is DOWN (${_CG_BRIDGE_DETAIL}), so you CANNOT reliably build or run tests through it. Do NOT 'keep rolling' through bridge-dependent work and do NOT silently work around it. EITHER (a) get the bridge restarted on the host and verify it answers /api/status, OR (b) STOP and surface the down bridge to the user (a real question about the outage is a valid awaiting-user stop). There are ${_count} open item(s) [${_sig}], but a broken CORE TOOL takes precedence over the backlog. (opt out: KYKLOS_BRIDGE_HEALTH_CHECK=off)"
fi
# A slow bridge is reported apart from a down one: the work goes on, and the note names the times measured.
_cg_slow_note=""
if [ "$_CG_BRIDGE_STATE" = slow ]; then
    _cg_slow_note=" Note: the KyklosBridge is SLOW, not down: it ${_CG_BRIDGE_DETAIL} (a loaded machine delays the connection; the bridge itself answers quickly once connected)."
    log "the KyklosBridge is slow, not down: it ${_CG_BRIDGE_DETAIL}"
fi

# _cg_named_next_text -> the instruction of a block that names the next item (R1), with the one way to disagree (R5)
# and no other exit (R2): no Quiet Wait sentence, no live-wait note, no owner-blocker paragraph, no count (R3).
_cg_named_next_text() {
    printf 'Start %s %s now: next_work offers it first among your open work, it is open, not blocked and waits on no open item. If you find it cannot be worked, end your message with a line '"'"'Not workable: %s — <cause>'"'"'; the stop then passes and the line is posted on the item.' \
        "$_CG_NEXT" "$_CG_NEXT_TITLE" "$_CG_NEXT"
}

# (6) BLOCK the unmotivated stop.
# MESSAGE DIET: the full ~1.4k-char doctrine is emitted ONCE per work-set; while the set signature
# is UNCHANGED since the previous blocked stop (the agent already read the doctrine for exactly this set), the block
# repeats as a ONE-LINE reminder. The DECISION is identical (still a block) — only the verbosity shrinks. An allow
# or a release by the refusal bound deletes the signature file, so the next block after any reset is full again; an
# unreadable state file reads as a changed set (fail-verbose).
_prevwake="$(cat "$WAKE_SIG_FILE" 2>/dev/null || echo)"
printf '%s' "$_QW_STATE" > "$WAKE_SIG_FILE" 2>/dev/null || true
if [ -n "$_prev" ] && [ "$_sigrec" = "$_prev" ] && [ "$_QW_STATE" = "$_prevwake" ]; then
    _plural="s"; [ "$_count" = 1 ] && _plural=""
    _ns_short=""; [ -n "${_CG_NONSTORY:-}" ] && _ns_short=" (non-story to triage: ${_CG_NONSTORY})"
    # R6: the short form quotes a bare closing question too, with its route.
    [ -n "${_CG_BARE_QUESTION:-}" ] && _ns_short="${_ns_short} (your question \"${_CG_BARE_QUESTION}\" is on no asking note: post it with story ask <id>, or decide it yourself)"
    if [ -n "$_CG_NEXT" ]; then
        emit_block "BLOCKED (continue-guard): still ${_count} open in-scope work item${_plural} [${_sig}]${_ns_short}. $(_cg_named_next_text)${_cg_slow_note}"
    fi
    emit_block "BLOCKED (continue-guard): still ${_count} open in-scope work item${_plural} [${_sig}]${_ns_short} — the set is unchanged; keep working it (full doctrine in this set's first block).${_cg_slow_note}${_qw_note}"
fi
if [ "$_mode" = directive ]; then _why="a standing continue-directive (any open scope item is fair game  -  keep rolling)"; else _why="an in-progress story you started (story + status::doing) still open"; fi
_plural="s"; [ "$_count" = 1 ] && _plural=""
# a NON-STORY open issue is WORK TO TRIAGE, not to ignore — teach the four sanctioned paths.
_ns_hint=""
# R6: a closing question to the owner with no asking note is named, so the agent posts it or decides it, and never
# reads the owner's next words as an answer to a question the owner was never asked in the tracker.
if [ -n "${_CG_BARE_QUESTION:-}" ]; then
    _ns_hint=" Your message asks the owner \"${_CG_BARE_QUESTION}\" but no asking note on GitLab holds that question, so nothing waits on the owner: post it on its story with story ask <id> --file <file> --searched \"<what you looked at>\" (that blocks the story on it), or decide it yourself and say what you decided."
fi
if [ -n "${_CG_NONSTORY:-}" ]; then
    _ns_hint="${_ns_hint} NON-STORY issue(s) among them [${_CG_NONSTORY}]: an open issue with no story label is STILL work — TRIAGE each: adopt it into the lifecycle ('story adopt <iid> --type <t> --epic <E0N>', with '--kind analysis|documentation' for a lightweight research/docs item), ROUTE it to its owner ('agent-msg route <iid> --to <agent>'), PARK it (the parked label), or CLOSE it with a disposition label (wontfix/duplicate/invalid). Silence is not an option: an unlabeled issue never goes invisible again."
fi
if [ -n "$_CG_NEXT" ]; then
    emit_block "BLOCKED (continue-guard): you are trying to STOP with ${_count} open in-scope work item${_plural} [${_sig}] and ${_why}  -  nothing is awaited from the user. $(_cg_named_next_text)${_ns_hint}${_cg_slow_note}"
fi
emit_block "BLOCKED (continue-guard): you are trying to STOP with ${_count} open in-scope work item${_plural} [${_sig}] and ${_why}  -  nothing is awaited from the user.${_ns_hint} Do NOT pause: pick up the next scope item and keep working (choose it with the bridge's next_work tool: it orders the open work and names the next item). If you are waiting on CI, that is NOT a stop  -  work another open item. If NOTHING else is open and you truly must wait for that pipeline, ARM A WATCH that will notify you the moment it lands (the Monitor tool, or a backgrounded 'bash' until-loop that exits on the terminal status); while that watch is verifiably running, your stop then passes quietly (Quiet Wait)  -  there is NO external poller that re-invokes you on its own; nothing wakes you unless YOU arm it. The ONLY ways to stop are the two you cannot self-author: finish ALL scope work, or ASK the user a real question (awaiting-user). When what stops you is something only the person can do, end your final message with the owner-blocker question: a line '${ASK_OWNER_BLOCKER_MARKER:-Blocked on you:} <what only they can do, and why>' followed by the question ending in '?' (ask it on the story first: story ask <id> --file <file> --searched \"<what you looked at>\" posts the note and blocks the story on it; the line then links that note). There is no agent-touchable stop marker  -  no 'stop-ok', no 'continue-blocked'.${_cg_slow_note}${_qw_note}"
