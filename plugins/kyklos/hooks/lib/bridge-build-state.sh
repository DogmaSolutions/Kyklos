#!/usr/bin/env bash
# bridge-build-state.sh -- ask the KyklosBridge whether it built a solution green on exactly the commit being pushed, so the
# push check (kyklos-slnx-green-guard.sh) accepts the bridge's own build besides the record record-slnx-green.sh writes.
# Source it; it defines functions only.
#
#   bridge_tree_args <solution-abs>
#       -> the bridge `build` / `build_state` arguments that address that solution's folder, relative to the project dir the
#          bridge serves (rc 2, nothing printed, when the solution lies outside it: the bridge could not reach it, and the
#          default solution would be the WRONG one). Shared with the recorder.
#   bridge_served_tree_args <solution-abs>
#       -> the `build` arguments that address that solution's folder when the session's bridge serves it: relative to its
#          solution root (as bridge_tree_args names it), or the absolute host folder under one of its extra tree roots
#          (the roots its read-only `diag` verb lists). rc 1 when it serves neither; rc 4 when a root matches but the
#          folder cannot be addressed; rc 3 for an unreadable answer; else bridge_mcp_call's codes (2: no bridge
#          configured, 7: a sealed test shell). Shared by the recorder's one-build-owner rule.
#   bridge_build_is_current <repo-top> <solution-rel> <solution-count> <sha>   (the count is kept for the callers and not read:
#       every solution is addressed by its own folder)
#       -> rc 0 only when ALL hold: <sha> is the repo's HEAD and its tracked files carry no change, and the bridge's
#          read-only `build_state` verb answers, for that solution's folder, that its last successful full build is exactly
#          the tree as it stands (current true) at HEAD <sha>. Anything else is rc 1: no bridge reachable, an older bridge
#          without the verb, an error or cut answer, no build recorded, another commit, a changed tree, a red build (a red
#          build is never recorded by the bridge). The caller then judges by the recorder's record alone: this answer can
#          only ADD an accepted push, never remove one, and a failure to ask is never read as a green build.
# [CySec] CWE-636 "Not Failing Securely": every doubt answers "not current". [RiskMitigation RA-03]

_KYKLOS_LOAD_PROBLEM_BRIDGE_BUILD_STATE=""
declare -F require_lib_into >/dev/null || . "$(dirname "${BASH_SOURCE[0]}")/require-lib.sh" 2>/dev/null   # sibling-load-ok: without it the next load fails and names require-lib.sh
# shellcheck source=json-answer.sh
require_lib_into _KYKLOS_LOAD_PROBLEM_BRIDGE_BUILD_STATE "$(dirname "${BASH_SOURCE[0]}")/json-answer.sh" json_test 2>/dev/null \
    || _KYKLOS_LOAD_PROBLEM_BRIDGE_BUILD_STATE="${_KYKLOS_LOAD_PROBLEM_BRIDGE_BUILD_STATE:-cannot load ${BASH_SOURCE[0]%/*}/require-lib.sh: the file is missing or failed to load}"
# shellcheck source=bridge-mcp.sh
require_lib_into _KYKLOS_LOAD_PROBLEM_BRIDGE_BUILD_STATE "$(dirname "${BASH_SOURCE[0]}")/bridge-mcp.sh" bridge_mcp_call bridge_mcp_is_error bridge_mcp_served_root bridge_mcp_text 2>/dev/null \
    || _KYKLOS_LOAD_PROBLEM_BRIDGE_BUILD_STATE="${_KYKLOS_LOAD_PROBLEM_BRIDGE_BUILD_STATE:-cannot load ${BASH_SOURCE[0]%/*}/require-lib.sh: the file is missing or failed to load}"

# bridge_root_in <host-root> <dir> -> the ancestor of <dir> (or <dir> itself) that is the bridge's host root <host-root>
# seen from here: the one whose trailing folder names match the host path's the longest (case ignored; the host is
# Windows), the shallower on a tie. rc 1 when none matches. PURE: the container never sees the host's drive or prefix,
# so the folder is found by its names, never by rewriting a host path.
bridge_root_in() {
    local h="${1//\\//}" a="$2" best="" bestscore=0 n score b i
    local -a comps=()
    IFS=/ read -r -a comps <<< "$h"
    local -a names=()
    for b in "${comps[@]}"; do case "$b" in ''|?:) ;; *) names+=("$b") ;; esac; done
    n=${#names[@]}
    [ "$n" -gt 0 ] || return 1
    while [ -n "$a" ] && [ "$a" != / ]; do
        b="$a"; i=$((n-1)); score=0
        while [ "$i" -ge 0 ] && [ -n "$b" ] && [ "$b" != / ]; do
            local x="${b##*/}" y="${names[$i]}"
            [ "${x,,}" = "${y,,}" ] || break
            score=$((score+1)); i=$((i-1)); b="${b%/*}"
        done
        if [ "$score" -gt 0 ] && [ "$score" -ge "$bestscore" ]; then best="$a"; bestscore="$score"; fi
        a="${a%/*}"
    done
    [ -n "$best" ] || return 1
    printf '%s' "$best"
}

