#!/usr/bin/env bash
# The first command is one group, read whole before any of it runs: it defines the refusal and checks that this file is
# itself whole (its last line is the end flag). A file cut inside the group defines nothing and fails to parse, so the
# caller's `|| exit 2` refuses; a file cut anywhere after it fails the check below, and kyklos_rulebook_or_refuse names it.
{
# The folder is cut from the path with no external program, so the rulebook loads even where only a few tools are found.
_kyklos_rulebook_dir="${BASH_SOURCE[0]%/*}"; [ "$_kyklos_rulebook_dir" = "${BASH_SOURCE[0]}" ] && _kyklos_rulebook_dir=.

# kyklos_rulebook_or_refuse -> prints the block decision naming the broken install and ends the hook; rc 0 when the rulebook
# loaded whole: its data (_kyklos_rulebook_whole) and this reader to its last line (_kyklos_rulebook_reader_whole, set by
# that line only, so a reader cut short never counts as loaded). Every PreToolUse guard that reaches the rulebook, itself
# or through a library, loads it first, on one line, and asks this function whatever the load answered (tests/
# test-rulebook.sh RB4b holds every guard to this exact form; it cannot be a helper, since the reader is what is broken):
#   . "<hooks>/lib/rulebook.sh" 2>/dev/null || :; declare -F kyklos_rulebook_or_refuse >/dev/null || { echo "kyklos: hooks/lib/rulebook.sh is missing or cut short; reinstall the plugin" >&2; exit 2; }; kyklos_rulebook_or_refuse || exit 2
# The `|| :` keeps a guard running under `set -e` to the refusal. The middle part is for this file itself missing, empty
# or cut inside its first group: the function is then unknown, so the guard names the file on stderr and exits 2, the
# other answer that refuses the tool. At the end of a session the hooks read the end flag instead, and only
# kyklos-continue-guard.sh refuses, once per session, so a broken install never traps the session there.
# [CySec] Prevents CWE-636 "Not Failing Securely": without it, a guard that ends on an unset value or a missing function
# (exit 1, or a "command not found" read as "no") lets the command through. [RiskMitigation RA-01]
kyklos_rulebook_or_refuse() {
    [ "${_kyklos_rulebook_whole:-}" = 1 ] && [ "${_kyklos_rulebook_reader_whole:-}" = 1 ] && return 0
    printf '{"decision":"block","reason":"BLOCKED (%s): the rulebook (hooks/lib/rulebook.sh, or its data hooks/lib/rulebook.generated.sh or hooks/lib/story-grammar.generated.sh) did not load whole (broken install: a file is missing, empty or cut short), so this check cannot run. Reinstall or repin the kyklos plugin.%s"}\n' \
        "${0##*/}" "$(. "$_kyklos_rulebook_dir/help-link.sh" 2>/dev/null && kyklos_help_json_suffix broken-install)"   # sibling-load-ok: the help link is an optional suffix; without it the refusal is printed whole, without the link
    exit 0
}

# [RiskMitigation RA-01] the reader is whole only when its own last line is the end flag; read with builtins alone.
# One read of the whole file, never a loop over its lines: every hook call loads this file, several of them more than once.
_kyklos_rulebook_whole=0; _kyklos_rulebook_reader_whole=0; _kyklos_rulebook_last=''; _kyklos_rulebook_lines=()
mapfile -t _kyklos_rulebook_lines < "${BASH_SOURCE[0]}"
[ "${#_kyklos_rulebook_lines[@]}" -eq 0 ] || _kyklos_rulebook_last="${_kyklos_rulebook_lines[-1]}"
unset _kyklos_rulebook_lines
if [ "$_kyklos_rulebook_last" != '_kyklos_rulebook_reader_whole=1' ]; then
    printf 'kyklos: the rulebook reader %s is cut short; reinstall the plugin.\n' "${BASH_SOURCE[0]}" >&2
    return 2 2>/dev/null || exit 2
fi
}

