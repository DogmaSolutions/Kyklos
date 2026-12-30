#!/usr/bin/env bash
# kyklos-rm-critical-path-guard.sh (Kyklos) - PreToolUse Bash. Refuses AT ONCE an rm/rmdir on a critical path.
#
# Why: Claude Code's built-in "Dangerous rm operation on critical path" check asks for approval on such commands and
# nothing turns it off (bypass mode, allow rules, a hook returning allow and the sandbox all leave it on). An agent
# working unattended waits two minutes for an answer that never comes, the command is denied, and after three such
# denials every later one is denied at once. This guard refuses the same forms immediately (exit 2) and names the
# safe way to do the same thing, so the agent rewrites the command instead of stalling. It errs on the side of
# refusing: it must never let through a form the built-in check would stop on.
#
# Critical forms (the judgement lives in lib/rm-critical-path.sh): "/" or a direct child of it; the home directory;
# the working directory or any parent of it; a glob under an additional working directory; a glob or a trailing slash
# directly under a shell variable ("$DIR"/*), or a variable followed by a common top-level name ("$P/usr"); a variable
# assigned from $(pwd) or $(git rev-parse --show-toplevel); a recursive target that is only command-substitution
# output; globs ending a path at the root, a root child, home or the working directory; and any path that expands a
# shell variable without the :? guard, in every spelling and anywhere in the argument ($x, "$D", ${D}, "$S/c",
# $d/$f, x/$v), which Claude Code asks about as a "possibly-empty variable path"; an rm of an unquoted command
# substitution ($(cat list), split into any number of paths). Allowed: ${VAR:?} and
# ${VAR:?message}, and an argument whose every expansion is guarded so. Nested forms are read too: ; && || pipes,
# loops, ( rm ... ), $( rm ... ), <( ... ) process substitutions (also glued to text), backticks, bash -c "..." (an
# option with a value before -c included, separate as in -o pipefail or clustered as in -euo pipefail), su -c and
# su --command=, script -c, eval, find -exec/-execdir/-ok, and wrappers such as sudo, env (-u NAME, -C dir, -S "..."),
# xargs, setsid, flock, busybox, parallel, coproc, strace, watch, fakeroot, pkexec, unbuffer, systemd-run or exec -a;
# chroot, taskset, runuser, sg and ip netns exec read their own plain-word operand (a root, a hex mask, a user, a
# group, a namespace) first; a wrapper's long option takes its value as the short one does (sudo --user git rm);
# NAME=value assignments are skipped where the shell or sudo skips them, at a command's start, after env and sudo, and
# after a shell keyword (sudo A=/git rm, then A=1 rm, ! A=1 rm, time A=1 rm), so an assignment's value is never taken
# for the command; a whole-word brace list is expanded ({rm,-f,x}) and a word is split at an IFS expansion (rm${IFS}x); ripgrep's
# --pre command runs on every searched file; git's `!` aliases and command-valued -c settings run through a shell;
# ssh runs its remote words (after an optional --) as a command, a remote shell's -c script included (ssh host sh -c
# '...'); ip's own options before netns exec (-n ns, -4) and a -- after the namespace hide nothing. Any other command is
# read as a wrapper, and judged from its rm word (or a shell's -c script: unshare -m bash -c '...') on (chrt -i 0 rm,
# nsenter -t 1 rm), only when every word before it is an option, an option's value, a number (decimal or 0x hex) or a
# path; an rm right after an option known to take a value (--exclude, --exclude-dir, -k) is that option's value (tar
# --exclude rm, pytest -k rm). Text where rm only ends another word (perform) is not scanned at all. A plain word before it (terraform state rm) or rm as the first
# argument (docker-compose rm, pm2 rm) names the command's own subcommand and is left alone, as are commands whose
# arguments are data or that are known to have an rm subcommand (echo, grep, git, docker, kubectl, ...), also behind an
# assignment prefix or the tool's own global options (A=x/sudo git rm, git -C dir rm, docker -H h rm); git never runs
# its argument (git /bin/rm). An rm inside quoted data (an echo or printf argument, a single-quoted string, a loop's
# quoted list, a heredoc body) is never read as a command, and a $ the shell does not expand ('a$b', \$b) is not a
# variable. Forms that run no rm are not judged: env X=1 RUN=rm $x runs $x, and {rm -f $x;} is a syntax error.
#
# A hook input that is not a JSON object (truncated, malformed, or no jq) is refused naming that cause: its raw text is
# not the command and is never judged in its place.
#
# Default ON. The only off switch: KYKLOS_RM_CRITICAL_PATH_GUARD=off (environment or .claude/standards.env); every
# use is audited. Wired: PreToolUse, matcher Bash.
set +e -uo pipefail

