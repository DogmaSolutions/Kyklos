#!/usr/bin/env bash
# kyklos-no-push-guard.sh (Kyklos) — PreToolUse Bash. Blocks `git push` unless this container is
# authorized to push, or the push is one a project session may make itself.
#
# Push is a PRIVILEGED operation; the policy is the PUSH POLICY section of the managed policy
# (dist/CLAUDE.kyklos.md). This hook enforces it as follows (the code below is the reference):
#   - KYKLOS_ALLOW_PUSH=1 (the push-authorised session named in the organisation's policy layer): any push,
#     except a force update or deletion of a shared ref (trunk, release/*, support/*, tag).
#   - a user-applied 'push-override' label on the story issue, or the one-shot marker
#       bash hooks/lib/override-marker.sh set push-ok <repo-dir>
#     (the marker counts only when KYKLOS_HARDEN_OVERRIDE is explicitly off; it is on by default).
#   - KYKLOS_CI_MONITOR=1: a non-force, non-tag push of the repo's own current feature/* or hotfix/* branch, or
#     of main/master in a trunk-declared repo.
#   - everything else: DENY.
#   - a push ALLOWED above is still refused, as "queued", while the person at the host has declared the git remote
#     unavailable: the bridge records it (repository without credentials, branch, commit) in its own queue through
#     its mode_queue_push verb, and hands it back when the mode ends. This only ADDS a refusal; a bridge that cannot
#     be read, or that does not know the verb, leaves the decision to the checks above. Off-switch:
#     KYKLOS_PUSH_QUEUE=off.
#
# Wired: PreToolUse, matcher Bash.
_GD_HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INPUT="$(cat || true)"
# [RiskMitigation RA-01] A broken rulebook (missing, empty or cut short) refuses by name, in the rulebook's one guard
# form, before the prologue: its own refusal (or exit 2 for a reader that defined nothing) is the whole answer.
# [CySec] CWE-636
# A rulebook that ends the shell while it loads (an exit in it) must not end the guard without a decision. Until the
# prologue's trap takes over, this trap lets through only the rulebook's own two answers: exit 2 (a reader that defined
# nothing, or a reader cut short), and exit 0 once kyklos_rulebook_or_refuse is defined and the rulebook does not read
# whole (its printed refusal). Any other end refuses, naming the rulebook. [RiskMitigation RA-01]
trap '_gd_rc=$?; if [ "$_gd_rc" = 2 ] || { [ "$_gd_rc" = 0 ] && declare -F kyklos_rulebook_or_refuse >/dev/null && ! { [ "${_kyklos_rulebook_whole:-}" = 1 ] && [ "${_kyklos_rulebook_reader_whole:-}" = 1 ]; }; }; then exit "$_gd_rc"; fi; printf %s "{\"decision\":\"block\",\"reason\":\"BLOCKED (broken kyklos install): the Kyklos install is broken, so the no-push guard cannot run its check: hooks/lib/rulebook.sh ended the shell while it loaded. It refuses every command. Edit and Write still work, so it can be repaired in place. Repair: relaunch the container so the kyklos plugin is installed again.\"}"; exit 0' EXIT
. "$(dirname "${BASH_SOURCE[0]}")/lib/rulebook.sh" 2>/dev/null || :; declare -F kyklos_rulebook_or_refuse >/dev/null || { echo "kyklos: hooks/lib/rulebook.sh is missing or cut short; reinstall the plugin" >&2; exit 2; }; kyklos_rulebook_or_refuse || exit 2
set +e -uo pipefail
# A broken install (a library missing, empty or cut short, or one that ends the shell while it loads) leaves this guard
# unable to tell an allowed push from a refused one, so it refuses every command, naming the library:
# lib/guard-prologue.sh arms an EXIT trap that blocks unless the guard reached a decision (guard_done). The inline trap
# below covers the prologue itself being missing or ending the shell.
# [CySec] CWE-636 (not failing securely): this guard allows by exiting 0 with no answer, so without it a library that
# ended the shell would let every push through, the push-authorised session's included. [RiskMitigation RA-01]
trap 'printf %s "{\"decision\":\"block\",\"reason\":\"BLOCKED (broken kyklos install): the no-push guard cannot load lib/guard-prologue.sh, so it refuses every command. Edit and Write still work, so it can be repaired in place. Repair: relaunch the container so the kyklos plugin is installed again.\"}"; exit 0' EXIT
# shellcheck source=lib/guard-prologue.sh
. "$_GD_HERE/lib/guard-prologue.sh" 2>/dev/null && declare -F guard_arm guard_load guard_load_optional guard_done guard_refuse >/dev/null \
  && guard_arm "the no-push guard" PreToolUse || exit 0
