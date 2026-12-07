#!/usr/bin/env bash
# audience-lint-allow.sh - the reader of a reviewed allow list in the audience-lint allow format, shared by the
# audience lint (and through it the external disclosure scan) and the public-source-refs write guard, so a line the
# list admits in a repository's scan is admitted by the guard too. Source it; it defines functions only.
#
# Format, one entry per line: <path glob><TAB><ERE the hit line "N:text" must match><TAB><reason>. Blank lines and
# lines starting with # are skipped. An entry without a reason, or whose pattern matches an empty line (it would admit
# every hit in its paths), is refused.
#
#   al_allow_load <file>                  rc 0 with the entries loaded into AL_ALLOW_GLOBS / AL_ALLOW_RES; rc 2 with
#                                         the reason on stderr when the file cannot be read or an entry is malformed.
#   al_allow_covers <path> <hit line> [grep option...]
#                                         rc 0 when an entry whose glob matches <path> has a pattern matching the hit
#                                         line ("N:text"); the options (for example -i) are passed to grep.

# shell options: inherited from the caller (a sourced-only library; it never runs on its own).

AL_ALLOW_GLOBS=(); AL_ALLOW_RES=()

al_allow_load() {
    local file="$1" glob re why
    AL_ALLOW_GLOBS=(); AL_ALLOW_RES=()
    if [ ! -r "$file" ]; then
        echo "audience-lint: allow-list not readable: $file" >&2
        return 2
    fi
    while IFS=$'\t' read -r glob re why; do
        case "$glob" in ''|'#'*) continue ;; esac
        if [ -z "$re" ] || [ -z "$why" ]; then
            echo "audience-lint: allow-list entry needs <glob><TAB><regex><TAB><reason>: $glob" >&2
            return 2
        fi
        # [CySec] CWE-183 (permissive list): an entry whose pattern matches an empty line would admit every hit in its
        # paths, a blanket skip; it is refused.
        if printf '\n' | grep -cE -- "$re" 2>/dev/null >/dev/null; then
            echo "audience-lint: allow-list entry matches any line (too broad; name the exact fixture line): $glob" >&2
            return 2
        fi
        AL_ALLOW_GLOBS+=("$glob"); AL_ALLOW_RES+=("$re")
    done < "$file"
    return 0
}

al_allow_covers() {
    local path="$1" hit="$2" i; shift 2
    for i in "${!AL_ALLOW_GLOBS[@]}"; do
        # shellcheck disable=SC2053  # the glob is intentionally unquoted: it is a pattern, not a literal
        [[ "$path" == ${AL_ALLOW_GLOBS[$i]} ]] || continue
        printf '%s\n' "$hit" | grep -cE "$@" -- "${AL_ALLOW_RES[$i]}" >/dev/null && return 0
    done
    return 1
}
