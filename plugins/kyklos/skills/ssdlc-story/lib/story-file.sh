#!/usr/bin/env bash
# story-file.sh -- `story file ...`: the files an issue's description and notes link, read and written through the
# KyklosBridge's item-file verbs (item_file_list, item_file_get, item_file_stage, item_file_attach, item_file_replace,
# item_file_delete). The bridge owns every rule: which files an issue links, the links it writes, the caps, Own Lane and
# the audit. This file only moves bytes in chunks (the bridge answers and takes at most one chunk per call), checks the
# whole file's SHA-256, and keeps every local path inside the workspace. Source it; it defines functions only.
#
#   story_file list <id>
#   story_file get <id> <file> [--note <n>] [--out <path>] [--force]
#   story_file attach <id> <path> [--name <name>] [--note <n> | --new-note [--text <text>]]
#   story_file replace <id> <file> <path> [--name <name>] [--note <n> | --place description]
#   story_file delete <id> <file> [--note <n> | --place description]
#
# <file> is the name GitLab wrote, the upload path (/uploads/<secret>/<name>) or the link. The workspace is
# $STORY_FILE_WORKSPACE, else $CLAUDE_PROJECT_DIR, else the current folder; a relative path (and the name the bridge
# answers for a download) is taken from the workspace root, wherever the command runs. rc 0 done; 1 refused or failed (the
# reason on stderr); 2 a usage error.

# shellcheck source=story-jq.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/story-jq.sh"   # story_jq: the one way a value of variable size reaches jq

# The largest chunk one call carries (the bridge refuses more), in bytes.
STORY_FILE_CHUNK_BYTES=$((1024 * 1024))

_story_file_die() { printf 'story file: %s\n' "$1" >&2; return "${2:-1}"; }

# _story_file_workspace -> the workspace root, resolved (symbolic links followed).
_story_file_workspace() {
    local root="${STORY_FILE_WORKSPACE:-${CLAUDE_PROJECT_DIR:-$PWD}}"
    realpath -e -- "$root" 2>/dev/null
}

