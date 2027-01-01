#!/usr/bin/env bash
# kyklos-mutation-timing.sh (Kyklos) -- advisory only: tells an agent that starts a mutation run whether the run is
# required or due. Whether it is (including the suspension switch) is decided by mutation-due.sh (below); the policy
# itself is the mutation section of the managed policy and the measuring-test-coverage skill.
#
#   before (PreToolUse on Bash and on the bridge get_mutation): when an agent starts a mutation run (the bridge
#          get_mutation, or `dotnet stryker` / `dotnet-stryker` in Bash) that is not required (no security-sensitive
#          code changed: the run is optional), or whose last recorded run already measured exactly the branch's
#          current source, tell it so and why (hookSpecificOutput.additionalContext).
#          Also, for a Bash Stryker run that names no --mutation-level, says that development runs use the lowest
#          level (Basic). Silent when the run is due and names a level, or anything is uncertain. Never blocks.
#   after  (PostToolUse on Bash and on the bridge get_mutation / get_job_result): record what a SUCCESSFUL run
#          measured -- a Bash Stryker run whose output carries Stryker's final score line, or a bridge result with
#          kind=mutation and produced=true. A failed or not-produced run is never recorded.
#
# Due-ness is decided in ONE place: skills/measuring-test-coverage/mutation-due.sh. Default on; the only off
# switch is KYKLOS_MUTATION_TIMING=off. Any parse error -> silent exit 0 (an advisory must never stop work).
set +e -uo pipefail

_MT_HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# A broken install never turns this advice into a refusal: the prologue is armed in nudge mode, on the event of the
# call (see lib/guard-prologue.sh). The inline trap covers the prologue itself being missing or ending the shell.
_MT_EVENT='PreToolUse'; [ "${1:-}" = after ] && _MT_EVENT='PostToolUse'
_MT_BROKEN='[kyklos] broken kyklos install: the mutation timing check cannot load lib/guard-prologue.sh, so it did not run its check. This command was let through UNCHECKED, because this check only advises; tell the owner. Repair: relaunch the container so the kyklos plugin is installed again.'
trap 'printf "{\"systemMessage\":\"%s\",\"hookSpecificOutput\":{\"hookEventName\":\"%s\",\"additionalContext\":\"%s\"}}" "$_MT_BROKEN" "$_MT_EVENT" "$_MT_BROKEN"; exit 0' EXIT
. "$_MT_HERE/lib/guard-prologue.sh" 2>/dev/null && declare -F guard_arm guard_load guard_refuse guard_done >/dev/null \
  && guard_arm "the mutation timing check" "$_MT_EVENT" "" nudge || exit 0
# The control switch is a checked load: without it the opt-out cannot be read, so the advice is not given and the answer
# says the check did not run, instead of ignoring the opt-out in silence.
guard_load "$_MT_HERE/lib/control-switch.sh" kyklos_control_off || guard_refuse   # kyklos_control_off: the one control-switch reader
kyklos_control_off "${KYKLOS_MUTATION_TIMING:-}" 2>/dev/null && guard_done
command -v jq >/dev/null 2>&1 || guard_done

MODE="${1:-}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DUE="$HERE/../skills/measuring-test-coverage/mutation-due.sh"
[ -f "$DUE" ] || guard_done

INPUT="$(cat 2>/dev/null || true)"
[ -n "$INPUT" ] || guard_done

tool="$(printf '%s' "$INPUT" | jq -r '.tool_name // empty' 2>/dev/null || true)"
cwd="$(printf '%s' "$INPUT" | jq -r '.cwd // empty' 2>/dev/null || true)"
[ -n "$cwd" ] || cwd="${CLAUDE_PROJECT_DIR:-$PWD}"

# The directory a mutation run measures: for a Bash command that starts with `cd <dir> &&` / `cd <dir>;`, that dir
# (relative to cwd); otherwise cwd. For the bridge, the named `tree` when given, else the project root.
# The scope is the one project the run mutates: the bridge `filter`, or Stryker's --project / -p; empty when none.
run_dir=""
scope=""
case "$tool" in
    Bash)
        cmd="$(printf '%s' "$INPUT" | jq -r '.tool_input.command // empty' 2>/dev/null || true)"
        # A Stryker invocation at a command position (start, or after ; & | ( ), not a word inside a longer text.
        printf '%s' "$cmd" | grep -cE '(^|[;&|(]\s*)(dotnet\s+stryker|dotnet-stryker)(\s|$)' >/dev/null || guard_done
        run_dir="$cwd"
        _cd="$(printf '%s' "$cmd" | sed -nE 's/^\s*cd\s+([^;&| ]+)\s*(&&|;).*/\1/p' | head -1)"
        if [ -n "$_cd" ]; then
            case "$_cd" in /*) run_dir="$_cd" ;; *) run_dir="$cwd/$_cd" ;; esac
        fi
        scope="$(printf '%s' "$cmd" | sed -nE 's/.*\s(--project|-p)(\s+|=)([^;&| ]+).*/\3/p' | head -1)"
        ;;
    mcp__KyklosBridge__get_mutation|mcp__KyklosBridge__get_job_result)
        _tree="$(printf '%s' "$INPUT" | jq -r '.tool_input.tree // empty | tostring' 2>/dev/null || true)"
        run_dir="${_tree:-${CLAUDE_PROJECT_DIR:-$cwd}}"
        scope="$(printf '%s' "$INPUT" | jq -r '.tool_input.filter // empty | tostring' 2>/dev/null || true)"
        ;;
    *) guard_done ;;
