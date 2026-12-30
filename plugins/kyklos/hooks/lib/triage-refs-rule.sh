#!/usr/bin/env bash
# triage-refs-rule.sh -- a new commit never cites a triage list. A triage list holds a release's findings until they are
# grouped by class; the fix for a finding goes to a story for its class (the open story that owns the class, or a new
# one), never to the list itself, so each list stays a small buffer and each class of problem is one story with its own
# spec, review and proof.
#   - A new commit whose `Refs:` trailers cite a triage item is refused, naming the item.
#   - A new commit on a story branch (`feature/story-<N>-...`, `hotfix/story-<N>-...`) whose number is a triage item is
#     refused the same way.
# Whether an item is a triage item is answered by the bridge alone (its read-only verb triage_item); this file keeps no
# copy of that rule. Judged only at commit time, on the agent's own new commit (the commit-message guard): no push, arm,
# settle or close reads it, so a commit already in a branch's history never stops that branch or its story.
# Default-on; KYKLOS_TRIAGE_REFS=off switches it off (an operator setting).
# Sourced; needs refs-footer.sh (refs_footer_cited, refs_footer_own_project) and git-cmd-detect.sh (story_num_from_branch).
_KYKLOS_LOAD_PROBLEM_TRIAGE_REFS_RULE=""
declare -F require_lib_into >/dev/null || . "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/require-lib.sh" 2>/dev/null   # sibling-load-ok: without it the next load fails and names require-lib.sh
# shellcheck source=refs-footer.sh
require_lib_into _KYKLOS_LOAD_PROBLEM_TRIAGE_REFS_RULE "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/refs-footer.sh" refs_footer_cited refs_footer_own_project 2>/dev/null || { REQUIRE_LIB_PROBLEM="${_KYKLOS_LOAD_PROBLEM_TRIAGE_REFS_RULE:-cannot load $(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/require-lib.sh: the file is missing or failed to load}"; return 1; }   # sibling-load-stops: the commit guard tests triage_refs_judgement and refuses a broken install

# The bridge verb that answers whether an item is a triage item, and its two answers.
TRIAGE_REFS_VERB="triage_item"
TRIAGE_REFS_ANSWER_YES="yes"
TRIAGE_REFS_ANSWER_NO="no"

# triage_refs_project REPO -> the story tracker's GitLab project of REPO (STORY_GITLAB_PROJECT), nothing when REPO's
# tracker is not GitLab: only a GitLab tracker holds triage lists, so the rule does not apply elsewhere.
triage_refs_project() {
    local cfg="$1/.claude/standards.env"
    command -v standards_env_value >/dev/null 2>&1 || . "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/standards-env.sh" 2>/dev/null   # sibling-load-ok: the next line returns when it did not load
    command -v standards_env_value >/dev/null 2>&1 || return 0
    [ "$(standards_env_value "$cfg" STORY_BACKEND)" = gitlab ] || return 0
    standards_env_value "$cfg" STORY_GITLAB_PROJECT
}

# triage_refs_answer PROJECT N -> "yes" when item N of PROJECT is a triage item, "no" when it is not (an item that does
# not exist included), "unknown: <why>" when the bridge cannot be asked or gives no such answer.
triage_refs_answer() {
    local project="$1" n="$2" reply text
    command -v bridge_mcp_call >/dev/null 2>&1 || . "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/bridge-mcp.sh" 2>/dev/null   # sibling-load-ok: the next line answers unknown when it did not load
    command -v bridge_mcp_call >/dev/null 2>&1 || { echo "unknown: the bridge client (hooks/lib/bridge-mcp.sh) is missing"; return 0; }
    reply="$(bridge_mcp_call "$TRIAGE_REFS_VERB" "$(jq -cn --arg i "$n" --arg p "$project" '{id:$i, project:$p}')" 15)" \
        || { echo "unknown: the bridge could not be reached"; return 0; }
    text="$(bridge_mcp_text "$reply" | tr -d '\r' | head -1)"
    if bridge_mcp_is_error "$reply"; then echo "unknown: the bridge refused $TRIAGE_REFS_VERB: $(printf '%s' "$text" | cut -c1-200)"; return 0; fi
    case "$text" in
        "$TRIAGE_REFS_ANSWER_YES") echo yes ;;
        "$TRIAGE_REFS_ANSWER_NO") echo no ;;
        *) echo "unknown: the bridge gave no $TRIAGE_REFS_VERB answer (update the bridge)" ;;
    esac
}

# triage_refs_judgement REPO BRANCH MESSAGE [command [FILETEXT]] -> one line: "refuse <text>" when the new commit cites a
# triage item or is made on a story branch whose number is one; "notice <text>" when the bridge could not answer for an
# item (the commit is not refused by this rule); nothing otherwise. MESSAGE and FILETEXT are read as in
# refs_rule_message_refusal (refs-rule.sh).
# [CySec] CWE-1188 (insecure default): the rule is on unless an operator switches it off by name. An item the bridge
# answers as a triage item is always refused; only an unanswered lookup lets the commit through, with a visible line
# (CWE-636 is weighed against stopping every commit of every agent during a bridge outage; the next commit asks again).
# [RiskMitigation RA-01] A wrong or missing lookup answer can neither stop every commit (an unanswered lookup passes
# with a visible line) nor let a triage list through (an answered one always refuses); the rule itself lives once, in
# the bridge.
triage_refs_judgement() {
    local repo="$1" branch="$2" msg="$3" mode="${4:-}" filetext="${5:-}" project own story items n answer refused="" unknown=""
    project="$(triage_refs_project "$repo")"
    [ -n "$project" ] || return 0
    own="$(refs_footer_own_project "$repo")"
    story="$(story_num_from_branch "$branch" | sed -E 's/^0*([0-9])/\1/')"
    # Only the tracker's own items: another project's item is not asked (the bridge answers for its served projects).
    items="$({ refs_footer_cited "$msg" "$own" "$mode"; [ -z "$filetext" ] || refs_footer_cited "$filetext" "$own"; [ -z "$story" ] || printf '%s\n' "$story"; } \
        | grep -E '^[0-9]+$' | sed -E 's/^0*([0-9])/\1/' | sort -un)"
    [ -n "$items" ] || return 0
    while read -r n; do
        [ -n "$n" ] || continue
        answer="$(triage_refs_answer "$project" "$n")"
        case "$answer" in
            yes) refused="$refused #$n" ;;
            no) ;;
            *) unknown="$unknown #$n (${answer#unknown: })" ;;
        esac
    done <<< "$items"
    if [ -n "$refused" ]; then
        local where="this commit cites${refused}"
        [ -n "$story" ] && printf '%s\n' "$refused" | grep -cw -- "#$story" >/dev/null && where="the branch '$branch' is named after #$story, and this commit cites${refused}"
        printf "refuse triage buffer: %s, a triage list (the release's buffer of findings waiting to be grouped by class). A commit never cites a triage list: the fix goes to a story for its class, the open story that owns the class (fold the finding into it) or a new story, committed on that story's branch (feature/story-<n>-<slug>) with Refs: #<n>. The list only records the finding.\n" "$where"
        return 0
    fi
    [ -z "$unknown" ] || printf "notice [kyklos] triage buffer: whether%s is a triage list could not be checked, so this commit is not refused by that rule; the next commit is checked again.\n" "$unknown"
    return 0
}
