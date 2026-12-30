#!/usr/bin/env bash
# api-scope.sh -- which GitLab tokens can the agent in this container read, and which of them can call the API?
# Source it; it defines functions only.
#
# A project whose api-scoped token is host-only (the bridge uses it, the agent's secret_read is refused) must never
# get an API-capable token back into the agent's reach. These functions look at exactly what the agent can read:
# the names the bridge serves (KYKLOS_BRIDGE_SECRETS) and token variables in the environment. Each readable GitLab
# token is introspected with GET /personal_access_tokens/self through gitlab_curl, so the value never reaches a
# variable of this script, a trace, a log or the output: only its scopes are printed.
#
#   api_scope_names                 -> candidate names, one per line (bridge-served names + *TOKEN* variables)
#   api_scope_probe <name> <api>    -> one line: "<name> api-capable <scopes>" | "<name> ok <scopes>" |
#                                      "<name> not-readable" | "<name> not-checked <reason>" |
#                                      "<name> bridge-held <where its scopes are>" | "<name> container-held <reason>"
#                                      In a session with a bridge no token is read: a served name is bridge-held (the
#                                      bridge doctor's tokens.served-scopes check reads its scopes on the host), and a
#                                      GitLab-named variable in the container's environment is container-held (a
#                                      warning: its value sits in the container, unchecked); only names are looked at.
#   api_scope_state                 -> the state the launcher told the container (KYKLOS_CONTAINER_API_TOKEN_STATE:
#                                      none | host-only | allowed; unset = allowed); rc 2 and a message for any other
#   api_scope_report <api>          -> one probe line per candidate name
#   api_scope_verdict <state> <report> -> rc 0 fine | 1 warning (api-capable token readable, not host-only; a
#                                      GitLab-named token held in the container of a bridge session; the dead direct-CI
#                                      switch set in a bridge session) | 2 error (api-capable token readable while host-only)

_KYKLOS_LOAD_PROBLEM_API_SCOPE=""
declare -F require_lib_into >/dev/null || . "$(dirname "${BASH_SOURCE[0]}")/require-lib.sh" 2>/dev/null   # sibling-load-ok: without it the next load fails and names require-lib.sh
require_lib_into _KYKLOS_LOAD_PROBLEM_API_SCOPE "$(dirname "${BASH_SOURCE[0]}")/gitlab-curl.sh" gitlab_curl gitlab_token_present 2>/dev/null \
    || _KYKLOS_LOAD_PROBLEM_API_SCOPE="${_KYKLOS_LOAD_PROBLEM_API_SCOPE:-cannot load ${BASH_SOURCE[0]%/*}/require-lib.sh: the file is missing or failed to load}"
# shellcheck source=/dev/null
require_lib_into _KYKLOS_LOAD_PROBLEM_API_SCOPE "$(dirname "${BASH_SOURCE[0]}")/rulebook.sh" kyklos_rule_word_in 2>/dev/null \
    || _KYKLOS_LOAD_PROBLEM_API_SCOPE="${_KYKLOS_LOAD_PROBLEM_API_SCOPE:-cannot load ${BASH_SOURCE[0]%/*}/require-lib.sh: the file is missing or failed to load}"

# Variables that hold the container's own plumbing, never a GitLab token the agent should be judged on.
# Also skipped: settings that hold the NAME of a token (*_TOKEN_ENV, *_TOKEN_NAME), not a token.
_API_SCOPE_IGNORED_VARS='^(KYKLOS_BRIDGE_AUTH_TOKEN|CLAUDE_CODE_OAUTH_TOKEN|CLAUDE_CODE_MESSAGING_TOKEN|ANTHROPIC_AUTH_TOKEN|GITHUB_TOKEN|.*_TOKEN_ENV|.*_TOKEN_NAME)$'

api_scope_names() {
    {
        printf '%s\n' "${KYKLOS_BRIDGE_SECRETS:-}" | tr ';, ' '\n\n\n'
        compgen -e | grep -E 'TOKEN' || true
    } | grep -E '^[A-Za-z_][A-Za-z0-9_]*$' | grep -vE "$_API_SCOPE_IGNORED_VARS" | sort -u
}

