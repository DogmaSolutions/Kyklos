#!/usr/bin/env bash
# owner-block-check.sh -- the ONE check, shared by the story-ask guard and the continue guard, that an item the agent's
# closing message says waits on the owner is really blocked on the owner. Source it; it defines functions only.
#
#   owner_block_items <closing message>
#       -> one line per item the closing message asks the owner about, or names in the owner-blocker form
#          ("Blocked on you: ... ?"): "<iid>TAB<project path or empty>". Which items a message names is read by the one
#          question reader (story-ask-detect.pl). An item is resolved in ITS OWN project: a "<group>/<project>#<n>"
#          reference names it, and so does a link in the message to that issue or to a note on it
#          (".../<group>/<project>/-/issues/<n>", ".../-/work_items/<n>" or "...#note_<m>"). An unqualified number (empty project) means the
#          session's own project and nothing else.
#   owner_block_judge <closing message> [<more text holding note links>] [<strict 0|1>]
#       -> one line per named item:
#            "refuse TAB <iid> TAB <project> TAB <note link or empty> TAB <cause>"   the stop must not be accepted
#            "blocked TAB <iid> TAB <project> TAB <asking note link> TAB <project id> TAB <project path>"
#            "skip TAB <iid> TAB <project>"                                           (only when strict is 0)
#          An item is blocked on the user when it carries the status::blocked-on-user label AND its header records the
#          asking note as its blocker: a "Blocked-On:" bullet "user since <yyyy-MM-dd>: <link to a note on that same
#          item>", the record the bridge writes for `story block <id> --kind user --on <note link>`. The note link of a
#          refusal is the first link to a note on that item in the given texts (empty when none is there).
#          Strict (the continue guard and the ask-user guard, which accept an owner-blocker stop or question): every
#          named item must be blocked on the user; a closed item is refused; an open issue that is not a story (a wait
#          with no story) counts as blocked only when it carries the asking note: its user block records one, or the
#          closing text links a note on that issue in its own project. Not strict (the story-ask guard, which judges
#          any question): a closed item and a non-story are skipped, so a question on a coordination issue stays
#          allowed once its note is posted.
#          The iid "?" in a refusal names no item: the whole check could not run (no jq or perl, the reader failed).
#          rc 0 always; a caller judges the lines.
#   owner_block_pending <closing message> [<more text holding note links>] [<strict 0|1>]
#       -> the refusals only, as "<iid>TAB<project>TAB<note link or empty>TAB<cause>".
#   owner_block_fresh_reads <transcript> <blocked lines> <home project>
#       -> one line per blocked item: "<iid>TAB<project>TAB<state>TAB<newest other note id or 0>", state one of
#          "read" (the turn that ends holds a story_read issue_notes answer showing the item's asking note), "ticked" (that read shows a ticked box,
#          "- [x]", in the asking note) or "none" (no such read). See the function for what counts as a read.
#   owner_claim_verify <text>
#       -> rc 0 when the text says nothing waits on the owner, or every such claim holds; rc 1 with OWNER_CLAIM_REFUSAL
#          naming each cause and the owner's live blocked items with their links. See the function.
#   owner_block_live_list [<project>]
#       -> "<iid>TAB<asking note link>TAB<title>" per open item blocked on the user now.
#   owner_block_command <iid> <note link or empty> [<project>]
#       -> the exact block command for one story (with its project when it is not the session's own).
#
# FAIL CLOSED: every doubt refuses the stop and names its cause, never lets it through: no project is known; the status
# cannot be read (no bridge, the bridge or the tracker did not answer, the answer is not an issue); the item still has an
# open task that can be worked (open-tasks.pl: a closing task such as proof, close, merge, release or review does not
# count); it is already blocked on something else (status::blocked-on-issue, -on-external, ...); its description has no
# task section the check recognises; an unqualified number is not confirmed by the bridge (story_get) as a story of the
# session's project (it may name an item of another project, which the message must then name with its project path or
# a link); or the overall read time (40 seconds, OWNER_BLOCK_BUDGET_SECONDS) is spent, for the items not yet read.
# [CySec] CWE-636 (Not Failing Securely): an owner-blocker stop that cannot be verified is never accepted.
#
# The status is read through the bridge's read verb coordination_show (lib/coordination-read.sh), never with a
# container token.
#
# Project: the project the message names with the item (a path or a link), else the session's home project,
# STORY_GITLAB_PROJECT, then CONTINUE_GUARD_PROJECT, then KYKLOS_ISSUES_PROJECT.

[ -n "${_OWNER_BLOCK_CHECK_LOADED:-}" ] && return 0
_OWNER_BLOCK_CHECK_LOADED=1
# The folder is cut from the path with shell builtins only, so the check loads its libraries even where the tools it
# then needs are missing (it refuses by name in that case, never loads half).
_OWNER_BLOCK_HERE="${BASH_SOURCE[0]%/*}"; [ "$_OWNER_BLOCK_HERE" = "${BASH_SOURCE[0]}" ] && _OWNER_BLOCK_HERE=.
_OWNER_BLOCK_HERE="$(cd "$_OWNER_BLOCK_HERE" && pwd)"
# shellcheck source=coordination-read.sh
. "$_OWNER_BLOCK_HERE/coordination-read.sh"
# The path words of an issue's web link (KYKLOS_RULE_ISSUE_LINK_WORDS: every form GitLab serves) come from the one
# rulebook; a missing rulebook stops the caller by name, so the check never reads links with a stale copy.
# shellcheck source=rulebook.sh
. "$_OWNER_BLOCK_HERE/rulebook.sh" || return 2
# The one reader of the session record: one unreadable line is skipped, never the end of the read, and a missing reader
# stops the caller by name (the record would otherwise read as holding nothing).
# shellcheck source=session-record.sh
. "$_OWNER_BLOCK_HERE/session-record.sh" || return 2

