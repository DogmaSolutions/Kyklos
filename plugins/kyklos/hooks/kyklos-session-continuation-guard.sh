#!/usr/bin/env bash
# kyklos-session-continuation-guard.sh (Kyklos) - ensures the rules are read in full in a fresh container and
# periodically thereafter, to counter context drift: the project's own CLAUDE.md and, where the machine has one, the
# managed policy (Claude Code's organisation-wide CLAUDE.md at its standard path); then, if present, a task-context file
# and an AI_TOOLS.md tooling doc. A container restart wipes the state dir, so the reads are required up front; within a
# container they are re-required every STALE_MINUTES (a new session in the same container inherits the last read).
#
# A rules read counts only when it is a WHOLE read of exactly that file: the Read call names the file's own path (a file
# merely named CLAUDE.md elsewhere does not count), and its offset/limit leave no line out. Claude Code puts both files
# into the context at session start, but in a long session the agent attends less to text read long ago; a re-read of
# the first few lines restored nothing, so it no longer clears the gate. The block also lists the docs/ files the
# project's CLAUDE.md links to, as advice (never required): the full text of each rule lives there.
#
# Wired (see hooks.json):
#   PostToolUse Read                          -> sets the "recently read" markers (never blocks)
#   PreToolUse  Edit|Write|MultiEdit | Bash | Agent
#                                             -> blocks until the rules (+ optional context/AI_TOOLS) are read
. "$(dirname "${BASH_SOURCE[0]}")/lib/json-escape.sh" 2>/dev/null || true   # kyklos_json_escape: the one escaper for text inside a JSON answer
. "$(dirname "${BASH_SOURCE[0]}")/lib/help-link.sh" 2>/dev/null || true     # kyklos_help_json_suffix: the help line every block ends with
. "$(dirname "${BASH_SOURCE[0]}")/lib/seal-rule.sh" 2>/dev/null || true     # kyklos_test_seam: test-only settings act only in a sealed test shell
command -v kyklos_help_json_suffix >/dev/null 2>&1 || kyklos_help_json_suffix() { :; }
command -v kyklos_test_seam >/dev/null 2>&1 || kyklos_test_seam() { :; }   # without the library the test seam is simply ignored (the live behaviour)
set -e +u -o pipefail

_cfg="$(. "$(dirname "${BASH_SOURCE[0]}")/lib/repo-role.sh" 2>/dev/null && repo_companion_root "${CLAUDE_PROJECT_DIR:-$(pwd)}" || printf '%s' "${CLAUDE_PROJECT_DIR:-$(pwd)}")/.claude/standards.env"
. "$(dirname "${BASH_SOURCE[0]}")/lib/standards-env.sh"; load_standards_env "$_cfg"   # PARSE, never source (CWE-829)
STATE_DIR="${KYKLOS_STATE_DIR:-/tmp/kyklos-state}"
mkdir -p "$STATE_DIR"

PROJECT_DIR="${CLAUDE_PROJECT_DIR:-$(pwd)}"
# A project directory inside a companion's nested source (CLAUDE_PROJECT_DIR or the session working directory) is
# resolved to the companion root, where Stories/ and .claude/ live.
. "$(dirname "${BASH_SOURCE[0]}")/lib/repo-role.sh" 2>/dev/null && PROJECT_DIR="$(repo_companion_root "$PROJECT_DIR")"
CLAUDE_MD_READ="$STATE_DIR/claudemd-read-this-session"
PLAN_READ="$STATE_DIR/plan-read-this-session"
AITOOLS_READ="$STATE_DIR/aitools-read-this-session"
POLICY_READ="$STATE_DIR/managed-policy-read-this-session"
STALE_MINUTES="${KYKLOS_CLAUDEMD_STALE_MINUTES:-45}"
HELP_ANCHOR="blocked-the-rules-have-not-been-re-read"
# The Read tool shows at most this many lines when the call names no limit (Claude Code's documented default), so a
# call without a limit is a whole read only of a file that is not longer.
READ_DEFAULT_LINE_WINDOW=2000
PROJECT_RULES="$PROJECT_DIR/CLAUDE.md"

# The operating system, asked once: only Git for Windows, MSYS and Cygwin read a backslash as a path separator and
# ignore the case of file names.
OS_NAME="$(uname -s 2>/dev/null || true)"