# [CySec] CWE-636: an input that is not a JSON object is refused naming the cause, never judged from its raw text.
guard_load "$_GD_HERE/lib/hook-input.sh" hook_input_refuse_json || guard_refuse   # the one hook-input reader
hook_input_refuse_json "$INPUT" && guard_done
# [json-answer-required] Every answer this hook reads goes through the JSON reader; without it a check would exit 127
# and fall into a fail-open path, so the hook refuses by name instead (a broken install). [CySec] CWE-636
guard_load "$_GD_HERE/lib/json-answer.sh" json_test || guard_refuse
guard_load "$_GD_HERE/lib/json-escape.sh" kyklos_json_escape || guard_refuse   # the one escaper for text inside a JSON answer
# The help line naming the troubleshooting guide's section is optional: without it an answer ends without the line.
guard_load_optional "$_GD_HERE/lib/help-link.sh" kyklos_help_json_suffix || kyklos_help_json_suffix() { :; }
# git_cmd_invokes: command-position git-subcommand detection (shared)
guard_load "$_GD_HERE/lib/git-cmd-detect.sh" git_cmd_invokes git_target_repo_dir || guard_refuse
# repo_workflow / repo_role: the SINGLE topology-fed resolver
guard_load "$_GD_HERE/lib/repo-role.sh" repo_workflow repo_role repo_model_invalid repo_setting_of topology_effective || guard_refuse
# The control-switch reader is optional: without it no switch reads as off, so every check stays on and the
# self-granted marker is never honoured.
guard_load_optional "$_GD_HERE/lib/control-switch.sh" kyklos_control_off || true

PROJECT_DIR="${CLAUDE_PROJECT_DIR:-$(pwd)}"
_cfg="$PROJECT_DIR/.claude/standards.env"
# PARSE, never source (CWE-829): a malformed line can't execute (would mis-resolve the push policy + spam the TUI).
guard_load "$_GD_HERE/lib/standards-env.sh" load_standards_env || guard_refuse
load_standards_env "$_cfg"
STATE_DIR="${KYKLOS_STATE_DIR:-/tmp/kyklos-state}"; mkdir -p "$STATE_DIR" 2>/dev/null
guard_load "$_GD_HERE/lib/override-marker.sh" override_take override_scope_of || guard_refuse   # the scoped, expiring one-shot override
OK_NAME=push-ok
OK_SCOPE_HINT="<repo-dir>"
# The ACTUAL shell command (jq-extracted) — feed THIS to the command-position detector, NOT the JSON envelope
# (in the envelope a `git push` sits inside a quoted string, correctly NOT a command position). An input that is
# not a JSON object was refused above (lib/hook-input.sh). The envelope is never judged: a line break in it is no line break.
CMD_REAL="$(printf '%s' "$INPUT" | jq -r '.tool_input.command // empty' 2>/dev/null || true)"
# The shell's ACTUAL working directory for the command, from the hook input (.cwd). A bare `git push`
# (no -C/cd) runs HERE, which is NOT necessarily PROJECT_DIR (CLAUDE_PROJECT_DIR may be unset/inner).
HOOK_CWD="$(printf '%s' "$INPUT" | sed -n 's/.*"cwd"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -1)"

# Resolve the repo a git command targets — delegates to the SHARED git_target_repo_dir (lib/git-cmd-detect.sh,
# sourced above) with op=push, so a `cd` AFTER the push is not mis-picked and the closed-loop allowance judges the
# repo the PUSH lands in. The resolver's rationale (incl. [RiskMitigation RA-01], the bare-push cwd resolution) lives
# with that shared helper.
target_repo_dir() { git_target_repo_dir "$1" "$HOOK_CWD" "$PROJECT_DIR" push; }

# Repository model: a TRUNK-DECLARED repo (a companion's private outer bookkeeping repo, KYKLOS_SOURCE_DIR
# selecting the inner GitFlow source) pushes its OWN trunk by design. Resolve the target repo's workflow so the
# trunk-bookkeeping push is allowed while the (public, GitFlow) source keeps only the feature/hotfix allowance.
# Unset model => gitflow (back-compat).
# repo_workflow() is provided by lib/repo-role.sh (sourced above) - the single topology-fed resolver. This
# guard consumes it (+ repo_role for the artifact-facade check); it does NOT re-derive the model inline.

# Only act on `git push` at a command position (a `git push` MENTION in a string is not a push). Shared detector.
git_cmd_invokes "$CMD_REAL" push || guard_done

# Two refusals that bind EVEN a push-authorized (KYKLOS_ALLOW_PUSH) session -> checked BEFORE the
# early exit. (a) an INVALID declared topology must never permit a push (no silent default reaches the push path);
# (b) the PUBLIC ARTIFACT FACADE (KYKLOS_ARTIFACT_FACADE=1 / a PriSouPubArt artifact) is published by its source
# repo's pipeline, NEVER hand-pushed. This wires the artifact-facade check the guard's comments already claimed.
# _np_block REASON [ANCHOR] -> print the block decision, its last line naming the guide's section (push-refused by default).
_np_block() { local r; r="$(kyklos_json_escape "$1")"; printf '{"decision":"block","reason":"%s%s"}' "$r" "$(kyklos_help_json_suffix "${2:-push-refused}")"; guard_done; }
_np_tgt="$(target_repo_dir "$CMD_REAL")"