# The label of a story blocked on the user, as the bridge's block verb sets it (the rulebook's story grammar).
readonly OWNER_BLOCK_STATUS_LABEL="$KYKLOS_RULE_BLOCKED_ON_USER_LABEL"

# _owner_block_note_link <item number, or a pattern for it> -> the pattern (grep -E, jq) of a link to a note on it.
_owner_block_note_link() { printf 'https?://[^[:space:]]+/-/(%s)/%s#note_[0-9]+' "$KYKLOS_RULE_ISSUE_LINK_WORDS" "$1"; }

# The pattern of the header bullet of an item blocked on the user, up to the link of its asking note.
readonly _OWNER_BLOCK_RECORD="${KYKLOS_RULE_BLOCKED_ON_BULLET}[[:space:]]*user ${KYKLOS_RULE_BLOCKED_SINCE}"

_owner_block_note() { printf '[kyklos] owner-block check: %s\n' "$1" >&2; }

owner_block_home_project() { printf '%s' "${STORY_GITLAB_PROJECT:-${CONTINUE_GUARD_PROJECT:-${KYKLOS_ISSUES_PROJECT:-}}}"; }

# _owner_block_budget -> the overall read time in whole seconds (OWNER_BLOCK_BUDGET_SECONDS; 40 when unset or not a
# number).
_owner_block_budget() {
    case "${OWNER_BLOCK_BUDGET_SECONDS:-}" in ''|*[!0-9]*) printf '40' ;; *) printf '%s' "$OWNER_BLOCK_BUDGET_SECONDS" ;; esac
}

# _owner_block_clock_ms -> the time in milliseconds the read budget is measured on: the shell's EPOCHREALTIME (bash 5),
# so the first read, made a few milliseconds after the clock is taken, is never counted as a whole second spent; where
# the shell has no EPOCHREALTIME, SECONDS in whole seconds, as before.
_owner_block_clock_ms() { _owner_block_ms_of "${EPOCHREALTIME:-}"; }

# _owner_block_ms_of <EPOCHREALTIME text or empty> -> milliseconds: the text kept to its digits (its separator follows
# the locale, a dot or a comma; six decimals), or SECONDS times 1000 when the text is empty.
_owner_block_ms_of() {
    local now="${1//[!0-9]/}"
    if [ -n "$now" ]; then printf '%s' "$((10#$now / 1000))"; else printf '%s' "$((SECONDS * 1000))"; fi
}

owner_block_command() {
    local prefix=""
    [ -n "${3:-}" ] && [ "${3:-}" != "$(owner_block_home_project)" ] && prefix="STORY_GITLAB_PROJECT=$3 "
    printf '%sstory block %s --kind user --on %s --reason $'"'"'<what blocks it>\\nsearched: <what you looked at>'"'" "$prefix" "$1" "${2:-<the note link story ask printed>}"
}

# _owner_block_link <iid> <text> -> the first link to a note on issue <iid> in the text.
_owner_block_link() {
    printf '%s' "$2" | grep -oE "https?://[^[:space:]\"'<>()]+/-/($KYKLOS_RULE_ISSUE_LINK_WORDS)/$1#note_[0-9]+" 2>/dev/null | head -n 1
}

# owner_block_items <closing message> -> "<iid>TAB<project path or empty>" per named item (see the header).
owner_block_items() { _owner_block_items_of ask "${1:-}"; }

# _owner_block_items_of <kind> <closing message> -> the items the question reader prints as "<kind> <iid> [<project>]"
# lines (ask: the items a question asks about; claim: the items an owner-waiting claim names), each resolved in its own
# project as owner_block_items describes.
_owner_block_items_of() {
    local kind="$1" closing="${2:-}" detected links iid qp paths p
    detected="$(printf '%s' "$closing" | perl "$_OWNER_BLOCK_HERE/story-ask-detect.pl" 2>/dev/null)" || return 1
    # Every issue link in the message (to the issue or to one of its notes) names that issue's project.
    links="$(printf '%s' "$closing" | perl -e 'my $w = shift; while (<STDIN>) { while (m{https?://[^/\s]+/(\S+?)/-/(?:$w)/(\d+)}g) { print(($2 + 0) . "\t$1\n"); } }' "$KYKLOS_RULE_ISSUE_LINK_WORDS" 2>/dev/null | sort -u)"
    while IFS=$'\t' read -r iid qp; do
        [[ "$iid" =~ ^[0-9]+$ ]] || continue
        if [ -n "$qp" ]; then printf '%s\t%s\n' "$iid" "$qp"; continue; fi
        paths="$(printf '%s\n' "$links" | awk -F'\t' -v i="$iid" '$1 == i && $2 != "" { print $2 }')"
        if [ -z "$paths" ]; then printf '%s\t\n' "$iid"; continue; fi
        while IFS= read -r p; do [ -n "$p" ] && printf '%s\t%s\n' "$iid" "$p"; done <<<"$paths"
    done < <(printf '%s\n' "$detected" | awk -v k="$kind" '$1 == k { print $2 "\t" $3 }') | sort -u
    return 0
}

