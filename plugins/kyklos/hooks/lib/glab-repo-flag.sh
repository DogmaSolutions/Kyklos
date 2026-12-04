#!/usr/bin/env bash
# glab-repo-flag.sh (Kyklos hook lib) -- the project a glab command names with its repository flag.
#
# glab acts on the repository it runs in unless the command names another one with -R / --repo (also written
# --repository, attached as -Rgroup/name, or with an equals sign: --repo=group/name, -R=group/name). A guard that reads an
# issue or merge request number from a glab command must read that number in the project the flag names, never in the
# session's own project: the same number there is an unrelated item.
#
# glab_repo_strip <text>       -> the text with every repository flag and its value removed, so the command words read
#                                 the same wherever the flag stands (glab -R a/b issue close 5 == glab issue close 5).
# glab_repo_flag_present <text> -> rc 0 when a repository flag stands in <text> (with or without a value).
# glab_repo_flag_values <text> -> each value a repository flag in <text> carries, one per line, one layer of surrounding
#                                 quotes removed.
# glab_repo_project <value> [api-host]
#                              -> the GitLab project path the value names (group/name, from a path, an https or ssh
#                                 address, or an scp-style git address; a trailing .git dropped). rc 1 when the value
#                                 cannot be read as one (a shell substitution, a quote left over, any other shape), or
#                                 when it is an address on another host than [api-host] (when given): then the project
#                                 cannot be named, and the caller refuses as "cannot verify".
# [CySec] CWE-436 Interpretation Conflict: the guard reads the target project the way glab reads it.
# [CySec] CWE-20 Improper Input Validation: only a project-path shape is ever returned.

_GLAB_REPO_FLAG_RE='(-R|--repo|--repository)([[:space:]]+|=)[^[:space:];|&]+|-R[^[:space:];|&=]+'

glab_repo_strip() {
    printf '%s' "${1:-}" | sed -E "s/(^|[[:space:]])(${_GLAB_REPO_FLAG_RE})/\\1/g"
}

# glab_repo_flag_present <text> -> rc 0 when <text> holds a repository flag in any form, a flag with no value included.
glab_repo_flag_present() {
    printf '%s' "${1:-}" | grep -Ec '(^|[[:space:]])(-R|--repo|--repository)([[:space:]=]|$)|(^|[[:space:]])-R[^[:space:]]' >/dev/null
}

glab_repo_flag_values() {
    printf '%s' "${1:-}" | tr ';|&' '\n\n\n' | awk '
        function unq(v) {
            if (v ~ /^".*"$/ || v ~ /^'"'"'.*'"'"'$/) v = substr(v, 2, length(v) - 2)
            return v
        }
        {
            for (i = 1; i <= NF; i++) {
                w = $i
                if (w == "-R" || w == "--repo" || w == "--repository") { if (i < NF) { i++; print unq($i) } else print ""; continue }
                if (w ~ /^(--repo|--repository|-R)=/) { sub(/^[^=]*=/, "", w); print unq(w); continue }
                if (w ~ /^-R./) { print unq(substr(w, 3)); continue }
            }
        }'
}

glab_repo_project() {
    local value="${1:-}" api_host="${2:-}" host="" path
    case "$value" in
        *'$'*|*'`'*|*'"'*|*"'"*|*'\'*|'') return 1 ;;
    esac
    case "$value" in
        *://*)
            path="${value#*://}"; host="${path%%/*}"; host="${host##*@}"; host="${host%%:*}"; path="${path#*/}" ;;
        *@*:*)
            host="${value#*@}"; host="${host%%:*}"; path="${value#*:}" ;;
        *)
            path="$value" ;;
    esac
    path="${path%/}"; path="${path%.git}"
    if [ -n "$host" ] && [ -n "$api_host" ] && [ "$host" != "$api_host" ]; then return 1; fi
    printf '%s' "$path" | grep -Ec '^[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)+$' >/dev/null || return 1
    case "/$path/" in */./*|*/../*) return 1 ;; esac
    printf '%s' "$path"
}
