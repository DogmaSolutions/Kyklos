#!/usr/bin/env bash
# owner-block-check.sh -- the ONE check, shared by the story-ask guard and the continue guard, that a story the agent's
# closing message says waits on the owner is really blocked on the owner. Source it; it defines functions only.
#
#   owner_block_pending <closing message> [<more text holding note links>]
#       -> one line per story that the closing message asks the owner about, or names in the owner-blocker form
#          ("Blocked on you: ... ?"), and that is NOT blocked on the user: "<iid>TAB<project>TAB<note link or empty>".
#          Which stories a message names is read by the one question reader (story-ask-detect.pl). A story is blocked on
#          the user when it carries the status::blocked-on-user label AND its header records the asking note as its
#          blocker: a "Blocked-On:" bullet "user since <yyyy-MM-dd>: <link to a note on that same story>", the record the
#          bridge writes for `story block <id> --kind user --on <note link>`. The note link printed with a story is the
#          first link to a note on it in the given texts (empty when none is there).
#          rc 0 always; a caller judges the printed list.
#   owner_block_command <iid> <note link or empty>
#       -> the exact block command for one story.
#
# NEVER A WEDGE: a story is not listed, and one stderr line names it and why, when its status cannot be read (no project
# is known, no bridge, the bridge or the tracker did not answer, the answer is not an issue); when it still has an open
# task that can be worked (open-tasks.pl: a closing task such as proof, close, merge, release or review does not count);
# when it is already blocked on something else (status::blocked-on-issue, -on-external, ...), whose blocker a block on
# the user would overwrite; when its description has no task section the check recognises; when an unqualified "story N"
# is not confirmed by the bridge (story_get) as a story of the session's project; or when the overall read time (40
# seconds, OWNER_BLOCK_BUDGET_SECONDS) is spent, for the stories not yet read. An item that is closed or is not a story
# (a coordination issue) is not listed either.
#
# The status is read through the bridge's read verb coordination_show (lib/coordination-read.sh), never with a
# container token: a session without a bridge cannot tell, and the stop passes.
#
# Project: the project path the message names with the item, else the session's home project, STORY_GITLAB_PROJECT,
# then CONTINUE_GUARD_PROJECT, then KYKLOS_ISSUES_PROJECT.

[ -n "${_OWNER_BLOCK_CHECK_LOADED:-}" ] && return 0
_OWNER_BLOCK_CHECK_LOADED=1
_OWNER_BLOCK_HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=coordination-read.sh
. "$_OWNER_BLOCK_HERE/coordination-read.sh"

# The label of a story blocked on the user, as the bridge's block verb sets it.
readonly OWNER_BLOCK_STATUS_LABEL="status::blocked-on-user"

_owner_block_note() { printf '[kyklos] owner-block check: %s\n' "$1" >&2; }

owner_block_home_project() { printf '%s' "${STORY_GITLAB_PROJECT:-${CONTINUE_GUARD_PROJECT:-${KYKLOS_ISSUES_PROJECT:-}}}"; }

owner_block_command() {
    printf 'story block %s --kind user --on %s --reason $'"'"'<what blocks it>\\nsearched: <what you looked at>'"'" "$1" "${2:-<the note link story ask printed>}"
}

# _owner_block_link <iid> <text> -> the first link to a note on issue <iid> in the text.
_owner_block_link() {
    printf '%s' "$2" | grep -oE "https?://[^[:space:]\"'<>()]+/-/issues/$1#note_[0-9]+" 2>/dev/null | head -n 1
}