_RG_HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$_RG_HERE/lib/rm-critical-path.sh"
. "$_RG_HERE/lib/standards-env.sh"
. "$_RG_HERE/lib/escape-audit.sh" 2>/dev/null || true
. "$_RG_HERE/lib/hook-input.sh"   # hook_input_unreadable: an input that is not a JSON object is refused, never guessed at

INPUT="$(cat || true)"
PROJECT_DIR="${CLAUDE_PROJECT_DIR:-}"
HOOK_CWD=""
# [CySec] CWE-636 (not failing securely), CWE-20: a hook input that cannot be read as a JSON object (truncated,
# malformed, or no jq to read it) is refused naming that cause (lib/hook-input.sh, the one reader): the command in it
# cannot be judged, and its raw text is never judged in its place.
if hook_input_unreadable "$INPUT"; then
    RMC_REASON="$HOOK_INPUT_REASON; a guard that cannot read its input does not let it through"
else
    CMD="$(printf '%s' "$INPUT" | jq -r '.tool_input.command // empty' 2>/dev/null || true)"
    [ -n "$CMD" ] || exit 0
    HOOK_CWD="$(printf '%s' "$INPUT" | jq -r '.cwd // empty' 2>/dev/null || true)"

    # Additional working directories Claude Code was given through settings (permissions.additionalDirectories).
    _extra=""
    for _f in "${HOME:-}/.claude/settings.json" "${PROJECT_DIR:+$PROJECT_DIR/.claude/settings.json}" "${PROJECT_DIR:+$PROJECT_DIR/.claude/settings.local.json}"; do
        [ -n "$_f" ] && [ -f "$_f" ] || continue
        _extra+="$(jq -r '.permissions.additionalDirectories[]? // empty' "$_f" 2>/dev/null)"$'\n'
    done

    RMC_CWD="${HOOK_CWD:-$PWD}" RMC_PROJECT_DIR="$PROJECT_DIR" RMC_EXTRA_DIRS="$_extra"
    export RMC_CWD RMC_PROJECT_DIR RMC_EXTRA_DIRS
    rm_critical_check "$CMD" || exit 0
fi

# [RiskMitigation RA-02] Default on; the one off switch is audited (CWE-1188, insecure default).
_switch="${KYKLOS_RM_CRITICAL_PATH_GUARD:-}"
[ -n "$_switch" ] || _switch="$(standards_env_value "${PROJECT_DIR:-${HOOK_CWD:-$PWD}}/.claude/standards.env" KYKLOS_RM_CRITICAL_PATH_GUARD)"
# shellcheck source=lib/control-switch.sh
. "$_RG_HERE/lib/control-switch.sh" 2>/dev/null || true   # kyklos_control_off: the one control-switch reader
if kyklos_control_off "$_switch"; then
    # Audited only when the guard would have refused (the reason names the target path, never the whole command).
    command -v escape_audit >/dev/null 2>&1 && escape_audit "rm-critical-path-guard-off" "reason=$RMC_REASON" 2>/dev/null
    exit 0
fi

cat >&2 <<EOF
[kyklos] rm critical-path guard: REFUSED - $RMC_REASON.
Claude Code stops every rm/rmdir on a critical path for an approval nobody gives in an unattended session (it waits two minutes, then denies; after three denials it denies all at once). Rewrite the command in a safe form:
  - a git worktree: git worktree remove --force <literal path> (it also drops the worktree's record, even when its folder is gone), or worktree remove --force <literal path> for one the worktree command made;
  - one literal, full path per call (rm -rf /tmp/work/build), never a glob, a trailing slash, "." or "..";
  - a variable: "\${D:?}/name" (the :? stops on an empty D), never "\$D", "\$D/name", "\$D"/* or "\$D"/;
  - a command substitution: run it first, then remove the literal paths it printed.
Only off switch: KYKLOS_RM_CRITICAL_PATH_GUARD=off (audited).
EOF
exit 2