# rulebook.sh (Kyklos hook lib) - the shell face of the one rulebook (shared/src/DogmaSolutions.Kyklos.Settings/Rules).
# Every hook that judges who may push, the self-drive default, a close mode, the API scopes, the token state or a
# topology asks these functions; none keeps its own copy. The data comes from rulebook.generated.sh, which the C# tests
# write and check; tests/test-rulebook.sh holds the shell answers to the same parity cases as the C# rulebook.
#   kyklos_push_possible            -> rc 0 when KYKLOS_ALLOW_PUSH or KYKLOS_CI_MONITOR is the rulebook's "on" value
#   kyklos_self_driving             -> rc 0 when KYKLOS_CI_SELF_DRIVE (or, unset, the rulebook default) is true
#   kyklos_ci_driven_source         -> rc 0 when the source's branches close through the pipeline
#   kyklos_rule_word_in <list> <w>  -> rc 0 when word <w> is in the space-separated <list>
#   kyklos_topology_row <topology>  -> "<shape> <workflow> <source-folder|->" on stdout; rc 1 for an unknown topology
# The conversation phrases (what a guard matches in the agent's or the person's words, one catalog per language under
# Rules/Phrases) come from conversation-phrases.generated.tsv, which the C# tests write and check the same way:
#   kyklos_conversation_languages   -> the active language codes, one per line, English first
#   kyklos_phrase_pattern <key>     -> the key's patterns in the active languages, joined as "(p1)|(p2)" (grep -E, awk)
#   kyklos_phrase_normalize         -> stdin to stdout: line ends, typographic apostrophes and accents in composed form
#   kyklos_phrase_match <key> <text> -> rc 0 when the text matches, 1 when not, 2 when the table or the key is missing
#   kyklos_rulebook_or_refuse       -> for a PreToolUse guard: the block decision when the rulebook did not load whole
# How a story's text is read (its blocker bullet, its task headings, a task, the blocked-on-user label) comes from
# story-grammar.generated.sh, written from StoryTextGrammar and checked the same way.
# Broken data (missing, empty, cut short) or a reader cut short fails closed: sourcing this file then answers rc 2 with a
# message naming it; a missing phrase table stops only the phrase functions (rc 2, naming the file), so a hook that reads
# no phrase loads.

# Pure helper, defined before the data check so a caller that survives a missing rulebook never meets an undefined function.
kyklos_rule_word_in() { case " $1 " in *" $2 "*) return 0 ;; *) return 1 ;; esac; }

# Every value the two data files hold. tests/test-rulebook.sh and tests/test-story-grammar.sh compare each list with its
# file, so a new value is never left out.
KYKLOS_RULEBOOK_VALUES="KYKLOS_RULE_SWITCH_ON KYKLOS_RULE_PUSH_SWITCHES KYKLOS_RULE_CLOSE_MODES_THAT_PUSH KYKLOS_RULE_MR_CLOSE_MODES \
KYKLOS_RULE_SELF_DRIVE_DEFAULT KYKLOS_RULE_API_CAPABLE_SCOPES KYKLOS_RULE_TOKEN_STATE_VAR KYKLOS_RULE_TOKEN_STATES \
KYKLOS_RULE_TOPOLOGIES KYKLOS_RULE_COMPANION_TOPOLOGIES KYKLOS_RULE_SECRETS_MODES KYKLOS_RULE_TOPOLOGY_ROWS \
KYKLOS_RULE_ISSUE_LINK_WORDS KYKLOS_RULE_ITEM_LINK_WORDS"
KYKLOS_GRAMMAR_VALUES="KYKLOS_RULE_BLOCKED_ON_USER_LABEL KYKLOS_RULE_BLOCKED_ON_BULLET KYKLOS_RULE_BLOCKED_SINCE KYKLOS_RULE_HEADING \
KYKLOS_RULE_TITLE_MARKUP KYKLOS_RULE_TITLE_TAIL KYKLOS_RULE_TASK_TITLE KYKLOS_RULE_OPEN_TASK KYKLOS_RULE_ANY_TASK KYKLOS_RULE_WAITING_TASK"