# _os_path_spelling <path> -> the path as this operating system spells the same file: on Windows backslashes become
# slashes and letters lower case; elsewhere it is unchanged, since there a backslash is an ordinary character of a file
# name and a name spelled with one is a different file. Nothing is resolved.
# [CySec] CWE-41 (improper resolution of path equivalence): two spellings compare equal only when the operating system
# itself reads them as the same file.
_os_path_spelling() {
    case "$OS_NAME" in
        MINGW*|MSYS*|CYGWIN*) local p="${1//\\//}"; printf '%s' "$p" | tr 'A-Z' 'a-z' ;;
        *)                    printf '%s' "$1" ;;
    esac
}

# managed_policy_path -> Claude Code's managed CLAUDE.md at its standard path for this operating system. The test-only
# setting KYKLOS_MANAGED_POLICY_TEST_PATH replaces it, and acts only in a sealed test shell.
managed_policy_path() {
    local seam
    seam="$(kyklos_test_seam "session-continuation guard" KYKLOS_MANAGED_POLICY_TEST_PATH)"
    if [ -n "$seam" ]; then printf '%s' "$seam"; return 0; fi
    case "$OS_NAME" in
        Darwin)               printf '%s' '/Library/Application Support/ClaudeCode/CLAUDE.md' ;;
        MINGW*|MSYS*|CYGWIN*) printf '%s' 'C:/Program Files/ClaudeCode/CLAUDE.md' ;;
        *)                    printf '%s' '/etc/claude-code/CLAUDE.md' ;;
    esac
}
# The policy gate applies only where the machine has a managed policy the agent can read: a machine without one has
# nothing to re-read, and an unreadable file could never be read to clear the gate.
MANAGED_POLICY="$(managed_policy_path)"
{ [ -f "$MANAGED_POLICY" ] && [ -r "$MANAGED_POLICY" ]; } || MANAGED_POLICY=""

# _norm_path <path> -> the path in one comparable spelling: the operating system's own spelling (_os_path_spelling),
# resolved without needing the file.
_norm_path() {
    local p
    p="$(_os_path_spelling "$1")"
    if command -v realpath >/dev/null 2>&1; then p="$(realpath -m -- "$p" 2>/dev/null || printf '%s' "$p")"; fi
    _os_path_spelling "$p"
}
_same_path() {
    local a b
    a="$(_norm_path "$1")"; b="$(_norm_path "$2")"
    [ -n "$a" ] && [ "$a" = "$b" ]
}
# _line_count <file> -> its number of lines, a last line without a newline included.
_line_count() { awk 'END { print NR }' "$1" 2>/dev/null || printf '0'; }

# _covers_whole_file <file> -> rc 0 when this Read call's offset (when given) starts at the first line and its limit (or,
# without one, the Read tool's default window) reaches the file's last line. A value that is not a plain number counts as
# partial; without jq, any offset or limit counts as partial.
_covers_whole_file() {
    local target="$1" offset="" limit="" lines pair
    if command -v jq >/dev/null 2>&1; then
        # Each Read argument as text: empty when absent or null; a number or a string as itself (the digit check below
        # judges it); any other present value (false, true, an array, an object) as text that is not a number, so the
        # read counts as partial.
        pair="$(printf '%s' "$INPUT" | jq -r '[.tool_input.offset, .tool_input.limit] | map(if . == null then "" elif type == "number" or type == "string" then tostring else "not-a-number" end) | @tsv' 2>/dev/null)" || return 1
        offset="${pair%%$'\t'*}"; limit="${pair#*$'\t'}"
    elif printf '%s' "$INPUT" | grep -cE '"(offset|limit)"[[:space:]]*:' >/dev/null; then
        return 1
    fi
    case "$offset" in ''|null) offset=1 ;; *[!0-9]*) return 1 ;; esac
    case "$limit" in ''|null) limit="$READ_DEFAULT_LINE_WINDOW" ;; *[!0-9]*) return 1 ;; esac
    # Shell arithmetic wraps past 19 digits, so a huge offset could wrap to 1: one with more than 9 digits is partial,
    # and a limit with more than 9 digits reaches any file's end.
    [ "${#offset}" -le 9 ] || return 1
    [ "${#limit}" -le 9 ] || limit=999999999
    [ "$((10#$offset))" -le 1 ] || return 1
    lines="$(_line_count "$target")"
    [ "$((10#$limit))" -ge "$lines" ]
}