# _np_parse_refspec <checked-out branch>: what the command pushes, read from the words after the last `git ... push`
# (up to the next command separator). Sets _np_rs_remote (the first positional word, may be empty), _np_rs_branch
# (the branch of its one refspec, `origin feature/x` or `origin HEAD:feature/x`; the checked-out branch when no refspec
# is given; empty when several refspecs are given) and _np_rs_src (that refspec's source, HEAD by default). Shared by
# the push queue record and the refusal text, so both read the pushed branch the same way.
_np_parse_refspec() {
    local current="$1" seg tok expect="" dst
    local -a toks positional=()
    seg="$(sed -E 's/.*(^|[[:space:];&|(])git([[:space:]]+-C[[:space:]]+[^[:space:]]+)*[[:space:]]+push([[:space:]]|$)//; s/(&&|\|\||;|\|).*//' <<< "$CMD_REAL")"
    read -ra toks <<< "${seg//[\"\']/}"
    for tok in "${toks[@]}"; do
        if [ -n "$expect" ]; then expect=""; continue; fi
        case "$tok" in
            -o|--push-option|--repo|--receive-pack|--exec) expect=1 ;;
            -*) ;;
            *) positional+=("$tok") ;;
        esac
    done
    _np_rs_remote="${positional[0]:-}"
    _np_rs_branch="$current"; _np_rs_src="HEAD"
    if [ "${#positional[@]}" -eq 2 ]; then
        dst="${positional[1]#+}"; _np_rs_src="${dst%%:*}"; dst="${dst#*:}"
        dst="${dst#refs/heads/}"
        [ "$dst" = "HEAD" ] && dst="$current"
        _np_rs_branch="$dst"; [ -n "$_np_rs_src" ] || _np_rs_src="HEAD"
    elif [ "${#positional[@]}" -gt 2 ]; then
        _np_rs_branch=""   # several refspecs: one record cannot name them, so the bridge refuses it while the mode is on
    fi
}

# The last step of every ALLOWED push: while the git remote is declared unavailable, the bridge queues the push and the
# guard refuses it as queued (the agent runs it when the mode ends, through this same guard). The record lives only in
# the bridge's host-side store, never in a file the agent can edit; the remote address loses any user name or token
# before it leaves (the bridge refuses one anyway). The record names what the command pushes: the branch of its one
# refspec (`origin feature/x`, `origin HEAD:feature/x`) and that refspec's commit, else the checked-out branch. A push the
# bridge cannot record while the mode is on (a detached HEAD, several refspecs, a project it does not serve) comes back
# "not queued, push refused:" and is refused too. Any other answer changes nothing.
# [CySec] Prevents CWE-522 "Insufficiently Protected Credentials": a credential embedded in the remote address is never
# sent to the queue. [RiskMitigation RA-01]
_np_queue_if_remote_down() {
    kyklos_control_off "${KYKLOS_PUSH_QUEUE:-}" && return 0
    command -v jq >/dev/null 2>&1 || return 0
    # The bridge client is required here: without it the queue cannot be asked whether the remote is declared
    # unavailable, so the push is refused as a broken install, naming it, never pushed unchecked. A bridge that is
    # loaded but cannot be reached is another matter: its answer below leaves the decision to the checks above.
    # [CySec] CWE-636: a check that cannot run fails closed. [RiskMitigation RA-01]
    # shellcheck source=lib/bridge-mcp.sh
    guard_load "$_GD_HERE/lib/bridge-mcp.sh" bridge_mcp_call bridge_mcp_is_error bridge_mcp_text || guard_refuse
    local current branch commit remote url args reply text src
    current="$(git -C "$_np_tgt" symbolic-ref --quiet --short HEAD 2>/dev/null)"
    _np_parse_refspec "$current"
    remote="$_np_rs_remote"; branch="$_np_rs_branch"; src="$_np_rs_src"
    commit="$(git -C "$_np_tgt" rev-parse --verify --quiet "$src^{commit}" 2>/dev/null)"
    if [ -z "$remote" ]; then
        remote="$(git -C "$_np_tgt" config --get "branch.$current.pushRemote" 2>/dev/null || git -C "$_np_tgt" config --get "branch.$current.remote" 2>/dev/null || echo origin)"
    fi
    case "$remote" in
        *://*|*@*:*) url="$remote" ;;
        *) url="$(git -C "$_np_tgt" remote get-url --push "$remote" 2>/dev/null)" ;;
    esac
    url="$(sed -E 's#^(https?://)[^/@]*@#\1#' <<< "$url")"
    args="$(jq -nc --arg r "$url" --arg b "$branch" --arg c "$commit" '{repository:$r,branch:$b,commit:$c}')" || return 0
    reply="$(bridge_mcp_call mode_queue_push "$args" 10)" || return 0
    bridge_mcp_is_error "$reply" && return 0
    text="$(bridge_mcp_text "$reply")"
    case "$text" in
        queued:*|"not queued, push refused:"*) _np_block "Push not made, $text" ;;
    esac
    return 0
}
_np_allow() { _np_queue_if_remote_down; guard_done; }
# Fail-SAFE on an UNDECIDABLE push target: the shared resolver returns the sentinel when a command substitution feeds
# the target, so the guard cannot tell which repo the push lands in. Refuse with a disambiguation remedy rather than
# judge a bogus literal path (and never resolve it to a repo that happened to match). [RiskMitigation RA-02]
[ "$_np_tgt" = "__UNDECIDABLE__" ] && _np_block "Push refused: the push target is UNDECIDABLE — it is fed by a command substitution, so the guard cannot determine which repo it lands in and fails safe. Re-run with an explicit, literal target, e.g. git -C <repo-dir> push origin <branch>."
_np_top="$(git -C "$_np_tgt" rev-parse --show-toplevel 2>/dev/null || echo "")"
# ONE BRANCH, ONE ITEM (lib/refs-rule.sh): the rule is enforced at commit time, on the agent's own new commit
# (kyklos-commit-message-guard). A commit already in the branch's history that cites another item (a fix the person made by
# hand for another item) never refuses a push: the finding is shown as information only. Switched off together with the
# commit footer rule.
if [ -n "$_np_top" ] && ! kyklos_control_off "${KYKLOS_REQUIRE_REFS:-}"; then
    # [refs-footer-required] the rule reads footers through the one definition (lib/refs-footer.sh): without it the
    # check would silently find nothing, so the push is refused by name instead (a broken install). [CySec] CWE-636
    # shellcheck source=lib/refs-rule.sh
    guard_load "$_GD_HERE/lib/refs-rule.sh" refs_footer_cited refs_rule_branch_finding || guard_refuse
    _np_rr="$(refs_rule_branch_finding "$_np_top")"
    [ -z "$_np_rr" ] || echo "[kyklos] information (never a refusal): $_np_rr" >&2