# _kyklos_rulebook_load <data file> <its values> -> rc 0 when the file loaded and set every value; an empty or cut file is
# as broken as a missing one. The values are cleared first, so one left by an earlier load or by the environment never
# hides the damage.
_kyklos_rulebook_load() {
    local name names
    _kyklos_rulebook_data="$_kyklos_rulebook_dir/$1"
    IFS=' ' read -ra names <<<"$2"
    unset "${names[@]}"
    [ -f "$_kyklos_rulebook_data" ] && [ -r "$_kyklos_rulebook_data" ] || return 1
    # shellcheck source=/dev/null
    . "$_kyklos_rulebook_data" 2>/dev/null || return 1
    for name in "${names[@]}"; do [ -n "${!name:-}" ] || return 1; done
}

# [RiskMitigation RA-01] a broken rulebook stops the caller by name; a guard never goes inert on missing data.
if _kyklos_rulebook_load rulebook.generated.sh "$KYKLOS_RULEBOOK_VALUES" \
    && _kyklos_rulebook_load story-grammar.generated.sh "$KYKLOS_GRAMMAR_VALUES"; then
    _kyklos_rulebook_whole=1
else
    printf 'kyklos: the rulebook data %s is missing, empty or cut short; reinstall the plugin.\n' "$_kyklos_rulebook_data" >&2
    return 2 2>/dev/null || exit 2
fi

kyklos_push_possible() {
    local name
    for name in $KYKLOS_RULE_PUSH_SWITCHES; do
        [ "${!name:-}" = "$KYKLOS_RULE_SWITCH_ON" ] && return 0
    done
    return 1
}

kyklos_self_driving() { [ "${KYKLOS_CI_SELF_DRIVE:-$KYKLOS_RULE_SELF_DRIVE_DEFAULT}" = "true" ]; }

# kyklos_ci_driven_source -> rc 0 when the source's branches close through the pipeline: a gitflow source that
# explicitly drives its own CI (KYKLOS_CI_SELF_DRIVE=true), or that may push and has a push repository. The same rule
# as SessionRules.CiDrivenSource, which the launcher's Check applies.
kyklos_ci_driven_source() {
    [ "${KYKLOS_SOURCE_WORKFLOW:-}" = "gitflow" ] || return 1
    [ "${KYKLOS_CI_SELF_DRIVE:-}" = "true" ] && return 0
    kyklos_push_possible && [ -n "${KYKLOS_PUSH_REPO_URL:-}" ]
}

kyklos_topology_row() {
    local row name rest
    for row in $KYKLOS_RULE_TOPOLOGY_ROWS; do
        name="${row%%:*}"; rest="${row#*:}"
        if [ "$name" = "${1:-}" ]; then
            printf '%s %s %s\n' "${rest%%:*}" "$(printf '%s' "$rest" | cut -d: -f2)" "${rest##*:}"
            return 0
        fi
    done
    return 1
}

# ---- Conversation phrases ------------------------------------------------------------------------------------------
# The table is read once per shell, on the first phrase call (a hook that reads no phrase never reads it). A caller that
# asks for a pattern inside a command substitution may call kyklos_phrases_load first, so the subshell inherits the
# loaded table and an unknown language code is reported once.
_kyklos_phrase_table="$_kyklos_rulebook_dir/conversation-phrases.generated.tsv"

