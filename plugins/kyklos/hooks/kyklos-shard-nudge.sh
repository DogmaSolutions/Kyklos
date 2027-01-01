#!/usr/bin/env bash
# kyklos-shard-nudge.sh (Kyklos) - PreToolUse on Bash and on Edit|Write|MultiEdit. ADVISORY: it only informs and never
# blocks; the command or the edit always goes ahead.
#
# Why: a whole test suite started in one go can run for most of an hour, and when it reaches a time limit the tempting
# answer is a longer limit instead of shorter runs. The bridge's own test verbs already say, at every launch, how a run
# is scoped and what it costs. This hook says the same where the bridge is not involved: a raw `dotnet test` (or
# `dotnet vstest`) the agent starts from its shell, and an edit that adds such a run to a CI definition. Both get ONE
# line (never repeated within the same command or edit) naming:
#   * how the run is scoped: the whole solution or suite, a filter, or the named test project(s);
#   * that its cost is not known from the shell (the recorded durations live with the bridge, whose `run_tests` and
#     `get_coverage` state the estimate), so the line never waits on, or fails with, the bridge;
#   * the scoped route, the default way to test a change (`test_facts`, then `projects`);
#   * the one rule about a story's whole-suite run, word for word the bridge's (RunTimeLimit.StoryRunFitRule; a bridge
#     test reads this file and fails when the two texts drift apart).
#
# A mention of `dotnet test` (an echo or grep argument, a quoted string, a heredoc body) is not a run and stays silent
# (the shared detector lib/dotnet-cmd-detect.sh). A CI edit is judged by the test runs it ADDS: an edit that keeps,
# moves or removes them stays silent. Anything the hook cannot read (no jq, a payload that is not JSON) stays silent:
# an advisory never stops work.
#
# Default on, with no setting: one informative line, like the bridge's own launch reminder. Wired: PreToolUse, matchers
# Bash and Edit|Write|MultiEdit.
set +e -uo pipefail

_SN_HERE="${BASH_SOURCE[0]%/*}"; [ "$_SN_HERE" = "${BASH_SOURCE[0]}" ] && _SN_HERE=.   # no dirname: it works on a PATH without coreutils
# A broken install never turns this advice into a refusal: the prologue is armed in nudge mode, so a library that does
# not load lets the command through and says the check did not run (lib/guard-prologue.sh). The inline trap covers the
# prologue itself being missing or ending the shell.
_SN_BROKEN='[kyklos] broken kyklos install: the shard check cannot load lib/guard-prologue.sh, so it did not run its check. This command was let through UNCHECKED, because this check only advises; tell the owner. Repair: relaunch the container so the kyklos plugin is installed again.'
trap 'printf "{\"systemMessage\":\"%s\",\"hookSpecificOutput\":{\"hookEventName\":\"PreToolUse\",\"additionalContext\":\"%s\"}}" "$_SN_BROKEN" "$_SN_BROKEN"; exit 0' EXIT
. "$_SN_HERE/lib/guard-prologue.sh" 2>/dev/null && declare -F guard_arm guard_load guard_done guard_refuse >/dev/null \
  && guard_arm "the shard check" PreToolUse "" nudge || exit 0
command -v jq >/dev/null 2>&1 || guard_done
guard_load "$_SN_HERE/lib/dotnet-cmd-detect.sh" dotnet_cmd_strip dotnet_cmd_invokes || guard_refuse

# The one rule, verbatim from the bridge (RunTimeLimit.StoryRunFitRule). Kept on one line inside a quoted heredoc so
# its apostrophe and backticks stay literal and the bridge's drift test finds it word for word.
IFS= read -r -d '' SHARD_RULE <<'STORY_RUN_FIT_RULE'
a story's whole-suite run must fit the bridge's default time limit or run as declared test shards (CoverageShards in the committed run settings), a shard runs at most 10 to 15 minutes on the slowest runner, a raised time limit does not get around it, and the scoped route is the default: test_facts for the story names the test projects that reach its changed lines, and get_coverage with those `projects` measures them
STORY_RUN_FIT_RULE
SHARD_RULE="${SHARD_RULE%$'\n'}"

SCOPED_ROUTE='The scoped route is the default: `test_facts` names the test projects that reach the changed lines, and `run_tests` or `get_coverage` with those `projects` runs only them.'

# A test run on a line of a CI definition (a YAML script line, not a shell command): `dotnet test|vstest` as a word.
CI_RUN_PATTERN='(^|[^[:alnum:]_./-])dotnet[[:space:]]+(test|vstest)([[:space:]"'"'"';&|]|$)'

INPUT="$(cat 2>/dev/null || true)"
[ -n "$INPUT" ] || guard_done
TOOL="$(printf '%s' "$INPUT" | jq -r '.tool_name // empty' 2>/dev/null)" || guard_done

# answer <text>: the one informative line, as PreToolUse additional context; no decision is ever given.
answer() {
    jq -cn --arg c "$1" '{hookSpecificOutput:{hookEventName:"PreToolUse",additionalContext:$c}}'
    guard_done
}

