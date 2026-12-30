#!/usr/bin/env bash
# shell-scan.sh - split shell command text into its simple commands, the way the shell reads them, and hand each one,
# with its words unquoted, to a judge. Shared by the guards that judge what a command runs (the rm critical-path guard,
# the bounded test-run guard). Source it; it defines functions only, and never evaluates or runs the text.
#
#   shell_scan <text> <depth> <base-offset>
#       Calls the function named by SHELL_SCAN_SIMPLE once per simple command, as `<judge> <depth> <word>...`, with the
#       words unquoted and redirections removed. Before each call SHELL_SCAN_OFFSETS holds, per word, the byte offset of
#       the word's first character in the top-level text, or -1 when the word comes from text that is not a literal
#       part of it (a shell's -c string, an eval argument); a judge that recurses copies the array first. <base-offset>
#       is the offset of <text> in the top-level text (0 for the top level, -1 when unknown). The bodies of ( ... )
#       subshells, $( ... ) and `...` substitutions are scanned at <depth>+1; a judge scans a -c string or an eval
#       argument itself, by calling shell_scan again with base -1. Nesting stops at SHELL_SCAN_MAX_DEPTH (default 8).
#       When SHELL_SCAN_STOP_VAR names a variable, the scan stops as soon as that variable is not empty.
#       When SHELL_SCAN_LITERAL_DOLLAR is set (one character that never appears in command text), a `$` the shell does
#       not expand (inside single quotes, or escaped as `\$`) is written as that character instead of `$`, so a judge can
#       tell a literal dollar from an expansion; a judge that rescans a word as a script (a -c string, an eval argument)
#       turns it back into `$` first, because that shell expands it.
#       SHELL_SCAN_HERESTRINGS holds, per call, the unquoted words the simple command reads as a here-string (`<<< word`),
#       which a judge may read as the standard input of the command (a shell runs it).
#       SHELL_SCAN_PIPE_IN holds the words of the simple command piped into this one (`a | b`: a's words when b is
#       judged; empty when none), and SHELL_SCAN_STDIN_FILE the file a plain `< file` redirects into it (empty when none).
#       SHELL_SCAN_ENDED_BY holds the separator that ended the simple command: `;`, `&&`, `||`, `|`, `&`, `newline`,
#       `(` (a subshell starts right after it), `)`, `{`, `}`, or `end` (the end of the text read). SHELL_SCAN_SCOPE is
#       the id of the read the command belongs to: 0 for the top-level text, a new id for each ( ... ) subshell,
#       $( ... ), `...` or <( ... ) body and for each script a judge reads again; SHELL_SCAN_SCOPE_PARENT is the id of
#       the read that started it (-1 at the top). A body is read when the scanner reaches it, before the command that
#       holds it is handed out, so a judge that keeps state per scope can start a new scope from its parent's state at
#       that moment. A command ended by `|` or `&`, or one with SHELL_SCAN_PIPE_IN set, runs in a shell of its own.
#       Nesting deeper than SHELL_SCAN_MAX_DEPTH is not read: SHELL_SCAN_TRUNCATED is then 1 (a top-level read, depth
#       0, sets it back to 0 first), so a judge that must not miss a command can refuse instead.
#   shell_scan_unwrap <depth> <word>...
#       The command a simple command really runs, read through assignments, wrappers and the commands that hand on a
#       script or a command (see the function's own comment): SHELL_SCAN_CMD_INDEX is the index of the command word,
#       or -1.
#   shell_scan_match_close <text> <index-of-opening-char> <open> <close>
#       SHELL_SCAN_POS = the index of the matching close character (quotes and nesting respected), or the text length
#       when the text is unbalanced.
#   SHELL_SCAN_ASSIGNMENT_RE, SHELL_SCAN_ASSIGNMENTS_FOLLOW_RE
#       A shell assignment word (NAME=value), and the words after which such assignments come before the command as
#       they do at a command's start: sudo (sudo NAME=value command) and the shell keywords a command may follow
#       (then A=1 cmd, ! A=1 cmd, time A=1 cmd). A judge skips them before it names the command, so an assignment's
#       value (A=/x/timeout) is never taken for the command.
#
# Heredoc bodies are not removed here: the caller strips them first (cmd-strip.sh, _cmd_strip_heredocs), because they
# are data. The caller sets LC_ALL=C so that offsets are byte offsets.
# [CySec] CWE-436 (Interpretation Conflict): a guard reads the command words the way the shell does, quotes and
# substitutions included. [RiskMitigation RA-01] The text is only read as a string (CWE-78); nesting is bounded (CWE-674).

