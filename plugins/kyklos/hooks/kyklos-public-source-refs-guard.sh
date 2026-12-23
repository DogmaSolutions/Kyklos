#!/usr/bin/env bash
# kyklos-public-source-refs-guard.sh — PreToolUse(Write|Edit|MultiEdit). TWO border checks, earliest possible
# catch (before the write even lands, let alone commits/pushes):
#   1. The COMPANION border: an internal tracker/backlog identifier written into the nested PUBLIC source
#      (the repo selected by KYKLOS_SOURCE_DIR) — private process artifacts never enter a public-shipped repo.
#   2. The CROSS-REPO border: an internal marker (tracker ids + the shared audience-lint grammar) written into
#      ANY git repo that is not the session's OWN project repo — internal references live ONLY in the internal
#      repo; every other repo may be or become publicly visible. DEFAULT-ON; opt out per-session with
#      KYKLOS_BORDER_CONTROL=off; extra internal-tier repos via KYKLOS_INTERNAL_REPOS (colon-separated
#      toplevels). Neither switch reaches border 1: a repository shaped like a source clone keeps the tracker
#      check. The own repo is recognised by identity (lib/same-repository.sh), so its worktrees and clones
#      are home too. Blocks only on PROVEN classification (a real foreign git repo + a real marker) — anything
#      ambiguous stays allowed so scratch files and new checkouts never wedge a session. The source named by
#      KYKLOS_SOURCE_DIR takes the organisation half of this border, after the companion border.
#
# The project's OWN names (KYKLOS_OWN_NAMES, a launcher setting read from the environment, never from a file) are
# exempted from the organisation half of border 2 in every repository the session writes: they are the project's own,
# wherever it writes them. In the session project's own nested source they count in full; in any other repository a
# dotted own name (the shape of a host name or an address) exempts nothing and a line holding an own name inside a
# dotted name (a host name, a package prefix; a full stop after it is punctuation) is judged with no own name, so the
# own names never let a host name or an address through.
# A source clone is recognised by its place: the folder KYKLOS_SOURCE_DIR names, a clone inside it or a clone beside it
# in the same sources folder, inside the session's OWN companion (proven by identity, lib/same-repository.sh). Within
# the own companion the clone is judged by that folder shape alone, not by its origin: an agent that clones an unrelated
# repository into its own sources folder is a mistake this guard does not detect, accepted under the threat model
# "mistakes, not hostility" (a deliberate act inside the session's own workspace is out of scope).
# The internal-reference half keeps the whole check in every repository; no list exempts nothing. A refusal for
# an organisation name says so and never repeats the name.
#
# Forbidden token shapes (private-tracker-specific): STORY-<n>, Story<n> (as an identifier, e.g. Story083Tests),
# source#<n>, FOUND-<n>, companion#<n>.
#
# FAIL-OPEN, per border:
#   companion border: needs KYKLOS_SOURCE_DIR; a target not under the nested public source, or no new content =>
#                     allow. It blocks only a write it can prove targets the public source AND adds a forbidden token.
#   cross-repo border: applies whether or not KYKLOS_SOURCE_DIR is set; blocks only a write into a proven foreign
#                     git repo that adds a real marker.
#
# Wired: PreToolUse, matcher Edit|Write|MultiEdit.
. "$(dirname "${BASH_SOURCE[0]}")/lib/json-escape.sh" 2>/dev/null || true   # kyklos_json_escape: the one escaper for text inside a JSON answer
# [RiskMitigation RA-01] A broken rulebook (missing, empty or cut short) refuses by name. [CySec] CWE-636
. "$(dirname "${BASH_SOURCE[0]}")/lib/rulebook.sh" 2>/dev/null || :; declare -F kyklos_rulebook_or_refuse >/dev/null || { echo "kyklos: hooks/lib/rulebook.sh is missing or cut short; reinstall the plugin" >&2; exit 2; }; kyklos_rulebook_or_refuse || exit 2
set +e -uo pipefail

