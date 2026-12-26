#!/usr/bin/env bash
# shared-repo-state.sh (Kyklos hook lib) - a git command that takes from, or rewrites, a list every worktree of a
# repository shares, without naming which entry it means.
#
# Every worktree of one repository shares ONE stash list (refs/stash) and ONE list of worktree records
# (.git/worktrees). From one worktree among several:
#   - a bare `git stash pop` / `apply` / `drop` / `branch <name>` takes the NEWEST entry, whoever made it, so another
#     worktree's old work lands here (with conflicts), or is dropped; `git stash clear` empties every worktree's list;
#   - `git worktree prune` drops the record of every worktree whose folder THIS machine cannot see (one reached from
#     another machine or container through a different path included), so that worktree stops working.
# Such a command is refused by default (KYKLOS_SHARED_REPO_STATE_GUARD=block); nudge only warns and lets it run.
# With one worktree the list is the agent's own and nothing is said. A form that only adds (`git stash`,
# `git stash push`) or only lists (`git worktree prune --dry-run`/`-n`) is never named.
#
# The stash forms are judged by a list of the SAFE forms, never by a list of the refused ones: `pop` and `apply` take
# only the whole words `--index`, `-q` and `--quiet`, `drop` only `-q` and `--quiet`, then exactly one literal older
# entry (`stash@{N}` or a bare `N`, with N at least 1); `branch` takes a branch name, then that one entry. Every other
# form (no entry, `stash@{0}`, `0`, any other option, `--`, a computed word, two entries, any other spelling of an
# entry such as `refs/stash` or `stash@{now}`) is named, with the word that made it so. No git call judges the entry, so
# a mistake of the reader inside a call it judges can only refuse too much, never let the newest entry through.
#
# The command line is read by the shared shell reader (lib/shell-scan.sh): one simple command at a time, its words
# unquoted, redirections (glued ones included) taken out, ( ), $( ), backtick and <( ) bodies as scopes of their own.
# shell_scan_unwrap, shared with the rm critical-path guard, sees through assignments, wrappers and keywords (env, sudo,
# command, nice, timeout, xargs, flock, if, then, ...) and hands on the string of eval, sh -c, bash -c, env -S, ... to
# be read again. A simple command is a stash call when its command word is git and, after git's own options, comes
# `stash` with a verb. Nesting past the reader's limit is refused on a line that names stash. Not seen (they need a
# deliberate spelling): shell and git aliases, a script, a variable that holds the verb or the command word, and a
# script fed to a shell on its standard input (`bash <<EOF`: heredoc bodies are data).
#
# The repository is asked of git per call, from the folder that call runs in, carried as the shell carries it: from the
# hook's folder (else the project folder), moved by `cd` and `pushd` through `;`, `&&`, `||` and newlines, never out of
# a subshell, a substitution, a command ended by `&` or `|`, or one a pipe feeds; a child scope starts from its
# parent's folder. `cd -`, `popd`, `cd` with no folder, a folder holding a variable, substitution, tilde or glob, an
# assignment or `export` of GIT_DIR, GIT_WORK_TREE, GIT_COMMON_DIR or GIT_NAMESPACE earlier in the shell, and a git
# option outside the check's lists make the folder undecided, and a call in an undecided folder is refused. git is
# asked with the call's own location options (-C, --git-dir, --work-tree, --namespace, --bare, --no-replace-objects) and
# location variables, never with -c, --config-env or --exec-path, so git's own precedence decides which repository.
#
#   shared_repo_state_form <command>               -> prints the form of the first call found ("git stash pop", ...),
#                                                     rc 0; rc 1 if none
#   shared_repo_state_worktrees <repo dir> [<global options> [<assignments>]]
#                                                  -> prints how many working copies the repository has (a bare
#                                                     repository's own entry is none); rc 1 when unreadable. The
#                                                     options and assignments are each one string, words joined by
#                                                     the unit separator (byte 31).
#   shared_repo_state_classify <command>           -> the spelling part, with no git call, shared by the guard and the
#                                                     advice scanner: one line per call that is not a safe form,
#                                                     rc 1 if none:
#                                                       "bare<TAB><form><TAB><label>"           no entry named
#                                                       "newest<TAB><form><TAB><label><TAB><word>"  stash@{0} or 0
#                                                       "other<TAB><form><TAB><label><TAB><word>"   a word outside the
#                                                                                               safe forms
#   shared_repo_state_judge <command> <hook cwd> <project dir>
#                                                  -> prints the text the agent must read, rc 0; rc 1 when nothing applies
#
# A repository whose worktree count cannot be read (no such folder, not a repository, a target the command computes)
# is judged as shared: the risk cannot be ruled out, so the command is refused (or, at nudge, the agent is warned),
# never let through in silence.
# [CySec] CWE-362 (a shared resource used without knowing who else holds it): the refusal names the entry-explicit
# forms before a command takes another worktree's entry.
# [RiskMitigation RA-01] Another worktree's stash entry or worktree record is not taken: the command is refused by
# default, and nudge only warns.
# shellcheck source-path=SCRIPTDIR
_SRS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=git-cmd-detect.sh
. "$_SRS_DIR/git-cmd-detect.sh"   # brings cmd-strip.sh: _cmd_strip_heredocs, heredoc bodies are data # sibling-load-ok: the guard's require_lib checks cmd_word_invokes and refuses when it did not load
# shellcheck source=shell-scan.sh
. "$_SRS_DIR/shell-scan.sh"       # shell_scan: the simple commands of the text, words unquoted, redirections out # sibling-load-ok: the guard's require_lib checks shell_scan and refuses when it did not load

