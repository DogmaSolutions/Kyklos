#!/usr/bin/env bash
# rm-critical-path.sh - decides whether a shell command runs rm/rmdir on a "critical path", the forms Claude Code's
# built-in "Dangerous rm operation on critical path" check asks about. Source it; it defines functions only.
#
# Why: that check cannot be turned off (bypass mode, allow rules, hooks and the sandbox all leave it on). Unattended,
# it waits two minutes and denies; after three such denials every later one is denied at once. A guard that refuses
# the same forms IMMEDIATELY, naming the safe alternative, turns a stall into a fast, actionable failure. The guard
# errs on the side of refusing: it must never let through a form the built-in check would stop on.
#
# Contract:
#   rm_critical_check <command>   rc 0 = refused (the reason is in RMC_REASON); rc 1 = nothing critical found.
# Context (read at call time, each optional):
#   RMC_CWD          the shell's working directory (default: $PWD)
#   RMC_PROJECT_DIR  the session's project directory (also a working directory)
#   RMC_HOME         the home directory (default: $HOME)
#   RMC_EXTRA_DIRS   additional working directories, one per line
#
# What is analysed: every simple command of the text, including the bodies of ( ... ) subshells, $( ... ) and
# `...` substitutions, `bash|sh|zsh|dash|ksh -c '<script>'` payloads and `eval` arguments, through wrappers such as
# sudo, env, command, nohup, time and xargs (the NAME=value assignments sudo, env and the shell keywords skip before the
# command skipped too), and the commands find runs through -exec, -execdir, -ok and -okdir. A
# target that expands a shell variable without the :? guard is refused too (_rmc_unguarded_variable). Heredoc bodies
# and quoted arguments of other commands are data and are never read as commands (so a script fed to a shell on stdin,
# `bash <<EOF ... EOF`, is not judged). Nesting is bounded (RMC_MAX_DEPTH).

_RMC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
. "$_RMC_DIR/cmd-strip.sh"   # _cmd_strip_heredocs: heredoc bodies are data
. "$_RMC_DIR/shell-scan.sh"  # shell_scan: the simple commands of the text, words unquoted

readonly RMC_MAX_DEPTH=8
# Names a variable is commonly followed by when it points at a system root (e.g. "$PREFIX/usr").
readonly RMC_TOP_LEVEL_NAMES=' bin boot dev etc home lib lib32 lib64 libx32 media mnt opt proc root run sbin srv sys tmp usr var Users Library System Applications Volumes private Windows '
# Marks a `$` the shell does not expand (single-quoted or escaped) in a scanned word, so it is never read as a variable.
readonly RMC_LITERAL_DOLLAR=$'\x01'
readonly RMC_VAR_RE='\$([A-Za-z_][A-Za-z0-9_]*|[0-9@*]|\{[#!]?([A-Za-z_][A-Za-z0-9_]*|[0-9]+)([:]?[-?=+%#/^,][^}]*)?\})'

RMC_REASON=""
RMC_TEXT=""
declare -A RMC_CWD_VARS=()

# _rmc_match_close <text> <index-of-opening-char> <open> <close> -> RMC_POS = index of the matching close char
# (quotes and nesting respected), or the text length when unbalanced. The shared scanner does the reading.
_rmc_match_close() { shell_scan_match_close "$@"; RMC_POS=$SHELL_SCAN_POS; }

# _rmc_scan <text> <depth> - split <text> into simple commands (lib/shell-scan.sh) and judge each with _rmc_simple.
# Stops at the first refusal (RMC_REASON set).
_rmc_scan() {
    SHELL_SCAN_SIMPLE=_rmc_simple SHELL_SCAN_STOP_VAR=RMC_REASON SHELL_SCAN_MAX_DEPTH=$RMC_MAX_DEPTH \
        SHELL_SCAN_LITERAL_DOLLAR=$RMC_LITERAL_DOLLAR shell_scan "$1" "$2" -1
}