# whole_read_of <file> -> rc 0 when this Read call read exactly <file> and every line of it: the call names the file's
# own path and covers the whole file. [CySec] CWE-807 (reliance on untrusted inputs in a security decision): a token
# read of a few lines, or of a look-alike file, never stands for reading the rules.
whole_read_of() {
    local target="$1"
    [ -n "$target" ] && [ -f "$target" ] || return 1
    _same_path "$FILE_PATH" "$target" || return 1
    _covers_whole_file "$target"
}

# allows_policy_read -> rc 0 when this PreToolUse call is a Read of exactly the managed policy, spelled as its standard
# path, covering the whole file. Only that call is pre-approved, so the periodic re-read the gate requires never asks
# the person for a permission; any other call gets no answer and the normal permission flow decides.
# [CySec] CWE-732 / CWE-284 (incorrect permission assignment / improper access control): the approval is scoped to one
# fixed, read-only file that Claude Code already loads into every session; it never names another path, a pattern, a
# resolved link or ".." spelling, or another tool, and it never denies.
allows_policy_read() {
    [ "$TOOL" = "Read" ] && [ "$EVENT" = "PreToolUse" ] && [ -n "$MANAGED_POLICY" ] || return 1
    [ -n "$FILE_PATH" ] && [ "$(_os_path_spelling "$FILE_PATH")" = "$(_os_path_spelling "$MANAGED_POLICY")" ] || return 1
    _covers_whole_file "$MANAGED_POLICY"
}

INPUT="$(cat || true)"
TOOL="$(printf '%s' "$INPUT" | grep -oE '"tool_name"[[:space:]]*:[[:space:]]*"[^"]+' | head -1 | sed -E 's/.*"//' 2>/dev/null || true)"
EVENT="$(printf '%s' "$INPUT" | grep -oE '"hook_event_name"[[:space:]]*:[[:space:]]*"[^"]+' | head -1 | sed -E 's/.*"//' 2>/dev/null || true)"
# [RiskMitigation RA-01] Before a tool runs, a broken rulebook (missing, empty or cut short) refuses by name, except for a
# read, which changes nothing and is how the cause is found. [CySec] CWE-636
if [ "$EVENT" = "PreToolUse" ] && [ "$TOOL" != "Read" ]; then
    . "$(dirname "${BASH_SOURCE[0]}")/lib/rulebook.sh" 2>/dev/null || :; declare -F kyklos_rulebook_or_refuse >/dev/null || { echo "kyklos: hooks/lib/rulebook.sh is missing or cut short; reinstall the plugin" >&2; exit 2; }; kyklos_rulebook_or_refuse || exit 2
fi

# read_file_path -> the Read call's tool_input.file_path, decoded from JSON (an escaped backslash or slash is read as the
# character it stands for); without jq, the raw text between the quotes.
read_file_path() {
    if command -v jq >/dev/null 2>&1; then
        printf '%s' "$INPUT" | jq -r '.tool_input.file_path // empty | strings' 2>/dev/null || true
    else
        printf '%s' "$INPUT" | grep -oE '"file_path"[[:space:]]*:[[:space:]]*"[^"]+' | head -1 | sed -E 's/.*"//' || true
    fi
}

# PreToolUse Read: pre-approve only the whole read of the managed policy; everything else gets no answer.
if [ "$TOOL" = "Read" ] && [ "$EVENT" = "PreToolUse" ]; then
    FILE_PATH="$(read_file_path)"
    if allows_policy_read; then
        printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"allow","permissionDecisionReason":"%s"}}' \
            "$(kyklos_json_escape "session-continuation guard: a whole read of the managed policy, which the rules re-read requires")"
    fi
    exit 0
fi

# Read calls (PostToolUse) SET the markers and never block.
if [ "$TOOL" = "Read" ]; then
    FILE_PATH="$(read_file_path)"
    whole_read_of "$PROJECT_RULES"  && echo read > "$CLAUDE_MD_READ"
    whole_read_of "$MANAGED_POLICY" && echo read > "$POLICY_READ"
    printf '%s' "$FILE_PATH" | grep -ciE '(BACKLOG\.md|Stories/.*\.md|PLAN\.md|plan.*\.md)$' >/dev/null && echo read > "$PLAN_READ"
    printf '%s' "$FILE_PATH" | grep -cE 'AI_TOOLS\.md$' >/dev/null                                      && echo read > "$AITOOLS_READ"
    exit 0