# _owner_block_judge <iid> <project> [<qualified>] -> prints "pending", "blocked", "skip" or "letthrough"; a let-through also names
# the story and why on stderr.
_owner_block_judge() {
    local iid="$1" proj="$2" qualified="${3:-}" out rc labels desc state task kind other
    if [ -z "$proj" ]; then
        _owner_block_note "story $iid: no project is known (STORY_GITLAB_PROJECT), so whether it is blocked on you cannot be read; this stop is let through."
        printf 'letthrough'; return 0
    fi
    out="$(coordination_read coordination_show "$(jq -cn --arg p "$proj" --arg i "$iid" '{project:$p, iid:$i}')" 2>/dev/null)"; rc=$?
    if [ "$rc" != 0 ]; then
        _owner_block_note "story $iid: its status could not be read ($(coordination_read_reason)); whether it is blocked on you is not checked and this stop is let through."
        printf 'letthrough'; return 0
    fi
    if ! printf '%s' "$out" | json_test '(type == "object") and ((.labels // null) | type == "array")'; then
        _owner_block_note "story $iid: the tracker's answer is not an issue; whether it is blocked on you is not checked and this stop is let through."
        printf 'letthrough'; return 0
    fi
    labels="$(printf '%s' "$out" | json_read '(.labels | join(","))')"
    state="$(printf '%s' "$out" | json_read '(.state // "")')"
    case ",$labels," in *,story,*) : ;; *) printf 'skip'; return 0 ;; esac
    [ "$state" = closed ] && { printf 'skip'; return 0; }
    desc="$(printf '%s' "$out" | json_read '(.description // "")')"
    case ",$labels," in
        *",$OWNER_BLOCK_STATUS_LABEL,"*)
            if printf '%s\n' "$desc" | tr -d '\r' | grep -Ec "^[[:space:]]*[-*][[:space:]]+\*\*Blocked-On:\*\*[[:space:]]*user since [0-9]{4}-[0-9]{2}-[0-9]{2}: https?://[^[:space:]]+/-/issues/$iid#note_[0-9]+" >/dev/null; then
                printf 'blocked'; return 0
            fi ;;
    esac
    other="$(printf '%s' "$labels" | tr ',' '\n' | grep -E '^status::blocked-on-' | grep -vxF "$OWNER_BLOCK_STATUS_LABEL" | head -n 1)"
    case "$other" in
        status::blocked-on-*)
            _owner_block_note "story $iid is already blocked on something else ($other); blocking it on you would overwrite its real blocker, so this stop is let through."
            printf 'letthrough'; return 0 ;;
    esac
    task="$(printf '%s' "$desc" | perl "$_OWNER_BLOCK_HERE/open-tasks.pl" 2>/dev/null)"
    if [ "$task" = UNRECOGNISED ]; then
        _owner_block_note "story $iid: its description has no task section this check recognises (a heading such as \"Tasks\" or \"To do\"), so whether any work can still be done is not known and this stop is let through."
        printf 'letthrough'; return 0
    fi
    if [ -n "$task" ]; then
        _owner_block_note "story $iid is not blocked on you, but it still has an open task that can be worked (\"$task\"); this stop is let through. Work that task, or mark it as blocked and, when no open task can be worked, block the story: $(owner_block_command "$iid" "")"
        printf 'letthrough'; return 0
    fi
    if [ -z "$qualified" ]; then
        # An unqualified "story N" is read in the session's own project; the bridge says whether item N there is a story.
        kind="$(coordination_read story_get "$(jq -cn --arg i "$iid" --arg p "$proj" '{id:$i, project:$p}')" 2>/dev/null)"; rc=$?
        kind="$(printf '%s' "$kind" | tr -d '\r' | head -n 1)"
        if [ "$rc" != 0 ] || [ "${kind##*|}" != story ]; then
            _owner_block_note "story $iid: the bridge does not confirm that item $iid of project $proj is a story (it may name an item of another project), so whether it is blocked on you is not checked and this stop is let through."
            printf 'letthrough'; return 0
        fi
    fi
    printf 'pending'
}

owner_block_pending() {
    local closing="${1:-}" links="${1:-}
${2:-}" detected iid qp proj verdict home started="$SECONDS" budget="${OWNER_BLOCK_BUDGET_SECONDS:-40}" skipped=""
    [ -n "$closing" ] || return 0
    command -v jq >/dev/null 2>&1 && command -v perl >/dev/null 2>&1 || { _owner_block_note "jq or perl is missing; not checked."; return 0; }
    detected="$(printf '%s' "$closing" | perl "$_OWNER_BLOCK_HERE/story-ask-detect.pl" 2>/dev/null)" || { _owner_block_note "the question reader failed; not checked."; return 0; }
    home="$(owner_block_home_project)"
    while IFS=$'\t' read -r iid qp; do
        [[ "$iid" =~ ^[0-9]+$ ]] || continue
        if [ $((SECONDS - started)) -ge "$budget" ]; then skipped="$skipped $iid"; continue; fi
        proj="${qp:-$home}"
        verdict="$(_owner_block_judge "$iid" "$proj" "$qp")"
        [ "$verdict" = pending ] && printf '%s\t%s\t%s\n' "$iid" "$proj" "$(_owner_block_link "$iid" "$links")"
    done < <(printf '%s\n' "$detected" | awk '$1 == "ask" { print $2 "\t" $3 }' | sort -u)
    [ -z "$skipped" ] || _owner_block_note "the reads took longer than ${budget} seconds in all; story${skipped} not judged and this stop is let through for them."
    return 0
}