# _rmc_unmark_dollar <variable name> - turn the scanner's literal-dollar marker in that variable back into a `$`.
_rmc_unmark_dollar() { printf -v "$1" '%s' "${!1//$RMC_LITERAL_DOLLAR/\$}"; }

# _rmc_scan_script <word> <depth> - judge a word that a shell runs as a script (a -c string, an eval argument, a remote
# command) one nesting level below <depth>. The scanner marks a `$` the shell does not expand in the words it hands to
# a judge; the shell that runs this script expands it, so the marker is turned back into `$` first.
_rmc_scan_script() { local script="$1"; _rmc_unmark_dollar script; _rmc_scan "$script" $(($2 + 1)); }

# _rmc_is_cwd_source <value> -> rc 0 when an assigned value is the working directory: $(pwd), $(git rev-parse
# --show-toplevel), $PWD.
_rmc_is_cwd_source() {
    local v="$1"
    [[ "$v" =~ ^\$\([[:space:]]*(builtin[[:space:]]+)?pwd([[:space:]]+-[LP])?[[:space:]]*\)$ ]] && return 0
    [[ "$v" =~ ^\$\([[:space:]]*git([[:space:]]+-C[[:space:]]+[^[:space:]]+)?[[:space:]]+rev-parse[[:space:]]+--show-toplevel[[:space:]]*\)$ ]] && return 0
    [[ "$v" =~ ^\$(PWD|\{PWD\})$ ]] && return 0
    return 1
}

_rmc_note_assignment() {
    local a="$1" name="${1%%=*}" val="${1#*=}"
    _rmc_is_cwd_source "$val" && RMC_CWD_VARS["$name"]=1
}

# _rmc_brace_items <word> -> rc 0 with RMC_BRACE_ITEMS set to the items of a whole-word brace list ({rm,-f,x} gives
# rm, -f and x; nested braces such as ${x} stay inside their item; empty items are dropped, as the shell drops them);
# rc 1 when the word is not such a list.
_rmc_brace_items() {
    local w="$1" i n=${#1} c depth=0 cur="" commas=0
    RMC_BRACE_ITEMS=()
    [[ "$w" == '{'*'}' ]] && (( n > 2 )) || return 1
    for (( i = 1; i < n - 1; i++ )); do
        c="${w:i:1}"
        case "$c" in
            '{') depth=$((depth + 1)); cur+="$c" ;;
            '}') depth=$((depth - 1)); (( depth < 0 )) && return 1; cur+="$c" ;;
            ',') if (( depth == 0 )); then [ -n "$cur" ] && RMC_BRACE_ITEMS+=("$cur"); cur=""; commas=1; else cur+="$c"; fi ;;
            *) cur+="$c" ;;
        esac
    done
    (( depth == 0 && commas )) || return 1
    [ -n "$cur" ] && RMC_BRACE_ITEMS+=("$cur")
    return 0
}

# _rmc_shell_words <array name> <word>... - the words the shell runs, from the scanner's unquoted words: a whole-word
# brace list is expanded ({rm,-f,$x} runs rm -f $x) and a word is split where it expands IFS (rm${IFS}$x runs rm $x).
# The scanner has already dropped the quotes, so a quoted list or a quoted $IFS is expanded too: that errs toward
# judging more words, never fewer.
_rmc_shell_words() {
    local -n _rsw_out="$1"; shift
    local w split
    local -a braced=() parts=()
    for w in "$@"; do
        if _rmc_brace_items "$w"; then braced+=("${RMC_BRACE_ITEMS[@]}"); else braced+=("$w"); fi
    done
    for w in "${braced[@]}"; do
        if [[ "$w" =~ \$(\{IFS\}|IFS([^A-Za-z0-9_]|$)) ]]; then
            split="${w//\$\{IFS\}/ }"
            while [[ "$split" =~ ^(.*)\$IFS([^A-Za-z0-9_].*)?$ ]]; do split="${BASH_REMATCH[1]} ${BASH_REMATCH[2]}"; done
            read -r -d '' -a parts <<< "$split"
            _rsw_out+=("${parts[@]}")
        else
            _rsw_out+=("$w")
        fi
    done
}