api_scope_probe() {
    local name="$1" api="$2" resp code body scopes
    case "$name" in
        *GITLAB*|*Gitlab*|*gitlab*) ;;
        *) printf '%s not-checked not a GitLab token name\n' "$name"; return 0 ;;
    esac
    if kyklos_bridge_session; then
        # [CySec] CWE-522: a session with a bridge never reads a GitLab token to learn its scopes; names only.
        if grep -qxF -- "$name" <<<"$(compgen -e)"; then
            printf '%s container-held unchecked: its value is held in the container environment, where the bridge cannot check it; keep it on the host (served by the bridge) instead\n' "$name"
        else
            printf '%s bridge-held held on the host by the bridge; its scopes are in the bridge doctor (check tokens.served-scopes, run kyklos:health)\n' "$name"
        fi
        return 0
    fi
    if ! gitlab_token_present "$name"; then
        printf '%s not-readable\n' "$name"; return 0
    fi
    resp="$(gitlab_curl "$name" -s --max-time 12 -w $'\n%{http_code}' "$api/personal_access_tokens/self" 2>/dev/null)" || {
        printf '%s not-checked GitLab did not answer\n' "$name"; return 0; }
    code="$(printf '%s' "$resp" | tail -n1)"; body="$(printf '%s' "$resp" | sed '$d')"
    case "$code" in
        200) ;;
        401) printf '%s not-checked GitLab refused the token (expired or revoked)\n' "$name"; return 0 ;;
        *)   printf '%s not-checked GitLab answered %s\n' "$name" "${code:-nothing}"; return 0 ;;
    esac
    scopes="$(printf '%s' "$body" | jq -r '(.scopes // []) | join(",")' 2>/dev/null)" || {
        printf '%s not-checked unreadable answer\n' "$name"; return 0; }
    local scope
    for scope in ${scopes//,/ }; do
        if kyklos_rule_word_in "$KYKLOS_RULE_API_CAPABLE_SCOPES" "$scope"; then
            printf '%s api-capable %s\n' "$name" "$scopes"; return 0
        fi
    done
    printf '%s ok %s\n' "$name" "${scopes:-none}"
}

# The token state the launcher told this container (the rulebook names the variable and its values: none, host-only,
# allowed). Unset means an older launcher that tells nothing: judged as allowed (a warning, never an error).
api_scope_state() {
    local var="$KYKLOS_RULE_TOKEN_STATE_VAR" s
    s="${!var:-allowed}"
    if kyklos_rule_word_in "$KYKLOS_RULE_TOKEN_STATES" "$s"; then
        printf '%s' "$s"
    else
        printf 'kyklos: %s must be one of %s, not "%s".\n' "$var" "$KYKLOS_RULE_TOKEN_STATES" "$s" >&2
        return 2
    fi
}

api_scope_report() {
    local api="$1" n
    while IFS= read -r n; do
        [ -n "$n" ] && api_scope_probe "$n" "$api"
    done < <(api_scope_names)
    # The old direct-CI switch does nothing in a session with a bridge (lib/ci-access.sh): say so, so it gets removed.
    if kyklos_bridge_session && [ "${KYKLOS_CI_DIRECT_TOKEN:-0}" = 1 ]; then
        printf 'KYKLOS_CI_DIRECT_TOKEN dead-switch has no effect in a bridge session; remove it\n'
    fi
}

api_scope_verdict() {
    local state="$1" report="$2"
    if printf '%s\n' "$report" | grep -c ' api-capable ' >/dev/null; then
        [ "$state" = host-only ] && return 2
        return 1
    fi
    printf '%s\n' "$report" | grep -cE ' (container-held|dead-switch) ' >/dev/null && return 1
    return 0
}

# A sibling this library loads did not load: the functions above are still defined (a guard that loads this file bare
# keeps its fallbacks), and the loader is told which file is missing (require_lib quotes REQUIRE_LIB_PROBLEM).
if [ -n "$_KYKLOS_LOAD_PROBLEM_API_SCOPE" ]; then
    # shellcheck disable=SC2034  # read by the loader (lib/require-lib.sh), which quotes it in its refusal
    REQUIRE_LIB_PROBLEM="$_KYKLOS_LOAD_PROBLEM_API_SCOPE"
    return 1
fi