fi
[ -n "$_np_top" ] && repo_model_invalid "$_np_top" && _np_block "Push refused: the target repo declares an INVALID topology (unknown value or a topology<->shape conflict). Fix it: run the ssdlc-repo-model interview (topology-declare.sh)."
[ "$(repo_role "$_np_tgt")" = "artifact" ] && _np_block "Push refused: this is a PUBLIC ARTIFACT FACADE - published by its source repo's pipeline, NEVER hand-pushed. Push the private SOURCE repo instead."

# _np_push_text: the text of the push commands alone ("git push <options> <positionals>" of every push in the command),
# so a word of another command chained before or after a push (`git fetch origin main && git push origin feature/x`,
# `rm -f x && git push ...`, `git branch -d old && git push ...`) never makes the push read as a trunk push, a force or a
# delete. Read by the shared push parser; when the parser cannot read the push cleanly (no push found, a positional or
# option the shell computes or quotes), the whole command is judged as before, so a doubt never loosens a check.
# push_positionals_all / push_options_unknown: the shared push parser, optional (without it the whole command is judged)
guard_load_optional "$_GD_HERE/lib/push-refspec.sh" push_reader_sees_push || true
# _np_push_plain <command>: rc 0 only when every push in the command is a plain one whose own words are all the guard
# needs: `git push ...` (or `git -C <dir> push ...`) is itself the command word of its part of the line, nothing feeds it
# (no pipe, xargs, env, eval, shell -c, command substitution) and no git configuration option (-c, --config,
# --config-env) can add a refspec or a force the words do not show. Any other shape is judged on the whole line.
# [CySec] Enforces least-privilege push (CWE-284): a push assembled outside its own words never reads as an allowed one.
_np_push_plain() {
    local c="$1" part
    printf '%s' "$c" | grep -cE '(^|[^|])\|([^|]|$)|\bxargs\b|\benv\b|\beval\b|\b(ba|z|da)?sh[[:space:]]+-c\b|`|\$\(|(^|[[:space:]])(-c|--config|--config-env)([[:space:]=]|$)' >/dev/null && return 1
    while IFS= read -r part; do
        printf '%s' "$part" | grep -cwE 'push' >/dev/null || continue
        printf '%s' "$part" | grep -cE '^[[:space:]]*git([[:space:]]+-C[[:space:]]+[^[:space:]]+)*[[:space:]]+push([[:space:]]|$)' >/dev/null || return 1
    done < <(printf '%s\n' "$c" | sed -E 's/&&|\|\||;/\n/g')
    return 0
}
# _np_push_text <command> <fallback>: the command is the real shell command the call runs; the fallback (the text the
# checks read before) is answered whenever the push is not plain or the parser cannot read it.
_np_push_text() {
    local c="$1" fallback="$2" opts pos
    if [ -z "$c" ] || ! _np_push_plain "$c" || ! command -v push_reader_sees_push >/dev/null 2>&1 || ! push_reader_sees_push "$c" \
        || push_positional_unknown_all "$c" || push_options_unknown "$c" >/dev/null; then
        printf '%s' "$fallback"; return 0
    fi
    opts="$(_pr_command_text "$c" | awk -v vopts="$_PR_VALUE_OPTS_RE" -v printers="$_PR_PRINTERS" -v want=options -v allpushes=1 \
        -f "$_PR_DIR/push-positionals.awk" | grep -v '^@@push$' | tr '\n' ' ')"
    pos="$(push_positionals_all "$c" | grep -v '^@@push$' | tr '\n' ' ')"
    printf 'git push %s%s' "$opts" "$pos"
}
# _np_shell_words <text>: the text with its words ended where the shell ends them, so every check below sees whole words:
# a continued line is joined, backslashes and quotes go (`--d\elete` is --delete, 'main' is main), and a bracket, a brace, a backtick or a
# redirect becomes a blank (`$(git push origin main --force)` ends in --force, not in `--force)`). A redirect such as
# `2>&1` goes first, so its `&` never reads as the end of the command; a real end (`;`, `&`, `|`) stands on its own.
# [CySec] Enforces least-privilege push (CWE-284): a glued character never hides an option or a trunk's name (CWE-184).
_np_shell_words() {
    printf '%s' "$1" | sed -zE 's/\\\n/ /g; s/[0-9]*[<>]&[0-9-]+|&>/ /g; s/[;&|]+/ & /g' | tr -d "\\\\\"'" | tr '`(){}<>' '       '
}
# _np_whole_command <command>: what the checks read when the push cannot be read on its own: the command without its message
# texts (what a commit message says is no option of the push), then every command the quoted texts hand to the shell, one
# per line (`git commit -m "$(git push --force origin main)"` runs that push).
# [CySec] Enforces least-privilege push (CWE-284): dropping a text as data never drops a push that runs (CWE-184).
# A text inside such a text is the documented limit of the shared reader (lib/cmd-strip.sh), which does not see that push.
_np_whole_command() { _gtd_drop_message_text "$1"; printf '\n'; _cmd_extract_shell_c "$1"; }
_NP_PUSH="$(_np_shell_words "$(_np_push_text "${CMD_REAL:-}" "$(_np_whole_command "$CMD_REAL")")")"