# shellcheck disable=SC2034  # read by the judges that source this file
SHELL_SCAN_ASSIGNMENT_RE='^[A-Za-z_][A-Za-z0-9_]*='
# shellcheck disable=SC2034  # read by the judges that source this file
SHELL_SCAN_ASSIGNMENTS_FOLLOW_RE='^(sudo|then|do|else|elif|if|while|until|!|time)$'
_SHELL_SCAN_PLAIN_RUN_RE=$'^[^\'"\\\\$`[:space:];|&<>(){}#]+'
_SHELL_SCAN_DQ_RUN_RE=$'^[^"\\\\$`]+'

shell_scan_match_close() {
    local s="$1" i=$(($2 + 1)) open="$3" close="$4" n=${#1} depth=1 c
    while (( i < n )); do
        c="${s:i:1}"
        case "$c" in
            \\) i=$((i + 2)); continue ;;
            "'") if [ "$open" != '`' ]; then local rest="${s:i+1}" ; local k="${rest%%\'*}"; i=$((i + ${#k} + 2)); continue; fi ;;
            '"') local j=$((i + 1))
                 while (( j < n )); do
                     case "${s:j:1}" in \\) j=$((j + 2)); continue ;; '"') break ;; esac
                     j=$((j + 1))
                 done
                 i=$((j + 1)); continue ;;
        esac
        if [ "$c" = "$close" ]; then
            depth=$((depth - 1)); (( depth == 0 )) && { SHELL_SCAN_POS=$i; return 0; }
        elif [ "$c" = "$open" ] && [ "$open" != "$close" ]; then
            depth=$((depth + 1))
        fi
        i=$((i + 1))
    done
    SHELL_SCAN_POS=$n
}

# _shell_scan_stopped -> rc 0 when the caller asked the scan to stop.
_shell_scan_stopped() { [ -n "${SHELL_SCAN_STOP_VAR:-}" ] && [ -n "${!SHELL_SCAN_STOP_VAR:-}" ]; }

