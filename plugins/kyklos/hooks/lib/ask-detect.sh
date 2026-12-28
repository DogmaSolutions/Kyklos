#!/usr/bin/env bash
# ask-detect.sh — the SINGLE source of truth for "is this a PROHIBITED prioritization / preference / defer-to-user
# question?" Used by BOTH kyklos-ask-user-guard.sh (PreToolUse:AskUserQuestion) and kyklos-continue-guard.sh (Stop,
# against the last assistant message) so the detection can never DRIFT between the two enforcement points — and so a
# prohibited question asked as PLAIN PROSE (which the AskUserQuestion hook never sees) is still caught at Stop.
#
# WHY: the standing directive is "prioritize autonomously, keep rolling — the USER intervenes proactively, the agent
# does NOT defer via questions." A question to the user is asked on its story first (story ask); the terminal
# question tool takes only the owner-blocker line below, once the story is blocked on that note. Everything
# else — "which next?", "in what order?", "your preference?", "keep rolling or…?", "do you want me to X or Y?",
# "where should I point next?", "…or step back?" — is a DISGUISED stop and must be refused.
#
# The phrases come from the conversation phrase catalogs (one per language, in the shared rulebook), read through
# rulebook.sh: the keys prioritization-question and owner-blocker-marker, in the languages KYKLOS_CONVERSATION_LANGUAGES
# chooses (English always). No phrase is written here.
#
# ask_prohibited_prioritization "<text>"  ->  exit 0 iff the text reads as a prohibited prioritization/preference/
# defer question. Input is matched case-insensitively; callers may pass the whole prompt or just the closing tail.
# A genuine authorization ("Should I publish X to nuget.org?" — a direct yes/no on ONE action) carries NONE of these
# tells and is NOT matched. When the phrase table cannot be read, every text counts as prohibited (both callers refuse
# on a match, so a broken install refuses instead of letting a disguised stop through), with the reader's message
# naming the missing file.

# The rulebook's phrase functions. A rulebook that does not load leaves them undefined; the functions below then answer
# the closed way (prohibited; no owner-blocker form).
# shellcheck source=rulebook.sh
. "${BASH_SOURCE[0]%/*}/rulebook.sh" 2>/dev/null || true
# Loaded once here, so a check run in a subshell does not read the table (or warn about an unknown language) again.
command -v kyklos_phrases_load >/dev/null 2>&1 && kyklos_phrases_load

ask_prohibited_prioritization() {
    # Keyed on the CHOICE / PREFERENCE / SEQUENCING / DEFER structure — NOT on polite framing. A single-action
    # authorization ("How should I proceed?", "Should I publish X?", "Shall I arm X?", "May I delete X?") carries none
    # of these tells and passes; a "which/what next", "X or step back", "keep rolling?", or "do you want me to X or Y?"
    # is caught. Deliberately NOT matching a bare "should i proceed"/"do you want me to <one action>" (those are how a
    # genuine authorization is phrased) — only the versions with a choice/next/or-defer/permission-to-continue tell.
    command -v kyklos_phrase_match >/dev/null 2>&1 || {
        printf 'kyklos: the rulebook (hooks/lib/rulebook.sh) did not load, so every question counts as a prioritization question.\n' >&2
        return 0
    }
    kyklos_phrase_match prioritization-question "${1:-}"
    [ "$?" -ne 1 ]
}

# ask_permission_question "<text>" -> exit 0 iff the text asks permission for ordinary work ("should I open one?",
# "may I start the work?", "do you want me to open a story?"): a permission frame followed by an ordinary-work verb, from
# the catalog key permission-question. Ordinary work is the agent's to decide; only an always-stop action goes to the
# owner, and a question about one (publish, delete, revoke) carries no ordinary-work verb, so it is not matched. When
# the phrase table cannot be read every text counts as one, as for the prioritization question, with the reader's
# message naming the missing key.
ask_permission_question() {
    command -v kyklos_phrase_match >/dev/null 2>&1 || {
        printf 'kyklos: the rulebook (hooks/lib/rulebook.sh) did not load, so every question counts as a permission question.\n' >&2
        return 0
    }
    kyklos_phrase_match permission-question "${1:-}"
    [ "$?" -ne 1 ]
}