# The unit separator that joins the words of a call's location options and variables into one field.
_SRS_US=$'\037'
# Marks a `$` the shell does not expand (single-quoted or escaped) in a scanned word, as the rm guard does: a word that
# holds a `$` of either kind is never a literal folder, option value or entry.
_SRS_LITERAL_DOLLAR=$'\001'
# [CySec] CWE-184 (a deny list that misses a spelling): the one spelling of an entry this check lets through, a literal
# older entry; everything else is refused, so a spelling the reader does not know can never pass.
_SRS_OLDER_RE='^(stash@\{0*[1-9][0-9]*\}|0*[1-9][0-9]*)$'
_SRS_NEWEST_RE='^(stash@\{0+\}|0+)$'
# A word the shell or git would compute or expand: a variable or substitution ($, a backtick, the literal-dollar mark),
# a tilde, or a glob.
_SRS_COMPUTED_RE=$'[$`\001~*?[]'
# git's own options before the subcommand (`git -h` of git 2.39 to 2.47, and --attr-source; kept together, read by the
# guard's suite against the git of the machine and a newer git's usage): those that take the next word as their value
# (or a glued `=value`), those that take a value only glued (`--exec-path=<dir>`), and those that take none. An option
# in none of the lists leaves the subcommand's place and the repository unknown: the call is judged in an undecided
# folder, so it is refused.
_SRS_GIT_VALUE_OPTIONS=' -C -c --git-dir --work-tree --namespace --super-prefix --config-env --attr-source '
_SRS_GIT_GLUED_OPTIONS=' --exec-path --list-cmds '
_SRS_GIT_FLAG_OPTIONS=' -v --version -h --help --html-path --man-path --info-path -p --paginate -P --no-pager --no-replace-objects --no-lazy-fetch --bare --no-optional-locks --literal-pathspecs --glob-pathspecs --noglob-pathspecs --icase-pathspecs --no-advice '
# Of those, the ones that decide which repository git reads, the only ones handed to the check's own git call (never
# -c, --config-env, --exec-path or a pager: they change what git runs, and the check must not run it for the agent).
_SRS_GIT_LOCATION_OPTIONS=' -C --git-dir --work-tree --namespace --bare --no-replace-objects '
# The variables that decide which repository git reads.
_SRS_GIT_LOCATION_VARS_RE='^(GIT_DIR|GIT_WORK_TREE|GIT_COMMON_DIR|GIT_NAMESPACE)='

# The calls found by the last read, one element per call, the same index in every array.
_SRS_KIND=(); _SRS_FORM=(); _SRS_LABEL=(); _SRS_WORD=(); _SRS_AT=(); _SRS_OPTS=(); _SRS_ENV=()
# The running folder of each scope the reader has seen (SHELL_SCAN_SCOPE), and the assignments of the simple command
# being read (handed out by shell_scan_unwrap).
declare -A _SRS_FOLDER=()
_SRS_ASSIGNED=()

