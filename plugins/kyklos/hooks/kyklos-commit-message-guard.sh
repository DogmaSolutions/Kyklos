#!/usr/bin/env bash
# kyklos-commit-message-guard.sh — PreToolUse(Bash). Vets a `git commit` BEFORE it is made, so a mechanical
# commit-policy violation is caught at commit time instead of failing the CI `validate-commit-message` job after a
# full push + CI loop. Three rules:
#   (1) Conventional-Commits SUBJECT — ESPECIALLY a scope with a comma or space (`test(services,data): …`).
#   (2) Refs FOOTER on EVERY commit — `Refs: #<id>` citing the pertinent issue (a story branch requires its exact
#       number; any other branch requires some `Refs: #<n>`), so the link survives a squash-merge and non-GitFlow
# repos. Opt out per-repo with KYKLOS_REQUIRE_REFS=0.
#   (3) NO AI ATTRIBUTION — a Co-Authored-By/Claude-Session/"Generated with Claude" trailer or an AI `--author`
# is blocked (Tier-0) — no override; the fix is to remove the AI line.
#
# Mirrors the CI Conventional Commits rules EXACTLY (same regex), so the local block and the
# CI gate agree. General: every Conventional-Commits repo benefits.
#
# FAIL-OPEN by design: no `git commit`, no `-m` message (editor-based commit — can't inspect), or an unparseable
# subject => exit 0 (allow). It only ever blocks a subject it can read AND prove non-conforming.
#
# Wired: PreToolUse, matcher Bash.
set +e -uo pipefail
_GD_HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INPUT="$(cat || true)"
# A broken install (a library missing, empty or cut short, or one that ends the shell while it loads) leaves this guard
# unable to tell a conforming commit from a refused one, so it refuses every command, naming the library:
# lib/guard-prologue.sh arms an EXIT trap that blocks unless the guard reached a decision (guard_done). The inline trap
# below covers the prologue itself being missing or ending the shell.
# [CySec] CWE-636 (not failing securely): without it the guard exits without a decision, and the commit runs unchecked.
trap 'printf %s "{\"decision\":\"block\",\"reason\":\"BLOCKED (broken kyklos install): the commit-message guard cannot load lib/guard-prologue.sh, so it refuses every command. Edit and Write still work, so it can be repaired in place. Repair: relaunch the container so the kyklos plugin is installed again.\"}"; exit 0' EXIT
# shellcheck source=lib/guard-prologue.sh
. "$_GD_HERE/lib/guard-prologue.sh" 2>/dev/null && declare -F guard_arm guard_load guard_load_optional guard_done guard_refuse >/dev/null \
  && guard_arm "the commit-message guard" PreToolUse || exit 0
# [CySec] CWE-636: an input that is not a JSON object is refused naming the cause, never judged from its raw text.
guard_load "$_GD_HERE/lib/hook-input.sh" hook_input_refuse_json || guard_refuse   # the one hook-input reader
hook_input_refuse_json "$INPUT" && guard_done
# [json-answer-required] The one-branch-one-item rule (4) reads the story tracker's answers through the JSON reader;
# without it that check would exit 127 and fall into a fail-open path, so the hook refuses by name instead (a broken
# install). [CySec] CWE-636
guard_load "$_GD_HERE/lib/json-answer.sh" json_test || guard_refuse
guard_load "$_GD_HERE/lib/json-escape.sh" kyklos_json_escape || guard_refuse   # the one escaper for text inside a JSON answer
# The help line naming the troubleshooting guide's section is optional: without it an answer ends without the line.
guard_load_optional "$_GD_HERE/lib/help-link.sh" kyklos_help_json_suffix || kyklos_help_json_suffix() { :; }
# git_cmd_invokes: command-position git-subcommand detection (shared)
guard_load "$_GD_HERE/lib/git-cmd-detect.sh" git_cmd_invokes git_target_repo_dir story_num_from_branch || guard_refuse
# The control-switch reader is optional: without it no switch reads as off, so every check stays on.
guard_load_optional "$_GD_HERE/lib/control-switch.sh" kyklos_control_off || true
# _tr_notice: the triage-buffer line shown when the commit passes (rule (5) below); empty when there is none.
_tr_notice=""
# _cm_allow -> the commit passes: the triage-buffer line, if any, is shown as the hook's message (never on stderr, which
# nobody reads here), then the guard is done. Every allow ends this way; every printed block ends in guard_done.
_cm_allow() {
    [ -z "$_tr_notice" ] || jq -cn --arg m "$_tr_notice" '{systemMessage:$m,hookSpecificOutput:{hookEventName:"PreToolUse",additionalContext:$m}}'
    guard_done
}
command -v jq >/dev/null 2>&1 || { echo "[kyklos] WARNING: commit-message guard INERT — jq is missing; Conventional-Commits enforcement is OFF (CI validate-commit-message is the backstop). Install jq." >&2; guard_done; }
cmd="$(printf '%s' "$INPUT" | jq -r '.tool_input.command // empty' 2>/dev/null || true)"
[ -n "$cmd" ] || _cm_allow
# Context for the Refs-footer story-branch check (below): the repo the commit targets + its branch.
HOOK_CWD="$(printf '%s' "$INPUT" | jq -r '.cwd // empty' 2>/dev/null || true)"
PROJECT_DIR="${CLAUDE_PROJECT_DIR:-$(pwd)}"