# _owner_block_judge <iid> <project> <qualified> <strict> [<note link the message gives>] -> one verdict line (see
# owner_block_judge), without the link of a refusal (the caller adds it).
_owner_block_judge() {
    local iid="$1" proj="$2" qualified="$3" strict="$4" given="${5:-}" out rc labels desc state task kind other note pid ppath gpath
    if [ -z "$proj" ]; then
        printf 'refuse\t%s\t\t\tno project is known for it (STORY_GITLAB_PROJECT is not set), so whether it is blocked on you cannot be read\n' "$iid"; return 0
    fi
    out="$(coordination_read coordination_show "$(jq -cn --arg p "$proj" --arg i "$iid" '{project:$p, iid:$i}')" 2>/dev/null)"; rc=$?
    if [ "$rc" != 0 ]; then
        printf 'refuse\t%s\t%s\t\tits status could not be read in project %s (%s)\n' "$iid" "$proj" "$proj" "$(coordination_read_reason | tr '\t\n' '  ')"; return 0
    fi
    if ! printf '%s' "$out" | json_test '(type == "object") and ((.labels // null) | type == "array")'; then
        printf 'refuse\t%s\t%s\t\tthe tracker answer for item %s of project %s is not an issue\n' "$iid" "$proj" "$iid" "$proj"; return 0
    fi
    labels="$(printf '%s' "$out" | json_read '(.labels | join(","))')"
    state="$(printf '%s' "$out" | json_read '(.state // "")')"
    pid="$(printf '%s' "$out" | json_read '(.project_id // "" | tostring)')"
    # An item a link named that turns out to be in the session's own project is named as the session's own.
    [ -n "$pid" ] && [ "$pid" = "$(owner_block_home_project)" ] && proj="$pid"
    desc="$(printf '%s' "$out" | json_read '(.description // "")')"
    ppath="$(printf '%s' "$out" | json_read '((.references.full // "") | sub("#[0-9]+$"; "")) as $r | if $r != "" then $r else ((.web_url // "") | capture("^https?://[^/]+/(?<p>.+)/-/(?:" + $w + ")/") | .p) // "" end' --arg w "$KYKLOS_RULE_ISSUE_LINK_WORDS")"
    note="$(printf '%s\n' "$desc" | tr -d '\r' | grep -E "$_OWNER_BLOCK_RECORD$(_owner_block_note_link "$iid")" | head -n 1 \
        | grep -oE "$(_owner_block_note_link "$iid")")"
    case ",$labels," in
        *,story,*) : ;;
        *)
            if [ "$strict" = 1 ]; then
                # An open issue that is not a story (a wait on something with no story, such as a host only the owner can
                # start) is accepted when it carries the asking note: its user block records one, or the message links a
                # note on that very issue in its own project. The re-read and the window then apply to that note.
                if [ "$state" = closed ]; then
                    printf 'refuse\t%s\t%s\t\titem %s of project %s is closed, so nothing on it waits on you\n' "$iid" "$proj" "$iid" "$proj"; return 0
                fi
                case ",$labels," in *",$OWNER_BLOCK_STATUS_LABEL,"*) [ -n "$note" ] && { printf 'blocked\t%s\t%s\t%s\t%s\t%s\n' "$iid" "$proj" "$note" "$pid" "$ppath"; return 0; } ;; esac
                gpath="$(printf '%s' "$given" | sed -nE "s#^https?://[^/]+/(.+)/-/($KYKLOS_RULE_ISSUE_LINK_WORDS)/[0-9]+\\#note_[0-9]+\$#\\1#p")"
                if [ -n "$gpath" ] && { [ "${gpath,,}" = "${proj,,}" ] || { [ -n "$ppath" ] && [ "${gpath,,}" = "${ppath,,}" ]; }; }; then
                    printf 'blocked\t%s\t%s\t%s\t%s\t%s\n' "$iid" "$proj" "$given" "$pid" "$ppath"; return 0
                fi
                printf 'refuse\t%s\t%s\t\titem %s of project %s is not a story and the message links no asking note on it; an issue that is not a story is accepted only with a link to its asking note (.../-/issues/%s#note_<n>, or .../-/work_items/%s#note_<n> as current GitLab versions print it) in its own project (if you mean an item of another project, name it with its project path or link its note)\n' "$iid" "$proj" "$iid" "$proj" "$iid" "$iid"; return 0
            fi
            printf 'skip\t%s\t%s\n' "$iid" "$proj"; return 0 ;;
    esac
    if [ "$state" = closed ]; then
        [ "$strict" = 1 ] && { printf 'refuse\t%s\t%s\t\tstory %s of project %s is closed, so nothing on it waits on you\n' "$iid" "$proj" "$iid" "$proj"; return 0; }
        printf 'skip\t%s\t%s\n' "$iid" "$proj"; return 0
    fi
    case ",$labels," in
        *",$OWNER_BLOCK_STATUS_LABEL,"*)
            if [ -n "$note" ]; then
                printf 'blocked\t%s\t%s\t%s\t%s\t%s\n' "$iid" "$proj" "$note" "$pid" "$ppath"; return 0
            fi ;;
    esac
    other="$(printf '%s' "$labels" | tr ',' '\n' | grep -E '^status::blocked-on-' | grep -vxF "$OWNER_BLOCK_STATUS_LABEL" | head -n 1)"
    case "$other" in
        status::blocked-on-*)
            printf 'refuse\t%s\t%s\t\tstory %s is blocked on something else (%s), not on you; it waits on that blocker, so do not ask the owner about it\n' "$iid" "$proj" "$iid" "$other"; return 0 ;;
    esac
    # A reader that stops (its grammar cannot be read) judged nothing: the refusal then says the work is not known, not that none is left.
    task="$(printf '%s' "$desc" | perl "$_OWNER_BLOCK_HERE/open-tasks.pl" 2>/dev/null)" || task=UNRECOGNISED
    if [ "$task" = UNRECOGNISED ]; then
        printf 'refuse\t%s\t%s\t\tstory %s has no task section this check recognises (a heading such as "Tasks" or "To do"), so whether work can still be done is not known; give it one\n' "$iid" "$proj" "$iid"; return 0
    fi
    if [ -n "$task" ]; then
        printf 'refuse\t%s\t%s\t\tstory %s still has an open task that can be worked ("%s"): work it, or mark it as blocked\n' "$iid" "$proj" "$iid" "$(printf '%s' "$task" | tr '\t' ' ')"; return 0
    fi
    if [ -z "$qualified" ]; then
        # An unqualified number is read in the session's own project only; the bridge says whether item N there is a story.
        kind="$(coordination_read story_get "$(jq -cn --arg i "$iid" --arg p "$proj" '{id:$i, project:$p}')" 2>/dev/null)"; rc=$?
        kind="$(printf '%s' "$kind" | tr -d '\r' | head -n 1)"
        if [ "$rc" != 0 ]; then
            printf 'refuse\t%s\t%s\t\tthe bridge could not say whether item %s of project %s (the session'"'"'s own) is a story (%s); if you mean an item of another project, name it with its project path or link its note\n' "$iid" "$proj" "$iid" "$proj" "$(coordination_read_reason | tr '\t\n' '  ')"; return 0
        fi
        if [ "${kind##*|}" != story ]; then
            printf 'refuse\t%s\t%s\t\tthe bridge does not confirm that item %s of project %s (the session'"'"'s own) is a story; if you mean an item of another project, name it with its project path or link its note\n' "$iid" "$proj" "$iid" "$proj"; return 0
        fi
    fi
    printf 'refuse\t%s\t%s\t\tstory %s is not blocked on you (the label %s with the asking note as its recorded blocker)\n' "$iid" "$proj" "$iid" "$OWNER_BLOCK_STATUS_LABEL"
}

