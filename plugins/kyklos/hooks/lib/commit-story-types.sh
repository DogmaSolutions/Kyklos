#!/usr/bin/env bash
# commit-story-types.sh -- the ONE rule for which commits need an in-progress story, read by every gate that decides
# it: the start guard (kyklos-story-start-guard.sh, on the agent's commit command) and the git commit gate
# (git/pre-commit-story-gate.sh, at the commit-msg stage). Only feature-scale work needs a story: a subject of
# Conventional Commits type feat, fix, refactor or perf (an optional scope, an optional '!' for a breaking change).
# Every other subject (docs, style, test, build, ci, chore, revert, a merge) records or tends work and needs none.
# Source it; it defines:
#   commit_subject_needs_story <subject>     -> rc 0 when the subject needs a story, rc 1 when it does not
#   commit_message_subject <message-file>    -> the subject of a commit message file (its first line that is neither
#                                               blank nor a comment); rc 1 and nothing printed when unreadable
# shell options: inherited from the caller (a sourced-only library).

# The subject shape of a feature-scale commit. One copy, never re-declared by a caller.
COMMIT_STORY_SUBJECT_ERE='^(feat|fix|refactor|perf)(\([a-zA-Z0-9_.-]+\))?!?: '

commit_subject_needs_story() {
    printf '%s\n' "$1" | grep -cE -- "$COMMIT_STORY_SUBJECT_ERE" >/dev/null
}

commit_message_subject() {
    local file="$1"
    [ -n "$file" ] && [ -r "$file" ] || return 1
    awk '/^[[:space:]]*$/ || /^#/ { next } { print; found = 1; exit } END { exit found ? 0 : 1 }' "$file"
}
