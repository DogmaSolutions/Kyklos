#!/usr/bin/env bash
# kyklos-quiet-push.sh (Kyklos) - PreToolUse on Bash. A push starts CI only when it is meant to prove the branch.
#
# Why: every push of a story branch starts its full pipeline, and most pushes are not the one that proves the branch
# (a backup, a review fix, a merge of the trunk). Those pushes fill the shared runners with pipelines nobody reads.
# GitLab's push option `ci.skip` saves the work without a pipeline; the push that arms the merge request, or a later
# `ci_pipeline_trigger` through the bridge, starts the one pipeline that proves the branch.
#
# What it does, for each `git push` in the command (read by the shared push reader, lib/push-refspec.sh):
#   * a push that carries both `ci.skip` and `merge_request.merge_when_pipeline_succeeds` (or `merge_request.auto_merge`)
#     is REFUSED, naming the push to run instead: GitLab would arm a merge request that waits for a pipeline that never
#     starts. This is the hook's only refusal, and the opt-out below never turns it off.
#   * a push of a story branch (feature/story-<N>-... or hotfix/story-<N>-...) that carries neither `ci.skip` nor the
#     arming option gets ONE informative line naming both forms. The push always goes on. The line is shown once per
#     branch per session (a record under KYKLOS_STATE_DIR); KYKLOS_CI_SKIP_HINT=off turns the line off.
#   * when the bridge's `test_facts` for the branch's story names changed lines only CI can measure (its line starting
#     with CI_ONLY_PREFIX below), the line asks for a push WITH CI instead and never suggests `ci.skip`. The bridge is
#     asked through its read-only `bridge` command under a short time limit; no answer in time, no command, or an answer
#     without that line leaves the plain line.
#
# It never stops a push on its own failure: no jq, an input that is not JSON, a push reader that does not load, options
# the reader cannot see (a variable, a config include) and a record that cannot be written all let the push go on (the
# last one shows the line again). A wedged reminder would cost more than the pipelines it saves.
# Wired: PreToolUse, matcher Bash.
# [RiskMitigation RA-02] The hint fails open: anything the hook cannot read or run lets the push go on.
command -v jq >/dev/null 2>&1 || exit 0
set +e -uo pipefail

_QP_HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# A push reader that does not load leaves the push alone (the refusal below is a convenience: GitLab itself would only
# arm a request that never merges, and the bridge says so when the arm is asked for).
. "$_QP_HERE/lib/push-refspec.sh" 2>/dev/null || exit 0
declare -F push_option_values_all >/dev/null && declare -F push_reader_sees_push >/dev/null || exit 0
. "$_QP_HERE/lib/control-switch.sh" 2>/dev/null || exit 0

INPUT="$(cat 2>/dev/null || true)"
[ -n "$INPUT" ] || exit 0
TOOL="$(printf '%s' "$INPUT" | jq -r '.tool_name // empty' 2>/dev/null)" || exit 0
[ "$TOOL" = Bash ] || exit 0
CMD="$(printf '%s' "$INPUT" | jq -r '.tool_input.command // empty' 2>/dev/null)"
[ -n "$CMD" ] || exit 0
push_reader_sees_push "$CMD" || exit 0

SKIP_RE='^ci\.skip$'
ARM_RE='^merge_request\.(merge_when_pipeline_succeeds|auto_merge)$'

# One record per push: "<skip> <arm> <unknown>", each 0 or 1.
PUSHES="$(push_option_values_all "$CMD" | awk -v skip="$SKIP_RE" -v arm="$ARM_RE" '
    function flush() { if (open) print s, a, u }
    /^@@push$/ { flush(); open = 1; s = 0; a = 0; u = 0; next }
    /^\?/ { u = 1; next }
    $0 ~ skip { s = 1 } $0 ~ arm { a = 1 }
    END { flush() }')"
[ -n "$PUSHES" ] || exit 0

# [RiskMitigation RA-01] ci.skip with arming would arm a request whose pipeline never starts: refused, naming the fix.
if printf '%s\n' "$PUSHES" | grep -cx '1 1 0' >/dev/null; then
    jq -cn --arg r "Push refused: it carries both -o ci.skip and -o merge_request.merge_when_pipeline_succeeds, so GitLab would arm a merge request that waits for a pipeline that never starts. To prove and merge the branch, push without ci.skip: -o merge_request.create -o merge_request.merge_when_pipeline_succeeds. To only save the work, keep -o ci.skip and drop the arming option; start the proving pipeline later with the bridge's ci_pipeline_trigger, then arm with mr_auto_merge." \
        '{decision:"block",reason:$r}'
    exit 0