# kyklos_phrases_load -> rc 0 when the table is loaded; rc 2, naming the file, when it is missing or holds no default.
kyklos_phrases_load() {
    [ "${_KYKLOS_PHRASES_LOADED:-}" = 1 ] && return 0
    # [RiskMitigation RA-03] a missing or broken table stops the phrase reader by name; a guard never matches with no
    # phrases (which would let every disguised stop through) and never with a stale copy of its own.
    if [ ! -r "$_kyklos_phrase_table" ]; then
        printf 'kyklos: the conversation phrase table %s is missing; reinstall the plugin.\n' "$_kyklos_phrase_table" >&2
        return 2
    fi
    declare -gA _KYKLOS_PHRASES=() _KYKLOS_PHRASE_ENGINES=()
    local key lang pattern default='' known=' ' tab=$'\t'
    while IFS=$'\t' read -r key lang pattern || [ -n "$key" ]; do
        case "$key" in
            ''|'#'*) continue ;;
            @default-languages) default="$pattern"; continue ;;
            @engines) _KYKLOS_PHRASE_ENGINES["$lang"]="$pattern"; continue ;;
        esac
        _KYKLOS_PHRASES["$key$tab$lang"]="$pattern"
        _KYKLOS_PHRASES["$key"]=1
        kyklos_rule_word_in "$known" "$lang" || known="$known$lang "
    done < "$_kyklos_phrase_table"
    if [ -z "$default" ]; then
        printf 'kyklos: the conversation phrase table %s holds no default language list; reinstall the plugin.\n' "$_kyklos_phrase_table" >&2
        return 2
    fi
    # The active languages: the setting, or the table's default when it is unset or blank; codes trimmed and folded to
    # lower case, an unknown code ignored with one warning line naming it, English always first (the same rule as
    # ConversationLanguages.Parse).
    local value="${KYKLOS_CONVERSATION_LANGUAGES:-}" raw name code chosen=' en ' listed
    [ -n "${value//[[:space:];]/}" ] || value="$default"
    listed="${known# }"; listed="${listed% }"
    # Split on ';' with read -ra, never an unquoted expansion: a '*' in the value is a code, not a file name pattern.
    local -a raws
    IFS=';' read -ra raws <<<"$value"
    for raw in "${raws[@]}"; do
        name="${raw#"${raw%%[![:space:]]*}"}"; name="${name%"${name##*[![:space:]]}"}"
        [ -n "$name" ] || continue
        code="${name,,}"
        if ! kyklos_rule_word_in "$known" "$code"; then
            printf 'kyklos: KYKLOS_CONVERSATION_LANGUAGES names the unknown language code "%s"; it is ignored (known: %s).\n' "$name" "$listed" >&2
        elif ! kyklos_rule_word_in "$chosen" "$code"; then
            chosen="$chosen$code "
        fi
    done
    _KYKLOS_PHRASE_LANGUAGES="${chosen# }"; _KYKLOS_PHRASE_LANGUAGES="${_KYKLOS_PHRASE_LANGUAGES% }"
    _KYKLOS_PHRASES_LOADED=1
}

kyklos_conversation_languages() {
    kyklos_phrases_load || return 2
    local code
    for code in $_KYKLOS_PHRASE_LANGUAGES; do printf '%s\n' "$code"; done
}

# kyklos_phrase_pattern <key> -> the key's pattern of every active language that uses it, each as a group, joined as
# alternatives: "(p1)|(p2)", the same text as ConversationPhrases.Pattern for a grep or awk key. A caller that puts it
# inside a longer expression wraps it in a group of its own. rc 2 for an unknown key, for a key that neither grep nor
# awk reads (its pattern is written for Perl or .NET, which read constructs grep does not), and for a key that no
# active language fills (an empty pattern would match every text).
kyklos_phrase_pattern() {
    kyklos_phrases_load || return 2
    local key="${1:-}" code joined='' one tab=$'\t'
    if [ -z "$key" ] || [ -z "${_KYKLOS_PHRASES[$key]:-}" ]; then
        printf 'kyklos: the conversation phrase table %s holds no key "%s".\n' "$_kyklos_phrase_table" "$key" >&2
        return 2
    fi
    case ",${_KYKLOS_PHRASE_ENGINES[$key]:-}," in
        *,grep,*|*,awk,*) ;;
        *)
            printf 'kyklos: the conversation phrase key "%s" is read by %s, not by grep or awk; read it with its own engine.\n' "$key" "${_KYKLOS_PHRASE_ENGINES[$key]:-no engine}" >&2
            return 2 ;;
    esac
    for code in $_KYKLOS_PHRASE_LANGUAGES; do
        one="${_KYKLOS_PHRASES[$key$tab$code]:-}"
        [ -n "$one" ] || continue
        joined="${joined:+$joined|}($one)"
    done
    if [ -z "$joined" ]; then
        printf 'kyklos: no active language fills the conversation phrase key "%s".\n' "$key" >&2
        return 2
    fi
    printf '%s\n' "$joined"
}