# _rmc_simple <depth> <word>... - judge one simple command (words already unquoted).
_rmc_simple() {
    local depth="$1"; shift
    local -a a=()
    _rmc_shell_words a "$@"
    local k n=${#a[@]} cmd
    # Assignments, wrappers and the commands that only run another command (a -c string, eval, find -exec, ssh, sg,
    # ip netns exec): the shared unwrapper (lib/shell-scan.sh) reads them, noting each assignment and judging each
    # script and each command it runs here.
    SHELL_SCAN_ASSIGNMENT_JUDGE=_rmc_note_assignment SHELL_SCAN_SCRIPT_JUDGE=_rmc_scan_script SHELL_SCAN_EXEC_JUDGE=_rmc_simple \
        shell_scan_unwrap "$depth" "${a[@]}"
    k=$SHELL_SCAN_CMD_INDEX
    (( k >= 0 && k < n )) || return 0
    cmd="${a[k]##*/}"
    case "$cmd" in
        export|local|declare|typeset|readonly)
            local j
            for (( j = k + 1; j < n; j++ )); do [[ "${a[j]}" =~ $SHELL_SCAN_ASSIGNMENT_RE ]] && _rmc_note_assignment "${a[j]}"; done ;;
        rm|rmdir)
            _rmc_rm_args "$cmd" "${a[@]:k+1}" ;;
        rg|ripgrep)
            _rmc_ripgrep_pre "${a[@]:k+1}" ;;
        git)
            _rmc_git_config_commands "$depth" "${a[@]:k+1}" ;;
        *)
            _rmc_embedded_rm "$depth" "$cmd" "${a[@]:k+1}" ;;
    esac
    return 0
}

# Options of ripgrep that take the next word as their value.
readonly RMC_RIPGREP_VALUE_OPTION_RE='^(-[efgtTABCmjMErd]|--(regexp|file|glob|iglob|type|type-not|after-context|before-context|context|max-count|threads|max-columns|encoding|replace|max-depth|pre-glob|type-add|sort|sortr|colors|color|path-separator|ignore-file|max-filesize|engine|dfa-size-limit|regex-size-limit))$'

# _rmc_ripgrep_pre <arg>... - ripgrep runs its --pre command on every file it searches (rg --pre rm x removes every file
# under x). When that command is rm or rmdir, every plain word of the call is judged as a recursive rm target (the
# pattern included: which word is the pattern cannot always be told, so the guard errs toward judging it), and a call
# that names no path searches the working directory, so it is judged as removing it.
_rmc_ripgrep_pre() {
    local -a args=("$@") plain=()
    local j n=$# pre="" w explicit_pattern=0
    for (( j = 0; j < n; j++ )); do
        w="${args[j]}"
        case "$w" in
            --pre) pre="${args[j+1]:-}"; j=$((j + 1)); continue ;;
            --pre=*) pre="${w#--pre=}"; continue ;;
            --) plain+=("${args[@]:j+1}"); break ;;
        esac
        if [[ "$w" =~ $RMC_RIPGREP_VALUE_OPTION_RE ]]; then
            [[ "$w" =~ ^(-[ef]|--regexp|--file)$ ]] && explicit_pattern=1
            j=$((j + 1)); continue
        fi
        [[ "$w" =~ ^(-[ef].+|--regexp=.*|--file=.*)$ ]] && explicit_pattern=1
        [[ "$w" == -?* ]] && continue
        plain+=("$w")
    done
    [[ "${pre##*/}" =~ ^(rm|rmdir)$ ]] || return 0
    (( ${#plain[@]} - (1 - explicit_pattern) > 0 )) || plain+=(.)
    _rmc_rm_args rm -r "${plain[@]}"
    [ -n "$RMC_REASON" ] && RMC_REASON+=" (ripgrep runs its --pre command, ${pre}, on every file it searches)"
    return 0
}

# _rmc_git_config_commands <depth> <arg>... - git runs some settings given with -c through a shell: a `!` alias
# (git -c alias.z='!rm x' z) and the command-valued settings (core.pager, core.editor, core.sshCommand, core.askPass,
# core.fsmonitor, sequence.editor, diff.external, pager.<command>, a `!` credential.helper). Each such value is
# judged as a script. git's own subcommands (git rm) stay git's.
_rmc_git_config_commands() {
    local depth="$1"; shift
    local -a args=("$@")
    local j n=$# kv key val
    for (( j = 0; j < n; j++ )); do
        case "${args[j]}" in
            -c) kv="${args[j+1]:-}"; j=$((j + 1)) ;;
            -C|--git-dir|--work-tree|--namespace|--exec-path|--config-env) j=$((j + 1)); continue ;;
            -*) continue ;;
            *) return 0 ;;   # the subcommand: git's options end here
        esac
        key="${kv%%=*}"; val="${kv#*=}"
        [ "$key" != "$kv" ] || continue
        key="${key,,}"
        case "$key" in
            alias.*|credential.helper) [[ "$val" == '!'* ]] || continue; val="${val#!}" ;;
            core.pager|core.editor|core.sshcommand|core.askpass|core.fsmonitor|sequence.editor|diff.external|pager.*) ;;
            *) continue ;;
        esac
        _rmc_scan_script "$val" "$depth"
        if [ -n "$RMC_REASON" ]; then RMC_REASON+=" (in the git setting ${key}, which git runs through a shell)"; return 0; fi
    done
    return 0
}

