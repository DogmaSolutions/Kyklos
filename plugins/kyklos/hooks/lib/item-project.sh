#!/usr/bin/env bash
# item-project.sh - the project of a repository, as the bridge's one repository resolver answers it. A thin call: the
# facts come from the one collector (repo-facts.sh), the decision from the bridge verb project_resolve; nothing here
# decides which project a repository is.
#
#   item_project_of <dir> [<project hint>]
#       rc 0: prints the canonical numeric GitLab id of the served project the repository at <dir> belongs to
#       rc 1: the bridge answered a code instead (PROJECT-REQUIRED, PROJECT-NOT-SERVED, PROJECT-AMBIGUOUS, ...): prints
#             its message
#       rc 2: no bridge could be asked (none configured, unreachable, or one without the project_resolve verb): prints why
#   The origin address decides; the repository's own STORY_GITLAB_PROJECT goes as the declared hint, and <project hint>
#   (a name, id or path the caller was given) as the project hint, which must agree with the origin.
#
#   item_story_project_of <dir> [served]
#       as item_project_of, for the project that holds the stories of the work in <dir>. The repository is resolved
#       first: its own project when the bridge serves its stories. Only when it does not (a companion's nested source,
#       whose project serves only pipelines; or, without "served", a repository the bridge does not serve at all,
#       PROJECT-NOT-SERVED) does it fall back to the session's bound story project (item_bound_story_project), else the one
#       story project the bridge serves (a bridge serving several then answers PROJECT-REQUIRED). With "served", a
#       repository the bridge does not serve keeps the bridge's answer (rc 1), never the session's project.
#
# [CySec] Prevents CWE-639 "Authorization Bypass Through User-Controlled Key": the project of an item is the bridge's
# answer for the item's own repository. Only the STORY project of a repository whose stories the bridge does not keep
# (a companion's nested source) falls back to the session's bound story project; a one-shot override stays scoped to the
# one repository it was set for, so that fallback never lets an override of one repository pass another's arm.

_IP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
_KYKLOS_LOAD_PROBLEM_ITEM_PROJECT=""
declare -F require_lib_into >/dev/null || . "$_IP_DIR/require-lib.sh" 2>/dev/null   # sibling-load-ok: without it the next load fails and names require-lib.sh
# shellcheck source=/dev/null
require_lib_into _KYKLOS_LOAD_PROBLEM_ITEM_PROJECT "$_IP_DIR/repo-facts.sh" repo_facts 2>/dev/null \
    || _KYKLOS_LOAD_PROBLEM_ITEM_PROJECT="${_KYKLOS_LOAD_PROBLEM_ITEM_PROJECT:-cannot load $_IP_DIR/require-lib.sh: the file is missing or failed to load}"
# shellcheck source=/dev/null
if ! command -v bridge_mcp_call >/dev/null 2>&1; then
    require_lib_into _KYKLOS_LOAD_PROBLEM_ITEM_PROJECT "$_IP_DIR/bridge-mcp.sh" bridge_mcp_call bridge_mcp_is_error bridge_mcp_text 2>/dev/null \
        || _KYKLOS_LOAD_PROBLEM_ITEM_PROJECT="${_KYKLOS_LOAD_PROBLEM_ITEM_PROJECT:-cannot load $_IP_DIR/require-lib.sh: the file is missing or failed to load}"
fi

# _ip_limit -> the seconds one bridge read of a lookup may take: 30, or what is left of the one budget a caller set for its
# whole lookup (ITEM_LOOKUP_DEADLINE, in epoch seconds), so a lookup of several reads never takes 30 seconds per read;
# 0 once that budget is spent, and the read is then not made (the caller's "cannot be told" answer).
_ip_limit() {
    local left
    case "${ITEM_LOOKUP_DEADLINE:-}" in ''|*[!0-9]*) printf 30; return 0 ;; esac
    left=$(( ITEM_LOOKUP_DEADLINE - $(date +%s) ))
    [ "$left" -gt 0 ] || left=0
    [ "$left" -lt 30 ] || left=30
    printf '%s' "$left"
}