# _srs_add <kind> <form> <label> <word> <at> <opts> <env> -> one call found.
_srs_add() {
    _SRS_KIND+=("$1"); _SRS_FORM+=("$2"); _SRS_LABEL+=("$3"); _SRS_WORD+=("$4"); _SRS_AT+=("$5"); _SRS_OPTS+=("$6"); _SRS_ENV+=("$7")
}

# _srs_note_assignment <word> -> the shell_scan_unwrap seam: keep each assignment of the simple command, in order.
_srs_note_assignment() { _SRS_ASSIGNED+=("$1"); }

# _srs_script <script> <depth> -> the shell_scan_unwrap seam: a string a shell runs (a -c string, an eval argument, ...)
# is read as commands of its own, a scope below the command that holds it.
_srs_script() { shell_scan "${1//$_SRS_LITERAL_DOLLAR/\$}" $(($2 + 1)) -1; }

# _srs_cd <folder> <word>... -> the folder after `cd` / `pushd` with these arguments, from <folder>; __UNDECIDABLE__
# when the shell computes it (no argument, `-`, `+N`, a variable, a substitution, a tilde or a glob).
_srs_cd() {
    local cur="$1"; shift
    while [ "$#" -gt 0 ]; do
        case "$1" in --) shift; break ;; -[LPe@]*) shift ;; *) break ;; esac
    done
    local dir="${1-}"
    if [ -z "$dir" ] || [[ $dir == [-+]* ]] || [[ $dir =~ $_SRS_COMPUTED_RE ]] || [ "$cur" = __UNDECIDABLE__ ]; then printf '__UNDECIDABLE__'; return; fi
    case "$dir" in /*) printf '%s' "$dir" ;; *) printf '%s' "$cur/$dir" ;; esac
}

# _srs_stash <form> <label prefix> <options allowed> <at> <opts> <env> <word>... -> the call found for a stash pop,
# apply, drop or branch: safe (nothing recorded) only as the allowed whole-word options and exactly one literal older
# entry.
_srs_stash() {
    local form="$1" label="$2" allowed="$3" at="$4" opts="$5" env="$6" w entry="" count=0
    shift 6
    for w in "$@"; do
        if [[ " $allowed " == *" $w "* ]]; then continue; fi
        if [[ $w == -* ]] || [[ $w =~ $_SRS_COMPUTED_RE ]] || [ "$count" -ge 1 ]; then
            _srs_add other "$form" "$label $*" "$w" "$at" "$opts" "$env"; return
        fi
        entry="$w"; count=1
    done
    if [ "$count" -eq 0 ]; then _srs_add bare "$form" "$label${*:+ $*}" "" "$at" "$opts" "$env"; return; fi
    [[ $entry =~ $_SRS_OLDER_RE ]] && return
    if [[ $entry =~ $_SRS_NEWEST_RE ]]; then _srs_add newest "$form" "$label $*" "$entry" "$at" "$opts" "$env"; return; fi
    _srs_add other "$form" "$label $*" "$entry" "$at" "$opts" "$env"
}

# _srs_git_call <depth> <at> <env> <word>... -> the words of a git call (from `git` on): its global options read by the
# lists above, then a stash pop/apply/drop/branch/clear or a worktree prune recorded with the folder, the location
# options and the location variables git is to be asked with.
_srs_git_call() {
    local depth="$1" at="$2" env="$3"; shift 3
    local -a a=("$@")
    local n=$# s=1 w name opts="" verb
    while (( s < n )); do
        w="${a[s]}"; name="${w%%=*}"
        if [[ $w != -* ]]; then break
        elif [[ $_SRS_GIT_VALUE_OPTIONS == *" $name "* ]]; then
            local value
            if [ "$name" != "$w" ]; then value="${w#*=}"; s=$((s + 1)); else value="${a[s+1]-}"; s=$((s + 2)); fi
            if [[ $_SRS_GIT_LOCATION_OPTIONS == *" $name "* ]]; then
                { [ -z "$value" ] || [[ $value =~ $_SRS_COMPUTED_RE ]]; } && at=__UNDECIDABLE__
                opts+="${opts:+$_SRS_US}$name$_SRS_US$value"
            fi
        elif [ "$name" != "$w" ] && [[ $_SRS_GIT_GLUED_OPTIONS == *" $name "* ]]; then s=$((s + 1))
        elif [[ $_SRS_GIT_FLAG_OPTIONS == *" $w "* ]]; then
            [[ $_SRS_GIT_LOCATION_OPTIONS == *" $w "* ]] && opts+="${opts:+$_SRS_US}$w"
            s=$((s + 1))
        else
            # An option git's lists do not hold: its value, if any, and the subcommand's place are unknown, so the first
            # `stash` or `worktree` after it is read as the subcommand, in an undecided folder.
            at=__UNDECIDABLE__
            for (( s = s + 1; s < n; s++ )); do case "${a[s]}" in stash|worktree) break ;; esac; done
            break
        fi
    done
    (( s + 1 < n )) || return 0
    verb="${a[s+1]}"
    case "${a[s]}:$verb" in
        stash:pop|stash:apply) _srs_stash "git stash $verb" "$verb" "--index -q --quiet" "$at" "$opts" "$env" "${a[@]:s+2}" ;;
        stash:drop) _srs_stash "git stash drop" drop "-q --quiet" "$at" "$opts" "$env" "${a[@]:s+2}" ;;
        stash:branch)
            w="${a[s+2]-}"
            if [ -z "$w" ] || [[ $w == -* ]] || [[ $w =~ $_SRS_COMPUTED_RE ]]; then
                _srs_add other "git stash branch" "branch ${a[*]:s+2}" "$w" "$at" "$opts" "$env"
            else
                _srs_stash "git stash branch" "branch $w" "" "$at" "$opts" "$env" "${a[@]:s+3}"
            fi ;;
        stash:clear) _srs_add clear "git stash clear" clear "" "$at" "$opts" "$env" ;;
        worktree:prune)
            for w in "${a[@]:s+2}"; do case "$w" in -n|--dry-run) return 0 ;; esac; done
            _srs_add prune "git worktree prune" prune "" "$at" "$opts" "$env" ;;
    esac
    return 0
}

# _srs_simple <depth> <word>... -> the shell_scan judge: carries the running folder of each scope as the shell does, and
# records each stash call and worktree prune of the simple command.
_srs_simple() {
    local depth="$1"; shift
    local -a a=("$@")
    local scope="$SHELL_SCAN_SCOPE" parent="$SHELL_SCAN_SCOPE_PARENT" k cmd at env="" w own=0 j
    # A scope starts with the folder its parent has when the scope's text is reached.
    [ -n "${_SRS_FOLDER[$scope]+set}" ] || _SRS_FOLDER[$scope]="${_SRS_FOLDER[$parent]:-${_SRS_FOLDER[0]}}"
    at="${_SRS_FOLDER[$scope]}"
    # A command ended by `|` or `&`, or one a pipe feeds, runs in a shell of its own: what it changes stays there.
    case "$SHELL_SCAN_ENDED_BY" in '|'|'&') own=1 ;; esac
    [ "${#SHELL_SCAN_PIPE_IN[@]}" -gt 0 ] && own=1
    _SRS_ASSIGNED=()
    SHELL_SCAN_ASSIGNMENT_JUDGE=_srs_note_assignment SHELL_SCAN_SCRIPT_JUDGE=_srs_script SHELL_SCAN_EXEC_JUDGE=_srs_simple \
        shell_scan_unwrap "$depth" "${a[@]}"
    k=$SHELL_SCAN_CMD_INDEX
    for w in "${_SRS_ASSIGNED[@]}"; do [[ $w =~ $_SRS_GIT_LOCATION_VARS_RE ]] && env+="${env:+$_SRS_US}$w"; done
    if (( k < 0 )); then
        # Assignments alone (`GIT_DIR=x;`) set the variable for the rest of this shell: the repository is then unknown.
        [ -n "$env" ] && (( ! own )) && _SRS_FOLDER[$scope]=__UNDECIDABLE__
        return 0
    fi
    cmd="${a[k]##*/}"; cmd="${cmd#\\}"
    case "$cmd" in
        cd|pushd) (( own )) || _SRS_FOLDER[$scope]="$(_srs_cd "$at" "${a[@]:k+1}")" ;;
        popd) (( own )) || _SRS_FOLDER[$scope]=__UNDECIDABLE__ ;;
        export|declare|typeset|local|readonly)
            # `export GIT_DIR=x`, `declare -x GIT_DIR=x`: a location variable set for the rest of this shell.
            for (( j = k + 1; j < ${#a[@]}; j++ )); do
                [[ ${a[j]} =~ $_SRS_GIT_LOCATION_VARS_RE ]] && { (( own )) || _SRS_FOLDER[$scope]=__UNDECIDABLE__; }
            done ;;
        git|git.exe) _srs_git_call "$depth" "$at" "$env" "${a[@]:k}" ;;
    esac
    return 0
}

# _srs_read <command> <start folder> -> fills the call arrays with every stash call and worktree prune of the command,
# rc 1 when there is none. Only the words shell_scan hands out are judged, never the raw text: quotes and backslashes
# the shell removes (`git "stash" pop`, `git st''ash pop`) cannot hide a call. Heredoc bodies are removed first: they are
# data (a script fed to a shell on its standard input, `bash <<EOF`, is not read).
_srs_read() {
    local LC_ALL=C
    local cmd="${1//\\$'\n'/ }"
    _SRS_KIND=(); _SRS_FORM=(); _SRS_LABEL=(); _SRS_WORD=(); _SRS_AT=(); _SRS_OPTS=(); _SRS_ENV=()
    _SRS_FOLDER=([0]="$2"); _SRS_TRUNCATED=0
    SHELL_SCAN_SIMPLE=_srs_simple SHELL_SCAN_STOP_VAR='' SHELL_SCAN_LITERAL_DOLLAR=$_SRS_LITERAL_DOLLAR \
        shell_scan "$(printf '%s\n' "$cmd" | _cmd_strip_heredocs)" 0 -1
    # Nesting past the reader's limit was left unread: a stash call may be hidden there.
    [ "${SHELL_SCAN_TRUNCATED:-0}" = 1 ] && _SRS_TRUNCATED=1
    [ "${#_SRS_KIND[@]}" -gt 0 ] || [ "$_SRS_TRUNCATED" = 1 ]
}

shared_repo_state_form() {
    _srs_read "$1" . || return 1
    printf '%s' "${_SRS_FORM[0]}"
}

# _srs_git <at> <opts> <env> <git args>... -> git run from the folder <at>, with the call's own location options and
# location variables (see _SRS_GIT_LOCATION_OPTIONS and _SRS_GIT_LOCATION_VARS_RE), and every variable of the hook's own environment that names a repository location cleared
# (GIT_DIR, GIT_WORK_TREE, GIT_COMMON_DIR, ...: the list is git's own, `git rev-parse --local-env-vars`), so git reads
# the repository the call acts on and never one the hook's environment happens to point at.
_srs_git() {
    local at="$1" opts="$2" env="$3"
    shift 3
    (
        local -a o=() e=()
        [ -n "$opts" ] && IFS="$_SRS_US" read -r -a o <<< "$opts"
        [ -n "$env" ] && IFS="$_SRS_US" read -r -a e <<< "$env"
        cd -- "$at" 2>/dev/null || exit 128
        # shellcheck disable=SC2046 # one variable name per word, from git itself
        unset $(git rev-parse --local-env-vars 2>/dev/null) 2>/dev/null
        if [ "${#e[@]}" -gt 0 ]; then export "${e[@]}"; fi
        git "${o[@]}" "$@"
    )
}

shared_repo_state_worktrees() {
    local listing
    case "$1" in ''|__UNDECIDABLE__) return 1 ;; esac
    listing="$(_srs_git "$1" "${2-}" "${3-}" worktree list --porcelain 2>/dev/null)" || return 1
    # A bare repository lists itself as an entry marked `bare`: it has no working copy and no stash of its own to lose,
    # so only the entries that are working copies count.
    printf '%s\n' "$listing" | awk '/^worktree /{n++} /^bare$/{n--} END{print n+0}' || return 1
}