# Commands whose arguments are data, or that have an rm subcommand of their own (git rm, docker rm): an rm word among
# their arguments is not the rm command.
readonly RMC_NOT_A_RUNNER=' echo printf cat grep egrep fgrep rg ag sed awk gawk less more head tail wc sort uniq tr cut man info which type whatis apropos help jq yq test [ [[ true false : git docker podman nerdctl buildah kubectl helm npm yarn pnpm svn hg gh glab cargo conda pip pip3 brew dvc dotnet aws gcloud az gsutil rclone mc s3cmd story agent-msg docker-compose podman-compose terraform tofu pm2 lxc incus ctr crictl nvm rustup bundle composer poetry kustomize sops '

# Options known to take a pattern or name as their value, where that value may be the word rm (tar --exclude rm,
# pytest -k rm): an rm word right after one of them is the option's value, not a command. After any other option an rm
# word is judged as the command a wrapper runs (ltrace -f rm, valgrind -q rm, tini -s rm), as before.
readonly RMC_VALUE_OPTION_RE='^(--exclude|--exclude-dir|-k)$'

# _rmc_embedded_rm <depth> <command> <arg>... - the class fix for wrappers the guard does not name (taskset, chrt,
# unshare, runuser, nsenter, chroot, ...): an unknown command that runs its arguments as a command is judged from its
# rm or rmdir word on, as it would run it. The command is read as such a wrapper only when every word before the rm
# word is an option, an option's value (the word right after a bare option such as -u or --reuid), a number or a path.
# A plain word before it (terraform state rm, go mod rm) or rm as the very first argument (docker-compose rm, pm2 rm,
# lxc rm, $tool rm) names a subcommand of the command's own, so the command is left alone; so are the commands in
# RMC_NOT_A_RUNNER (data arguments, or an rm subcommand of their own) whatever their options. A refusal on this path
# says that the rm word was read as the command.
_rmc_embedded_rm() {
    local depth="$1" cmd="$2"; shift 2
    [[ "$RMC_NOT_A_RUNNER" == *" $cmd "* ]] && return 0
    local -a rest=("$@")
    local r w prev=""
    for (( r = 0; r < ${#rest[@]}; r++ )); do
        w="${rest[r]}"
        if [[ "$w" =~ ^((/usr)?/bin/)?(rm|rmdir)$ ]]; then
            (( r == 0 )) && return 0   # rm as the first argument: the command's own subcommand
            # Right after an option known to take a value (RMC_VALUE_OPTION_RE), rm is that value, not a command.
            # [RiskMitigation RA-01] Only the options named there relax so; after any other option the rm is judged,
            # and the suite holds a refused case for each wrapper (ltrace -f, valgrind -q, gdb -q --args, tini -s).
            [[ "$prev" =~ $RMC_VALUE_OPTION_RE ]] && return 0
            _rmc_simple "$depth" "${rest[@]:r}"
            [ -n "$RMC_REASON" ] && RMC_REASON+=" (the word '$w' after '$cmd' was read as the command $cmd runs; if it is a subcommand of $cmd, guard the variable all the same)"
            return 0
        fi
        # A shell after the wrapper's options runs its -c script (unshare -m bash -c '...', nsenter -t 1 sh -c '...').
        if [[ "$w" =~ ^((/usr)?/bin/)?(bash|sh|zsh|dash|ksh)$ ]]; then
            _rmc_simple "$depth" "${rest[@]:r}"
            [ -n "$RMC_REASON" ] && RMC_REASON+=" (the shell '$w' after '$cmd' was read as the command $cmd runs)"
            return 0
        fi
        if [[ "$w" == -* ]] || [[ "$w" =~ ^[0-9][0-9.,:]*$|^0[xX][0-9a-fA-F]+$ ]] || [[ "$w" == */* ]] || [[ "$w" == [.~]* ]] \
            || [[ "$prev" =~ ^(-[A-Za-z]|--[A-Za-z][A-Za-z-]*)$ ]]; then
            prev="$w"; continue
        fi
        return 0   # a plain word: a subcommand name, so the rm after it belongs to the command itself
    done
    return 0
}

# _rmc_rm_args <rm|rmdir> <arg>... - split options from targets and judge each target.
_rmc_rm_args() {
    local tool="$1"; shift
    local recursive=0 endopts=0 t
    local -a targets=()
    for t in "$@"; do
        if (( ! endopts )) && [ "$t" = -- ]; then endopts=1; continue; fi
        if (( ! endopts )) && [[ "$t" == --* ]]; then [ "$t" = --recursive ] && recursive=1; continue; fi
        if (( ! endopts )) && [[ "$t" == -?* ]]; then [[ "$t" == *[rR]* ]] && recursive=1; continue; fi
        targets+=("$t")
    done
    for t in "${targets[@]}"; do
        _rmc_target "$tool" "$recursive" "$t" && return 0
        _rmc_unguarded_variable "$t" && return 0
    done
    return 1
}

# _rmc_norm <absolute path> -> the path with //, /./ and /../ resolved lexically, no trailing slash ("/" for root).
_rmc_norm() {
    local p="$1" seg out=""
    local IFS=/
    local -a parts=()
    for seg in $p; do
        case "$seg" in ''|.) ;; ..) (( ${#parts[@]} )) && unset 'parts[${#parts[@]}-1]' ;; *) parts+=("$seg") ;; esac
    done
    for seg in "${parts[@]}"; do out+="/$seg"; done
    printf '%s' "${out:-/}"
}

# _rmc_is_within <path> <dir> -> rc 0 when <path> is <dir> or inside it (both normalised).
_rmc_is_within() { [ "$1" = "$2" ] || [ "$2" = / ] || [[ "$1" == "$2"/* ]]; }

# _rmc_protected_dir <normalised path> -> prints why the directory itself must not be removed; rc 1 when it may.
_rmc_protected_dir() {
    local p="$1" d
    [ "$p" = / ] && { printf 'the filesystem root'; return 0; }
    [[ "$p" =~ ^/[^/]+$ ]] && { printf 'a direct child of the filesystem root'; return 0; }
    [ -n "$RMC_HOME_N" ] && [ "$p" = "$RMC_HOME_N" ] && { printf 'the home directory'; return 0; }
    for d in "${RMC_WORK_DIRS[@]}"; do
        _rmc_is_within "$d" "$p" && { [ "$d" = "$p" ] && printf 'the working directory' || printf 'a parent of the working directory %s' "$d"; return 0; }
    done
    for d in "${RMC_EXTRA_N[@]}"; do
        _rmc_is_within "$d" "$p" && { [ "$d" = "$p" ] && printf 'an additional working directory' || printf 'a parent of the additional working directory %s' "$d"; return 0; }
    done
    return 1
}

# _rmc_literal <rm|rmdir> <path text with no variables or substitutions> -> rc 0 (RMC_REASON set) when critical.
_rmc_literal() {
    local tool="$1" t="$2" raw="$2" abs why
    case "$t" in
        '~') t="$RMC_HOME_N" ;;
        '~/'*) t="$RMC_HOME_N/${t#\~/}" ;;
        '~'*) return 1 ;;   # another user's home: not judged
    esac
    case "$t" in /*) abs="$t" ;; *) abs="$RMC_CWD_N/$t" ;; esac
    if [[ "$abs" == *[\*\?\[]* ]]; then
        # A glob: judge the directory the first globbed component lives in.
        local pre="${abs%%[\*\?\[]*}" parent
        parent="$(_rmc_norm "${pre%/*}")"; [[ "$pre" == */ ]] && parent="$(_rmc_norm "$pre")"
        [ -n "${pre%/*}" ] || parent=/
        local d
        for d in "${RMC_EXTRA_N[@]}"; do
            _rmc_is_within "$parent" "$d" && { RMC_REASON="'$raw' is a glob under the additional working directory $d"; return 0; }
        done
        why="$(_rmc_protected_dir "$parent")" && { RMC_REASON="'$raw' is a glob directly under $why"; return 0; }
        return 1
    fi
    abs="$(_rmc_norm "$abs")"
    if why="$(_rmc_protected_dir "$abs")"; then
        RMC_REASON="'$raw' is $why"; [ "$abs" = "$raw" ] || RMC_REASON="'$raw' resolves to $abs, $why"
        return 0
    fi
    return 1
}

# _rmc_unquoted_in_text <word> -> rc 0 when the command text holds <word> as written, unquoted: at the start of the text
# or after a blank, never right after a quote or a backslash (the scanner has dropped the quotes, so the original text
# is read for them).
_rmc_unquoted_in_text() {
    local w="$1"
    [[ "${RMC_TEXT:-}" == "$w"* ]] && return 0
    [[ "${RMC_TEXT:-}" == *[[:space:]]"$w"* ]]
}

# _rmc_target <rm|rmdir> <recursive 0|1> <target, unquoted> -> rc 0 (RMC_REASON set) when critical.
_rmc_target() {
    local tool="$1" rec="$2" t="$3" name rest first
    [ -n "$t" ] || return 1
    # A substitution: only-substitution output under a recursive rm is refused; a working-directory substitution is
    # read as that directory; any other leading substitution is judged like a variable.
    if [[ "$t" == '$('* ]]; then
        _rmc_match_close "$t" 1 '(' ')'
        local sub="${t:0:RMC_POS+1}"; rest="${t:RMC_POS+1}"
        if _rmc_is_cwd_source "$sub"; then t="$RMC_CWD_N$rest"
        else
            if [ -z "$rest" ] && (( rec )); then RMC_REASON="'$t' removes, recursively, whatever a command substitution prints"; return 0; fi
            # Unquoted, the output is split into any number of paths (none, many, or a critical one) that cannot be
            # judged beforehand; quoted ("$(cmd)") it is one path, judged like a variable below.
            if [ -z "$rest" ] && _rmc_unquoted_in_text "$t"; then
                RMC_REASON="'$t' is an unquoted command substitution: rm removes every word it prints, which cannot be judged before it runs"; return 0
            fi
            t="\$__SUBST__$rest"
        fi
    fi
    if [[ "$t" =~ ^$RMC_VAR_RE ]]; then
        local ref="${BASH_REMATCH[0]}"
        rest="${t:${#ref}}"
        name="${ref#\$}"; name="${name#\{}"; name="${name%\}}"; name="${name%%[:?=+%#/^,-]*}"; name="${name#[#!]}"
        if [ "$name" = HOME ]; then _rmc_literal "$tool" "$RMC_HOME_N$rest"; return; fi
        if [ "$name" = PWD ] || [ -n "${RMC_CWD_VARS[$name]:-}" ]; then
            _rmc_literal "$tool" "$RMC_CWD_N$rest" && { RMC_REASON="${RMC_REASON} (the variable \$$name holds the working directory)"; return 0; }
            return 1
        fi
    fi
    # Any variable (or substitution) followed by a trailing slash, a glob, or a common top-level name.
    local scan="$t"
    while [[ "$scan" =~ ($RMC_VAR_RE|\$__SUBST__)(.*)$ ]]; do
        rest="${BASH_REMATCH[${#BASH_REMATCH[@]}-1]}"
        local after="${rest#/}"
        if [ "$after" != "$rest" ]; then
            after="${after##/}"
            first="${after%%/*}"
            if [ -z "$first" ]; then RMC_REASON="'$3' ends in a slash directly under a shell variable (an empty variable makes it the filesystem root)"; return 0; fi
            local first_bare="$first"   # a ${VAR:?} expansion holds a '?' that is not a glob
            while [[ "$first_bare" =~ \$\{[^}]*\} ]]; do first_bare="${first_bare/"${BASH_REMATCH[0]}"/}"; done
            if [[ "$first_bare" == *[\*\?\[]* ]]; then RMC_REASON="'$3' is a glob directly under a shell variable"; return 0; fi
            if [[ "$RMC_TOP_LEVEL_NAMES" == *" $first "* ]]; then RMC_REASON="'$3' is a shell variable followed by the common top-level name '$first'"; return 0; fi
        fi
        scan="$rest"
        [[ "$scan" == *'$'* ]] || break
    done
    [[ "$t" == *'$'* ]] && return 1   # a variable we cannot resolve: its own forms were judged above
    _rmc_literal "$tool" "$t"
}

# _rmc_unguarded_variable <target, unquoted> -> rc 0 (RMC_REASON set) when the target expands a shell variable without
# the :? guard. Claude Code's built-in check asks for approval on an rm whose path holds a variable that may be empty
# ("possibly-empty variable path"); ${VAR:?} makes the shell stop on an empty VAR instead, so it is the one form that
# passes. Every expansion counts, wherever it stands in the argument. Not variables of this rule: a `$` the shell does
# not expand (marked by the scanner), the never-empty special parameters ($$ $! $? $# $-, ${#VAR}), and a command
# substitution (judged by _rmc_target). ${arr[i]:?} counts as guarded. The reason names the argument and the first
# unguarded variable; when every unguarded expansion is a plain $NAME or ${NAME}, it gives the argument rewritten with
# each as ${NAME:?}; otherwise (an operator, a subscript, an indirection, which a rewrite would change) it says to
# guard the variable first and then derive the path.
_rmc_unguarded_variable() {
    local t="$1" i=0 n=${#1} c nx inner name first="" fixed="" ref
    local guarded_re='^([A-Za-z_][A-Za-z0-9_]*(\[[^]]*\])?|[0-9]+|[@*]):[?]' plain=1 never_empty_re='^(#.+|[$!?#-])$'
    while (( i < n )); do
        c="${t:i:1}"
        if [ "$c" != '$' ]; then fixed+="$c"; i=$((i + 1)); continue; fi
        nx="${t:i+1:1}"; name=""; ref=""
        case "$nx" in
            '(')
                _rmc_match_close "$t" $((i + 1)) '(' ')'
                fixed+="${t:i:RMC_POS-i+1}"; i=$((RMC_POS + 1)); continue ;;
            '{')
                _rmc_match_close "$t" $((i + 1)) '{' '}'
                ref="${t:i:RMC_POS-i+1}"; inner="${t:i+2:RMC_POS-i-2}"; i=$((RMC_POS + 1))
                if [[ "$inner" =~ $guarded_re ]] || [[ "$inner" =~ $never_empty_re ]]; then
                    fixed+="$ref"; continue
                fi
                [[ "$inner" =~ ^!?([A-Za-z_][A-Za-z0-9_]*|[0-9]+|[@*]) ]] && name="${BASH_REMATCH[1]}"
                [ -n "$name" ] || { fixed+="$ref"; continue; }
                [ "$inner" = "$name" ] || plain=0 ;;   # an operator, a subscript or an indirection
            [A-Za-z_])
                [[ "${t:i+1}" =~ ^[A-Za-z_][A-Za-z0-9_]* ]]; name="${BASH_REMATCH[0]}"; ref="\$$name"; i=$((i + 1 + ${#name})) ;;
            [0-9@*])
                name="$nx"; ref="\$$name"; i=$((i + 2)) ;;
            *)
                fixed+="$c"; i=$((i + 1)); continue ;;
        esac
        [ -n "$first" ] || first="$name"
        fixed+="\${$name:?}"
    done
    [ -n "$first" ] || return 1
    local shown="$t"
    _rmc_unmark_dollar shown; _rmc_unmark_dollar fixed
    RMC_REASON="'$shown' expands the shell variable \$$first without the :? guard (Claude Code asks about an rm on a possibly-empty variable path); "
    if (( plain )); then RMC_REASON+="write the argument as \"$fixed\""
    else RMC_REASON+="guard the variable first, then derive the path: P=\"$shown\" in one step, then rm \"\${P:?}\""; fi
    return 0
}

# rm_critical_mentions_rm <text> -> rc 0 when the text may hold an rm or rmdir word (the cheap pre-filter of the full
# scan). Quotes and backslashes are dropped first, so a name split by quotes (r''m) is whole again. The name must end a
# shell word, and start one: at the text's start, after a separator, a path slash, an assignment's = or a brace, or
# glued after an option's letters (env -Srm, rm${IFS}x). Text where rm only ends another word (perform, confirm) never
# reaches the full scan, so a long ordinary command costs one regex.
rm_critical_mentions_rm() {
    local LC_ALL=C bare="${1//[\'\"\\]/}"
    [[ "$bare" =~ (^|[^A-Za-z0-9_.-]|-[A-Za-z]+)(rm|rmdir)([^A-Za-z0-9_.-]|$) ]]
}

# [CySec] Refuses deletion of critical filesystem paths named by agent-supplied command text (CWE-73, external control
# of a file path; CWE-1286). [RiskMitigation RA-01] The command text is only ever read as a string: nothing in it is
# evaluated or executed, and nesting is bounded by RMC_MAX_DEPTH (CWE-78, CWE-674).
rm_critical_check() {
    local LC_ALL=C   # byte offsets: substring access stays cheap on long commands; only ASCII characters split words
    RMC_REASON=""; RMC_CWD_VARS=()
    local text="$1" d
    rm_critical_mentions_rm "$text" || return 1
    RMC_TEXT="$text"
    RMC_HOME_N=""; [ -n "${RMC_HOME:-${HOME:-}}" ] && RMC_HOME_N="$(_rmc_norm "${RMC_HOME:-$HOME}")"
    RMC_CWD_N="$(_rmc_norm "${RMC_CWD:-$PWD}")"
    RMC_WORK_DIRS=("$RMC_CWD_N")
    [ -n "${RMC_PROJECT_DIR:-}" ] && RMC_WORK_DIRS+=("$(_rmc_norm "$RMC_PROJECT_DIR")")
    RMC_EXTRA_N=()
    while IFS= read -r d; do
        [ -n "$d" ] || continue
        case "$d" in '~') d="$RMC_HOME_N" ;; '~/'*) d="$RMC_HOME_N/${d#\~/}" ;; /*) : ;; *) d="$RMC_CWD_N/$d" ;; esac
        RMC_EXTRA_N+=("$(_rmc_norm "$d")")
    done <<< "${RMC_EXTRA_DIRS:-}"
    text="$(printf '%s\n' "$text" | _cmd_strip_heredocs)"
    _rmc_scan "$text" 0
    [ -n "$RMC_REASON" ]
}