# kyklos_phrase_normalize: stdin to stdout. Windows and old Mac line ends become LF, the typographic apostrophes (U+2019,
# U+2018, U+02BC) a straight one, and a letter followed by a combining accent its composed form, as
# ConversationPhrases.Normalize does. Perl does it where Perl is found (the hooks require it); without Perl only the
# line ends and the apostrophes are handled, in bash alone, so the text survives on a host with no other tool.
kyklos_phrase_normalize() {
    if command -v perl >/dev/null 2>&1; then
        perl -e 'use strict; no warnings; use Unicode::Normalize qw(NFC); binmode(STDIN, ":encoding(UTF-8)"); binmode(STDOUT, ":encoding(UTF-8)"); local $/; my $t = <STDIN>; $t = "" unless defined $t; $t =~ s/\r\n?/\n/g; $t =~ tr/\x{2019}\x{2018}\x{02BC}/\x27\x27\x27/; print NFC($t);'
    else
        local t='' q="'"
        IFS= read -r -d '' t || true
        t="${t//$'\r\n'/$'\n'}"; t="${t//$'\r'/$'\n'}"
        t="${t//$'\342\200\231'/$q}"; t="${t//$'\342\200\230'/$q}"; t="${t//$'\312\274'/$q}"
        printf '%s' "$t"
    fi
}

# The matching engine, chosen once per shell: grep under a UTF-8 locale (it folds accented capitals); else Perl, decoding
# the text; else grep on plain bytes, with one warning line (English matches exactly as before, accented capitals may be
# missed). The probe asks grep to fold a real accented capital, so a locale that is named but not installed is not taken.
_kyklos_phrase_engine_pick() {
    [ -n "${_KYKLOS_PHRASE_ENGINE:-}" ] && return 0
    local loc upper lower
    upper="$(printf '\303\210')"; lower="$(printf '\303\250')"
    for loc in C.UTF-8 C.utf8 en_US.UTF-8 en_US.utf8; do
        # bounded: a locale name, one of four constants
        if printf '%s\n' "$upper" | LC_ALL="$loc" grep -iq -- "$lower" 2>/dev/null; then
            _KYKLOS_PHRASE_ENGINE=grep; _KYKLOS_PHRASE_LOCALE="$loc"; return 0
        fi
    done
    if command -v perl >/dev/null 2>&1; then _KYKLOS_PHRASE_ENGINE=perl; return 0; fi
    _KYKLOS_PHRASE_ENGINE=bytes
    printf 'kyklos: neither a UTF-8 locale nor Perl is available; conversation phrases are matched on plain bytes, so accented capitals may be missed.\n' >&2
}

kyklos_phrase_match() {
    local pattern text rc
    pattern="$(kyklos_phrase_pattern "${1:-}")" || return 2
    text="$(kyklos_phrase_normalize <<<"${2:-}")"
    _kyklos_phrase_engine_pick
    case "$_KYKLOS_PHRASE_ENGINE" in
        grep)  LC_ALL="$_KYKLOS_PHRASE_LOCALE" grep -iEc -- "$pattern" <<<"$text" >/dev/null; rc=$? ;;
        perl)  KYKLOS_PHRASE_RE="$pattern" perl -e 'use strict; no warnings; binmode(STDIN, ":encoding(UTF-8)"); my $p = $ENV{KYKLOS_PHRASE_RE}; utf8::decode($p); my $re = eval { qr/$p/i } or exit 2; while (my $l = <STDIN>) { chomp $l; exit 0 if $l =~ $re; } exit 1;' <<<"$text"; rc=$? ;;
        *)     printf '%s\n' "$text" | LC_ALL=C grep -iEq -- "$pattern"; rc=$? ;;
    esac
    [ "$rc" -le 1 ] || printf 'kyklos: the conversation phrase key "%s" could not be matched (status %s).\n' "${1:-}" "$rc" >&2
    return "$rc"
}

# The end flag: the last line, so it is set only when every function above was read. Nothing may follow it.
_kyklos_rulebook_reader_whole=1