INPUT="$(cat || true)"
command -v jq >/dev/null 2>&1 || { echo "[kyklos] WARNING: public-source-refs guard INERT — jq is missing; internal-ref leak-prevention on public source files is NOT enforced. Install jq." >&2; exit 0; }
# An unset KYKLOS_SOURCE_DIR only disables the COMPANION border - the cross-repo border below still applies.
srcdir="${KYKLOS_SOURCE_DIR:-}"

fp="$(printf '%s' "$INPUT" | jq -r '.tool_input.file_path // empty' 2>/dev/null || true)"
[ -n "$fp" ] || exit 0

# Is the target under the nested public source? A companion may hold several source clones: the folder KYKLOS_SOURCE_DIR
# names (relative to the companion), a clone directly inside it (Repo/<clone>), or a clone beside it in the same sources
# folder (Repo/<other> next to Repo/<clone>). Each is a git repository nested in an OUTER git repository (the companion).
# PROJECT_DIR-independent. (The general resolver for the public source is repo_public_source_of in lib/repo-role.sh.)
dir="$(dirname "$fp")"
top="$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null || echo "")"
[ -n "$top" ] || exit 0

# source_clone_companion <toplevel> -> print the companion's toplevel and return 0 when <toplevel> is one of the
# companion's source clones by the rule above; rc 1 otherwise (no KYKLOS_SOURCE_DIR, no outer repository, or another
# place). Only the clone's own folder is judged, so the answer covers that clone and nothing nested elsewhere.
source_clone_companion() {
    local cand="$1" parent rel sd up
    [ -n "$srcdir" ] && [ -n "$cand" ] || return 1
    parent="$(git -C "$(dirname "$cand")" rev-parse --show-toplevel 2>/dev/null)" || return 1
    [ -n "$parent" ] && [ "$parent" != "$cand" ] || return 1
    rel="${cand#"$parent"/}"; [ "$rel" != "$cand" ] || return 1
    sd="${srcdir%/}"; sd="${sd#./}"; up="$(dirname "$sd")"
    case "$rel" in
        "$sd"|"$sd"/*) [ "$rel" = "$sd" ] || [ "$(dirname "$rel")" = "$sd" ] || return 1 ;;
        *) [ "$up" != . ] && [ "$(dirname "$rel")" = "$up" ] || return 1 ;;
    esac
    printf '%s' "$parent"
}
# The session's own repository: the companion whose source clones may take the narrower companion border. Read once here,
# before either border, so a nested repository of ANY other repository is never taken for the session's own source.
own="$(git -C "${CLAUDE_PROJECT_DIR:-.}" rev-parse --show-toplevel 2>/dev/null || echo "")"
# shellcheck source=SCRIPTDIR/lib/same-repository.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib/same-repository.sh"
# own_companion <toplevel> -> rc 0 when <toplevel> is the session's own repository (or a worktree or clone of it).
own_companion() { [ -n "$own" ] && [ -n "$1" ] && { [ "$1" = "$own" ] || same_repository "$1" "$own"; }; }
# The companion border (and its narrower marker set in border 2) applies only to a source clone of the session's OWN
# companion: the same folder shape inside another repository proves nothing, so that repository keeps the whole border.
# [CySec] Prevents CWE-200: a foreign repository shaped like <repo>/Repo/<clone> never takes the own source's exemptions.
# Border 1 (the tracker-id border, not switchable) holds for every repository shaped like a source clone, whether or not
# the session's own repository is known: an unknown or foreign companion narrows only the companion exemption below.
_source_shape=0; _companion_target=0
if _sc_parent="$(source_clone_companion "$top")"; then
    _source_shape=1
    own_companion "$_sc_parent" && _companion_target=1
fi

# The NEW content being written (Write.content, Edit.new_string, or MultiEdit.edits[].new_string).
newtext="$(printf '%s' "$INPUT" | jq -r '
    .tool_input.content
    // .tool_input.new_string
    // ([.tool_input.edits[]?.new_string] | join("\n"))
    // empty' 2>/dev/null || true)"
[ -n "$newtext" ] || exit 0

# Forbidden private-tracker token shapes.
pat='STORY-[0-9]+|Story[0-9]+|source#[0-9]+|FOUND-[0-9]+|companion#[0-9]+'

# block_with <reason> -> the hook's refusal, quoted for its JSON answer.
block_with() {
    local reason="$1"
    reason="$(kyklos_json_escape "$reason")"
    printf '{"decision":"block","reason":"%s"}' "$reason"
}

# own_nested_source -> 0 only when the target is a checkout of one of the source clones of the session's own companion
# (source_clone_companion): the target, or the main checkout of a linked worktree, is the folder KYKLOS_SOURCE_DIR names
# or a clone in its sources folder, and the companion around it is the session's own. The folder comes from the
# environment only, never from a file the agent can edit; unset, nothing is the own source.
# [CySec] Prevents CWE-200: the own-name exemption reaches only the session's own companion's source clones, each judged
# by its own folder, never another repository nested elsewhere or in another companion.
own_nested_source() {
    local cand parent
    [ -n "$srcdir" ] || return 1
    for cand in "$top" "$(_rr_main_checkout "$top" 2>/dev/null)"; do
        [ -n "$cand" ] || continue
        parent="$(source_clone_companion "$cand")" || continue
        own_companion "$parent" && return 0
    done
    return 1
}

# --- border 1: the public source carries no private tracker identifier. Not switchable, and independent of whether the
#     session's own repository could be read.
if [ "$_source_shape" = 1 ]; then
    hit="$(printf '%s' "$newtext" | grep -oE "$pat" 2>/dev/null | sort -u | head -6 | tr '\n' ' ' | sed 's/ $//')"
    if [ -n "$hit" ]; then
        block_with "BLOCKED: '$(basename "$fp")' is in the PUBLIC source ('$srcdir') but the new content introduces internal tracker identifier(s): ${hit}. The public source must stay FREE of private process artifacts (STORY-NNN, StoryNNN, source#N, FOUND-N, companion#N) — they are AI/agent/process leakage, not shippable code. Rename/rephrase without the tracker id: e.g. a test type named after its story number -> a behaviour name like 'DbUtilsConversionCoverageTests'; cite a fix by WHAT it does, not its story number. (A genuine public GitHub issue number is none of these private shapes.)"
        exit 0
    fi
fi

# --- border 2: a write into a FOREIGN git repo (not the session's own project repo, not an allowlisted
#     internal tier) must not introduce internal markers: the tracker shapes above, cross-project issue refs,
#     or the shared audience-lint grammar (ONE pattern source with the docs lint - the grammar cannot fork).
{
    # shellcheck source=lib/control-switch.sh
    . "$(dirname "${BASH_SOURCE[0]}")/lib/control-switch.sh" 2>/dev/null || true   # kyklos_control_off: the one control-switch reader
    kyklos_control_off "${KYKLOS_BORDER_CONTROL:-}" && exit 0
    [ -n "$own" ] || exit 0
    # A linked worktree or a clone of the session's own repository is the same repository, judged by identity
    # (shared git store, or remotes that all point at it), never by its folder.
    own_companion "$top" && exit 0
    case ":${KYKLOS_INTERNAL_REPOS:-}:" in *":$top:"*) exit 0 ;; esac
    # The source named by KYKLOS_SOURCE_DIR already passed its tracker check above; of this border it takes only the
    # organisation half, because a public source may name a language version or an upstream project's issue.
    xpat="$pat|[A-Za-z][A-Za-z0-9-]*#[0-9]+"
    [ "$_companion_target" = 1 ] && xpat="$pat"
    hit=""
    # One allow list with the repository's disclosure scan: a line the target repository's own reviewed allow list
    # admits (named by KYKLOS_DISCLOSURE_ALLOW_LIST in its .claude/standards.env, a path relative to its root) is not
    # judged here either, so the write guard and the scan cannot disagree. The list is read case-sensitively, never
    # wider than the scan reads it. No setting: every line is judged, as before. The list is committed in the repository
    # being written, so an entry could admit its own write; the scan reads the same committed list, and the threat
    # model is mistakes, not hostility.
    # [CySec] CWE-183: an unreadable or malformed list refuses the write (it never widens what passes).
    . "$(dirname "${BASH_SOURCE[0]}")/lib/standards-env.sh" 2>/dev/null
    _pallow=""
    command -v standards_env_value >/dev/null 2>&1 && _pallow="$(standards_env_value "$top/.claude/standards.env" KYKLOS_DISCLOSURE_ALLOW_LIST)"
    if [ -n "$_pallow" ]; then
        case "$_pallow" in /*) ;; *) _pallow="$top/$_pallow" ;; esac
        # shellcheck source=SCRIPTDIR/../skills/update-docs/audience-lint-allow.sh
        _pallowerr=""; _pallowerrf="$(mktemp "${TMPDIR:-/tmp}/border-control-allow.XXXXXX" 2>/dev/null)" || _pallowerrf=/dev/null
        # Loaded in this shell (never in a command substitution), so the entries stay set for the filter below.
        _pallowok=0
        . "$(dirname "${BASH_SOURCE[0]}")/../skills/update-docs/audience-lint-allow.sh" 2>/dev/null \
            && al_allow_load "$_pallow" 2>"$_pallowerrf" && _pallowok=1
        [ "$_pallowerrf" = /dev/null ] || { _pallowerr="$(head -1 "$_pallowerrf")"; rm -f "$_pallowerrf"; }
        if [ "$_pallowok" = 1 ]; then
            _prel="${fp#"$top"/}"; _pn=0; _pkept=""
            while IFS= read -r _pline || [ -n "$_pline" ]; do
                _pn=$((_pn + 1))
                al_allow_covers "$_prel" "$_pn:$_pline" || _pkept+="$_pline"$'\n'
            done <<< "$newtext"
            newtext="$_pkept"
        else
            hit="(cannot check: the allow list named by KYKLOS_DISCLOSURE_ALLOW_LIST in '$top/.claude/standards.env' could not be used: ${_pallowerr:-the allow-list reader did not load}; fix the setting or the list)"
        fi
    fi
    [ -n "$hit" ] || hit="$(printf '%s' "$newtext" | grep -oE "$xpat" 2>/dev/null | sort -u | head -6 | tr '\n' ' ' | sed 's/ $//')"
    if [ -z "$hit" ]; then
        _pdir="$(dirname "${BASH_SOURCE[0]}")/../skills/update-docs"
        _plib="$_pdir/audience-lint-patterns.txt"
        # The generic shipped set plus the organisation-specific half from configuration (the same loader the docs lint
        # uses). Without an organisation half the generic set still runs and one notice says so; never a silent skip.
        _pgen=() _porg=""
        [ "$_companion_target" = 0 ] && [ -f "$_plib" ] && mapfile -t _pgen < "$_plib"
        if [ -f "$_pdir/audience-lint-org-patterns.sh" ]; then
            # shellcheck source=SCRIPTDIR/../skills/update-docs/audience-lint-org-patterns.sh
            . "$_pdir/audience-lint-org-patterns.sh"
            # The loader's own reason (never a pattern) goes into the block reason, so a refusal says what to fix.
            _perrf="$(mktemp "${TMPDIR:-/tmp}/border-control-err.XXXXXX" 2>/dev/null)" || _perrf=/dev/null
            _porgtext="$(al_org_patterns 2>"$_perrf")"; _prc=$?
            _perr="$( [ "$_perrf" = /dev/null ] || { head -1 "$_perrf"; rm -f "$_perrf"; } )"
            if [ "$_prc" -eq 0 ]; then
                _porg="$_porgtext"
            elif [ "$_prc" -eq 1 ]; then
                al_org_patterns_notice
            else
                # An unreadable named file or an invalid pattern is a configuration error: block, never pass.
                hit="(cannot check: ${_perr:-the organisation patterns are misconfigured}; fix AUDIENCE_LINT_ORG_PATTERNS or AUDIENCE_LINT_ORG_PATTERNS_FILE, or the tool it names)"
            fi
        fi
        # The generic patterns judge the text with its version values masked, as the docs lint does (one mask): a
        # version number such as an assembly's file version is never read as a private address.
        _pmasked="$newtext"
        if [ "${#_pgen[@]}" -gt 0 ]; then
            # shellcheck source=SCRIPTDIR/../skills/update-docs/audience-lint-version-mask.sh
            if . "$_pdir/audience-lint-version-mask.sh" 2>/dev/null; then
                _pmasked="$(printf '%s' "$newtext" | al_mask_versions)"
            else
                hit="(cannot check: the version mask of the generic patterns did not load; reinstall the plugin)"
            fi
        fi
        # The generic set is matched with the lint's own case rule (case ignored unless AUDIENCE_LINT_CASE_SENSITIVE=1),
        # so the border and the lint refuse the same text however it is capitalised.
        # [CySec] Prevents CWE-178 "Improper Handling of Case Sensitivity": a marker written in another letter case never
        # passes the border while the lint refuses it.
        _pcase=(-i)
        [ "${AUDIENCE_LINT_CASE_SENSITIVE:-0}" = "1" ] && _pcase=()
        for _pl in ${_pgen[@]+"${_pgen[@]}"}; do
            [ -z "$hit" ] || break
            _pl="${_pl%$'\r'}"
            case "$_pl" in ''|'#'*) continue ;; esac
            if printf '%s' "$_pmasked" | grep -cE ${_pcase[@]+"${_pcase[@]}"} -- "$_pl" 2>/dev/null >/dev/null; then
                hit="generic marker: $(printf '%s' "$_pmasked" | grep -oE ${_pcase[@]+"${_pcase[@]}"} -- "$_pl" 2>/dev/null | sort -u | head -3 | tr '\n' ' ' | sed 's/ $//')"
            fi
        done
        # The organisation half is matched by the loader, plain and sealed entries alike, each in its own case mode.
        # [CySec] Prevents CWE-200: a sealed name is never repeated in the reason, and a plain entry's reason names its
        # category and the matched text, never an organisation pattern, which may name the organisation's customers.
        if [ -z "$hit" ] && [ -n "$_porg" ]; then
            # The own names count in every repository the session writes, here only: the internal-reference half above
            # never takes them. In the own nested source they count in full. Everywhere else they count narrower:
            # [CySec] Prevents CWE-200 (a host name or an address reaching a public-bound repository through the own
            # names): outside the own nested source a dotted own name (the shape of a host name or an IPv4 address)
            # exempts nothing, and a line that holds an own name inside a dotted name (the run of letters, digits, '_',
            # '-' and '.' around it still holds a dot once the dots at its ends are trimmed: a host name, a package
            # prefix) is judged with no own name at all; a full stop or an ellipsis after the name is punctuation. A
            # resolver that cannot load proves nothing: the narrower rule.
            _pown="" _pown_outside=0 _psplit_failed=0
            if [ -n "${KYKLOS_OWN_NAMES:-}" ]; then
                _pown="$(al_org_own_names)"
                # shellcheck source=SCRIPTDIR/lib/repo-role.sh
                if ! { . "$(dirname "${BASH_SOURCE[0]}")/lib/repo-role.sh" 2>/dev/null && own_nested_source; }; then
                    _pown_outside=1
                    _pown="$(printf '%s\n' "$_pown" | grep -av '[.]')"
                fi
            fi
            _ptmp="$(mktemp "${TMPDIR:-/tmp}/border-control.XXXXXX")" && _pdotted="$(mktemp "${TMPDIR:-/tmp}/border-control.XXXXXX")" && {
                printf '%s\n' "$newtext" > "$_ptmp"
                : > "$_pdotted"
                # Outside the own source, the lines holding an own name inside a dotted name move to a second file of
                # the same line count (blank elsewhere), scanned with no own name; the first file keeps the other lines.
                # A split that cannot be written refuses: the lines are never judged on an emptied file.
                if [ "$_pown_outside" = 1 ] && [ -n "$_pown" ]; then
                    LC_ALL=C awk -v names="$(printf '%s' "$_pown" | tr '\n' ' ')" -v dotted="$_pdotted" '
                        BEGIN { n = split(names, own, " ") }
                        {
                            text = tolower($0); near = 0
                            for (i = 1; i <= n && !near; i++) {
                                start = 0
                                while ((at = index(substr(text, start + 1), own[i])) > 0) {
                                    at += start
                                    # The run around the name, its end dots trimmed: a dot left inside is a dotted name.
                                    from = at; to = at + length(own[i]) - 1
                                    while (from > 1 && substr(text, from - 1, 1) ~ /[a-z0-9_.-]/) from--
                                    while (to < length(text) && substr(text, to + 1, 1) ~ /[a-z0-9_.-]/) to++
                                    run = substr(text, from, to - from + 1)
                                    sub(/^\.+/, "", run); sub(/\.+$/, "", run)
                                    if (index(run, ".") > 0) { near = 1; break }
                                    start = at
                                }
                            }
                            if (near) { print "" ; print $0 > dotted } else { print $0; print "" > dotted }
                        }' "$_ptmp" > "$_ptmp.kept" && mv "$_ptmp.kept" "$_ptmp" \
                        || { rm -f "$_ptmp.kept"; _psplit_failed=1; }
                fi
                if [ "${_psplit_failed:-0}" = 1 ]; then
                    rm -f "$_ptmp" "$_pdotted"
                    hit="(cannot check: the lines holding an own name could not be split)"
                else
                    # org_scan <entries> -> the hits of both files: the kept lines with the own names, the dotted ones without.
                    org_scan() {
                        al_org_scan "$_ptmp" "$1" "$_pown"
                        [ -s "$_pdotted" ] && al_org_scan "$_pdotted" "$1" ""
                        return 0
                    }
                    _phits="$(org_scan "$(printf '%s\n' "$_porg" | grep -a '^sealed')")"
                    # A line-0 hit is "could not be checked", which names no organisation word.
                    if [ -n "$_phits" ] && ! printf '%s\n' "$_phits" | grep -ac "^0"$'\t' >/dev/null; then
                        _porgname=1
                    elif [ -z "$_phits" ]; then
                        _phits="$(org_scan "$(printf '%s\n' "$_porg" | grep -a '^re')")"
                    fi
                    rm -f "$_ptmp" "$_pdotted"
                    if [ -n "$_phits" ] && [ "${_porgname:-0}" = 0 ]; then
                        hit="$(printf '%s\n' "$_phits" | head -1 | cut -f2): $(printf '%s\n' "$_phits" | cut -f3 | sort -u | head -3 | tr '\n' ' ' | sed 's/ $//')"
                    fi
                fi
            } || hit="(cannot check: no temporary file for the organisation patterns)"
        fi
    fi
    if [ "${_porgname:-0}" = 1 ]; then
        block_with "BLOCKED: '$(basename "$fp")' is not in this session's own project repo, and the new content contains an organisation name from the sealed list (not repeated here). Organisation names stay out of every repo that may be or become publicly visible: reword without the name. A project's own names are allowed in every repository its session writes through the launcher setting KYKLOS_OWN_NAMES (outside its own nested source never as part of a dotted name, which may be a host name); a private repository of the organisation is exempt when listed in KYKLOS_INTERNAL_REPOS; a line that is the repository's own reviewed product vocabulary is admitted by an entry of the allow list that KYKLOS_DISCLOSURE_ALLOW_LIST names in its .claude/standards.env (the same list its disclosure scan reads). Deliberate exception for the session: KYKLOS_BORDER_CONTROL=off."
        exit 0
    fi
    [ -n "$hit" ] || exit 0
    block_with "BLOCKED: '$(basename "$fp")' is in a repo that is NOT this session's own project repo ('$top' vs '$own'), and the new content introduces internal marker(s): ${hit}. Internal references (story ids, issue refs, infra details) live ONLY in the internal repository - every other repo may be or become publicly visible. State the INTENT instead of the tracker/infra reference. Ways out: add the repo to KYKLOS_INTERNAL_REPOS (a private repository of the organisation); for a line that is the repository's own reviewed product vocabulary, an entry of the allow list that KYKLOS_DISCLOSURE_ALLOW_LIST names in its .claude/standards.env (the same list its disclosure scan reads); deliberate exception for the session: KYKLOS_BORDER_CONTROL=off."
    exit 0
}