# _ip_ask <what> <arguments json> -> the project_resolve answer's JSON text (rc 0), or why not (rc 1: a refusal, rc 2:
# no bridge could be asked).
_ip_ask() {
    local what="$1" args="$2" reply rc=0 text limit
    limit="$(_ip_limit)"
    [ "$limit" -gt 0 ] || { printf 'the time for this lookup ran out before the bridge could be asked which project %s is' "$what"; return 2; }
    reply="$(bridge_mcp_call project_resolve "$args" "$limit")" || rc=$?
    if [ "$rc" -ne 0 ]; then printf 'the bridge could not be asked which project %s is (bridge client rc %s)' "$what" "$rc"; return 2; fi
    text="$(bridge_mcp_text "$reply")"
    if bridge_mcp_is_error "$reply"; then
        case "$text" in
            *"unknown tool"*) printf 'the bridge has no project_resolve verb (update the bridge)'; return 2 ;;
        esac
        printf 'the bridge refused to resolve the project of %s: %s' "$what" "$(printf '%s' "$text" | tr '\n' ' ' | cut -c1-300)"; return 1
    fi
    # An answer that names neither a project nor a code is no answer: the bridge could not say.
    [ -n "$(printf '%s' "$text" | jq -r 'objects | (.code // .project.id // empty) | tostring' 2>/dev/null)" ] \
        || { printf 'the bridge'"'"'s answer about the project of %s could not be read' "$what"; return 2; }
    printf '%s' "$text"
}

# _ip_id <answer json> [stories] -> the answer's project id (rc 0), or its message (rc 1); with "stories", a project the
# bridge does not serve for stories is rc 3.
_ip_id() {
    local text="$1" want="${2:-}" id code stories
    id="$(printf '%s' "$text" | jq -r '.project.id // empty' 2>/dev/null)"
    code="$(printf '%s' "$text" | jq -r '.code // empty' 2>/dev/null)"
    stories="$(printf '%s' "$text" | jq -r '.project.stories // false' 2>/dev/null)"
    case "$id" in
        ''|*[!0-9]*) ;;
        *) if [ -z "$code" ]; then
               if [ "$want" = stories ] && [ "$stories" != true ]; then return 3; fi
               printf '%s' "$id"; return 0
           fi ;;
    esac
    printf '%s' "$(printf '%s' "$text" | jq -r '.message // "the bridge named no project"' 2>/dev/null | tr '\n' ' ' | cut -c1-300)"
    return 1
}

# _ip_args <dir> <hint> -> the repository question of <dir>: purpose item, its origin, its declared project, the hint.
_ip_args() {
    local facts origin declared
    facts="$(repo_facts "$1")" || return 1
    origin="$(printf '%s' "$facts" | jq -r '.[0].origin // ""')"
    declared="$(printf '%s' "$facts" | jq -r '.[0].declared // ""')"
    # bounded: a remote address and a project path or id (each a path, under PATH_MAX, 4096 bytes)
    jq -cn --arg r "$origin" --arg d "$declared" --arg p "${2:-}" \
        '{purpose:"item"} + (if $r == "" then {} else {repository:$r} end) + (if $d == "" then {} else {declared:$d} end) + (if $p == "" then {} else {project:$p} end)'
}

item_project_of() {
    local dir="${1:-.}" hint="${2:-}" args text rc=0
    args="$(_ip_args "$dir" "$hint")" || { printf 'the repository facts of %s could not be read' "$dir"; return 2; }
    text="$(_ip_ask "$dir" "$args")" || { rc=$?; printf '%s' "$text"; return "$rc"; }
    _ip_id "$text"
}

# item_bound_story_project -> the story project the session names itself: the bound one (KYKLOS_PROOF_PROJECT), else the
# tracker project its stories are issues of (STORY_GITLAB_PROJECT); a numeric id, leading zeros dropped; nothing when neither
# is set. The one rule for a token check and for the story project of a companion's nested source repository.
item_bound_story_project() {
    local p="${_PTG_PROJECT:-${KYKLOS_PROOF_PROJECT:-}}"
    case "$p" in ''|*[!0-9]*) p="" ;; esac
    if [ -z "$p" ]; then
        case "${STORY_GITLAB_PROJECT:-}" in ''|*[!0-9]*) ;; *) p="$STORY_GITLAB_PROJECT" ;; esac
    fi
    [ -n "$p" ] || return 0
    printf '%s' "$p" | sed -E 's/^0+([0-9])/\1/'
}

