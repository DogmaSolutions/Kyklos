#!/usr/bin/env bash
_KYKLOS_LOAD_PROBLEM_STORY_ADOPTION=""
# story-adoption.sh (Kyklos hook lib) - the SINGLE definition of "this GitLab issue is an ADOPTED story" for the shell side
# (the bridge's twin is StoryAdoption.cs; both state the same four parts, and each suite tests them).
#
# An issue WITHOUT the story label is neither adoptable nor adopted. An issue WITH it is adopted only when all four hold:
#   1+2. the words a person wrote are quoted verbatim and the description follows the story template: adoption writes
#        both (the metadata header, of which its Story-Type and Epic lines are judged; the original words under their heading);
#   3.   the labels are applied: type, kind, severity, phase, and status while the issue is open;
#   4.   it is attached to an epic: its milestone, open or closed, has a title that is an epic id (E and digits, then a
#        blank, a dash, a colon or the end - "E2E hardening" is no epic, the same rule as epic-records.jq).
# A story missing any of them is ADOPTABLE: `story adopt` completes it. The story label alone was never adoption: a user
# can create an issue with the label pre-applied, and every label-only check then waved it through.
declare -F require_lib_into >/dev/null || . "$(dirname "${BASH_SOURCE[0]}")/require-lib.sh" 2>/dev/null   # sibling-load-ok: without it the next load fails and names require-lib.sh
# shellcheck source=lib/json-answer.sh
require_lib_into _KYKLOS_LOAD_PROBLEM_STORY_ADOPTION "$(dirname "${BASH_SOURCE[0]}")/json-answer.sh" json_read json_test 2>/dev/null \
    || _KYKLOS_LOAD_PROBLEM_STORY_ADOPTION="${_KYKLOS_LOAD_PROBLEM_STORY_ADOPTION:-cannot load ${BASH_SOURCE[0]%/*}/require-lib.sh: the file is missing or failed to load}"  # json_test / json_read: an empty or cut answer is never valid

# story_issue_adoption_missing <issue-json> [story-label] -> prints what the story lacks to be adopted, one piece per line
# in the order of the rule (nothing when it is adopted). Exit 1 when the issue carries no story label (it is no story at
# all, so nothing is printed), else 0. Pure (no I/O beyond jq on its argument).
story_issue_adoption_missing() {
    local json="$1" label="${2:-story}"
    # the story label is matched as the bridge's label codec matches it: trimmed, any letter case
    # bounded: a label name (GitLab caps a label at 255 characters)
    printf '%s' "$json" | json_test 'any((.labels // [])[]; type == "string" and (gsub("^\\s+|\\s+$"; "") | ascii_downcase) == ($L | ascii_downcase))' --arg L "$label" || return 1
    # [no-fail-open] An answer the rule cannot read is never taken for an adopted story: it lacks what cannot be read.
    printf '%s' "$json" | jq -r -L "$(dirname "${BASH_SOURCE[0]}")" -f "$(dirname "${BASH_SOURCE[0]}")/story-adoption-missing.jq" 2>/dev/null \
        || printf 'a readable issue (its labels, description and milestone could not be read)\n'
}

# story_issue_is_adopted <issue-json> [story-label] -> exit 0 iff the issue carries the story label AND all four parts of
# the adoption (story_issue_adoption_missing prints nothing). The adoption test the story backend, and through it the
# branch guard and the story tool, use.
story_issue_is_adopted() {
    local missing
    missing="$(story_issue_adoption_missing "$@")" || return 1
    [ -z "$missing" ]
}

# story_rule_unread <file> -> rc 5 (the story tool's install exit), after saying which of its own rule files it cannot
# read: a broken install, never an answer. Every story reader that loads a rule file refuses through it, so no caller
# takes a missing file for "nothing found" and writes on. [CySec] CWE-703: a broken install never rewrites a story.
story_rule_unread() {
    printf '[story] the story tool cannot read its rule file %s (a broken install), so nothing was written; reinstall or repin the kyklos plugin\n' "$1" >&2
    return 5
}

# story_issue_vocabulary <issue-json> <jq-expression> -> the expression evaluated with the codec vocabulary
# (story-adoption-vocabulary.jq) on the issue: the one way adoption reads the issue's type and status. rc 5 when the
# vocabulary file cannot be read (story_rule_unread), so adoption never reads a broken install as an issue without a type,
# a status or a header.
story_issue_vocabulary() {
    local here; here="$(dirname "${BASH_SOURCE[0]}")"
    [ -r "$here/story-adoption-vocabulary.jq" ] || { story_rule_unread story-adoption-vocabulary.jq; return; }
    printf '%s' "$1" | jq -r -L "$here" "include \"story-adoption-vocabulary\"; $2" 2>/dev/null
}

# A sibling this library loads did not load: the functions above are still defined (a guard that loads this file bare
# keeps its fallbacks), and the loader is told which file is missing (require_lib quotes REQUIRE_LIB_PROBLEM).
if [ -n "$_KYKLOS_LOAD_PROBLEM_STORY_ADOPTION" ]; then
    # shellcheck disable=SC2034  # read by the loader (lib/require-lib.sh), which quotes it in its refusal
    REQUIRE_LIB_PROBLEM="$_KYKLOS_LOAD_PROBLEM_STORY_ADOPTION"
    return 1
fi