shared_repo_state_classify() {
    local i
    _srs_read "$1" . || return 1
    [ "${#_SRS_KIND[@]}" -gt 0 ] || return 1
    for i in "${!_SRS_KIND[@]}"; do
        case "${_SRS_KIND[i]}" in
            bare|clear|prune) printf 'bare\t%s\t%s\n' "${_SRS_FORM[i]}" "${_SRS_LABEL[i]}" ;;
            *) printf '%s\t%s\t%s\t%s\n' "${_SRS_KIND[i]}" "${_SRS_FORM[i]}" "${_SRS_LABEL[i]}" "${_SRS_WORD[i]}" ;;
        esac
    done
}

# _srs_what <i> -> what call <i> does to the shared list, as the refusal names it.
_srs_what() {
    local i="$1"
    case "${_SRS_KIND[i]}" in
        bare) printf '%s' "'git stash ${_SRS_LABEL[i]}' without an entry takes the newest stash entry, whoever made it" ;;
        newest) printf '%s' "'git stash ${_SRS_LABEL[i]}' names the newest stash entry, the one a bare form takes, whoever made it" ;;
        clear) printf '%s' "'git stash clear' empties the one stash list every worktree shares, every other worktree's entries included" ;;
        *) printf '%s' "'git stash ${_SRS_LABEL[i]}' is not a form this check can tell safe (the word '${_SRS_WORD[i]}'): only the options --index, -q and --quiet (drop: -q and --quiet) and exactly one literal older entry, 'stash@{N}' or 'N' with N at least 1, are, so it may take the newest stash entry, whoever made it" ;;
    esac
}