# The push classes that rewrite or remove history, detected ONCE for both paths below.
# Git's options are case-sensitive, so the force and delete tests are too: the -F of `git commit -F` or the -D of
# `git branch -D`, read when the whole line is judged, is no option of a push.
# _np_push_long TEXT OPTION... -> rc 0 when a push of TEXT carries one of the long OPTIONs (named without the dashes),
# written in full or as any beginning of it, as git reads long options: `--force-w` is --force-with-lease, `--del` is
# --delete. Only the words after `push`, up to the end of that command, are read, so `git fetch --prune` beside a push is
# no option of the push. A beginning git would call ambiguous counts too (git refuses it anyway).
# [CySec] Enforces least-privilege push (CWE-284): closes the shortened-option evasion of every check below (CWE-184).
_np_push_long() {
    local text="$1" part word option; shift
    local -a words
    while IFS= read -r part; do
        [[ "$part" =~ (^|[[:space:]])push[[:space:]]+(.*)$ ]] || continue
        read -r -a words <<< "${BASH_REMATCH[2]}"
        for word in "${words[@]}"; do
            word="${word//[\"\']/}"; word="${word%%=*}"
            [[ "$word" == --?* ]] || continue
            for option in "$@"; do [[ "--$option" == "$word"* ]] && return 0; done
        done
    done < <(printf '%s\n' "$text" | tr ';&|' '\n\n\n')
    return 1
}
# _np_is_force: any force form - --force, --force-with-lease[=..], --force-if-includes, -f (also bundled, e.g. -fu)
# or a +refspec (a non-fast-forward update), and --mirror, which force-updates and deletes every ref of the remote.
_np_is_force() {
    _np_push_long "$1" force force-with-lease force-if-includes mirror && return 0
    printf '%s' "$1" | grep -cE '(^|[[:space:]])(--force|--force-with-lease|--force-if-includes|-f)([[:space:]=]|$)' >/dev/null && return 0
    # A BUNDLED short-flag group can hide -f (e.g. `git push -fu origin x`): an f inside a run of lowercase short
    # flags, anchored on whitespace so a filename or refspec containing 'f' is not caught. [CySec] Enforces
    # least-privilege push (CWE-284): closes the bundled-force-flag evasion of the force-push denial.
    printf '%s' "$1" | grep -cE '(^|[[:space:]])-[a-eg-z]*f[a-z]*([[:space:]]|$)' >/dev/null && return 0
    # A `+refspec` (`+feature/x`, `+HEAD:main`) is a force update the flags miss. [CySec] Enforces least-privilege
    # push (CWE-284): closes the +refspec force-push evasion of the force-push denial.
    printf '%s' "$1" | grep -cE '(^|[[:space:]])\+[^[:space:]]' >/dev/null && return 0
    return 1
}
# _np_is_delete: --delete, -d (also bundled), an empty-source refspec `:ref`, or --prune, which deletes the remote's
# branches that have no local one.
_np_is_delete() {
    _np_push_long "$1" delete prune && return 0
    printf '%s' "$1" | grep -cE '(^|[[:space:]])(--delete|-[a-ce-z]*d[a-z]*)([[:space:]]|$)' >/dev/null && return 0
    printf '%s' "$1" | grep -cE '(^|[[:space:]]):[^[:space:]]' >/dev/null && return 0
    return 1
}
# _np_shared_ref: the push names a trunk (main/master/develop, also as +main, :main or a refspec destination),
# release/*, support/* or any tag; --mirror and --prune reach every branch without naming one.
_np_shared_ref() {
    _np_push_long "$1" mirror prune tags follow-tags && return 0
    printf '%s' "$1" | grep -ciE '(^|[[:space:]"+:])(refs/heads/)?(master|main|develop)([[:space:]"]|$)' >/dev/null && return 0
    printf '%s' "$1" | grep -ciE '(release|support)/[^[:space:]"]*(:|[[:space:]"]|$)' >/dev/null && return 0
    printf '%s' "$1" | grep -ciE '(^|[[:space:]])--(tags|follow-tags)([[:space:]"]|$)|refs/tags/' >/dev/null && return 0
    # A tag pushed by its bare name (`v1.2`, `+v1.2`, `:v1.2`, `HEAD:v1.2`): a token naming an existing tag of the
    # target repository. [CySec] Enforces integrity of published tags (CWE-284): closes the bare-name evasion.
    local tok
    for tok in $(printf '%s' "$1" | tr '"' ' '); do
        tok="${tok##*:}"; tok="${tok#+}"
        case "$tok" in ''|-*|*[!A-Za-z0-9._/-]*) continue ;; esac
        git -C "$_np_tgt" show-ref --verify --quiet "refs/tags/$tok" 2>/dev/null && return 0
    done
    return 1
}