# _bridge_root_ambiguous <project-dir> <match> -> rc 0 when a folder from <project-dir> down to the parent of <match>
# holds a solution file at its top (that folder could be the bridge's root as well); rc 1 when <match> is the project
# folder itself or no such folder exists. A match outside the project folder is ambiguous too.
_bridge_root_ambiguous() {
    local p="$1" m="$2" d f
    [ "$m" = "$p" ] && return 1
    case "$m/" in "$p/"*) ;; *) return 0 ;; esac
    d="${m%/*}"
    while :; do
        for f in "$d"/*.sln "$d"/*.slnx; do [ -f "$f" ] && return 0; done
        [ "$d" = "$p" ] && return 1
        d="${d%/*}"
    done
}

bridge_tree_args() {
    local proj soldir tree host root
    proj="$(cd "${CLAUDE_PROJECT_DIR:-$(pwd)}" 2>/dev/null && pwd -P)" || return 2
    soldir="${1%/*}"
    # The folder the bridge resolves a relative tree under is the root it names on its answers; it is found among the
    # solution's own ancestors. Only when the bridge names none (unreachable, or older) is the project folder assumed,
    # as before: a wrong guess is then refused by the bridge, never answered with another solution's build.
    # A folder found only by its names is trusted when nothing nearer the project folder could be the root instead: a
    # folder between the project folder and the match that holds a solution of its own makes the match ambiguous (a
    # subfolder can share the root's name), and the project folder is kept. A wrong guess is refused by the bridge;
    # a wrong match would be answered with another solution's build. [CySec] CWE-636 "Not Failing Securely".
    if host="$(bridge_mcp_served_root 30 2>/dev/null)" && root="$(bridge_root_in "$host" "$soldir")" \
        && ! _bridge_root_ambiguous "$proj" "$root"; then proj="$root"; fi
    case "$soldir/" in
        "$proj/"*) tree="${soldir#"$proj"}"; tree="${tree#/}"; [ -n "$tree" ] || tree="." ;;
        *) return 2 ;;
    esac
    # [CySec] Mitigates CWE-78/CWE-88: the folder is a JSON argument built by jq, never interpolated into a shell or
    # a JSON string by hand. [RiskMitigation RA-05]
    jq -cn --arg tree "$tree" '{tree: $tree}'
}

bridge_served_tree_args() {
    local soldir="${1%/*}" reply rc=0 text host root rel tree line
    reply="$(bridge_mcp_call diag '{}' 30)" || rc=$?
    [ "$rc" -eq 0 ] || return "$rc"
    bridge_mcp_is_error "$reply" && return 3
    text="$(bridge_mcp_text "$reply" | tr -d '\r')"
    host="$(printf '%s\n' "$text" | sed -n 's/^solutionRoot=//p' | head -n 1)"
    [ -n "$host" ] || return 3
    if bridge_root_in "$host" "$soldir" >/dev/null; then
        bridge_tree_args "$1" || return 4
        return 0
    fi
    while IFS= read -r line; do
        host="${line#*=}"
        root="$(bridge_root_in "$host" "$soldir")" || continue
        rel="${soldir#"$root"}"; rel="${rel#/}"
        tree="${host%[\\/]}"
        [ -z "$rel" ] || tree="$tree\\${rel//\//\\}"
        # [CySec] Mitigates CWE-78/CWE-88: the folder is a JSON argument built by jq, never interpolated by hand.
        jq -cn --arg tree "$tree" '{tree: $tree}'
        return 0
    done < <(printf '%s\n' "$text" | grep -E '^treeRoot\[[0-9]+\]=')
    return 1
}

bridge_build_is_current() {
    local top="$1" sol="$2" sha="$4" head args reply
    [ -n "$sha" ] || return 1
    command -v git >/dev/null 2>&1 || return 1
    head="$(git -C "$top" rev-parse HEAD 2>/dev/null)" || return 1
    [ "$head" = "$sha" ] || return 1
    # Tracked changes in this folder would be a build of other content than the commit; the bridge sees them too, this
    # is the second look from the side that pushes.
    git -C "$top" diff --quiet HEAD -- 2>/dev/null || return 1
    # Always the solution's own folder, even when the repository holds one solution: an empty argument set asks for
    # the bridge's configured solution, which is another repository's when this one is a clone inside the served folder.
    args="$(bridge_tree_args "$top/$sol")" || return 1
    reply="$(bridge_mcp_call build_state "$args" 60)" || return 1
    bridge_mcp_is_error "$reply" && return 1
    printf '%s' "$reply" | json_test '.result.current == true and .result.head == $sha' --arg sha "$sha"
}

# A sibling this library loads did not load: the functions above are still defined (a guard that loads this file bare
# keeps its fallbacks), and the loader is told which file is missing (require_lib quotes REQUIRE_LIB_PROBLEM).
if [ -n "$_KYKLOS_LOAD_PROBLEM_BRIDGE_BUILD_STATE" ]; then
    # shellcheck disable=SC2034  # read by the loader (lib/require-lib.sh), which quotes it in its refusal
    REQUIRE_LIB_PROBLEM="$_KYKLOS_LOAD_PROBLEM_BRIDGE_BUILD_STATE"
    return 1
fi