# Only a real `git commit` (allow intervening git options like `-C <dir>`), and only when it carries a -m message.
# git_cmd_invokes anchors the match to a COMMAND POSITION, so a `git commit -m ...` inside a quoted string or a
# piped data payload is a MENTION, not this call's commit, and is NOT blocked. See
# lib/git-cmd-detect.sh for the shared rule (one source of truth across every git-subcommand guard).
git_cmd_invokes "$cmd" commit || _cm_allow

# shellcheck source=lib/shell-scan.sh
guard_load "$_GD_HERE/lib/shell-scan.sh" shell_scan || guard_refuse   # the words of the command that writes a message file, unquoted

# _cfw_last_words <depth> <word>... - shell_scan judge: keeps the words of the last simple command it is handed.
_cfw_last_words() { shift; CFW_WORDS=("$@"); }

# commit_file_written_text <command> <file as written after -F> -> how the command writes the message file before
# git commit reads it:
#   rc 1  the command does not write the file (a redirection, tee, cp, mv or install naming it): read the file itself;
#   rc 0  it does, and the text it writes is printed: a `printf` or `echo` with literal words redirected into the file,
#         or `cat > file <<'END'` with a quoted heredoc delimiter (nothing is run: bash's printf builtin formats words
#         that hold no expansion);
#   rc 2  it does, and the text cannot be known before the command runs (any other writer, an expansion in a word).
commit_file_written_text() {
    local cmd="$1" file="$2" f_re redir_re prefix rest w out dollar=$'\x01' opt_e=0 opt_n=0 delim dash body line
    f_re="$(printf '%s' "$file" | sed -E 's/[][\.*^$+?(){}|\\/]/\\&/g')"
    redir_re="(^|[^0-9<>&])[0-9]?>>?\|?[[:space:]]*[\"']?${f_re}[\"']?([[:space:];&|)]|\$)"
    if ! [[ "$cmd" =~ $redir_re ]]; then
        printf '%s' "$cmd" | grep -cE -- "(^|[;&|[:space:]])(tee|cp|mv|install)[[:space:]]([^;&|]*[[:space:]])?[\"']?${f_re}[\"']?([[:space:];&|)]|\$)" >/dev/null && return 2
        return 1
    fi
    prefix="${cmd%%"${BASH_REMATCH[0]}"*}${BASH_REMATCH[1]}"
    rest="${cmd#*"${BASH_REMATCH[0]}"}"
    CFW_WORDS=()
    LC_ALL=C SHELL_SCAN_SIMPLE=_cfw_last_words SHELL_SCAN_LITERAL_DOLLAR="$dollar" shell_scan "$prefix" 0 -1
    (( ${#CFW_WORDS[@]} )) || return 2
    for w in "${CFW_WORDS[@]}"; do [[ "$w" == *'$'* || "$w" == *'`'* ]] && return 2; done
    CFW_WORDS=("${CFW_WORDS[@]//$dollar/\$}")
    case "${CFW_WORDS[0]}" in
        printf)
            CFW_WORDS=("${CFW_WORDS[@]:1}")
            [ "${CFW_WORDS[0]:-}" = -- ] && CFW_WORDS=("${CFW_WORDS[@]:1}")
            (( ${#CFW_WORDS[@]} )) && [[ "${CFW_WORDS[0]}" != -* ]] || return 2
            printf -v out -- "${CFW_WORDS[@]}" 2>/dev/null || return 2
            printf '%s' "$out"; return 0 ;;
        echo)
            CFW_WORDS=("${CFW_WORDS[@]:1}")
            while [[ "${CFW_WORDS[0]:-}" =~ ^-[neE]+$ ]]; do
                [[ "${CFW_WORDS[0]}" == *n* ]] && opt_n=1
                [[ "${CFW_WORDS[0]}" == *e* ]] && opt_e=1
                CFW_WORDS=("${CFW_WORDS[@]:1}")
            done
            out="${CFW_WORDS[*]}"
            (( opt_e )) && printf -v out '%b' "$out"
            (( opt_n )) || out+=$'\n'
            printf '%s' "$out"; return 0 ;;
        cat)
            (( ${#CFW_WORDS[@]} == 1 )) || return 2
            [[ "$rest" =~ ^[[:space:]]*\<\<(-?)[[:space:]]*([\"\'])([A-Za-z_][A-Za-z0-9_]*)[\"\'] ]] || return 2
            delim="${BASH_REMATCH[3]}"; dash="${BASH_REMATCH[1]}"
            body=""; local started=0 found=0
            while IFS= read -r line; do
                if (( ! started )); then started=1; continue; fi   # the rest of the line holding the operator
                [ -n "$dash" ] && line="${line#"${line%%[!$'\t']*}"}"
                [ "$line" = "$delim" ] && { found=1; break; }
                body+="$line"$'\n'
            done <<< "$rest"
            (( found )) || return 2
            printf '%s' "$body"; return 0 ;;
    esac
    return 2
}

# --- (4) ONE BRANCH, ONE ITEM (lib/refs-rule.sh): on a story branch every Refs: trailer names that story; on any other
# branch a commit cites only the item its earlier commits cite. Judged on the -m text and on a -F/--file message file
# the guard can read, so a story's merge request carries only the story's own change (the file set its coverage token
# and its close read). Switched off together with the footer rule (2) below.
if ! kyklos_control_off "${KYKLOS_REQUIRE_REFS:-}"; then
    # [refs-footer-required] Both footer reads (this rule and rule (2) below) go through the one footer definition; without
    # it they would exit 127 and fall into a fail-open path, so the hook refuses by name instead (a broken install). It is
    # loaded only here, after the opt-out: a repository that switched the footer rules off is not refused for a missing
    # reader. [CySec] CWE-636
    # shellcheck source=lib/refs-rule.sh
    guard_load "$_GD_HERE/lib/refs-rule.sh" refs_footer_cited refs_footer_lead_plain refs_rule_message_refusal || guard_refuse
    _rr_tgt="$(git_target_repo_dir "$cmd" "$HOOK_CWD" "$PROJECT_DIR")"
    _rr_filetext=""
    _rr_file="$(printf '%s' "$cmd" | grep -oE -- '(^|[[:space:]])(-F[[:space:]]*|--file[=[:space:]])[^[:space:];&|]+' | head -1 | sed -E "s/^[[:space:]]*(-F[[:space:]]*|--file[=[:space:]])//; s/^[\"']//; s/[\"']\$//")"
    if [ -n "$_rr_file" ] && [ "$_rr_file" != - ]; then
        # The message file the same command writes (printf ... > msg && git commit -F msg) is judged by the text the
        # command writes, never by the file's old content, which the commit will not use.
        _rr_written="$(commit_file_written_text "$cmd" "$_rr_file")"; _rr_wrc=$?
        if [ "$_rr_wrc" = 2 ]; then
            reason="BLOCKED: this command writes the commit message file '$_rr_file' and then commits it with -F, and the guard cannot tell what it will write (only a printf or echo with literal words, or a cat heredoc with a quoted delimiter, can be read before the command runs). The file's present content is not what the commit will use, so it is not judged either. Write the message file in one call (for example with the file tool), then run git commit -F '$_rr_file' in the next."
            reason="$(kyklos_json_escape "$reason")"
            printf '{"decision":"block","reason":"%s%s"}' "$reason" "$(kyklos_help_json_suffix commit-blocked)"
            guard_done
        fi
        if [ "$_rr_wrc" = 0 ]; then
            _rr_filetext="$_rr_written"
        else
            case "$_rr_file" in /*) ;; *) _rr_file="${HOOK_CWD:-$PROJECT_DIR}/$_rr_file" ;; esac
            [ -r "$_rr_file" ] && _rr_filetext="$(cat "$_rr_file" 2>/dev/null)"
        fi
    fi
    # --- (5) TRIAGE BUFFER (lib/triage-refs-rule.sh): a new commit never cites a triage list, and is never made on a story
    # branch whose number is one; the fix goes to a story for its class. Judged before the one-item rule, so a commit citing
    # a story and a triage list together is refused for the triage list. The bridge alone tells a triage item (verb
    # triage_item). Off with KYKLOS_TRIAGE_REFS=off.
    # [CySec] CWE-1188: on by default; an answered triage item always refuses. A lookup the bridge does not answer lets the
    # commit through with a visible line instead of stopping every commit during an outage (the next commit asks again).
    _tr_notice=""
    if kyklos_control_off "${KYKLOS_TRIAGE_REFS:-}"; then
        _tr_notice="[kyklos] triage buffer: the rule that refuses a commit citing a triage list is off (KYKLOS_TRIAGE_REFS=off), so this commit was not checked against it."
    else
        # shellcheck source=lib/triage-refs-rule.sh
        guard_load "$_GD_HERE/lib/triage-refs-rule.sh" triage_refs_judgement || guard_refuse
        _tr_line="$(triage_refs_judgement "$_rr_tgt" "$(git -C "$_rr_tgt" rev-parse --abbrev-ref HEAD 2>/dev/null)" "$cmd" command "$_rr_filetext")"
        case "$_tr_line" in
            "refuse "*)
                reason="$(kyklos_json_escape "BLOCKED: ${_tr_line#refuse }")"
                printf '{"decision":"block","reason":"%s%s"}' "$reason" "$(kyklos_help_json_suffix commit-blocked-triage-buffer)"
                guard_done ;;
            "notice "*) _tr_notice="${_tr_line#notice }" ;;
        esac
    fi
    # A notice does not stop the commit: it goes on to the other rules, and their answer, if any, is the one printed. Only
    # when every rule lets it through is the line shown (_cm_allow).
    # the command line is read as a command, the -F file as a message (a footer starts a line there)
    _rr_why="$(refs_rule_message_refusal "$_rr_tgt" "$(git -C "$_rr_tgt" rev-parse --abbrev-ref HEAD 2>/dev/null)" "$cmd" command "$_rr_filetext")"
    if [ -n "$_rr_why" ]; then
        reason="BLOCKED: $_rr_why"
        reason="$(kyklos_json_escape "$reason")"
        printf '{"decision":"block","reason":"%s%s"}' "$reason" "$(kyklos_help_json_suffix commit-blocked)"
        guard_done
    fi
fi

printf '%s' "$cmd" | grep -cE -- '(^|[[:space:]])-m([[:space:]=]|$)' >/dev/null || _cm_allow

# git's own Revert format (`Revert "<original subject>"`) carries EMBEDDED quotes that defeat naive extraction;
# exempt it at the command level, before extracting (mirrors ConventionalCommitRules.ps1's Revert exception).
printf '%s' "$cmd" | grep -cE -- '-m[[:space:]=]+["'"'"']Revert ' >/dev/null && _cm_allow

# Extract the FIRST -m subject = the FIRST LINE of the first -m value. Multi-line aware (a real commit carries a
# body/footer, so the value spans newlines): the old line-based `grep '"[^"]*"'` matched NOTHING on a multi-line -m
# and fail-opened, which is why a comma-scope subject on a bodied commit slipped through. awk finds the opening
# quote and prints up to the closing quote ON THAT LINE, else the rest of that line (= the subject). Double-quote
# first (the overwhelming form), then a single-line single-quote fallback.
subj="$(printf '%s' "$cmd" | awk 'match($0,/-m[ \t=]+"/){r=substr($0,RSTART+RLENGTH);q=index(r,"\"");if(q>0)print substr(r,1,q-1);else print r;exit}')"
[ -n "$subj" ] || subj="$(printf '%s' "$cmd" | grep -oE -- "-m[[:space:]=]+'[^']*'" | head -1 | sed -E "s/^-m[[:space:]=]+'//; s/'\$//")"

# A command-substitution (-m "$(...)") or ANSI-C-quoted (-m $'...') value cannot be resolved statically by
# the extractor above: it captures a shell artifact ($( / $' / a bare $), not the real subject. A legitimate
# Conventional-Commits subject NEVER begins with '$' (it starts with a type token), so a leading '$' means the
# subject is UNPARSEABLE => fail-OPEN on the SUBJECT rule (the CI validate-commit-message job checks the resolved
# message; the Refs + AI rules below still scan the whole command and are unaffected). This was a live false-block.
case "$subj" in '$'*) subj="" ;; esac

# git's own Revert format is exempt entirely (mirrors ConventionalCommitRules.ps1).
case "$subj" in 'Revert "'*) _cm_allow ;; esac

# --- (1) Conventional-Commits SUBJECT rule (only when a subject was extractable; unreadable => fail-open here,
# but the Refs rule below still applies). Scope (optional) is a SINGLE token [a-zA-Z0-9_.-] — comma/space cannot match.
if [ -n "$subj" ] && ! printf '%s' "$subj" | grep -cE '^(feat|fix|docs|style|refactor|perf|test|build|ci|chore|revert)(\([a-zA-Z0-9_.-]+\))?!?: .+' >/dev/null; then
    reason="BLOCKED: commit subject is not Conventional Commits: '$subj'. Required: <type>(<scope>): <subject> — type in feat|fix|docs|style|refactor|perf|test|build|ci|chore|revert; scope OPTIONAL and a SINGLE token [a-zA-Z0-9_.-] (NO comma, NO space); append '!' for a breaking change."
    if printf '%s' "$subj" | grep -cE '\([^)]*[, ][^)]*\)' >/dev/null; then
        reason="${reason} Your scope contains a comma or space — collapse it to ONE token (e.g. 'test(services-data): ...', not 'test(services,data): ...')."
    fi
    reason="${reason} This is the SAME rule as the CI validate-commit-message job — fixing it now avoids a wasted push + CI loop."
    reason="$(kyklos_json_escape "$reason")"
    printf '{"decision":"block","reason":"%s%s"}' "$reason" "$(kyklos_help_json_suffix commit-blocked)"
    guard_done
fi

# --- (3) NO AI ATTRIBUTION (Tier-0). A commit must NEVER cite AI authorship — not in the message/body/footer
# and not via --author. Blocks the known machine-appended traces: a `Co-Authored-By:` trailer naming an AI, a
# `Claude-Session:` link, a "Generated with … Claude" marker, or an `--author=` that names an AI. Scanned against the
# WHOLE command (newline-safe), like the Refs rule. The patterns are ANCHORED to the trailer/flag prefix, so a plain
# subject that merely mentions "Claude" (e.g. `feat(api): add Claude model support`) is NOT a match — only an actual
# attribution line is. There is deliberately NO override: the fix is to remove the AI line, never to bypass the ban.
if printf '%s' "$cmd" | grep -icE 'co-authored-by:.*(claude|anthropic)|claude-session:|generated with.*claude|--author=.*(claude|anthropic)' >/dev/null; then
    reason="BLOCKED (Tier-0, no AI attribution): this commit cites AI authorship — a Co-Authored-By/Claude-Session/'Generated with Claude' trailer or an AI --author. NEVER add an AI trace to a commit (message, body, footer, OR author); the author stays the local git identity. Remove the AI line(s) and re-commit. This is enforced mechanically now — there is no override."
    reason="$(kyklos_json_escape "$reason")"
    printf '{"decision":"block","reason":"%s%s"}' "$reason" "$(kyklos_help_json_suffix commit-blocked)"
    guard_done
fi

# --- (2) Refs FOOTER rule: EVERY commit MUST carry a `Refs: #<N>` trailer citing the
# pertinent issue. The branch name is NOT a durable link — it is gone after a squash/FF-merge to trunk, and it never
# exists in a non-GitFlow repo — so the issue linkage must live IN the commit message. When the branch encodes a
# story (feature/story-<N>-…) the EXACT number is required; on any other branch (or a non-GitFlow repo) ANY
# `Refs: #<digits>` satisfies it and the agent supplies the pertinent id. Matched against the whole command
# (newline-safe). Only a PLAIN `#<N>` as the first item of a footer line counts here (refs_footer_lead_plain), exactly
# what the CI validate-commit-message job accepts, so a commit this rule lets through is never refused by CI; a
# project-qualified item (`group/project#N`) satisfies the attribution readers but not this rule, until the CI job reads
# the whole footer definition. Default-ON; a repo with NO issue tracker opts out with KYKLOS_REQUIRE_REFS=0 in
# .claude/standards.env. Editor commits (no -m) already exited above (fail-open — the message can't be inspected).
if ! kyklos_control_off "${KYKLOS_REQUIRE_REFS:-}"; then
    tgt="$(git_target_repo_dir "$cmd" "$HOOK_CWD" "$PROJECT_DIR")"
    branch="$(git -C "$tgt" rev-parse --abbrev-ref HEAD 2>/dev/null || echo "")"
    storynum="$(story_num_from_branch "$branch")"
    # The footer is read by the one definition (lib/refs-footer.sh), through its CI-visible reading: the plain first item
    # of each footer line. No project path is needed, so a bridge that is down never refuses a commit.
    _rf_leads="$(refs_footer_lead_plain "$cmd" command)"
    if [ -n "$storynum" ]; then
        # Story branch: require the EXACT number (a ref to 12 must not satisfy 1; a padded ref is the same number).
        if ! printf '%s\n' "$_rf_leads" | grep -cxF -- "$(printf '%s' "$storynum" | sed -E 's/^0+([0-9])/\1/')" >/dev/null; then
            reason="BLOCKED: commit on story branch '$branch' is missing its 'Refs: #${storynum}' footer. Add a trailer line — a blank line, then 'Refs: #${storynum}' (the plain item first on its line; a project-qualified item is not accepted yet) — so the commit is tied to STORY-${storynum} (it must survive the merge to trunk and auto-link the GitLab issue). SAME rule as the CI validate-commit-message job. Example (bash ANSI-C quoting keeps the newlines):  git commit -m \$'feat(x): subject\\n\\n<body>\\n\\nRefs: #${storynum}'"
            reason="$(kyklos_json_escape "$reason")"
            printf '{"decision":"block","reason":"%s%s"}' "$reason" "$(kyklos_help_json_suffix commit-blocked)"
            guard_done
        fi
    else
        # Any other branch (incl. a trunk in a non-GitFlow repo): require SOME `Refs: #<digits>` footer.
        if [ -z "$_rf_leads" ]; then
            reason="BLOCKED: commit is missing a 'Refs: #<id>' footer citing the pertinent issue. EVERY commit must carry it — the branch name is LOST on a squash-merge and ABSENT in non-GitFlow repos, so the issue link must live in the commit message. Add a trailer: a blank line, then 'Refs: #<id>' (the issue this commit pertains to, a plain item first on its line; a project-qualified item is not accepted yet, SAME rule as the CI validate-commit-message job). If this repo genuinely has no issue tracker, set KYKLOS_REQUIRE_REFS=0 in .claude/standards.env. Example:  git commit -m \"feat(x): subject\" -m \"Refs: #123\""
            reason="$(kyklos_json_escape "$reason")"
            printf '{"decision":"block","reason":"%s%s"}' "$reason" "$(kyklos_help_json_suffix commit-blocked)"
            guard_done
        fi
    fi
fi
_cm_allow