item_story_project_of() {
    local dir="${1:-.}" only_served="${2:-}" args text rc=0 out
    args="$(_ip_args "$dir" "")" || { printf 'the repository facts of %s could not be read' "$dir"; return 2; }
    text="$(_ip_ask "$dir" "$args")" || { rc=$?; printf '%s' "$text"; return "$rc"; }
    out="$(_ip_id "$text" stories)"; rc=$?
    # A repository whose project serves no stories, or is not served at all (a companion's nested source repository: its
    # project is not the story project), has the session's story project.
    local notserved=0
    [ "$(printf '%s' "$text" | jq -r '.code // empty' 2>/dev/null)" = PROJECT-NOT-SERVED ] && [ "$only_served" != served ] && notserved=1
    [ "$rc" -eq 3 ] || [ "$notserved" = 1 ] || { printf '%s' "$out"; return "$rc"; }
    local bound; bound="$(item_bound_story_project)"
    if [ -n "$bound" ]; then printf '%s' "$bound"; return 0; fi
    # Nothing is bound: the story project is the bridge's only one.
    text="$(_ip_ask "the stories of $dir" '{"purpose":"item"}')" || { rc=$?; printf '%s' "$text"; return "$rc"; }
    out="$(_ip_id "$text" stories)"; rc=$?
    [ "$rc" -ne 3 ] || { printf 'the bridge answered a project that serves no stories for the stories of %s' "$dir"; return 1; }
    printf '%s' "$out"; return "$rc"
}

# item_session_story_project [<setting>] -> the session's own story project: the bound one (item_bound_story_project),
# else <setting> (a STORY_GITLAB_PROJECT value the caller read before its own settings replaced it), else the
# STORY_GITLAB_PROJECT of the session's settings file, else of the environment; nothing when none names a numeric id.
item_session_story_project() {
    local setting="${1:-}"
    if [ -z "$setting" ]; then
        command -v standards_env_value >/dev/null 2>&1 || . "$_IP_DIR/standards-env.sh" 2>/dev/null
        command -v standards_env_value >/dev/null 2>&1 \
            && setting="$(standards_env_value "${CLAUDE_PROJECT_DIR:-}/.claude/standards.env" STORY_GITLAB_PROJECT 2>/dev/null)"
    fi
    [ -n "$setting" ] || setting="${STORY_GITLAB_PROJECT:-}"
    # bounded: a project id or path (GitLab caps a project path at 255 characters per part)
    STORY_GITLAB_PROJECT="$setting" item_bound_story_project
}

# The label that marks an issue as a story: the story tool's own setting (STORY_GITLAB_LABEL, default "story", read the same
# way by skills/ssdlc-story/lib/story-backend-gitlab.sh), the label the bridge also reads a story by.
ITEM_STORY_LABEL="${STORY_GITLAB_LABEL:-story}"

# _ip_story_status <project> <story> -> what GitLab says of issue <story> of <project>, read through the bridge's
# story_read verb: "story" (the issue is there and carries the story label), "other" (the issue is there but is no story:
# GitLab answers 200 for any issue), 404 (GitLab has no such issue there) or another refusal code; nothing when it cannot
# be told (no bridge, no answer, an answer that cannot be read, a 200 whose label list cannot be read, or the lookup's
# time budget spent: _ip_limit).
# [CySec] Prevents CWE-639 "Authorization Bypass Through User-Controlled Key": an issue that merely shares the story's
# number is never taken for the story; an answer that does not show the labels tells nothing.
_ip_story_status() {
    local limit; limit="$(_ip_limit)"
    [ "$limit" -gt 0 ] || return 0
    # bounded: a project id or path and an issue number (GitLab caps a project path at 255 characters per part)
    coordination_read story_read "$(jq -cn --arg p "$1" --arg i "$2" '{project:$p, resource:"issue", iid:$i}')" "$limit" 2>/dev/null \
        | jq -r --arg l "$ITEM_STORY_LABEL" 'objects | (.status | tostring) as $s
            | if ($s | test("^[0-9]{3}$") | not) then empty
              elif $s != "200" then $s
              elif (.body.labels | type) != "array" then empty
              elif (.body.labels | index($l)) then "story" else "other" end' 2>/dev/null || true
}