owner_block_judge() {
    local closing="${1:-}" links="${1:-}
${2:-}" strict="${3:-0}" items budget
    [ -n "$closing" ] || return 0
    if ! command -v jq >/dev/null 2>&1 || ! command -v perl >/dev/null 2>&1; then
        printf 'refuse\t?\t\t\tjq or perl is missing, so the items it names cannot be checked\n'; return 0
    fi
    items="$(owner_block_items "$closing")" || { printf 'refuse\t?\t\t\tthe question reader failed, so the items it names cannot be checked\n'; return 0; }
    # The budget is the time of the reads: its clock starts once the items are known, so the question reader's own time
    # never uses it up.
    budget="$(_owner_block_budget)"
    _owner_block_judge_items "$items" "$closing" "$links" "$strict" "$(_owner_block_clock_ms)" "$budget"
}

# _owner_block_judge_items <items> <closing> <link texts> <strict> <start ms> <budget seconds> -> the verdict lines of
# owner_block_judge for the given "<iid>TAB<project>" items (shared by the question check and the claim check).
_owner_block_judge_items() {
    local items="$1" closing="$2" links="$3" strict="$4" started="$5" budget="$6" iid qp proj line home cause
    home="$(owner_block_home_project)"
    while IFS=$'\t' read -r iid qp; do
        [[ "$iid" =~ ^[0-9]+$ ]] || continue
        proj="${qp:-$home}"
        if [ $(($(_owner_block_clock_ms) - started)) -ge $((10#$budget * 1000)) ]; then
            line="$(printf 'refuse\t%s\t%s\t\tit was not read: the reads took longer than %s seconds in all' "$iid" "$proj" "$budget")"
        else
            line="$(_owner_block_judge "$iid" "$proj" "$qp" "$strict" "$(_owner_block_link "$iid" "$closing")")"
        fi
        case "$line" in
            refuse$'\t'*)
                # The note link of a refusal: the first link to a note on that item in the given texts.
                proj="$(printf '%s' "$line" | cut -f3)"; cause="$(printf '%s' "$line" | cut -f5)"   # cut, not read: a tab IFS would merge the empty fields
                _owner_block_note "item $iid${proj:+ of project $proj}: $cause; this stop is refused."
                printf 'refuse\t%s\t%s\t%s\t%s\n' "$iid" "$proj" "$(_owner_block_link "$iid" "$links")" "$cause" ;;
            *) printf '%s\n' "$line" ;;
        esac
    done <<<"$items"
    return 0
}

owner_block_pending() {
    owner_block_judge "$@" | awk -F'\t' -v OFS='\t' '$1 == "refuse" { print $2, $3, $4, $5 }'
    return 0
}

# owner_block_fresh_reads <transcript> <blocked lines> <home project> -> per blocked item, whether the turn that ends
# holds a read of its asking note (see the header). Only the tool calls and results the harness wrote are read (the
# "assistant" tool_use blocks and the "user" tool_result blocks of the transcript), never the assistant's prose.
#
# The turn that ends: the entries after the previous assistant stop (the last assistant entry before the closing
# message whose stop_reason is "end_turn"), so a read made before an earlier stop never counts. While the turn is still
# open (its last assistant entry is a tool call, as when the ask-user guard judges an AskUserQuestion), it is the
# entries after the last stop. A transcript with no
# stop_reason at all (an older harness) falls back to the entries after the last prompt or notification.
#
# A read of the asking note is a call that succeeded (no is_error), named that item in its project and SHOWS the asking
# note's current body, so a ticked box in it is seen: the bridge's story_read with resource "issue_notes" whose answer
# holds that note id with its body. Nothing else counts (coordination_show, a read of the description, the story tool's
# structure or ask commands): none of them shows the note, so a tick would go unseen.
# The project a call names matches the item's when it is the item's project id, its path (or a trailing part of it),
# the project the message named, or empty while the item is in the session's own project.
# "newest other note id": the newest written note after the asking note by another author than the asking note's (an
# answer in words), 0 when none was seen.
owner_block_fresh_reads() {
    local transcript="$1" blocked="$2" home="$3" items
    [ -n "$blocked" ] || return 0
    items="$(printf '%s\n' "$blocked" | awk -F'\t' '$1 == "blocked"' | jq -Rsc --arg h "$home" '
        split("\n") | map(select(length > 0) | split("\t")
          | {iid: .[1], proj: .[2], link: .[3], pid: (.[4] // ""), path: (.[5] // ""),
             note: ((.[3] | capture("#note_(?<n>[0-9]+)$") | .n) // "")})')" || return 1
    if [ -z "$transcript" ] || [ ! -r "$transcript" ]; then
        printf '%s' "$items" | jq -r '.[] | "\(.iid)\t\(.proj)\tnone\t0"'; return 0
    fi
    session_record_entries "$transcript" lines 3000 | jq -rs --argjson items "$items" --arg home "$home" '
        def pm($a; $b): ($a | ascii_downcase) as $x | ($b | ascii_downcase) as $y
            | $x != "" and $y != "" and ($x == $y or ($x | endswith("/" + $y)) or ($y | endswith("/" + $x)));
        def text_of: if type == "string" then . elif type == "array" then ([.[]? | select(type == "object") | .text // empty] | join("\n")) else "" end;
        [.[] | select(type == "object" and (.type == "assistant" or .type == "user"))] as $e
        | ([range(0; $e | length) | select($e[.].type == "assistant" and ($e[.].message.stop_reason // "") == "end_turn")]) as $stops
        | ([range(0; $e | length) | select($e[.].type == "assistant")] | last) as $lastA
        | ($stops | last) as $lastS
        | (if $lastS != null and ([$e[($lastS + 1):][] | select(.type == "user")
                | select(((.message.content // "") | if type == "array" then (map(select(type == "object" and .type == "tool_result")) | length) == 0 else true end))] | length) > 0 then
              # A prompt or a notification followed the last stop: a new turn is open, and it starts after that stop.
              $lastS
           elif $lastA != null and ($e[$lastA].message.stop_reason // "") != "" and ($e[$lastA].message.stop_reason // "") != "end_turn" then
              # The turn is still open (a tool call is being made, such as AskUserQuestion): it starts after the last stop.
              ($stops | last // -1)
           elif ($stops | length) > 0 then
              ($stops[-1]) as $last | ($e[$last].message.id // null) as $mid
              | ([$stops[] | select(. < $last and (($e[.].message.id // "x") != ($mid // "y")))] | last // -1)
           elif ([.[] | select(type == "object" and .type == "assistant" and (.message.stop_reason != null))] | length) > 0 then -1
           else
              ([range(0; $e | length) | select($e[.].type == "user"
                  and ((($e[.].message.content // "") | if type == "array" then (map(select(type == "object" and .type == "tool_result")) | length) == 0 else true end)))] | last // -1)
           end) as $from
        | $e[($from + 1):] as $w
        | [$w[] | select(.type == "assistant") | (.message.content // []) | if type == "array" then .[] else empty end
           | select(type == "object" and .type == "tool_use") | {id, name, input: (.input // {})}] as $calls
        | ([$w[] | select(.type == "user") | (.message.content // []) | if type == "array" then .[] else empty end
           | select(type == "object" and .type == "tool_result") | {(.tool_use_id // ""): {error: (.is_error == true), text: (.content | text_of)}}] | add // {}) as $res
        | [$calls[] | . as $c | ($res[$c.id] // null) as $r | select($r != null and ($r.error | not))
           | select(($c.name | test("(^|__)story_read$")) and (($c.input.resource // "") == "issue_notes"))
           | {project: (($c.input.project // "") | tostring), iid: (($c.input.iid // "") | tostring), text: $r.text}] as $reads
        | $items[] | . as $it
        | [$reads[] | select(.iid == $it.iid)
           | select(.project as $p
                    | ($p == "" and ($it.proj == $home or pm($it.proj; $home) or ($it.pid != "" and $it.pid == $home)))
                      or ($p != "" and ($p == $it.pid or $p == $it.proj or pm($p; $it.path) or pm($p; $it.proj))))
           | (.text | try fromjson catch null) as $j
           | (($j.body // $j) | if type == "array" then . else [] end) as $notes
           | ($notes | map(select(type == "object" and (.id | tostring) == $it.note and ((.body // null) | type) == "string")) | .[0]) as $n
           | select($n != null)
           | {state: (if ($n.body | test("(^|\\n)\\s*[-*+]\\s+\\[[xX]\\]")) then "ticked" else "read" end),
              other: ([$notes[] | select(type == "object") | select((.system // false) | not) | select(((.id // 0) | tonumber) > ($it.note | tonumber))
                       | select(((.author.username // "") != ($n.author.username // "")))
                       | (.id | tonumber)] | max // 0)}] as $hits
        | (if any($hits[]; .state == "ticked") then "ticked" elif ($hits | length) > 0 then "read" else "none" end) as $s
        | "\($it.iid)\t\($it.proj)\t\($s)\t\([$hits[].other] | max // 0)"' 2>/dev/null
}

# owner_block_verify <closing text> <transcript> <session id> <state dir> -> rc 0 when an owner-blocker may be accepted
# (and records it as pending in the reminder window), rc 1 with OWNER_BLOCK_REFUSAL holding the causes (each sentence
# starts with a space; the caller adds its own lead). The ONE verification both guards apply (the continue guard at
# Stop, the ask-user guard before AskUserQuestion):
#   - the text names at least one item (one that names none cannot be verified);
#   - every item resolves in its own project and is blocked on the user with its asking note (owner_block_judge, strict);
#   - the turn holds a read showing each asking note's current body (owner_block_fresh_reads), with no ticked box;
#   - every owner-waiting claim of the text holds (owner_claim_verify: each asking note linked in full, no bare note
#     number, every item a claim names blocked on the user);
#   - the same set of items and notes did not end another turn within CONTINUE_GUARD_OWNER_REMINDER_HOURS (default 4);
#     after that window the text links each asking note. An accepted owner-blocker is recorded as pending and counts
#     once the transcript shows its turn really ended (_owner_block_stop_outcome).
# The clock is the guard's settable clock (wake_now, lib/wake-sources.sh). Fail closed: a missing clock, a linked or
# unwritable record refuses.
# [CySec] CWE-636 (Not Failing Securely): an owner-blocker that cannot be verified is never accepted.
owner_block_verify() {
    command -v wake_now >/dev/null 2>&1 || . "$_OWNER_BLOCK_HERE/wake-sources.sh" 2>/dev/null
    local text="$1" transcript="$2" session="$3" state_dir="$4"
    local home judged refusals blocked line iid proj link cause name msg="" fresh state other note sigparts=""
    OWNER_BLOCK_REFUSAL=""
    home="$(owner_block_home_project)"
    judged="$(owner_block_judge "$text" "" 1)"
    # Every field is read with cut: a tab IFS would merge the empty fields of a line.
    refusals="$(printf '%s\n' "$judged" | awk -F'\t' '$1 == "refuse"')"
    if [ -n "$refusals" ]; then
        while IFS= read -r line; do
            [ -n "$line" ] || continue
            iid="$(printf '%s' "$line" | cut -f2)"; proj="$(printf '%s' "$line" | cut -f3)"
            link="$(printf '%s' "$line" | cut -f4)"; cause="$(printf '%s' "$line" | cut -f5)"
            if [ "$iid" = "?" ]; then msg="$msg $cause."; continue; fi
            name="story $iid"; [ -n "$proj" ] && [ "$proj" != "$home" ] && name="item $iid of project $proj"
            msg="$msg ${name}: ${cause}; when it truly waits on the owner, block it on its asking note: $(owner_block_command "$iid" "$link" "$proj")."
        done <<<"$refusals"
        OWNER_BLOCK_REFUSAL="${msg}"; return 1
    fi
    blocked="$(printf '%s\n' "$judged" | awk -F'\t' '$1 == "blocked"')"
    if [ -n "$blocked" ]; then
        fresh="$(owner_block_fresh_reads "$transcript" "$blocked" "$home")" || fresh=""
        while IFS= read -r line; do
            [ -n "$line" ] || continue
            iid="$(printf '%s' "$line" | cut -f2)"; proj="$(printf '%s' "$line" | cut -f3)"; link="$(printf '%s' "$line" | cut -f4)"
            note="${link##*#note_}"
            name="story $iid"; [ -n "$proj" ] && [ "$proj" != "$home" ] && name="item $iid of project $proj"
            state="$(printf '%s\n' "$fresh" | awk -F'\t' -v i="$iid" -v p="$proj" '$1 == i && $2 == p { print $3; exit }')"
            other="$(printf '%s\n' "$fresh" | awk -F'\t' -v i="$iid" -v p="$proj" '$1 == i && $2 == p { print $4; exit }')"
            case "$state" in
                ticked) msg="$msg the owner answered on ${link}: act on it (${name}).";;
                read) sigparts="$sigparts ${proj}/${iid}@${note}+${other:-0}" ;;
                *) msg="$msg re-read ${name} note ${note} first: the owner may have answered (in this turn, read its notes with the bridge's story_read, resource issue_notes, on a page that holds note ${note}; nothing else shows the note's ticks), then end the turn again." ;;
            esac
        done <<<"$blocked"
        if [ -n "$msg" ]; then
            OWNER_BLOCK_REFUSAL="${msg}"; return 1
        fi
    else
        # No item named: nothing can be verified (no status, no asking note to re-read, no tick), and a reworded line
        # would pass again and again. An owner-blocker with open work names the item and its asking note.
        OWNER_BLOCK_REFUSAL=" it names no item, so nothing in it can be verified. Name the item and its asking note: ask the owner on the story it concerns with story ask <id> --file <file> --searched \"<what you looked at>\", which posts the note and blocks that story on it in one step, or, for a wait that has no story (a host only the owner can start), ask on an open issue about it and link that note; re-read the note in the same turn, and name the item and link the note in the 'Blocked on you:' line."
        return 1
    fi
    # Every claim in the text (the owner-blocker line and any other sentence that says something waits on the owner)
    # holds: each named item blocked on the user, each asking note linked in full, no note named by its number only.
    if ! owner_claim_verify "$text"; then
        OWNER_BLOCK_REFUSAL="${OWNER_CLAIM_REFUSAL}"; return 1
    fi
    _owner_block_reminder_check "$(printf '%s\n' $sigparts | sort | tr '\n' ' ' | sed 's/ *$//')" "$blocked" "$text" "$transcript" "$session" "$state_dir"
}

# owner_block_live_list [<project>] -> one line per open item of the project (the session's own by default) that is
# blocked on the user now: "<iid>TAB<asking note link or empty>TAB<title>". rc 1 when the list could
# not be read, with one line saying why (it runs in a command substitution, so no variable could carry it). Read
# through the bridge (coordination_issues).
owner_block_live_list() {
    local proj="${1:-$(owner_block_home_project)}" out rc
    if [ -z "$proj" ]; then printf 'no project is known (STORY_GITLAB_PROJECT is not set)\n'; return 1; fi
    out="$(coordination_read coordination_issues "$(jq -cn --arg p "$proj" --arg l "$OWNER_BLOCK_STATUS_LABEL" '{scope:"project", id:$p, labels:$l}')" 2>/dev/null)"; rc=$?
    if [ "$rc" != 0 ] || ! printf '%s' "$out" | json_test 'type == "array"'; then
        printf 'the bridge did not list them (%s)\n' "$(coordination_read_reason | tr '\t\n' '  ')"; return 1
    fi
    printf '%s' "$out" | jq -r --arg record "$_OWNER_BLOCK_RECORD" --arg own "$(_owner_block_note_link '<iid>')" --arg any "$(_owner_block_note_link '[0-9]+')" '.[] | select((.state // "opened") != "closed")
        | (.iid | tostring) as $i | ($own | sub("<iid>"; $i)) as $l
        | ((.description // "") | gsub("\r"; "") | split("\n")
           | map(select(test($record + $l)))
           | (.[0] // "") | (match($any) | .string) // "") as $note
        | "\($i)\t\($note)\t\((.title // "") | gsub("[\t\n]"; " "))"' 2>/dev/null
}

# _owner_block_live_text -> the sentence that lists the owner's live blocked items and their links (or says why not).
_owner_block_live_text() {
    local list line iid link title text="" proj
    proj="$(owner_block_home_project)"
    if ! list="$(owner_block_live_list "$proj")"; then
        printf ' The items blocked on you could not be listed: %s.' "$(printf '%s' "$list" | head -n 1)"; return 0
    fi
    if [ -z "$list" ]; then
        printf ' Nothing is blocked on you in project %s now: ask on the story first (story ask <id> --file <file> --searched "<what you looked at>"), which posts the note and blocks the story on it in one step.' "$proj"; return 0
    fi
    while IFS=$'\t' read -r iid link title; do
        [ -n "$iid" ] || continue
        text="$text story ${iid}${title:+ ($title)}: ${link:-no asking note recorded};"
    done <<<"$list"
    printf ' Blocked on you now in project %s:%s.' "$proj" "${text%;}"
}

# owner_claim_verify <text> -> rc 0 when the text claims nothing waits on the owner, or every claim holds; rc 1 with
# OWNER_CLAIM_REFUSAL holding the causes and the list of the owner's live blocked items with their links (each sentence
# starts with a space; the caller adds its lead). The ONE claim check the Stop guard and the ask-user guard apply. A
# claim is any statement that something waits on the owner, in any wording (the question reader's claim lines,
# story-ask-detect.pl). It holds only when:
#   - it names at least one story or issue (a claim of bare numbers, or of nothing, is refused);
#   - every note it names by number is also linked in full in the text;
#   - every item it names is blocked on the user now (read live, owner_block_judge strict: the status::blocked-on-user
#     label with the asking note as its recorded blocker, in its own project);
#   - the text carries the full link of each item's recorded asking note.
# Fail closed: no jq or perl, or a reader that fails, refuses a text that reads as a claim.
# [CySec] CWE-636 (Not Failing Securely): a claim that cannot be verified is never accepted.
owner_claim_verify() {
    local text="${1:-}" detected items judged line iid proj link cause name msg="" home n
    OWNER_CLAIM_REFUSAL=""
    [ -n "$text" ] || return 0
    home="$(owner_block_home_project)"
    if ! command -v jq >/dev/null 2>&1 || ! command -v perl >/dev/null 2>&1; then
        kyklos_phrase_match owner-claim-hint "$text"
        [ "$?" -eq 1 ] && return 0
        OWNER_CLAIM_REFUSAL=" jq or perl is missing, so a message that says something waits on you cannot be checked."; return 1
    fi
    if ! detected="$(printf '%s' "$text" | perl "$_OWNER_BLOCK_HERE/story-ask-detect.pl" 2>/dev/null)"; then
        OWNER_CLAIM_REFUSAL=" the question reader failed, so whether it says something waits on you cannot be checked."; return 1
    fi
    printf '%s\n' "$detected" | grep -cE '^claim(note|less)? ' >/dev/null || return 0
    while IFS= read -r line; do
        [ -n "$line" ] && msg="$msg it says that something or someone waits on you (\"${line#claimless }\") but it names no item, so nothing in it can be verified. Name the item and its asking note: each story or issue as \"story <n>\" or its link, and the full link of its asking note."
    done < <(printf '%s\n' "$detected" | grep '^claimless ')
    while IFS= read -r n; do
        [ -n "$n" ] && msg="$msg note $n is named by its number only: give the full link of each asking note as the tracker prints it (.../-/issues/<n>#note_$n, or .../-/work_items/<n>#note_$n on current GitLab versions)."
    done < <(printf '%s\n' "$detected" | awk '$1 == "claimnote" && $3 == "bare" { print $2 }')
    items="$(_owner_block_items_of claim "$text")" || { OWNER_CLAIM_REFUSAL=" the question reader failed, so the items it names cannot be checked."; return 1; }
    judged="$(_owner_block_judge_items "$items" "$text" "$text" 1 "$(_owner_block_clock_ms)" "$(_owner_block_budget)")"
    while IFS= read -r line; do
        [ -n "$line" ] || continue
        iid="$(printf '%s' "$line" | cut -f2)"; proj="$(printf '%s' "$line" | cut -f3)"
        name="story $iid"; [ -n "$proj" ] && [ "$proj" != "$home" ] && name="item $iid of project $proj"
        case "$line" in
            refuse$'\t'*)
                link="$(printf '%s' "$line" | cut -f4)"; cause="$(printf '%s' "$line" | cut -f5)"
                msg="$msg ${name}: ${cause}; when it truly waits on you, block it on its asking note: $(owner_block_command "$iid" "$link" "$proj")." ;;
            blocked$'\t'*)
                link="$(printf '%s' "$line" | cut -f4)"
                case "$text" in *"$link"*) : ;; *) msg="$msg ${name} is blocked on you, but the message does not carry the full link of its asking note: write ${link}." ;; esac ;;
        esac
    done <<<"$judged"
    [ -n "$msg" ] || return 0
    OWNER_CLAIM_REFUSAL="${msg}$(_owner_block_live_text)"
    return 1
}

# _owner_block_stop_outcome <message id> -> how the turn that ended on that assistant message went, read from the transcript:
# "blocked" (a Stop hook refused it: its "Stop hook feedback" entry follows the message), "open" (nothing follows it yet:
# this is the same stop judged again) or "ended" (a prompt or a notification followed it, or the message is no longer
# in the read tail, or it has no id: counted as ended, the strict side).
_owner_block_stop_outcome() {
    local mid="$1" transcript="$2"
    [ -n "$mid" ] && [ -n "$transcript" ] && [ -r "$transcript" ] || { printf 'ended'; return 0; }
    session_record_entries "$transcript" lines 3000 | jq -rs --arg m "$mid" '
        def text_of: if type == "string" then . elif type == "array" then ([.[]? | select(type == "object") | .text // empty] | join("\n")) else "" end;
        [.[] | select(type == "object" and (.type == "assistant" or .type == "user"))] as $e
        | ([range(0; $e | length) | select($e[.].type == "assistant" and (($e[.].message.id // $e[.].uuid // "") == $m))] | last) as $i
        | if $i == null then "ended"
          else [$e[($i + 1):][] | select(.type == "user")
                | select(((.message.content // "") | if type == "array" then (map(select(type == "object" and .type == "tool_result")) | length) == 0 else true end))
                | ((.message.content // "") | text_of)] as $u
          | if ($u | length) == 0 then (if ([$e[($i + 1):][] | select(.type == "assistant")] | length) > 0 then "ended" else "open" end)
            elif any($u[]; test("^\\s*Stop hook feedback")) then "blocked"
            else "ended" end
          end' 2>/dev/null || printf 'ended'
}

# _owner_block_reminder_check <signature> <blocked lines> -> rc 0 when this owner-blocker may be accepted now (and records
# it as pending); rc 1 with OWNER_BLOCK_REFUSAL set when the same set of items and notes ENDED a turn within the
# window, or a later reminder lacks an asking note's link, or the record or the clock fails (fail closed).
# The record, one line each: "c<TAB><epoch><TAB><signature>" for an owner-blocker that ended a turn (the newest 20 kept,
# so alternating two reminders is still seen), and at most one "p<TAB><epoch><TAB><signature><TAB><message id>" for the
# last accepted stop, settled at the next judgement by _owner_block_stop_outcome: ended -> counted, blocked -> dropped, open (the
# same message judged again) -> left pending.
_owner_block_reminder_check() {
    local sig="$1" blocked="$2" text="$3" transcript="$4" session="$5" state_dir="$6"
    local hours now sid file line kind at psig pmid committed="" since="" mid outcome iid link missing=""
    hours="$(wake_int "${CONTINUE_GUARD_OWNER_REMINDER_HOURS:-}" 4)"; [ "$hours" -ge 1 ] || hours=4
    if ! command -v wake_now >/dev/null 2>&1 || ! now="$(wake_now 2>/dev/null)"; then
        OWNER_BLOCK_REFUSAL=" the clock could not be read, so whether it repeats an earlier reminder cannot be judged."
        return 1
    fi
    sid="$(printf '%s' "$session" | tr -c 'A-Za-z0-9_-' '_')"
    file="$state_dir/continue-guard.owner-reminder.${sid:-nosession}"
    if [ -L "$file" ]; then
        OWNER_BLOCK_REFUSAL=" the reminder record ${file} is a link, so a repeat could not be told apart."
        return 1
    fi
    mid="$(session_record_entries "$transcript" lines 800 | jq -rc 'select(.type == "assistant") | (.message.id // .uuid // "")' 2>/dev/null | tail -n 1)"
    if [ -f "$file" ]; then
        while IFS= read -r line; do
            kind="$(printf '%s' "$line" | cut -f1)"; at="$(wake_int "$(printf '%s' "$line" | cut -f2)" "")"; psig="$(printf '%s' "$line" | cut -f3)"
            [ -n "$at" ] || continue
            case "$kind" in
                c) committed="${committed}c"$'\t'"${at}"$'\t'"${psig}"$'\n' ;;
                p) pmid="$(printf '%s' "$line" | cut -f4)"
                   outcome="$(_owner_block_stop_outcome "$pmid" "$transcript")"
                   [ "$outcome" = open ] && [ "$pmid" != "$mid" ] && outcome=ended
                   [ "$outcome" = ended ] && committed="${committed}c"$'\t'"${at}"$'\t'"${psig}"$'\n' ;;
            esac
        done < "$file"
    fi
    since="$(printf '%s' "$committed" | awk -F'\t' -v s="$sig" '$3 == s { t = $2 } END { print t }')"
    if [ -n "$since" ]; then
        if [ $((now - since)) -lt $((hours * 3600)) ]; then
            OWNER_BLOCK_REFUSAL=" it repeats the owner-blocker that already ended a turn $(((now - since) / 60)) minute(s) ago, with no new answer from the owner since. Waiting on the owner is a wait, not a new question: do not repeat the reminder. Work the other open items; when nothing else can be worked, arm a Monitor with a timeout of at most ${WAKE_CAP_MINUTES:-60} minutes that watches the asking note for an answer, and your stop passes quietly (Quiet Wait). A reminder is accepted again after ${hours} hour(s), and it must then restate the four ask items (context, references, why it is the owner's, the effect of each option) and link the asking note."
            return 1
        fi
        while IFS= read -r line; do
            [ -n "$line" ] || continue
            iid="$(printf '%s' "$line" | cut -f2)"; link="$(printf '%s' "$line" | cut -f4)"
            printf '%s' "$text" | grep -cE -- "/-/($KYKLOS_RULE_ISSUE_LINK_WORDS)/${iid}#note_${link##*#note_}" >/dev/null || missing="$missing $link"
        done <<<"$blocked"
        if [ -n "$missing" ]; then
            OWNER_BLOCK_REFUSAL=" a reminder after ${hours} hour(s) must link the asking note and restate the four ask items (context, references, why it is the owner's, the effect of each option); it does not link:${missing}."
            return 1
        fi
    fi
    mkdir -p -- "$state_dir" 2>/dev/null
    if ! { { printf '%s' "$committed" | sed '/^$/d' | tail -n 20; printf 'p\t%s\t%s\t%s\n' "$now" "$sig" "$mid"; } > "$file.tmp.$$" && mv -f -- "$file.tmp.$$" "$file"; } 2>/dev/null; then
        rm -f -- "$file.tmp.$$" 2>/dev/null
        OWNER_BLOCK_REFUSAL=" the reminder record could not be written in ${file}, so a repeat could not be told apart."
        return 1
    fi
    return 0
}