shell_scan() {
    local s="$1" depth="$2" base="${3:--1}"
    # A top-level read starts with no truncation and scope ids from 0; a deeper one past the limit is cut short, and says
    # so, so a judge that must not miss a command can refuse instead of answering on a partial read.
    (( depth == 0 )) && { SHELL_SCAN_TRUNCATED=0; _SHELL_SCAN_SCOPE_NEXT=0; }
    (( depth > ${SHELL_SCAN_MAX_DEPTH:-8} )) && { SHELL_SCAN_TRUNCATED=1; return 0; }
    # This read is one scope: the top level is 0, every body and script read below it gets a new id; its parent is the
    # scope of the read that started it (the caller's _ssc_scope, seen through bash's dynamic scoping), -1 at the top.
    local _ssc_parent=-1
    (( depth > 0 )) && _ssc_parent="${_ssc_scope:-0}"
    local _ssc_scope=0
    if (( depth > 0 )); then _SHELL_SCAN_SCOPE_NEXT=$(( ${_SHELL_SCAN_SCOPE_NEXT:-0} + 1 )); _ssc_scope=$_SHELL_SCAN_SCOPE_NEXT; fi
    local -a words=() offs=() heres=() pipein=()
    local w="" inw=0 i=0 n=${#1} c nx body end skipnext=0 wstart=0 herenext=0 stdinnext=0 stdinfile="" piping=0
    _flush_word() {
        if (( inw )); then
            if (( skipnext )); then
                skipnext=0; (( herenext )) && heres+=("$w"); (( stdinnext )) && stdinfile="$w"; herenext=0; stdinnext=0
            else words+=("$w"); offs+=($(( base < 0 ? -1 : base + wstart ))); fi
        fi
        w=""; inw=0
    }
    _flush_cmd() {
        _flush_word
        if (( ${#words[@]} )); then
            # shellcheck disable=SC2034  # read by the judge
            SHELL_SCAN_ENDED_BY="$1"
            # shellcheck disable=SC2034  # read by the judge
            SHELL_SCAN_SCOPE=$_ssc_scope
            # shellcheck disable=SC2034  # read by the judge
            SHELL_SCAN_SCOPE_PARENT=$_ssc_parent
            # shellcheck disable=SC2034  # read by the judge
            SHELL_SCAN_OFFSETS=("${offs[@]}")
            # shellcheck disable=SC2034  # read by the judge
            SHELL_SCAN_HERESTRINGS=("${heres[@]}")
            # shellcheck disable=SC2034  # read by the judge
            SHELL_SCAN_PIPE_IN=("${pipein[@]}")
            # shellcheck disable=SC2034  # read by the judge
            SHELL_SCAN_STDIN_FILE="$stdinfile"
            "$SHELL_SCAN_SIMPLE" "$depth" "${words[@]}"
            if (( piping )); then pipein=("${words[@]}"); else pipein=(); fi
        fi
        piping=0
        words=(); offs=(); heres=(); stdinfile=""
    }
    while (( i < n )); do
        _shell_scan_stopped && return 0
        c="${s:i:1}"; nx="${s:i+1:1}"
        if (( ! inw )); then
            case "$c" in ' '|$'\t'|$'\r'|';'|'|'|$'\n'|'&'|'<'|'>'|'('|')'|'{'|'}'|'#') ;; *) wstart=$i ;; esac
        fi
        case "$c" in
            "'")
                local rest="${s:i+1}"; local lit="${rest%%\'*}"
                [ -n "${SHELL_SCAN_LITERAL_DOLLAR:-}" ] && w+="${lit//\$/$SHELL_SCAN_LITERAL_DOLLAR}" || w+="$lit"
                inw=1; i=$((i + ${#lit} + 2)) ;;
            '"')
                inw=1; i=$((i + 1))
                while (( i < n )); do
                    c="${s:i:1}"
                    case "$c" in
                        \\) case "${s:i+1:1}" in
                               '$') w+="${SHELL_SCAN_LITERAL_DOLLAR:-\$}" ;;
                               '"'|'\'|'`') w+="${s:i+1:1}" ;;
                               *) w+="\\${s:i+1:1}" ;;
                           esac; i=$((i + 2)) ;;
                        '"') i=$((i + 1)); break ;;
                        '$') if [ "${s:i+1:1}" = '(' ]; then
                                 shell_scan_match_close "$s" $((i + 1)) '(' ')'; end=$SHELL_SCAN_POS; body="${s:i+2:end-i-2}"
                                 shell_scan "$body" $((depth + 1)) $(( base < 0 ? -1 : base + i + 2 )); w+="\$($body)"; i=$((end + 1))
                             elif [ "${s:i+1:1}" = '{' ]; then
                                 shell_scan_match_close "$s" $((i + 1)) '{' '}'; w+="${s:i:SHELL_SCAN_POS-i+1}"; i=$((SHELL_SCAN_POS + 1))
                             else w+='$'; i=$((i + 1)); fi ;;
                        '`') shell_scan_match_close "$s" "$i" '`' '`'; end=$SHELL_SCAN_POS; body="${s:i+1:end-i-1}"
                             shell_scan "$body" $((depth + 1)) $(( base < 0 ? -1 : base + i + 1 )); w+="\$($body)"; i=$((end + 1)) ;;
                        *) if [[ "${s:i:512}" =~ $_SHELL_SCAN_DQ_RUN_RE ]]; then w+="${BASH_REMATCH[0]}"; i=$((i + ${#BASH_REMATCH[0]}))
                           else w+="$c"; i=$((i + 1)); fi ;;
                    esac
                done ;;
            \\)
                if [ "$nx" = $'\n' ]; then i=$((i + 2))
                elif [ "$nx" = '$' ]; then w+="${SHELL_SCAN_LITERAL_DOLLAR:-\$}"; inw=1; i=$((i + 2))
                else w+="$nx"; inw=1; i=$((i + 2)); fi ;;
            '$')
                if [ "$nx" = '(' ]; then
                    shell_scan_match_close "$s" $((i + 1)) '(' ')'; end=$SHELL_SCAN_POS; body="${s:i+2:end-i-2}"
                    shell_scan "$body" $((depth + 1)) $(( base < 0 ? -1 : base + i + 2 )); w+="\$($body)"; inw=1; i=$((end + 1))
                elif [ "$nx" = '{' ]; then
                    shell_scan_match_close "$s" $((i + 1)) '{' '}'; w+="${s:i:SHELL_SCAN_POS-i+1}"; inw=1; i=$((SHELL_SCAN_POS + 1))
                elif [ "$nx" = "'" ]; then
                    # $'...' (ANSI-C quoting): literal text with backslash escapes, never an expansion.
                    local j=$((i + 2))
                    while (( j < n )); do
                        case "${s:j:1}" in \\) j=$((j + 2)); continue ;; "'") break ;; esac
                        j=$((j + 1))
                    done
                    local ansi="${s:i+2:j-i-2}"
                    [ -n "${SHELL_SCAN_LITERAL_DOLLAR:-}" ] && w+="${ansi//\$/$SHELL_SCAN_LITERAL_DOLLAR}" || w+="$ansi"
                    inw=1; i=$((j + 1))
                else w+='$'; inw=1; i=$((i + 1)); fi ;;
            '`')
                shell_scan_match_close "$s" "$i" '`' '`'; end=$SHELL_SCAN_POS; body="${s:i+1:end-i-1}"
                shell_scan "$body" $((depth + 1)) $(( base < 0 ? -1 : base + i + 1 )); w+="\$($body)"; inw=1; i=$((end + 1)) ;;
            ' '|$'\t'|$'\r')
                _flush_word; i=$((i + 1)) ;;
            ';') _flush_cmd ';'; i=$((i + 1)) ;;
            $'\n') _flush_cmd newline; i=$((i + 1)) ;;
            '|')
                # A single | pipes this command's output into the next one; || is a logical or.
                if [ "$nx" = '|' ]; then _flush_cmd '||'; i=$((i + 2))
                else piping=1; _flush_cmd '|'; i=$((i + 1)); fi ;;
            '&')
                if [ "$nx" = '>' ]; then _flush_word; skipnext=1; i=$((i + 2)); [ "${s:i:1}" = '>' ] && i=$((i + 1))
                elif [ "$nx" = '&' ]; then _flush_cmd '&&'; i=$((i + 2))
                else _flush_cmd '&'; i=$((i + 1)); fi ;;
            '<'|'>')
                if [ "$nx" = '(' ] && ! { (( inw )) && [[ "$w" =~ ^[0-9]+$ ]]; }; then
                    # A process substitution, <(cmd) or >(cmd), also glued to text before it (x<(cmd), a=<(cmd)): its
                    # body runs as commands, and it is part of one word (an argument, or the target of a redirection
                    # before it); it is not a redirection itself. Only a file descriptor number before it (2>(cmd))
                    # leaves it to the redirection reading below.
                    (( inw )) || wstart=$i
                    shell_scan_match_close "$s" $((i + 1)) '(' ')'; end=$SHELL_SCAN_POS; body="${s:i+2:end-i-2}"
                    shell_scan "$body" $((depth + 1)) $(( base < 0 ? -1 : base + i + 2 )); w+="\$($body)"; inw=1; i=$((end + 1))
                    continue
                fi
                # A redirection: the word before it (a file descriptor number) and the word after it (the target) are
                # not arguments. `>&2` / `2>&1` carry their target in the same token.
                [[ "$w" =~ ^[0-9]*$ ]] && { w=""; inw=0; }
                _flush_word
                [ "${s:i:3}" = '<<<' ] && herenext=1
                [ "$c" = '<' ] && [[ "$nx" != [\<\>\&] ]] && stdinnext=1
                i=$((i + 1))
                while [[ "${s:i:1}" == [\<\>\&\|] ]]; do i=$((i + 1)); done
                skipnext=1
                while [ "${s:i:1}" = ' ' ]; do i=$((i + 1)); done ;;
            '(')
                if (( inw )); then w+="$c"; i=$((i + 1))
                else
                    _flush_cmd '('
                    shell_scan_match_close "$s" "$i" '(' ')'; end=$SHELL_SCAN_POS; body="${s:i+1:end-i-1}"
                    shell_scan "$body" $((depth + 1)) $(( base < 0 ? -1 : base + i + 1 )); i=$((end + 1))
                    # A redirection operator right before a subshell has no target word: it never takes the next word.
                    skipnext=0; herenext=0; stdinnext=0
                fi ;;
            ')'|'{'|'}')
                # '{' opens a group only as a word of its own; '{}' or '{a,b}' is an ordinary word (find -exec ... {}).
                if [ "$c" = '{' ] && (( ! inw )) && [ -n "$nx" ] && [[ "$nx" != [[:space:]\;\&\|] ]]; then
                    wstart=$i; w+="$c"; inw=1; i=$((i + 1))
                elif (( inw )) && [ "$c" != ')' ]; then w+="$c"; i=$((i + 1)); else _flush_cmd "$c"; i=$((i + 1)); fi ;;
            '#')
                if (( inw )); then w+="$c"; i=$((i + 1))
                else local rest="${s:i}"; local cm="${rest%%$'\n'*}"; i=$((i + ${#cm})); fi ;;
            *)
                # Take the whole run of ordinary characters at once (a per-character loop is slow on long commands).
                if [[ "${s:i:512}" =~ $_SHELL_SCAN_PLAIN_RUN_RE ]]; then w+="${BASH_REMATCH[0]}"; i=$((i + ${#BASH_REMATCH[0]}))
                else w+="$c"; i=$((i + 1)); fi
                inw=1 ;;
        esac
    done
    _flush_cmd end
    return 0
}

# wrapper:option pairs where the option takes the next word as its value (sudo -u root, xargs -I {}, exec -a name).
# The long spellings count the same: sudo --user git rm ... must not read the user name as the command.
SHELL_SCAN_WRAPPER_VALUE_OPTION_RE='^(sudo|doas):-[ugCDhprtU]$|^xargs:-[IndPLsEa]$|^(timeout:-[sk]|nice:-n|ionice:-[cnp]|exec:-a|stdbuf:-[ioe])$|^strace:-[oepsuEPI]$|^parallel:-[jSa]$|^(sudo|doas):--(user|group|chdir|close-from|host|prompt|role|type|other-user|chroot|command-timeout|login-class)$|^xargs:--(max-args|max-procs|delimiter|arg-file|max-chars|process-slot-var)$|^timeout:--(signal|kill-after)$|^nice:--adjustment$|^ionice:--(class|classdata|pid)$|^stdbuf:--(input|output|error)$|^strace:--(output|attach|user|string-limit|env|trace-path)$|^parallel:--(jobs|sshlogin|arg-file)$'

# _shell_scan_ssh <depth> <arg>... - ssh [options] <host> <command words>: the remote shell runs the command words joined.
_shell_scan_ssh() {
    local depth="$1"; shift
    local -a a=("$@")
    local k=0 n=$# remote
    while (( k < n )) && [[ "${a[k]}" == -* ]]; do
        [[ "${a[k]}" =~ ^-[pilFoJLRDbcEeimOQSWwB]$ ]] && k=$((k + 1))
        k=$((k + 1))
    done
    k=$((k + 1))   # the host
    [ "${a[k]:-}" = -- ] && k=$((k + 1))   # ssh host -- <command>: the -- only ends ssh's options
    (( k < n )) || return 0
    remote="${a[*]:k}"
    "${SHELL_SCAN_SCRIPT_JUDGE:-:}" "${remote}" "$depth"
    _shell_scan_stopped && return 0
    # The same words read as a command of their own, as they were quoted locally: a remote shell's -c script
    # (ssh host sh -c 'rm ...') is then unwrapped like a local one. The remote shell may split it differently; the
    # judge errs toward reading the script the person wrote.
    "${SHELL_SCAN_EXEC_JUDGE:-:}" "$depth" "${a[@]:k}"
}

# shell_scan_unwrap <depth> <word>... - the command a simple command really runs, read through what only runs another
# command: the leading NAME=value assignments, the wrappers and shell keywords (sudo, env, timeout, nice, xargs, flock,
# taskset, chroot, runuser, watch, then, do, if, !, ... with their own options and the values those options take), and
# the commands that hand a script or a command of their own to be run (bash/sh/zsh/dash/ksh/su/runuser/script -c, eval,
# env -S, watch, flock -c, sg, ssh, find -exec/-execdir/-ok/-okdir, ip netns exec). The words are the judge's own,
# already unquoted. It sets SHELL_SCAN_CMD_INDEX to the index of the command word, or -1 when the simple command runs
# no command of its own beyond the ones it handed on. Three seams, each optional (a no-op when unset):
#   SHELL_SCAN_ASSIGNMENT_JUDGE <word>          each assignment word skipped before the command, in order (env's too);
#   SHELL_SCAN_SCRIPT_JUDGE <script> <depth>    each string a shell runs as a script (a -c string, an eval argument,
#                                               env -S, watch, flock -c, sg, a remote ssh command);
#   SHELL_SCAN_EXEC_JUDGE <depth> <word>...     each command run as words of its own (find -exec, ip netns exec).
# A judge that sets SHELL_SCAN_STOP_VAR's variable stops the reading of a find with several -exec.
# [CySec] CWE-436 (Interpretation Conflict): one reading of what a wrapper runs, shared by every guard that judges a
# command, so no guard reads a wrapper the others see through.
shell_scan_unwrap() {
    local _ssu_k=-1
    _shell_scan_unwrap_body "$@"
    SHELL_SCAN_CMD_INDEX=$_ssu_k
}

# _shell_scan_unwrap_body <depth> <word>... - the reading of shell_scan_unwrap; it sets the caller's _ssu_k (a judge it
# calls may unwrap again, so the answer is set only once every judge has returned).
_shell_scan_unwrap_body() {
    local depth="$1"; shift
    local -a a=("$@")
    local k=0 n=$# cmd
    # leading assignments
    while (( k < n )) && [[ "${a[k]}" =~ $SHELL_SCAN_ASSIGNMENT_RE ]]; do "${SHELL_SCAN_ASSIGNMENT_JUDGE:-:}" "${a[k]}"; k=$((k + 1)); done
    # wrappers
    while (( k < n )); do
        cmd="${a[k]##*/}"
        case "$cmd" in
            sudo|doas|command|builtin|exec|nohup|time|nice|ionice|stdbuf|timeout|xargs|setsid|busybox|coproc|strace|parallel|fakeroot|pkexec|unbuffer|systemd-run|then|do|else|elif|if|while|until|'!')
                k=$((k + 1))
                while (( k < n )) && [[ "${a[k]}" == -* ]]; do
                    # An option that takes the next word as its value (sudo -u root, xargs -I {}, timeout -s KILL).
                    [[ "$cmd:${a[k]}" =~ $SHELL_SCAN_WRAPPER_VALUE_OPTION_RE ]] && k=$((k + 1))
                    k=$((k + 1))
                done
                [ "$cmd" = timeout ] && (( k < n )) && [[ "${a[k]}" =~ ^[0-9.]+[smhd]?$ ]] && k=$((k + 1))
                # [CySec] CWE-73: the assignments sudo and the shell skip before the command are skipped here too, so
                # `sudo A=/git rm $x` is judged as the rm it runs, never as a tool named by an assignment's value.
                if [[ "$cmd" =~ $SHELL_SCAN_ASSIGNMENTS_FOLLOW_RE ]]; then
                    while (( k < n )) && [[ "${a[k]}" =~ $SHELL_SCAN_ASSIGNMENT_RE ]]; do "${SHELL_SCAN_ASSIGNMENT_JUDGE:-:}" "${a[k]}"; k=$((k + 1)); done
                fi ;;
            chroot)
                # chroot [--userspec u:g] [--groups g] <root> <command...>: the root is an operand, never the command.
                k=$((k + 1))
                while (( k < n )) && [[ "${a[k]}" == -* ]]; do
                    [[ "${a[k]}" =~ ^--(userspec|groups)$ ]] && k=$((k + 1))
                    k=$((k + 1))
                done
                k=$((k + 1)) ;;
            taskset)
                # taskset [options] <mask> <command...>, or taskset -c <cpu list> <command...>; -p acts on a process.
                local listed=0
                k=$((k + 1))
                while (( k < n )) && [[ "${a[k]}" == -* ]]; do
                    [[ "${a[k]}" =~ ^-[A-Za-z]*p|^--pid$ ]] && return 0
                    [[ "${a[k]}" =~ ^(-[A-Za-z]*c|--cpu-list)$ ]] && { listed=1; k=$((k + 1)); }
                    [[ "${a[k]}" =~ ^-[A-Za-z]*c.+|^--cpu-list= ]] && listed=1   # the list attached: -c0-3, --cpu-list=0-3
                    k=$((k + 1))
                done
                # The mask is skipped only when it has a mask's shape (hex, with or without 0x): any other word stays
                # judged as the command, so an unexpected form errs toward refusing.
                (( ! listed )) && (( k < n )) && [[ "${a[k]}" =~ ^(0[xX])?[0-9a-fA-F]+$ ]] && k=$((k + 1)) ;;
            runuser)
                # runuser -u <user> [--] <command...>; the other form (runuser <user> -c '<command>') is read like su.
                local w has_c=0
                for w in "${a[@]:k+1}"; do [[ "$w" =~ ^(-[A-Za-z]*c[A-Za-z]*|--command(=.*)?)$ ]] && has_c=1; done
                (( has_c )) && break
                k=$((k + 1))
                while (( k < n )) && [[ "${a[k]}" == -* ]] && [ "${a[k]}" != -- ]; do
                    [[ "${a[k]}" =~ ^(-[ugGsw]|--user|--group|--supp-group|--shell|--whitelist-environment)$ ]] && k=$((k + 1))
                    k=$((k + 1))
                done
                [ "${a[k]:-}" = -- ] && k=$((k + 1)) ;;
            flock)
                # flock [options] <file|fd> <command...>, or flock [options] <file> -c '<command>'.
                k=$((k + 1))
                while (( k < n )) && [[ "${a[k]}" == -* ]]; do
                    [[ "${a[k]}" =~ ^(-[wE]|--timeout|--wait|--conflict-exit-code)$ ]] && k=$((k + 1))
                    k=$((k + 1))
                done
                k=$((k + 1))   # the lock file or descriptor
                if (( k < n )) && [[ "${a[k]}" =~ ^(-c|--command)$ ]]; then
                    (( k + 1 < n )) && "${SHELL_SCAN_SCRIPT_JUDGE:-:}" "${a[k+1]}" "$depth"
                    return 0
                fi ;;
            watch)
                # watch joins its arguments into one script that a shell runs.
                k=$((k + 1))
                while (( k < n )) && [[ "${a[k]}" == -* ]]; do
                    [[ "${a[k]}" =~ ^(-n|--interval|-q|--equexit)$ ]] && k=$((k + 1))
                    k=$((k + 1))
                done
                local watched="${a[*]:k}"
                "${SHELL_SCAN_SCRIPT_JUDGE:-:}" "${watched}" "$depth"
                return 0 ;;
            env)
                k=$((k + 1))
                while (( k < n )) && { [[ "${a[k]}" == -* ]] || [[ "${a[k]}" =~ $SHELL_SCAN_ASSIGNMENT_RE ]]; }; do
                    if [[ "${a[k]}" =~ ^(-S|--split-string)$ ]] || [[ "${a[k]}" =~ ^(-S.+|--split-string=.*)$ ]]; then
                        # env -S '<command line>': the string is split into the command and its arguments.
                        local split
                        if [[ "${a[k]}" =~ ^(-S|--split-string)$ ]]; then split="${a[*]:k+1}"; else split="${a[k]#-S}"; split="${split#--split-string=} ${a[*]:k+1}"; fi
                        "${SHELL_SCAN_SCRIPT_JUDGE:-:}" "${split}" "$depth"
                        return 0
                    fi
                    # An option that takes the next word as its value (env -u NAME, env -C dir).
                    [[ "${a[k]}" =~ ^(-u|-C|--unset|--chdir)$ ]] && k=$((k + 1))
                    [[ "${a[k]}" =~ $SHELL_SCAN_ASSIGNMENT_RE ]] && "${SHELL_SCAN_ASSIGNMENT_JUDGE:-:}" "${a[k]}"; k=$((k + 1)); done ;;
            *) break ;;
        esac
    done
    (( k < n )) || return 0
    cmd="${a[k]##*/}"
    case "$cmd" in
        bash|sh|zsh|dash|ksh|su|runuser|script)
            local j script_at=-1
            for (( j = k + 1; j < n; j++ )); do
                if [[ "$cmd" =~ ^(su|runuser)$ ]] && [[ "${a[j]}" == --command=* ]]; then
                    local su_script="${a[j]#--command=}"
                    "${SHELL_SCAN_SCRIPT_JUDGE:-:}" "${su_script}" "$depth"
                    break
                fi
                if [[ "${a[j]}" =~ ^-[A-Za-z]*c[A-Za-z]*$ ]] || { [[ "$cmd" =~ ^(su|runuser)$ ]] && [ "${a[j]}" = --command ]; }; then
                    script_at=$((j + 1))
                    [ "${a[script_at]:-}" = -- ] && script_at=$((script_at + 1))
                    break
                fi
                # An option that takes the next word as its value hides nothing: skip the value and read on
                # (bash -o pipefail -c, an option cluster ending in o or O such as -euo pipefail, bash -O extglob -c,
                # bash --rcfile f -c, su -s /bin/sh -c). A cluster holding c was read above as the -c itself.
                if [[ "${a[j]}" =~ ^([-+][A-Za-z]*[oO]|--rcfile|--init-file)$ ]] || { [[ "$cmd" =~ ^(su|runuser)$ ]] && [[ "${a[j]}" =~ ^(-[sgGuw]|--shell|--group|--supp-group|--user|--whitelist-environment)$ ]]; }; then
                    j=$((j + 1)); continue
                fi
                [[ "${a[j]}" == [-+]* ]] && continue
                [[ "$cmd" =~ ^(su|runuser)$ ]] && continue   # the user name
                break
            done
            # The shell that runs the -c string expands every $ in it, single-quoted outside or not.
            (( script_at >= 0 && script_at < n )) && "${SHELL_SCAN_SCRIPT_JUDGE:-:}" "${a[script_at]}" "$depth" ;;
        eval)
            local script="${a[*]:k+1}"
            "${SHELL_SCAN_SCRIPT_JUDGE:-:}" "${script}" "$depth" ;;
        find)
            # -exec / -execdir / -ok / -okdir run the words up to ';' or '+' as a command of their own.
            local j m
            local -a exec_words
            for (( j = k + 1; j < n; j++ )); do
                case "${a[j]}" in -exec|-execdir|-ok|-okdir) ;; *) continue ;; esac
                exec_words=()
                for (( m = j + 1; m < n; m++ )); do
                    case "${a[m]}" in ';'|'+') break ;; esac
                    exec_words+=("${a[m]}")
                done
                (( ${#exec_words[@]} )) && "${SHELL_SCAN_EXEC_JUDGE:-:}" "$depth" "${exec_words[@]}"
                _shell_scan_stopped && return 0
                j=$m
            done ;;
        ssh)
            _shell_scan_ssh "$depth" "${a[@]:k+1}" ;;
        sg)
            # sg [-] <group> -c '<command>', or sg [-] <group> <command words> (run by a shell).
            local j=$((k + 1)) sg_script
            [ "${a[j]:-}" = - ] && j=$((j + 1))
            j=$((j + 1))   # the group
            if [ "${a[j]:-}" = -c ]; then sg_script="${a[j+1]:-}"; else sg_script="${a[*]:j}"; fi
            [ -n "$sg_script" ] && "${SHELL_SCAN_SCRIPT_JUDGE:-:}" "${sg_script}" "$depth" ;;
        ip)
            # ip [options] netns exec <name> [--] <command...>: the command runs in that network namespace. ip's own
            # options come first (-4, -n <ns>, -netns <ns>, -b <file>, ...), and a -- after the name only ends options.
            local j=$((k + 1))
            while (( j < n )) && [[ "${a[j]}" == -* ]]; do
                [[ "${a[j]}" =~ ^-(n|netns|b|batch|f|family|rc|rcvbuf)$ ]] && j=$((j + 1))
                j=$((j + 1))
            done
            if [ "${a[j]:-}" = netns ] && [ "${a[j+1]:-}" = exec ]; then
                j=$((j + 3))   # netns exec <name>
                [ "${a[j]:-}" = -- ] && j=$((j + 1))
                (( j < n )) && "${SHELL_SCAN_EXEC_JUDGE:-:}" "$depth" "${a[@]:j}"
            fi ;;
        *) _ssu_k=$k ;;
    esac
    return 0
}