# item_story_home_of <dir> <repository project> <story> [<session setting>] -> the project that holds story <story> of work
# in the repository at <dir>, whose story project the bridge named <repository project> (item_story_project_of). A
# workspace may keep its stories in its own project while the work happens in a repository cloned inside it, whose
# project holds none of them. A project holds the story when GitLab has issue <story> there carrying the story label
# (_ip_story_status): an issue of the same number that is no story (a bug report in the clone's project) does not.
#   rc 0: prints <repository project> unless <dir> lies inside the session's workspace (CLAUDE_PROJECT_DIR), GitLab
#         answers that <repository project> has no story <story> (no such issue, or an issue that is no story), and the
#         session's story project (item_session_story_project) has it: then that project. When the repository's
#         project cannot be asked, it is printed too: the answer before this lookup existed.
#   rc 1: prints why, naming each project and what it answered: <story> is a story of neither project, or of none when
#         the session names no other story project.
#   rc 2: prints why: the repository's project has no such story and the session's could not be asked.
# The reads share the caller's time budget (ITEM_LOOKUP_DEADLINE, see _ip_limit).
# [CySec] Prevents CWE-639 "Authorization Bypass Through User-Controlled Key": the repository's own project is asked
# first and wins whenever it holds the story; the session's is used only for a repository inside the session's own
# workspace (never another project's worktree, whose story numbers are not the session's), after GitLab answered that
# the repository's has no such story and confirmed the story in the session's. An unanswerable lookup never moves the
# question.
item_story_home_of() {
    local dir="$1" repo_project="$2" story="$3" session status why own here repo_has
    own="$(cd "${CLAUDE_PROJECT_DIR:-/nonexistent-session-project}" 2>/dev/null && pwd -P)"
    here="$(cd "$dir" 2>/dev/null && pwd -P)"
    case "$here/" in
        "${own:-/nonexistent-session-project}"/*) ;;
        *) printf '%s' "$repo_project"; return 0 ;;
    esac
    command -v coordination_read >/dev/null 2>&1 || . "$_IP_DIR/coordination-read.sh"
    status="$(_ip_story_status "$repo_project" "$story")"
    case "$status" in
        404) repo_has="no issue $story" ;;
        other) repo_has="an issue $story that is no story (it carries no $ITEM_STORY_LABEL label)" ;;
        *) printf '%s' "$repo_project"; return 0 ;;
    esac
    session="$(item_session_story_project "${4:-}")"
    if [ -z "$session" ] || [ "$session" = "$repo_project" ]; then
        printf 'story %s is no story of project %s, the repository'"'"'s project (it has %s), and the session names no other story project' "$story" "$repo_project" "$repo_has"
        return 1
    fi
    status="$(_ip_story_status "$session" "$story")"
    case "$status" in
        story) printf '%s' "$session"; return 0 ;;
        404|other)
            local session_has="no issue $story"
            [ "$status" = 404 ] || session_has="an issue $story that is no story (it carries no $ITEM_STORY_LABEL label)"
            printf 'story %s is a story neither of project %s (the repository'"'"'s project, which has %s) nor of project %s (the session'"'"'s story project, which has %s)' \
                "$story" "$repo_project" "$repo_has" "$session" "$session_has"
            return 1 ;;
    esac
    if [ -n "$status" ]; then why="GitLab answered $status"
    elif [ "$(_ip_limit)" -eq 0 ]; then why="the time for this lookup ran out"
    else why="$(coordination_read_reason)"; [ -n "$why" ] || why="its answer did not show the issue's labels"; fi
    printf 'story %s is no story of project %s (the repository'"'"'s project, which has %s), and whether it is one of project %s, the session'"'"'s story project, could not be told (%s)' \
        "$story" "$repo_project" "$repo_has" "$session" "$why"
    return 2
}

# item_trunk_names_of <dir> -> the trunk branch names of the repository at <dir>, one per line, as the bridge names them
# from GitLab (project_resolve with trunk): the integration trunk (develop when GitLab has it) first, then the default
# branch when it differs (rc 0); rc 1 / rc 2 as item_project_of, printing why, and the caller keeps its own rule. Kept per
# repository for the life of the process, so the several reads of one command ask once.
# [CySec] Prevents CWE-345 "Insufficient Verification of Data Authenticity": the trunk is GitLab's, read through the
# bridge, never a local ref such as origin/HEAD that a local command can point anywhere.
item_trunk_names_of() {
    local dir="${1:-.}" args text names rc=0 key
    key="$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null || printf '%s' "$dir")"
    if [ "${_IP_TRUNK_KEY:-}" = "$key" ]; then printf '%s' "$_IP_TRUNK_NAMES"; return "$_IP_TRUNK_RC"; fi
    args="$(_ip_args "$dir" "")" || { printf 'the repository facts of %s could not be read' "$dir"; return 2; }
    args="$(printf '%s' "$args" | jq -c '. + {trunk:true}')"
    text="$(_ip_ask "$dir" "$args")" || rc=$?
    if [ "$rc" -eq 0 ]; then
        names="$(printf '%s' "$text" | jq -r '.trunk.branch // empty, .trunk.default_branch // empty' 2>/dev/null | awk 'NF && !seen[$0]++')"
        # [CySec] Prevents CWE-88 "Argument Injection": only plain branch names reach a git ref.
        case "$names" in
            ''|-*|*$'\n'-*|*..*|*[!A-Za-z0-9._/$'\n'-]*) text="the bridge named no usable trunk for $dir"; rc=1 ;;
            *) text="$names" ;;
        esac
    fi
    _IP_TRUNK_KEY="$key"; _IP_TRUNK_NAMES="$text"; _IP_TRUNK_RC="$rc"
    printf '%s' "$text"; return "$rc"
}

# item_trunk_refs_of <dir> -> the remote-tracking refs (refs/remotes/origin/<name>) of the trunks the bridge names for the
# repository at <dir> (item_trunk_names_of) that the clone holds, integration trunk first, one per line (rc 0); rc 1 / 2
# as item_trunk_names_of, and the caller keeps its own rule. A named trunk the clone does not hold yet is left out.
item_trunk_refs_of() {
    local dir="${1:-.}" names n rc=0
    names="$(item_trunk_names_of "$dir")" || { rc=$?; printf '%s' "$names"; return "$rc"; }
    while IFS= read -r n; do
        [ -n "$n" ] || continue
        git -C "$dir" show-ref --verify --quiet "refs/remotes/origin/$n" && printf 'refs/remotes/origin/%s\n' "$n"
    done <<< "$names"
    return 0
}

if [ "${BASH_SOURCE[0]:-$0}" = "$0" ]; then
    # Run as a command on a broken install: say so and stop before doing anything; the library's own answer below
    # (return 1 to its loader) cannot end a script run with bash.
    if [ -n "$_KYKLOS_LOAD_PROBLEM_ITEM_PROJECT" ]; then
        echo "item-project: a broken install: $_KYKLOS_LOAD_PROBLEM_ITEM_PROJECT. Nothing was done; reinstall or repin the kyklos plugin." >&2
        exit 9
    fi
    item_project_of "$@"
fi

# A sibling this library loads did not load: the functions above are still defined (a guard that loads this file bare
# keeps its fallbacks), and the loader is told which file is missing (require_lib quotes REQUIRE_LIB_PROBLEM).
if [ -n "$_KYKLOS_LOAD_PROBLEM_ITEM_PROJECT" ]; then
    # shellcheck disable=SC2034  # read by the loader (lib/require-lib.sh), which quotes it in its refusal
    REQUIRE_LIB_PROBLEM="$_KYKLOS_LOAD_PROBLEM_ITEM_PROJECT"
    return 1
fi