shared_repo_state_judge() {
    local i start="${2:-$3}" at count why="" form="" what top shown
    declare -A seen=()
    [ -d "$start" ] || start="$3"
    # No repository in the hook's folder: the project folder, as before.
    [ -n "$3" ] && ! git -C "$start" rev-parse --git-dir >/dev/null 2>&1 && start="$3"
    _srs_read "$1" "$start" || return 1
    if [ "$_SRS_TRUNCATED" = 1 ]; then
        form="git stash"
        what="this command nests subshells or substitutions deeper than the check reads, so a stash call it holds there cannot be judged"
        why="the check refuses rather than miss a call that takes another worktree's newest entry; write the command with less nesting"
    fi
    for i in "${!_SRS_KIND[@]}"; do
        [ -z "$form" ] || break
        at="${_SRS_AT[i]}"
        if [ "$at" = __UNDECIDABLE__ ]; then
            why="the folder or repository it acts on cannot be told ('cd -', popd, 'cd' with no folder, a variable, a substitution, a tilde or a glob in a folder, GIT_DIR or GIT_WORK_TREE set earlier in the command, or a git option the check does not know), so the worktrees of its repository could not be counted and another worktree's entries cannot be ruled out"
        elif count="${seen[$at$_SRS_US${_SRS_OPTS[i]}$_SRS_US${_SRS_ENV[i]}]:-$(shared_repo_state_worktrees "$at" "${_SRS_OPTS[i]}" "${_SRS_ENV[i]}")}" && [ -n "$count" ]; then
            seen[$at$_SRS_US${_SRS_OPTS[i]}$_SRS_US${_SRS_ENV[i]}]="$count"
            [ "$count" -gt 1 ] || continue
            top="$(_srs_git "$at" "${_SRS_OPTS[i]}" "${_SRS_ENV[i]}" rev-parse --show-toplevel 2>/dev/null)" || top=""
            why="the repository at ${top:-$at} has $count worktrees, and they all share one stash list and one list of worktree records"
        else
            shown="${_SRS_OPTS[i]//$_SRS_US/ }"; [ -n "$shown" ] && shown=" with git options '$shown'"
            why="the worktrees of the repository it targets could not be counted (from $at$shown), so another worktree's entries cannot be ruled out"
        fi
        form="${_SRS_FORM[i]}"; what="$(_srs_what "$i")"
        break
    done
    [ -n "$form" ] || return 1
    case "$form" in
        "git worktree prune")
            printf '%s' "'$form' drops the record of every worktree whose folder this machine cannot see: $why. A worktree reached from another machine or container through a different path loses its record and stops working. Safe forms: 'git worktree prune --dry-run --verbose' first, then 'git worktree remove <path>' for each record that is yours; lock a worktree another machine uses ('git worktree lock <path>'), since prune never drops a locked one." ;;
        *)
            printf '%s' "$what: $why, so another worktree's old work can land here or be lost. Safe forms: 'git show <rev>:<path>' to read a file of another state, a temporary branch or commit for work in progress, or the explicit 'stash@{n}' of an older entry this worktree made: find it with 'git stash list' and check that its 'On <branch>:' label names this worktree's branch. Every name of the newest entry ('stash@{0}', 'refs/stash', 'stash@{now}', a computed one) is judged like the bare form. If the newest entry is this worktree's own (its label names this worktree's branch), restore it without taking it from the shared list: 'git stash show -p stash@{0} | git apply'; next time, commit to a temporary branch instead of stashing." ;;
    esac
    printf ' (Setting: KYKLOS_SHARED_REPO_STATE_GUARD=block, the default, refuses; nudge only warns; off says nothing.)'
    return 0
}