# Authorized container (the push-authorised session)? It pushes trunks and shared repos, but it never REWRITES or DELETES shared
# history: a force update or deletion of a trunk, release/*, support/* or a tag is refused even here. Its own
# feature/hotfix branches stay force-pushable (a rebase of unmerged work). [CySec] Enforces least-privilege push
# (CWE-284) and integrity of shared history (CWE-494 class: what every consumer builds from).
if [ "${KYKLOS_ALLOW_PUSH:-0}" = "1" ]; then
    if { _np_is_force "$_NP_PUSH" || _np_is_delete "$_NP_PUSH"; } && _np_shared_ref "$_NP_PUSH"; then
        _np_block "Push refused: this would force-update or delete a SHARED ref (a trunk main/master/develop, release/*, support/* or a tag). Even a push-authorized session never rewrites or deletes shared history. Push a new commit instead, or ask the owner to do it by hand."
    fi
    _np_allow
fi
# Override, hardest rung FIRST: a USER-applied `push-override` label on the pushed branch's story issue.
# An agent cannot author a label as ANOTHER GitLab user, so it cannot self-grant this (unlike the touch-able marker
# below). Fail-closed => falls through to the legacy marker.
# The label reader is optional: without it no label is read, so the push falls through to the refusals below.
_np_label_reader=0
guard_load_optional "$_GD_HERE/lib/user-applied-label.sh" override_user_applied && _np_label_reader=1
if [ "$_np_label_reader" = 1 ] && override_user_applied "$CMD_REAL" "push-override"; then
    echo "[kyklos] no-push gate: ALLOWED by a USER-applied 'push-override' label on the story issue (un-self-grantable)." >&2; _np_allow
fi
# Legacy one-shot self-touch escape — honored only while the hardening is explicitly off. Warns that it is a
# SELF-GRANTED (deprecated) override: it counts only when KYKLOS_HARDEN_OVERRIDE is explicitly off (on by default, so
# by default only the user-applied label authorizes).
if kyklos_control_off "${KYKLOS_HARDEN_OVERRIDE:-}" && override_take "$OK_NAME" "$(override_scope_of "${_np_top:-$PROJECT_DIR}")" "$INPUT"; then
    echo "[kyklos] no-push gate: OVERRIDDEN once ($OK_NAME spent) — push allowed via a SELF-GRANTED marker. DEPRECATED: remove the KYKLOS_HARDEN_OVERRIDE opt-out to require a user-applied 'push-override' label instead." >&2; _np_allow
fi

