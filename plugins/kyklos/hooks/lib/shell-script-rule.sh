#!/usr/bin/env bash
# shell-script-rule.sh - what a shell script is, for the plugin hooks and the CI checks: a file named *.sh or *.bash, or a
# file whose first line is a bash or sh shebang whatever its name (#!/bin/bash, #!/bin/sh -e, #!/usr/bin/env bash), as
# bashcov finds the scripts it measures. The shell twin of the bridge's ShellScriptRule; HookShellScriptRuleTests runs it
# against that rule on the rule's own cases, so the hooks, the CI checks and the bridge judge the same files.
# Sourced by proof-tool-gate.sh (and through it by the auto-merge coverage guard) and by ci/check-sh-coverage-scope.sh.

# proof_tool_shell_shebang FIRST_LINE -> exit 0 iff FIRST_LINE is a bash or sh shebang: "#!", then an interpreter whose
# last path part is bash or sh, or env whose first word that is neither an option nor a variable assignment is one of
# them. A byte-order mark before it and a carriage return are read past. The shell twin of ShellScriptRule.HasShellShebang.
proof_tool_shell_shebang() {
    local line="${1-}" word interpreter
    local -a words
    line="${line#$'\xEF\xBB\xBF'}"
    case "$line" in '#!'*) ;; *) return 1 ;; esac
    line="${line#??}"
    IFS=$' \t\r' read -r -a words <<< "$line"
    [ "${#words[@]}" -gt 0 ] || return 1
    interpreter="${words[0]##*/}"
    case "$interpreter" in bash|sh) return 0 ;; env) ;; *) return 1 ;; esac
    for word in "${words[@]:1}"; do
        case "$word" in -*|*=*) continue ;; esac
        case "${word##*/}" in bash|sh) return 0 ;; *) return 1 ;; esac
    done
    return 1
}

# proof_tool_is_shell_script PATH [FIRST_LINE] -> exit 0 iff PATH is a shell script: a name ending in .sh or .bash, or a
# FIRST_LINE (the file's first line; empty when it was not read, so the name alone decides) that is a bash or sh shebang,
# as bashcov finds the scripts it measures. The shell twin of the bridge's ShellScriptRule.IsShellScript
# (HookShellScriptRuleTests compares them), so the hook judges a script without a .sh name as the close does.
proof_tool_is_shell_script() {
    case "${1-}" in *.sh|*.bash) return 0 ;; esac
    proof_tool_shell_shebang "${2-}"
}

# proof_tool_first_line FILE -> print the first line of FILE, at most 512 bytes of it (ShellScriptRule.FirstLineLimit);
# nothing when it cannot be read (missing, a folder, no access).
# [CySec] Prevents CWE-400 "Uncontrolled Resource Consumption": a file without a line end (a large binary) is read only
# up to the limit, never whole.
proof_tool_first_line() {
    [ -f "${1-}" ] && [ -r "$1" ] || return 0
    head -c 512 -- "$1" 2>/dev/null | head -n 1 | tr -d '\0'
}

# proof_tool_first_line_at REPO COMMIT PATH -> print the first line of PATH as COMMIT holds it, at most 512 bytes of it;
# nothing when COMMIT does not hold PATH (deleted there, or not a file), so the name alone decides.
# [CySec] Prevents CWE-400 "Uncontrolled Resource Consumption": only the first 512 bytes of the blob are kept.
proof_tool_first_line_at() {
    git -C "${1-}" cat-file blob "${2-}:${3-}" 2>/dev/null | head -c 512 | head -n 1 | tr -d '\0'
}

# proof_tool_is_judged_code PATH FIRST_LINE -> exit 0 iff the content ledger judges PATH: a C# file (*.cs, *.CS), or a
# shell script by proof_tool_is_shell_script. The one answer for every hook and check that asks which changed files the
# ledger judges.
proof_tool_is_judged_code() {
    case "${1-}" in *.cs|*.CS) return 0 ;; esac
    proof_tool_is_shell_script "${1-}" "${2-}"
}