fi

# POST-Bash: interrogating the SSoT restores task context just as reading the mirror does. Under the GitLab backend
# the authority is GitLab, NOT the Stories/BACKLOG.md file (that file is only a generated projection) -- so a live
# GitLab interrogation (a real story subcommand 'story refresh|proof|structure|materialize', or a direct issues-API read) SATISFIES the
# task-context gate. This is why the gate does not FORCE a file read: query the source of truth and you are done.
# Gated to PostToolUse so it never short-circuits the PreToolUse Bash BLOCK (which must still fire on an unread session).
if [ "$TOOL" = "Bash" ] && [ "$EVENT" = "PostToolUse" ]; then
    printf '%s' "$INPUT" | grep -cE 'story[[:space:]]+(refresh|proof|structure|materialize)|/api/v[0-9]+/projects/[0-9]+/issues' \
 >/dev/null        && echo read > "$PLAN_READ"
    exit 0
fi

stale() { [ ! -f "$1" ] || [ -n "$(find "$1" -mmin +"$STALE_MINUTES" 2>/dev/null)" ]; }

# A new project has no CLAUDE.md yet, so Gate 1 cannot be met by reading it: without this admission the first session
# could create nothing at all, not even the file the gate asks for. While the project's own CLAUDE.md does not exist,
# the call that only creates it passes: a Write, Edit or MultiEdit of exactly that path, or a Bash command that is one
# plain 'touch <path>', ': > <path>' or 'cp <file> <path>' and nothing else. Once the file exists, it must be read as
# before. [CySec] CWE-863: the admission is bound to the one path and to commands with no other effect.
creates_project_rules() {
    local target="$PROJECT_DIR/CLAUDE.md" fp cmd cwd p q='["'"'"']?' word='[A-Za-z0-9._/~+@:-]+'
    # A symlink in its place (dangling or not) is not "no CLAUDE.md": writing through it would create its target,
    # anywhere, so the exception never applies to one (CWE-59).
    { [ -e "$target" ] || [ -L "$target" ]; } && return 1
    case "$TOOL" in
        Write|Edit|MultiEdit)
            fp="$(printf '%s' "$INPUT" | grep -oE '"file_path"[[:space:]]*:[[:space:]]*"[^"]+' | head -1 | sed -E 's/.*"//' || true)"
            _same_path "$fp" "$target"; return ;;
        Bash)
            command -v jq >/dev/null 2>&1 || return 1
            cmd="$(printf '%s' "$INPUT" | jq -r '.tool_input.command // empty' 2>/dev/null)" || return 1
            cwd="$(printf '%s' "$INPUT" | jq -r '.cwd // empty' 2>/dev/null)"; cwd="${cwd:-$PROJECT_DIR}"
            # One line, one command: any character the shell reads as a separator, a substitution or an append refuses it.
            case "$cmd" in *$'\n'*|*';'*|*'&'*|*'|'*|*'$'*|*'`'*|*'<'*|*'>>'*|*'('*|*')'*) return 1 ;; esac
            cmd="$(printf '%s' "$cmd" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')"
            if [[ "$cmd" =~ ^touch[[:space:]]+${q}(${word})${q}$ ]] || [[ "$cmd" =~ ^(:|true)?[[:space:]]*\>[[:space:]]*${q}(${word})${q}$ ]] \
                || [[ "$cmd" =~ ^cp[[:space:]]+${q}[A-Za-z0-9._/~+@:][A-Za-z0-9._/~+@:-]*${q}[[:space:]]+${q}(${word})${q}$ ]]; then
                p="${BASH_REMATCH[${#BASH_REMATCH[@]}-1]}"
            else
                return 1
            fi
            case "$p" in /*) ;; *) p="$cwd/$p" ;; esac
            _same_path "$p" "$target"; return ;;
    esac
    return 1
}

# EXEMPT from the PreToolUse Bash block the very commands the block tells the agent to
# run — a whitelisted GitLab interrogation (a real story subcommand: refresh|proof|structure|materialize) or a direct issues-API read.
# These are read-only SoT interrogations that RESTORE context (the PostToolUse handler above then marks it read), so
# blocking them is self-defeating: it would make the very command the block tells the agent to run impossible, leaving
# only "Read the mirror" as the real escape while the message says to interrogate GitLab (a chicken-and-egg). The
# suggested commands MUST be ones the shipped story CLI actually accepts -- 'list'/'show' were suggested but never
# existed, so an agent following the hint hit 'unknown subcommand' and went in circles. Letting the real ones RUN
# closes the loop. Scoped to PreToolUse Bash so it never affects the Edit/Write/Agent gates.
if [ "$TOOL" = "Bash" ] && [ "$EVENT" = "PreToolUse" ]; then
    printf '%s' "$INPUT" | grep -cE 'story[[:space:]]+(refresh|proof|structure|materialize)|/api/v[0-9]+/projects/[0-9]+/issues' \
 >/dev/null        && exit 0
fi

# linked_docs -> the docs/ files the project's CLAUDE.md links to that exist in the project, in order of first mention.
linked_docs() {
    [ -f "$PROJECT_RULES" ] || return 0
    grep -oE '(^|[^A-Za-z0-9_./-])docs/[A-Za-z0-9_./-]+\.md' "$PROJECT_RULES" 2>/dev/null | sed -E 's/^[^d]//' \
        | awk '!seen[$0]++' | while IFS= read -r d; do
            case "$d" in *..*) continue ;; esac
            [ -f "$PROJECT_DIR/$d" ] && printf '%s\n' "$d"
        done
}

# _rules_item <file> <what it is> -> one entry of the files to read, with the limit to pass when the file is longer
# than the Read tool's default window.
_rules_item() {
    local lines
    printf '%s at %s' "$2" "$1"
    [ -f "$1" ] || return 0
    lines="$(_line_count "$1")"
    [ "$lines" -gt "$READ_DEFAULT_LINE_WINDOW" ] && printf ' (it has %s lines, more than the %s the Read tool shows by default: pass a limit of at least %s)' "$lines" "$READ_DEFAULT_LINE_WINDOW" "$lines"
    return 0
}

# Gate 1: the rules (the project's own CLAUDE.md and, where present, the managed policy) read in full recently.
_need_project=0; _need_policy=0
stale "$CLAUDE_MD_READ" && _need_project=1
[ -n "$MANAGED_POLICY" ] && stale "$POLICY_READ" && _need_policy=1
if [ "$_need_project" -eq 1 ] || [ "$_need_policy" -eq 1 ]; then
    # Each file is named by its full path, so the agent reads exactly the file that counts.
    [ "$_need_project" -eq 1 ] && creates_project_rules && exit 0
    _items=""
    [ "$_need_project" -eq 1 ] && _items="$(_rules_item "$PROJECT_RULES" "the project's own CLAUDE.md (the project rules)")"
    if [ "$_need_policy" -eq 1 ]; then
        _policy_item="$(_rules_item "$MANAGED_POLICY" "the managed policy (the engineering policy Claude Code loads for every project on this machine)")"
        _items="${_items:+$_items; and }$_policy_item"
    fi
    _missing=""
    if [ "$_need_project" -eq 1 ] && ! { [ -e "$PROJECT_RULES" ] || [ -L "$PROJECT_RULES" ]; }; then
        _missing=" This project has no CLAUDE.md yet: create it first (the Write tool on exactly $PROJECT_RULES, or one plain 'touch', ': >' or 'cp <file>' command onto that path), which this gate allows while the file does not exist, then read it."
    fi
    _docs_hint=""
    mapfile -t _docs < <(linked_docs)
    if [ "${#_docs[@]}" -gt 0 ]; then
        _shown=("${_docs[@]:0:40}")
        _more=""; [ "${#_docs[@]}" -gt 40 ] && _more=" and $(( ${#_docs[@]} - 40 )) more"
        _list="$(printf '%s, ' "${_shown[@]}")"; _list="${_list%, }"
        _docs_hint=" Advice, not required: the full text of each rule lives in the docs/ files the project's CLAUDE.md links to; re-read the one that covers your current step: ${_list}${_more}."
    fi
    _rules_reason="BLOCKED (session-continuation guard): the rules have not been read in full recently (a fresh container, or more than ${STALE_MINUTES} minutes since the last full read); in a long session the agent attends less to rules it read long ago. Read in full, with no offset or limit that leaves part of the file out: ${_items}. A read of part of a file, or of another file named CLAUDE.md, does not count.${_missing}${_docs_hint}"
    printf '{"decision":"block","reason":"%s%s"}' "$(kyklos_json_escape "$_rules_reason")" "$(kyklos_help_json_suffix "$HELP_ANCHOR")"
    exit 0
fi

# Gate 2: task context, only if the project uses one.
CONTEXT_FILE=""; _ctx_is_backlog=0
if [ -f "$PROJECT_DIR/Stories/BACKLOG.md" ]; then CONTEXT_FILE="Stories/BACKLOG.md (then the ACTIVE story it points to)"; _ctx_is_backlog=1;
elif [ -f "$PROJECT_DIR/PLAN.md" ]; then CONTEXT_FILE="PLAN.md"; fi
if [ -n "$CONTEXT_FILE" ] && stale "$PLAN_READ"; then
    _ctx_note=""
    # Under the GITLAB backend Stories/BACKLOG.md is a DERIVED mirror refreshed only by
    # kyklos-story-mirror-refresh.sh at SessionStart, ONCE per container — yet THIS gate re-demands the read every
    # STALE_MINUTES for the whole session. So a >45-min session's "restore task context" read is served from a
    # never-re-refreshed mirror (a FALSE "context restored"). Fix: on our OWN staleness timer, before forcing the
    # re-read, refresh the mirror from GitLab so the context is actually current. Best-effort + bounded so a slow or
    # unreachable GitLab can NEVER wedge this always-on guard; and if the refresh could not reach GitLab, SAY the
    # mirror may be stale (fail loud) rather than silently presenting a stale projection as fresh context.
    if [ "$_ctx_is_backlog" -eq 1 ] && [ "${STORY_BACKEND:-local}" = gitlab ]; then
        _story="$(dirname "${BASH_SOURCE[0]}")/../skills/ssdlc-story/story"
        if [ -f "$_story" ]; then
            if command -v timeout >/dev/null 2>&1; then
                CLAUDE_PROJECT_DIR="$PROJECT_DIR" timeout 25 bash "$_story" refresh --dir "$PROJECT_DIR/Stories" >/dev/null 2>&1 || true
            else
                CLAUDE_PROJECT_DIR="$PROJECT_DIR" bash "$_story" refresh --dir "$PROJECT_DIR/Stories" >/dev/null 2>&1 || true
            fi
        fi
        if [ -f "$PROJECT_DIR/Stories/.mirror-stale" ]; then
            _ctx_note=" WARNING: GitLab was UNREACHABLE at refresh, so this mirror MAY BE STALE -- re-run 'story refresh' when GitLab is back before trusting task context."
        else
            _ctx_note=" (The mirror was just refreshed from GitLab.)"
        fi
    fi
    # SSoT-first framing: under the GitLab backend the authority is GitLab, and the mirror file is only a projection,
    # so tell the agent to INTERROGATE GitLab (which also satisfies the gate) rather than presenting the file as the
    # thing to read. On the FS backend the file genuinely IS the source of truth, so the plain read message stands.
    if [ "$_ctx_is_backlog" -eq 1 ] && [ "${STORY_BACKEND:-local}" = gitlab ]; then
        _reason="BLOCKED: restore current task context from GitLab (the SSoT for this workspace). Interrogate it directly -- run 'story refresh' (re-syncs the backlog from GitLab), or 'story structure <id>' / 'story proof <id>' for a specific story -- any of which satisfies this gate; the local mirror Stories/BACKLOG.md is only a projection of GitLab (I just refreshed it), not the authority, so reading it also works but is the fallback.$_ctx_note"
    else
        _reason="BLOCKED: task context ($CONTEXT_FILE) has not been read recently. Read it to restore task context.$_ctx_note"
    fi
    printf '{"decision":"block","reason":"%s%s"}' "$(kyklos_json_escape "$_reason")" "$(kyklos_help_json_suffix "$HELP_ANCHOR")"
    exit 0
fi

# Gate 3: AI_TOOLS.md, only if the project has one.
if [ -f "$PROJECT_DIR/AI_TOOLS.md" ] && stale "$AITOOLS_READ"; then
    printf '{"decision":"block","reason":"%s%s"}' "BLOCKED: AI_TOOLS.md exists but has not been read recently. Read it to reload the tooling details before continuing." "$(kyklos_help_json_suffix "$HELP_ANCHOR")"
    exit 0
fi

exit 0