# ---- Closed-loop allowance (feature/hotfix, monitored) ----
# A PROJECT session MAY push its OWN feature/hotfix branch, but ONLY when a CI monitor is configured
# (KYKLOS_CI_MONITOR=1) — so it can watch the pipeline its push triggers and close the story only on
# green (why these branches are safe to push: the closed-loop exception of the PUSH POLICY in the managed
# policy). Everything riskier stays blocked: trunks (master/main/develop),
# release/*, support/*, TAG pushes, and FORCE pushes. With no monitor configured, ALL project pushes stay
# blocked (fall through). [CySec] Enforces least-privilege push (CWE-284): the high-risk push classes stay
# impossible-by-design; only the provably-safe feature/hotfix case is opened, and only when observable.
# [RiskMitigation RA-01] the current-branch-must-be-feature/hotfix gate + explicit deny of trunk/tag/force/
# release/support destinations keeps a too-permissive push impossible even under an adversarial refspec.
if [ "${KYKLOS_CI_MONITOR:-0}" = "1" ]; then
    _tgt="$(target_repo_dir "$CMD_REAL")"
    push_branch="$(git -C "$_tgt" rev-parse --abbrev-ref HEAD 2>/dev/null || echo "")"
    # Force/tag pushes are NEVER bookkeeping and stay denied regardless of workflow.
    _forcetag=0
    printf '%s' "$_NP_PUSH" | grep -ciE '(^|[[:space:]])--tags([[:space:]"]|$)|refs/tags/' >/dev/null && _forcetag=1
    _np_is_force "$_NP_PUSH" && _forcetag=1
    _np_push_long "$_NP_PUSH" tags prune && _forcetag=1
    _np_is_delete "$_NP_PUSH" && _np_shared_ref "$_NP_PUSH" && _forcetag=1

    # TRUNK-DECLARED repo (e.g. the private companion): a non-force/non-tag push to its OWN trunk (main/master)
    # is the declared bookkeeping workflow. The GitFlow source is NOT trunk (repo_workflow => gitflow), so this
    # NEVER opens a trunk push to the public source. [RiskMitigation RA-01]
    if [ "$_forcetag" = 0 ] && [ "$(repo_workflow "$_tgt")" = "trunk" ]; then
        case "$push_branch" in
            main|master) _np_allow ;;   # ALLOW: trunk bookkeeping push to a trunk-declared repo
        esac
    fi

    # GitFlow repo: the existing feature/hotfix-only allowance; trunks/release/support/tags/force stay blocked.
    deny="$_forcetag"
    printf '%s' "$_NP_PUSH" | grep -ciE '[[:space:]"](master|main|develop)([[:space:]"]|$)' >/dev/null && deny=1
    printf '%s' "$_NP_PUSH" | grep -ciE ':(refs/heads/)?(master|main|develop)([[:space:]"]|$)' >/dev/null && deny=1
    printf '%s' "$_NP_PUSH" | grep -ciE '(release|support)/[^[:space:]"]*(:|[[:space:]"]|$)' >/dev/null && deny=1
    # A push the closed loop cannot tie to the checked-out feature branch: a trunk named by its full ref, or every
    # branch at once (--all, --branches, --mirror), on the whole line as on the push alone.
    printf '%s\n%s' "$_NP_PUSH" "$CMD_REAL" | grep -ciE '(^|[[:space:]"+:])refs/heads/(master|main|develop)([[:space:]"]|$)' >/dev/null && deny=1
    printf '%s\n%s' "$_NP_PUSH" "$CMD_REAL" | grep -ciE '(^|[[:space:]])--(all|branches|mirror)([[:space:]"=]|$)' >/dev/null && deny=1
    _np_push_long "$_NP_PUSH" all branches && deny=1
    if [ "$deny" = 0 ]; then
        case "$push_branch" in
            feature/*|hotfix/*) _np_allow ;;   # ALLOW: observable feature/hotfix push under the closed loop
        esac
    fi
fi

# The refusal explains itself: WHY (the kind of push, and the topology, KYKLOS_CI_MONITOR and KYKLOS_ALLOW_PUSH as
# read) and WHICH setting, if any, would allow it. It only describes the decision taken above; it never changes which
# push passes.
_np_cur="$(git -C "$_np_tgt" symbolic-ref --quiet --short HEAD 2>/dev/null || echo "")"
_np_wf="$(repo_workflow "$_np_tgt")"
_np_topo="$(topology_effective "$(repo_setting_of "$_np_tgt" KYKLOS_PROJECT_TOPOLOGY 2>/dev/null || true)" \
    "$(repo_setting_of "$_np_tgt" KYKLOS_REPO_SHAPE 2>/dev/null || true)" 2>/dev/null)" || _np_topo="not declared"
_np_topo="$_np_topo ($(repo_role "$_np_tgt") repository, $_np_wf branch model)"
_np_trunk_names() { printf '%s' "$1" | grep -ciE '(^|[[:space:]"+:])(refs/heads/)?(master|main|develop)([[:space:]"]|$)' >/dev/null; }
_np_release_names() { printf '%s' "$1" | grep -ciE '(release|support)/[^[:space:]"]*(:|[[:space:]"]|$)' >/dev/null; }
_np_tag_names() {
    printf '%s' "$1" | grep -ciE '(^|[[:space:]])--(tags|follow-tags)([[:space:]"]|$)|refs/tags/' >/dev/null && return 0
    # A tag pushed by its bare name: a shared ref that is neither a trunk nor a release/support branch.
    _np_shared_ref "$1" && ! _np_trunk_names "$1" && ! _np_release_names "$1"
}
# _np_kind_of: the kind of push, from the command first (force, tag, a named trunk, a named release/support branch),
# else from the checked-out branch a bare push sends.
_np_kind_of() {
    if _np_push_long "$_NP_PUSH" all branches mirror prune; then printf 'every'
    elif _np_is_force "$_NP_PUSH"; then printf 'force'
    elif _np_tag_names "$_NP_PUSH"; then printf 'tag'
    elif _np_trunk_names "$_NP_PUSH"; then printf 'trunk'
    elif _np_release_names "$_NP_PUSH"; then printf 'release'
    else
        case "$_np_cur" in
            main|master|develop) printf 'trunk' ;;
            release/*|support/*) printf 'release' ;;
            feature/*|hotfix/*) printf 'feature' ;;
            "") printf 'detached' ;;
            *) printf 'other' ;;
        esac
    fi
}
_np_only_authorised="Only the push-authorised session your organisation names (KYKLOS_ALLOW_PUSH=1) may push it; a project session pushes its story branch and lets the merge request bring the work to the trunk."
# _np_kind_named_elsewhere: the closed-loop allowance (KYKLOS_CI_MONITOR=1) judges the CHECKED-OUT branch, so when the
# command names another branch (and nothing in the command itself decides the kind: no force, tag, trunk or
# release/support name), the kind read from the checked-out branch describes a push the command does not make. Say
# what really decided instead. Text only: the decision above is unchanged.
_np_kind_named_elsewhere() {
    [ "${KYKLOS_CI_MONITOR:-0}" = "1" ] && [ -n "$_np_cur" ] || return 1
    if _np_push_long "$_NP_PUSH" all branches mirror prune || _np_is_force "$_NP_PUSH" || _np_tag_names "$_NP_PUSH" || _np_trunk_names "$_NP_PUSH" || _np_release_names "$_NP_PUSH"; then
        return 1
    fi
    _np_parse_refspec "$_np_cur"
    [ -n "$_np_rs_branch" ] && [ "$_np_rs_branch" != "$_np_cur" ]
}
_np_kind_of_refusal() { if _np_kind_named_elsewhere; then printf 'named-elsewhere'; else _np_kind_of; fi; }
case "$(_np_kind_of_refusal)" in
    named-elsewhere)
        _np_parse_refspec "$_np_cur"
        _np_kind="the command pushes the branch $_np_rs_branch, but the checked-out branch is $_np_cur, and the closed-loop allowance judges the checked-out branch: switch to the branch you push"
        _np_fix="check out $_np_rs_branch (git switch $_np_rs_branch) and push it from there, by name or as HEAD, without force; only a feature/* or hotfix/* branch can be pushed this way." ;;
    every)
        _np_kind="it reaches every branch at once (--all, --branches, --mirror or --prune), and may overwrite or delete branches it does not name"
        _np_fix="No setting lets a project session push every branch. Push one branch by its name." ;;
    force)
        _np_kind="it is a force push, which rewrites the history of the branch it updates"
        _np_fix="No setting lets a project session force-push. The push-authorised session (KYKLOS_ALLOW_PUSH=1) may force-push only a feature/* or hotfix/* branch, never a trunk, a release/* or support/* branch or a tag. Push a new commit instead." ;;
    tag)
        _np_kind="it pushes a tag"
        _np_fix="$_np_only_authorised" ;;
    trunk)
        _np_kind="it pushes a trunk (main, master or develop)"
        case "$_np_wf:$_np_cur:${KYKLOS_CI_MONITOR:-0}" in
            trunk:main:1|trunk:master:1) _np_fix="$_np_only_authorised" ;;
            trunk:main:*|trunk:master:*) _np_fix="KYKLOS_CI_MONITOR=1 would allow it: this repository's branch model is trunk-based, so a project session then pushes its own main or master, without force." ;;
            *) _np_fix="$_np_only_authorised" ;;
        esac ;;
    release)
        _np_kind="it pushes a release/* or support/* branch"
        _np_fix="$_np_only_authorised" ;;
    feature)
        _np_kind="it pushes the feature or hotfix branch $_np_cur"
        if [ "${KYKLOS_CI_MONITOR:-0}" = "1" ]; then
            _np_fix="KYKLOS_CI_MONITOR=1 is already set: push only the current branch, by name or as HEAD, without force."
        else
            _np_fix="KYKLOS_CI_MONITOR=1 would allow it: a project session then pushes its own current feature/* or hotfix/* branch, without force, and watches the pipeline the push starts."
        fi ;;
    detached)
        _np_kind="no branch is checked out (a detached HEAD), so it is not a push of a feature or hotfix branch"
        _np_fix="No setting lets a project session push it: check out a feature/* or hotfix/* branch and push that." ;;
    *)
        _np_kind="it pushes the branch $_np_cur, which is not a feature/* or hotfix/* branch"
        _np_fix="No setting lets a project session push it: move the work to a feature/* or hotfix/* branch and push that." ;;
esac
reason="Push refused: $_np_kind. Read for this push: topology $_np_topo, KYKLOS_CI_MONITOR=${KYKLOS_CI_MONITOR:-not set}, KYKLOS_ALLOW_PUSH=${KYKLOS_ALLOW_PUSH:-not set}. What would allow it: $_np_fix The rules: the PUSH POLICY section of the managed policy. For a single authorized exception: bash $OVERRIDE_MARKER_CLI set $OK_NAME $OK_SCOPE_HINT"
reason="$(kyklos_json_escape "$reason")"
printf '{"decision":"block","reason":"%s%s"}' "$reason" "$(kyklos_help_json_suffix push-refused)"
guard_done