# scope_of <stripped command>: the widest test run of the command, in words. Ranked whole suite > filter > projects,
# because a filtered run still builds and starts every test project.
scope_of() {
    local rank=0 text="" segment name
    while IFS= read -r segment; do
        printf '%s' "$segment" | grep -ciE '(^|[^[:alnum:]_./-])dotnet[[:space:]]+(test|vstest)([[:space:]]|$)' >/dev/null || continue
        if printf '%s' "$segment" | grep -cE '(^|[[:space:]])--filter([[:space:]=]|$)' >/dev/null; then
            [ "$rank" -lt 2 ] && { rank=2; text="with a filter (every test project is still built and started; \`projects\` builds and starts only the named ones)"; }
        elif name="$(printf '%s' "$segment" | grep -oE '[^[:space:]]+\.slnx?([[:space:]]|$)' | head -1 | tr -d '[:space:]')"; [ -n "$name" ]; then
            rank=3; text="the whole solution ($(basename "$name")), not sharded and not scoped"
        elif name="$(printf '%s' "$segment" | grep -oE '[^[:space:]]+\.((cs|fs|vb)proj|dll)([[:space:]]|$)' | head -1 | tr -d '[:space:]')"; [ -n "$name" ]; then
            [ "$rank" -lt 1 ] && { rank=1; text="scoped to the named test project(s) ($(basename "$name"))"; }
        else
            rank=3; text="the whole suite of its folder (no solution, project or filter named), not sharded and not scoped"
        fi
    done < <(printf '%s\n' "$1" | tr ';&|' '\n\n\n')
    printf '%s' "$text"
}

# ci_runs <text>: how many test runs the text of a CI definition starts (comment lines are not runs).
ci_runs() { printf '%s\n' "$1" | grep -vE '^[[:space:]]*#' | grep -cE "$CI_RUN_PATTERN"; }

# is_ci_definition <path>: GitLab CI files (and their includes), GitHub workflows, Azure Pipelines.
is_ci_definition() {
    case "$1" in
        *.gitlab-ci.yml|*.gitlab-ci.yaml|*/.gitlab/ci/*.yml|*/.gitlab/ci/*.yaml) return 0 ;;
        */.github/workflows/*.yml|*/.github/workflows/*.yaml) return 0 ;;
    esac
    case "$(basename "$1")" in
        .gitlab-ci.yml|.gitlab-ci.yaml|azure-pipelines*.yml|azure-pipelines*.yaml) return 0 ;;
    esac
    return 1
}

case "$TOOL" in
    Bash)
        CMD="$(printf '%s' "$INPUT" | jq -r '.tool_input.command // empty' 2>/dev/null)"
        [ -n "$CMD" ] || guard_done
        dotnet_cmd_invokes "$CMD" "test|vstest" || guard_done
        SCOPE="$(scope_of "$(dotnet_cmd_strip "$CMD")")"
        [ -n "$SCOPE" ] || guard_done
        answer "[kyklos] shard check: this \`dotnet test\` runs $SCOPE. Its cost is not known from the shell: the bridge's \`run_tests\` and \`get_coverage\` state the recorded estimate against the run limit. $SCOPED_ROUTE The rule: $SHARD_RULE. This line only informs; the command runs."
        ;;
    Edit|Write|MultiEdit)
        FILE="$(printf '%s' "$INPUT" | jq -r '.tool_input.file_path // empty' 2>/dev/null)"
        [ -n "$FILE" ] && is_ci_definition "$FILE" || guard_done
        case "$TOOL" in
            Edit)
                OLD="$(printf '%s' "$INPUT" | jq -r '.tool_input.old_string // empty' 2>/dev/null)"
                NEW="$(printf '%s' "$INPUT" | jq -r '.tool_input.new_string // empty' 2>/dev/null)" ;;
            MultiEdit)
                OLD="$(printf '%s' "$INPUT" | jq -r '[.tool_input.edits[]?.old_string // empty] | join("\n")' 2>/dev/null)"
                NEW="$(printf '%s' "$INPUT" | jq -r '[.tool_input.edits[]?.new_string // empty] | join("\n")' 2>/dev/null)" ;;
            *)
                OLD="$(cat -- "$FILE" 2>/dev/null || true)"
                NEW="$(printf '%s' "$INPUT" | jq -r '.tool_input.content // empty' 2>/dev/null)" ;;
        esac
        [ "$(ci_runs "$NEW")" -gt "$(ci_runs "$OLD")" ] || guard_done
        answer "[kyklos] shard check: this edit adds a \`dotnet test\` to the CI definition $(basename "$FILE"). A CI test job is a run like any other: split a long suite into short jobs, one job per shard, and never raise the job's time limit to fit it. $SCOPED_ROUTE The rule: $SHARD_RULE. This line only informs; the edit goes ahead."
        ;;
esac
guard_done