esac
[ -d "$run_dir" ] || guard_done

case "$MODE" in
    before)
        # get_job_result is a collection, not a new run: never advise on it.
        [ "$tool" = "mcp__KyklosBridge__get_job_result" ] && guard_done
        msg=""
        verdict="$(bash "$DUE" check "$run_dir" "$scope" 2>/dev/null)"; rc=$?
        if [ "$rc" -eq 1 ]; then          # DUE (0) or error (2): no timing advice, the run proceeds
            case "$verdict" in
                "NOT REQUIRED:"*)
                    msg="[kyklos] Mutation run not required. ${verdict#NOT REQUIRED: } (Policy: the measuring-test-coverage skill.)" ;;
                *)
                    msg="[kyklos] Mutation run not due. ${verdict#NOT DUE: } (When a run is due: the measuring-test-coverage skill.)" ;;
            esac
        fi
        # A local Stryker run that names no level runs at Stryker's own default (Standard); development runs use the
        # lowest level unless a higher one is asked for (the bridge get_mutation already defaults to it).
        if [ "$tool" = "Bash" ] && ! printf '%s' "$cmd" | grep -cE '(\s)(--mutation-level|-l)(\s|=)' >/dev/null; then
            msg="${msg:+$msg }[kyklos] This Stryker run names no --mutation-level, so Stryker would use Standard. Development runs use the lowest level: add --mutation-level Basic (a bridge get_mutation run uses the bridge's KYKLOS_BRIDGE_MUTATION_LEVEL instead)."
        fi
        [ -n "$msg" ] || guard_done
        msg="$msg KYKLOS_MUTATION_TIMING=off silences this advice."
        jq -cn --arg c "$msg" '{hookSpecificOutput:{hookEventName:"PreToolUse",additionalContext:$c}}'
        guard_done
        ;;
    after)
        jobs_dir="${KYKLOS_STATE_DIR:-/tmp/kyklos-state}/mutation-ledger/jobs"
        # A bridge run that answers pending is collected later by get_job_result, whose input names only the job:
        # remember the run's tree and scope under its job id now, and use them when the result arrives.
        if [ "$tool" = "mcp__KyklosBridge__get_mutation" ]; then
            _job="$(printf '%s' "$INPUT" | grep -oE '\\?"jobId\\?"\s*:\s*\\?"[A-Za-z0-9]+' | grep -oE '[A-Za-z0-9]+$' | head -1)"
            if [ -n "$_job" ] && printf '%s' "$INPUT" | grep -cE '\\?"pending\\?"\s*:\s*true' >/dev/null; then
                mkdir -p "$jobs_dir" && printf '%s\n%s\n' "$run_dir" "$scope" > "$jobs_dir/$_job"
                guard_done
            fi
        elif [ "$tool" = "mcp__KyklosBridge__get_job_result" ]; then
            _job="$(printf '%s' "$INPUT" | jq -r '.tool_input.jobId // empty | tostring' 2>/dev/null || true)"
            case "$_job" in ''|*[!A-Za-z0-9]*) guard_done ;; esac   # an unknown or odd id: the run cannot be attributed
            [ -f "$jobs_dir/$_job" ] || guard_done                    # not a mutation run this hook saw start
            run_dir="$(sed -n 1p "$jobs_dir/$_job")"; scope="$(sed -n 2p "$jobs_dir/$_job")"
            printf '%s' "$INPUT" | grep -cE '\\?"pending\\?"\s*:\s*true' >/dev/null && guard_done   # still running: keep the note
            rm -f "$jobs_dir/$_job"
        fi
        ok=0
        case "$tool" in
            Bash)
                printf '%s' "$INPUT" | grep -ciE 'final mutation score is\s*[0-9]' >/dev/null && ok=1 ;;
            *)
                printf '%s' "$INPUT" | grep -cE '\\?"kind\\?"\s*:\s*\\?"mutation\\?"' \
 >/dev/null                    && printf '%s' "$INPUT" | grep -cE '\\?"produced\\?"\s*:\s*true' >/dev/null && ok=1 ;;
        esac
        [ "$ok" -eq 1 ] || guard_done
        bash "$DUE" record "$run_dir" "$scope" >/dev/null 2>&1 || true
        guard_done
        ;;
    *) guard_done ;;
esac
