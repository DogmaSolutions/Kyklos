#!/usr/bin/env bash
# next-item.sh -- the one reader of "which item comes next" for the continue guard: the bridge's next_work order,
# narrowed to the guard's own open in-scope work and to the items the agent has not declared not workable.
# Source it; it defines functions only. It needs lib/bridge-mcp.sh (loaded here when missing) and jq.
#
#   cg_next_item <open set> <declared set> <projects>
#       -> rc 0 and one line "<project>#<id><TAB><title>" on stdout: the first item next_work offers (its NEXT line, then
#          its ORDER list) that is in <open set> and not in <declared set>, asked project by project in <projects>
#          (space or comma separated) within NEXT_ITEM_BUDGET_SECONDS (default 20) in all;
#          rc 1 when every project answered and none of its items is in the open set (nothing to name);
#          rc 2 when no project's answer could be read (no bridge, a timeout, an error, an answer in a form the reader
#          does not know); NEXT_ITEM_WHY then names the cause.
#       An open-set token matches as "<project>#<id>" or as a bare "<id>" (a single-project scope lists bare numbers).
#       A declared-set token is "<project>#<id>". An item outside the open set is never named.

# shellcheck source=bridge-mcp.sh
command -v bridge_mcp_call >/dev/null 2>&1 || . "${BASH_SOURCE[0]%/*}/bridge-mcp.sh" 2>/dev/null || true   # sibling-load-ok: checked where it is used (command -v bridge_mcp_call), naming no item

NEXT_ITEM_WHY=""

# _next_item_ids <answer text> -> "<id><TAB><title>" lines, in next_work's order (NEXT first, then ORDER), each once.
_next_item_ids() {
    printf '%s\n' "${1:-}" | LC_ALL=C awk '
        function take(s,    id, title) {
            if (!match(s, /^#[0-9]+ /)) return
            id = substr(s, 2, RLENGTH - 2); title = substr(s, RLENGTH + 1)
            sub(/ - (started|not started).*$/, "", title)
            if (!(id in seen)) { seen[id] = 1; printf "%s\t%s\n", id, title }
        }
        /^NEXT: #[0-9]+ / { take(substr($0, 7)); next }
        /^[A-Z][A-Z ]*[(:]/ { inorder = ($0 ~ /^ORDER/) ; next }
        inorder && /^ +[0-9]+\. #[0-9]+ / { s = $0; sub(/^ +[0-9]+\. /, "", s); take(s) }'
}

cg_next_item() {
    local open=" ${1:-} " declared=" ${2:-} " projects budget start p reply rc text read_any=0 id title
    projects="$(printf '%s' "${3:-}" | tr ',' ' ')"
    budget="${NEXT_ITEM_BUDGET_SECONDS:-20}"; case "$budget" in ''|*[!0-9]*) budget=20 ;; esac
    NEXT_ITEM_WHY=""
    if ! command -v bridge_mcp_call >/dev/null 2>&1; then NEXT_ITEM_WHY="the bridge client (hooks/lib/bridge-mcp.sh) did not load"; return 2; fi
    [ -n "${projects// /}" ] || { NEXT_ITEM_WHY="no project is in the guard's scope"; return 2; }
    start=$SECONDS
    for p in $projects; do
        [ $((SECONDS - start)) -lt "$budget" ] || { NEXT_ITEM_WHY="${NEXT_ITEM_WHY:+$NEXT_ITEM_WHY; }the ${budget}s budget ran out before project $p"; break; }
        rc=0; reply="$(bridge_mcp_call next_work "$(jq -cn --arg p "$p" '{project:$p}')" $((budget - (SECONDS - start))) 2>/dev/null)" || rc=$?
        if [ "$rc" -ne 0 ] || bridge_mcp_is_error "$reply"; then
            NEXT_ITEM_WHY="${NEXT_ITEM_WHY:+$NEXT_ITEM_WHY; }next_work for project $p did not answer (rc $rc)"; continue
        fi
        text="$(bridge_mcp_text "$reply" 2>/dev/null)"
        case "$text" in 'NEXT:'*|*$'\nORDER'*) ;; *) NEXT_ITEM_WHY="${NEXT_ITEM_WHY:+$NEXT_ITEM_WHY; }next_work for project $p answered in a form this reader does not know"; continue ;; esac
        read_any=1
        while IFS=$'\t' read -r id title; do
            [ -n "$id" ] || continue
            case "$declared" in *" $p#$id "*) continue ;; esac
            case "$open" in *" $p#$id "*|*" $id "*) printf '%s#%s\t%s\n' "$p" "$id" "$title"; return 0 ;; esac
        done < <(_next_item_ids "$text")
    done
    [ "$read_any" = 1 ] && return 1
    return 2
}