# THE OWNER-BLOCKER QUESTION: the one recognisable form an agent uses to end its turn on something only the person can
# do (a host step, a credential only they hold, a decision that is theirs). Both enforcement points accept it with no
# override: the ask-user guard lets such an AskUserQuestion through, and the continue-guard accepts a stop whose final
# message carries it. The form is a line that starts with the marker below (or its form in another active language,
# from the catalog key owner-blocker-marker), names the blocker in words (what only the person can do, and why), and
# asks the question, ending with a question mark:
#     Blocked on you: the CI host is powered off and only you can start it. Can you power it on?
# A prioritization or preference question is still refused even in this form (the prioritization check runs first):
# the marker names a blocker, it does not turn "which next?" into one.
# The English marker, named in the guards' messages (which stay English).
# shellcheck disable=SC2034  # read by the guards that source this file
ASK_OWNER_BLOCKER_MARKER='Blocked on you:'

# ask_names_owner_blocker "<text>" -> exit 0 iff the text carries the owner-blocker question: the marker at the start
# of a line or of a sentence (case-insensitive; leading spaces, a list bullet and bold markers allowed), then at least ten characters
# naming the blocker, then a question mark in the same paragraph (the marker line and the non-blank lines after it),
# at most OWNER_BLOCKER_SPAN characters after the marker. The marker inside a sentence, a quote (`>`), a code span or a
# fenced code block does not count, so a message that only mentions or quotes the form cannot end a turn. With no
# phrase table the form is never recognised (the stricter answer: the stop or question is judged as any other).
OWNER_BLOCKER_SPAN=400
ask_names_owner_blocker() {
    local marker
    command -v kyklos_phrase_pattern >/dev/null 2>&1 || return 1
    marker="$(kyklos_phrase_pattern owner-blocker-marker)" || return 1
    printf '%s\n' "${1:-}" | kyklos_phrase_normalize | awk -v span="$OWNER_BLOCKER_SPAN" -v marker="$marker" '
        # The first question mark: the ASCII one, or the full-width one some keyboards type.
        function firstq(s,    a, b) { a = index(s, "?"); b = index(s, "？"); if (a && b) return (a < b) ? a : b; return a ? a : b }
        BEGIN {
            # The marker of every active language (each ends with its colon), at the start of a line or a sentence.
            start = "(^[[:space:]]*([-*+][[:space:]]+)?|[.!][[:space:]]+)(\\*\\*|__)?(" marker ")(\\*\\*|__)?[[:space:]]*[^[:space:]?`]"
        }
        { line = tolower($0) }
        line ~ /^[[:space:]]*(```|~~~)/ { fenced = !fenced; inpara = 0; next }
        fenced { next }
        inpara {
            if (line ~ /^[[:space:]]*$/) { inpara = 0; next }
            buf = buf " " line
            q = firstq(buf)
            if (q) { if (q > 10 && q <= span) { found = 1; exit } inpara = 0; next }
            if (length(buf) > span) inpara = 0
            next
        }
        line ~ /^[[:space:]]*>/ { next }
        match(line, start) {
            before = substr(line, 1, RSTART); ticks = gsub(/`/, "`", before)
            if (ticks % 2) next
            buf = substr(line, RSTART); sub(/^[^:]*:(\*\*|__)?[[:space:]]*/, "", buf)
            q = firstq(buf)
            if (q) { if (q > 10 && q <= span) { found = 1; exit } next }
            inpara = 1
        }
        END { exit found ? 0 : 1 }'
}

# THE DEFERRAL STATEMENT: a closing statement that leaves started or open work to the owner's go, with no question
# ("On your go I'll start the design.", "Ready when you are.", "Let me know and I'll take the next one."). It asks
# nothing the owner must answer, so it is no ask; it hands the decision back while work is open. The continue-guard
# refuses it when open work exists. The phrases come from the catalog key deferral-statement.
# ask_deferral_statement "<text>" -> exit 0 iff the closing part of the text (its last DEFERRAL_TAIL_BYTES bytes) carries
# a deferral statement outside a quote (`>`), a code span or a fenced code block, so a message that only mentions the
# wording does not count. With no phrase table nothing counts: the stop is judged by the open-work checks as before.
DEFERRAL_TAIL_BYTES=320
ask_deferral_statement() {
    command -v kyklos_phrase_match >/dev/null 2>&1 || return 1
    local text
    text="$(printf '%s\n' "${1:-}" | awk '
        /^[[:space:]]*(```|~~~)/ { fenced = !fenced; next }
        fenced || /^[[:space:]]*>/ { next }
        { gsub(/`[^`]*`/, " "); print }' | tail -c "$DEFERRAL_TAIL_BYTES")"
    [ -n "$text" ] || return 1
    kyklos_phrase_match deferral-statement "$text"   # 0 a match; 1 none; 2 unreadable, never a deferral
}