fi

# The hint: only when no push of the command already chose (ci.skip or arming) and every option could be read.
printf '%s\n' "$PUSHES" | grep -cvx '0 0 0' >/dev/null && exit 0
declare -F kyklos_control_off >/dev/null && kyklos_control_off "${KYKLOS_CI_SKIP_HINT:-}" && exit 0
push_is_delete "$CMD" && exit 0
push_sends_every_branch "$CMD" && exit 0
push_positional_unknown "$CMD" && exit 0

BRANCH="$(push_refspec_dest "$CMD")"
if [ -z "$BRANCH" ] || [ "$BRANCH" = HEAD ]; then
    CWD="$(printf '%s' "$INPUT" | jq -r '.cwd // empty' 2>/dev/null)"
    DIR="$(git_target_repo_dir "$CMD" "$CWD" "${CLAUDE_PROJECT_DIR:-$CWD}" push 2>/dev/null)"
    [ -n "$DIR" ] && [ "$DIR" != __UNDECIDABLE__ ] || exit 0
    BRANCH="$(timeout 5 git -C "$DIR" symbolic-ref --short -q HEAD 2>/dev/null)"
fi
[ -n "$(story_num_from_branch "$BRANCH")" ] || exit 0

STORY="$(story_num_from_branch "$BRANCH")"

# Once per branch per session, for each of the two lines. A record that cannot be read or written shows the line again,
# never refuses.
SESSION="$(printf '%s' "$INPUT" | jq -r '.session_id // empty' 2>/dev/null)"
RECORD_DIR="${KYKLOS_STATE_DIR:-/tmp/kyklos-state}/quiet-push"
RECORD="$RECORD_DIR/$(printf '%s__%s' "${SESSION:-no-session}" "$BRANCH" | tr -c 'A-Za-z0-9._-' '_')"
[ -e "$RECORD.skip" ] && [ -e "$RECORD.ci" ] && exit 0

# The bridge's answer, read by the opening words of its line (the bridge's TestFactsHost.CiOnlyPrefix; a bridge test
# checks this text). A slow, missing or silent bridge leaves CI_ONLY empty: the plain line.
CI_ONLY_PREFIX='CI-only lines: '
CI_ONLY=""
if command -v bridge >/dev/null 2>&1; then
    # [RiskMitigation RA-02] The bridge gets 3 seconds; a slow or absent bridge leaves the plain hint, never a wait.
    FACTS="$(timeout -k 1 3 bridge test_facts "$(jq -cn --arg s "$STORY" '{story:$s}')" 2>/dev/null)"
    CI_ONLY="$(printf '%s\n' "$FACTS" | awk -v p="$CI_ONLY_PREFIX" 'index($0, p) == 1 { n = substr($0, length(p) + 1); sub(/ .*/, "", n); if (n ~ /^[0-9]+$/ && n > 0) { print n; exit } }')"
fi

if [ -n "$CI_ONLY" ]; then
    [ -e "$RECORD.ci" ] && exit 0
    mkdir -p "$RECORD_DIR" 2>/dev/null && : > "$RECORD.ci" 2>/dev/null
    jq -cn --arg c "[kyklos] quiet push: this push should run CI: $CI_ONLY changed lines only CI can measure, and the story's proof waits on them. Push $BRANCH with CI (the push that arms its merge request: -o merge_request.create -o merge_request.merge_when_pipeline_succeeds), or start the pipeline on its head with the bridge's ci_pipeline_trigger. Shown once per branch per session; KYKLOS_CI_SKIP_HINT=off turns this line off. This line only informs; the push goes on." \
        '{hookSpecificOutput:{hookEventName:"PreToolUse",additionalContext:$c}}'
    exit 0
fi

[ -e "$RECORD.skip" ] && exit 0
mkdir -p "$RECORD_DIR" 2>/dev/null && : > "$RECORD.skip" 2>/dev/null

jq -cn --arg c "[kyklos] quiet push: this push of $BRANCH starts a full CI pipeline. A push that only saves work (a backup, a review fix, a merge of the trunk) should carry -o ci.skip. The push that proves and merges the branch runs the one pipeline: -o merge_request.create -o merge_request.merge_when_pipeline_succeeds, or later the bridge's ci_pipeline_trigger. Shown once per branch per session; KYKLOS_CI_SKIP_HINT=off turns this line off. This line only informs; the push goes on." \
    '{hookSpecificOutput:{hookEventName:"PreToolUse",additionalContext:$c}}'
exit 0
