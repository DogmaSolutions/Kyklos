#!/usr/bin/env bash
# api-scope-check.sh -- print which GitLab tokens the agent in this container can read and which of them can call the
# API, with the project's verdict. Values are never printed: only names and scopes.
#
#   api-scope-check.sh            -> report lines, then "verdict: fine|warning|error (<state>)"
#   api-scope-check.sh --ledger   -> how often each hook still fell back to a direct token ("<count> <caller>"), from
#                                    ${KYKLOS_STATE_DIR}/direct-token-fallback.log; exit 0 when none, 1 when any.
# Exit codes: 0 fine, 1 warning (api-capable token readable while the project still serves or is in transition),
# 2 error (api-capable token readable while the project is host-only), 3 cannot check (no API base configured).
set -uo pipefail
if [ "${1:-}" = "--ledger" ]; then
    ledger="${KYKLOS_STATE_DIR:-/tmp/kyklos-state}/direct-token-fallback.log"
    counts="$(cut -f2 "$ledger" 2>/dev/null | sort | uniq -c | sort -rn | sed 's/^ *//')"
    [ -n "$counts" ] || { echo "ledger: no direct-token fallback recorded"; exit 0; }
    printf '%s\n' "$counts"
    echo "ledger: $(cut -f2 "$ledger" | wc -l | tr -d ' ') direct-token fallback(s) recorded"
    exit 1
fi
_KYKLOS_LOAD_PROBLEM_API_SCOPE_CHECK=""
declare -F require_lib_into >/dev/null || . "$(dirname "${BASH_SOURCE[0]}")/require-lib.sh" 2>/dev/null   # sibling-load-ok: without it the next load fails and names require-lib.sh
require_lib_into _KYKLOS_LOAD_PROBLEM_API_SCOPE_CHECK "$(dirname "${BASH_SOURCE[0]}")/api-scope.sh" api_scope_report api_scope_state api_scope_verdict 2>/dev/null \
    || _KYKLOS_LOAD_PROBLEM_API_SCOPE_CHECK="${_KYKLOS_LOAD_PROBLEM_API_SCOPE_CHECK:-cannot load ${BASH_SOURCE[0]%/*}/require-lib.sh: the file is missing or failed to load}"
require_lib_into _KYKLOS_LOAD_PROBLEM_API_SCOPE_CHECK "$(dirname "${BASH_SOURCE[0]}")/gitlab-api-base.sh" gitlab_api_base 2>/dev/null \
    || _KYKLOS_LOAD_PROBLEM_API_SCOPE_CHECK="${_KYKLOS_LOAD_PROBLEM_API_SCOPE_CHECK:-cannot load ${BASH_SOURCE[0]%/*}/require-lib.sh: the file is missing or failed to load}"
# A sibling did not load: this script is run, never sourced, so it answers the broken install itself, as the check that
# could not run (exit 3), instead of going on into a function that is not there.
[ -z "$_KYKLOS_LOAD_PROBLEM_API_SCOPE_CHECK" ] || { echo "verdict: cannot check (a broken install: $_KYKLOS_LOAD_PROBLEM_API_SCOPE_CHECK; reinstall or repin the kyklos plugin)"; exit 3; }
state="$(api_scope_state)" || exit 2
# A session with a bridge reads no token, so it needs no API base: the names are judged, the bridge doctor holds the scopes.
api="$(gitlab_api_base 2>/dev/null)" || kyklos_bridge_session || { echo "verdict: cannot check (no GitLab API base is configured)"; exit 3; }
report="$(api_scope_report "$api")"
[ -n "$report" ] && printf '%s\n' "$report"
api_scope_verdict "$state" "$report"; rc=$?
case "$rc" in
    0) echo "verdict: fine ($state)" ;;
    1) if printf '%s\n' "$report" | grep -c ' api-capable ' >/dev/null; then
           echo "verdict: warning ($state): the agent can read a token that can call the GitLab API"
       else
           echo "verdict: warning ($state): a GitLab token is held in the container where the bridge cannot check it, or a switch is set that has no effect in a bridge session"
       fi ;;
    2) echo "verdict: error ($state): the project is host-only, yet the agent can read a token that can call the GitLab API" ;;
esac
exit "$rc"