# _story_file_inside <path> -> the path resolved (links followed, the last part may not exist yet) when it lies inside the
# workspace; refused otherwise. A relative path is taken from the workspace root, not the current folder.
# [CySec] Prevents CWE-22 "Improper Limitation of a Pathname to a Restricted Directory": a file is read from, or written
# to, the workspace only; '..', an absolute path elsewhere or a link that leaves the workspace is refused before any call.
_story_file_inside() {
    local path="$1" root resolved
    root="$(_story_file_workspace)" || { _story_file_die "the workspace folder cannot be resolved"; return 1; }
    case "$path" in
        /*) ;;
        *) path="$root/$path" ;;
    esac
    resolved="$(realpath -m -- "$path" 2>/dev/null)" || { _story_file_die "the path '$path' cannot be resolved"; return 1; }
    case "$resolved/" in
        "$root"/*) printf '%s' "$resolved" ;;
        *) _story_file_die "'$path' is outside the workspace ($root); a file is read from and written to the workspace only"; return 1 ;;
    esac
}

# _story_file_call <verb> <arguments-json> -> the bridge's answer text; rc 1 with the bridge's reason on stderr.
_story_file_call() {
    local text rc
    text="$(coordination_read "$1" "$2")"; rc=$?
    if [ "$rc" -ne 0 ]; then
        _story_file_die "the bridge did not do $1: $(coordination_read_reason)"
        return 1
    fi
    printf '%s' "$text"
}

# _story_file_show <verb> <arguments-json> -> the bridge's answer, pretty-printed; the call's own status.
_story_file_show() {
    local answer
    answer="$(_story_file_call "$1" "$2")" || return 1
    jq . <<<"$answer"
}

_story_file_project() {
    [ -n "${STORY_GITLAB_PROJECT:-}" ] || { _story_file_die "STORY_GITLAB_PROJECT is unset: no project to act in" 2; return 2; }
    printf '%s' "$STORY_GITLAB_PROJECT"
}

# _story_file_stage <file> -> the staged id and the file's SHA-256 ("<id> <sha>"), the file sent in chunks.
_story_file_stage() {
    local file="$1" size offset=0 staged="" chunk args answer
    size="$(wc -c < "$file" | tr -d '[:space:]')"
    [ "${size:-0}" -gt 0 ] || { _story_file_die "'$file' is empty; nothing was sent"; return 1; }
    chunk="$(mktemp "${TMPDIR:-/tmp}/story-file.XXXXXX")" || return 1
    while [ "$offset" -lt "$size" ]; do
        # The chunk reaches jq from a file, never as a command-line argument (one argument is capped at 128 KiB).
        tail -c +"$((offset + 1))" -- "$file" | head -c "$STORY_FILE_CHUNK_BYTES" | base64 -w0 > "$chunk"
        args="$(story_jq -cn --arg p "$(_story_file_project)" --arg s "$staged" --rawfile c "$chunk" \
            '{project:$p, content:$c} + (if $s == "" then {} else {staged:$s} end)')"
        answer="$(_story_file_call item_file_stage "$args")" || { rm -f -- "$chunk"; return 1; }
        staged="$(printf '%s' "$answer" | jq -r '.staged // empty')"
        [ -n "$staged" ] || { rm -f -- "$chunk"; _story_file_die "the bridge answered no staged id"; return 1; }
        offset=$((offset + STORY_FILE_CHUNK_BYTES))
    done
    rm -f -- "$chunk"
    printf '%s %s\n' "$staged" "$(sha256sum -- "$file" | cut -d' ' -f1)"
}

# _story_file_options <args...> -> the options as JSON (note, new_note, text, place, name, out, force), or a usage refusal.
_story_file_options() {
    local json='{}'
    while [ "$#" -gt 0 ]; do
        # Every option that takes a value: one given last without it is a usage error, since `shift 2` with a single
        # argument left removes nothing and the loop would never end.
        case "$1" in
            --note|--text|--place|--name|--out) [ "$#" -ge 2 ] || { _story_file_die "$1 needs a value" 2; return 2; } ;;
        esac
        case "$1" in
            --note) [ -n "${2:-}" ] || { _story_file_die "--note needs a note id" 2; return 2; }; json="$(story_jq -c --arg v "$2" '. + {note:$v}' <<<"$json")"; shift 2 ;;
            --new-note) json="$(jq -c '. + {new_note:"true"}' <<<"$json")"; shift ;;
            --text) json="$(story_jq -c --arg v "${2:-}" '. + {text:$v}' <<<"$json")"; shift 2 ;;
            --place) json="$(story_jq -c --arg v "${2:-}" '. + {place:$v}' <<<"$json")"; shift 2 ;;
            --name) json="$(story_jq -c --arg v "${2:-}" '. + {name:$v}' <<<"$json")"; shift 2 ;;
            --out) json="$(story_jq -c --arg v "${2:-}" '. + {out:$v}' <<<"$json")"; shift 2 ;;
            --force) json="$(jq -c '. + {force:"true"}' <<<"$json")"; shift ;;
            *) _story_file_die "unknown option '$1'" 2; return 2 ;;
        esac
    done
    printf '%s' "$json"
}

_story_file_list() {
    local id="${1:-}"
    [ -n "$id" ] && [ "$#" -eq 1 ] || { _story_file_die "usage: story file list <id>" 2; return 2; }
    _story_file_show item_file_list "$(story_jq -cn --arg p "$(_story_file_project)" --arg i "$id" '{project:$p, id:$i}')"
}

_story_file_get() {
    local id="${1:-}" file="${2:-}" options out target dir part offset=0 args answer done="false" sha="" name length size
    [ -n "$id" ] && [ -n "$file" ] || { _story_file_die "usage: story file get <id> <file> [--note <n>] [--out <path>] [--force]" 2; return 2; }
    shift 2
    options="$(_story_file_options "$@")" || return $?
    out="$(jq -r '.out // empty' <<<"$options")"
    # An output path the agent named is checked before any call; a name the bridge answers is checked on its first chunk.
    if [ -n "$out" ]; then
        _story_file_inside "$out" >/dev/null || return 1
    fi
    while [ "$done" != "true" ]; do
        args="$(story_jq -cn --arg p "$(_story_file_project)" --arg i "$id" --arg f "$file" --arg o "$offset" --json x "$options" \
            '{project:$p, id:$i, file:$f, offset:$o} + ($x | with_entries(select(.key == "note")))')"
        answer="$(_story_file_call item_file_get "$args")" || { [ -n "${part:-}" ] && rm -f -- "$part"; return 1; }
        if [ -z "${part:-}" ]; then
            name="$(jq -r '.name' <<<"$answer")"
            target="$(_story_file_inside "${out:-$name}")" || return 1
            if [ -e "$target" ] && [ "$(jq -r '.force // empty' <<<"$options")" != "true" ]; then
                _story_file_die "'$target' exists; pass --force to overwrite it, or --out another path"; return 1
            fi
            dir="$(dirname -- "$target")"
            mkdir -p -- "$dir" || return 1
            part="$(mktemp "$dir/.story-file.XXXXXX")" || return 1
        fi
        # A malformed answer (no length or done, a chunk past the size it named) stops the loop instead of asking forever:
        # every chunk but the last of an empty file advances by at least one byte and never past the size.
        length="$(jq -r '.length // empty' <<<"$answer")"; size="$(jq -r '.size // empty' <<<"$answer")"
        done="$(jq -r '.done' <<<"$answer")"
        if ! [[ "$length" =~ ^[0-9]+$ && "$size" =~ ^[0-9]+$ && "$done" =~ ^(true|false)$ ]] \
            || { [ "$length" -eq 0 ] && [ "$done" != "true" ]; } || [ "$((offset + length))" -gt "$size" ]; then
            rm -f -- "$part"
            _story_file_die "the bridge answered a malformed chunk (length '$length', size '$size', done '$done'); nothing was written"; return 1
        fi
        jq -r '.content' <<<"$answer" | base64 -d >> "$part" || { rm -f -- "$part"; return 1; }
        offset=$((offset + length))
        sha="$(jq -r '.sha256' <<<"$answer")"
    done
    # [CySec] Prevents CWE-354 "Improper Validation of Integrity Check Value": the file is kept only when its bytes are,
    # whole, the ones the bridge read (its SHA-256); a chunk lost or changed on the way leaves nothing behind.
    if [ "$(sha256sum -- "$part" | cut -d' ' -f1)" != "$sha" ]; then
        rm -f -- "$part"
        _story_file_die "the received bytes do not match the file's SHA-256 ($sha); nothing was written"; return 1
    fi
    mv -f -- "$part" "$target" || return 1
    printf 'wrote %s (%s bytes, SHA-256 %s)\n' "$target" "$(wc -c < "$target" | tr -d '[:space:]')" "$sha"
}

# _story_file_send <verb> <id> <local path> <options-json> [file] -> stages the local file and runs attach or replace.
_story_file_send() {
    local verb="$1" id="$2" path="$3" options="$4" file="${5:-}" source staged sha args
    source="$(_story_file_inside "$path")" || return 1
    [ -f "$source" ] && [ -r "$source" ] || { _story_file_die "no readable file: $path"; return 1; }
    read -r staged sha < <(_story_file_stage "$source") || return 1
    [ -n "$staged" ] || return 1
    args="$(story_jq -cn --arg p "$(_story_file_project)" --arg i "$id" --arg s "$staged" --arg h "$sha" --arg f "$file" \
        --arg n "$(basename -- "$source")" --json x "$options" \
        '{project:$p, id:$i, staged:$s, sha256:$h, name:$n} + (if $f == "" then {} else {file:$f} end)
         + ($x | with_entries(select(.key != "out" and .key != "force")))')"
    _story_file_show "$verb" "$args"
}

_story_file_attach() {
    local id="${1:-}" path="${2:-}" options
    [ -n "$id" ] && [ -n "$path" ] || { _story_file_die "usage: story file attach <id> <path> [--name <name>] [--note <n> | --new-note [--text <text>]]" 2; return 2; }
    shift 2
    options="$(_story_file_options "$@")" || return $?
    _story_file_send item_file_attach "$id" "$path" "$options"
}

_story_file_replace() {
    local id="${1:-}" file="${2:-}" path="${3:-}" options
    [ -n "$id" ] && [ -n "$file" ] && [ -n "$path" ] || { _story_file_die "usage: story file replace <id> <file> <path> [--name <name>] [--note <n> | --place description]" 2; return 2; }
    shift 3
    options="$(_story_file_options "$@")" || return $?
    # Without --name the new file keeps the old name; the bridge decides that, so the local name is sent only when asked.
    if [ "$(jq -r '.name // empty' <<<"$options")" = "" ]; then
        options="$(jq -c '. + {name:""}' <<<"$options")"
    fi
    _story_file_send item_file_replace "$id" "$path" "$options" "$file"
}

_story_file_delete() {
    local id="${1:-}" file="${2:-}" options
    [ -n "$id" ] && [ -n "$file" ] || { _story_file_die "usage: story file delete <id> <file> [--note <n> | --place description]" 2; return 2; }
    shift 2
    options="$(_story_file_options "$@")" || return $?
    _story_file_show item_file_delete "$(story_jq -cn --arg p "$(_story_file_project)" --arg i "$id" --arg f "$file" --json x "$options" \
        '{project:$p, id:$i, file:$f} + $x')"
}

story_file() {
    local sub="${1:-}"
    [ "$#" -gt 0 ] && shift
    command -v jq >/dev/null 2>&1 || { _story_file_die "jq is required"; return 1; }
    case "$sub" in
        list) _story_file_list "$@" ;;
        get) _story_file_get "$@" ;;
        attach) _story_file_attach "$@" ;;
        replace) _story_file_replace "$@" ;;
        delete) _story_file_delete "$@" ;;
        *) _story_file_die "usage: story file list|get|attach|replace|delete <id> ... (see the story tool's help)" 2; return 2 ;;
    esac
}
