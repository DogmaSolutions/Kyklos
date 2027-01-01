#!/usr/bin/env bash
# guard-prologue.sh -- a PreToolUse guard that ends before it decides refuses the command.
#
# A guard loads its libraries into its own shell. A library that stops loading part-way is caught by require_lib, but
# one that ends the shell while it loads (`exit 0`, `exit 1`, a `trap 'exit 0' EXIT` or RETURN that fires) ends the
# GUARD itself, and a guard that exits without a decision lets the command through. The prologue arms an EXIT trap
# that prints the guard's block decision unless the guard reached a deliberate allow or block (guard_done), and
# re-arms it after every library load, so a library's own trap cannot replace it.
#
# Which answer a broken install gets depends on the hook's event. A guard on a tool call (PreToolUse, PostToolUse,
# PostToolUseFailure, PermissionRequest) refuses. A guard on any other event (Stop, SubagentStop, UserPromptSubmit,
# SessionStart, ...) lets the turn or the prompt through and shows the same broken-install text, so a broken install never
# traps the session: the agent can still end its turn and tell the owner, and the owner can still reach the agent.
# A guard that only advises arms in nudge mode (guard_arm's MODE): on a tool call too it lets the command through and
# says its check did not run, to the owner (systemMessage) and to the agent (additionalContext), so an advice never turns
# into a refusal of every command. The mode is declared once, at guard_arm; an unknown mode is read as refuse.
#
# Use, before any other library is loaded (the inline trap covers this file itself being missing or ending the shell):
#   trap '...inline block...; exit 0' EXIT
#   . "$HERE/lib/guard-prologue.sh" 2>/dev/null && guard_arm "the epic gate" PreToolUse || exit 0
#   (a guard that only advises: guard_arm "the shard check" PreToolUse "" nudge, and an inline trap that lets through)
#   (a guard registered on several events reads the event of each call: guard_event_from_input "$PAYLOAD")
#   guard_load "$HERE/lib/issue-api-detect.sh" var:IAD_CLIENT_RE iad_normalize_cmd ... || exit 0   # refused by the trap
#   ...
#   guard_done                       # every deliberate allow and every printed block ends this way
# A library cannot replace the trap either: while the guard runs, `trap` ignores EXIT and RETURN (see trap below).
# Scope: this protects against an accidental broken install, not a hostile library (one that redefines these
# functions, or calls `builtin trap`, can still end the guard). The prologue itself is the root: the inline trap in
# each guard covers it being missing or ending the shell, not it replacing that trap.
# [CySec] Fails closed when a security check cannot run (CWE-636 Not Failing Securely). [RiskMitigation RA-03]

. "$(dirname "${BASH_SOURCE[0]}")/json-escape.sh" 2>/dev/null || true   # sibling-load-ok: _guard_json_text below escapes without it (kyklos_json_escape: the one escaper for text inside a JSON answer)
# _guard_json_text TEXT -> TEXT escaped for a JSON string: kyklos_json_escape when json-escape.sh loaded; else (that
# library is the missing one) a fallback that escapes backslashes and quotes and drops control characters, enough for
# the fixed broken-install text, so the answer is still valid JSON.
_guard_json_text() {
  if declare -F kyklos_json_escape >/dev/null; then kyklos_json_escape "$1"; return; fi
  printf '%s' "$1" | tr -d '\000-\037' | sed 's/\\/\\\\/g; s/"/\\"/g'
}
_GUARD_PROLOGUE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd)"

# shellcheck disable=SC2120  # WHAT is optional: a re-arm after a load keeps the name given first
# guard_arm WHAT [EVENT [STILL_WORKS [MODE]]] -> arm (or re-arm) the EXIT trap for the guard named WHAT ("the epic gate"),
# registered on the hook event EVENT (see guard_event_is_tool; empty keeps the one given before); clear a RETURN trap.
# STILL_WORKS is the sentence the tool-call refusal says about what still works while this guard refuses; empty keeps
# the one given before, and with none given the refusal says that Edit and Write still work (a guard on Bash only).
# MODE is refuse (the default) or nudge (a guard that only advises: a broken install lets the command through with the
# text); empty keeps the one given before. Any other word is read as refuse, and the refusal names it.
guard_arm() {
  _KYKLOS_GUARD_WHAT="${1:-${_KYKLOS_GUARD_WHAT:-a kyklos guard}}"
  _KYKLOS_GUARD_EVENT="${2:-${_KYKLOS_GUARD_EVENT:-}}"
  _KYKLOS_GUARD_STILL_WORKS="${3:-${_KYKLOS_GUARD_STILL_WORKS:-}}"
  _KYKLOS_GUARD_MODE="${4:-${_KYKLOS_GUARD_MODE:-refuse}}"
  _KYKLOS_GUARD_DECIDED="${_KYKLOS_GUARD_DECIDED:-0}"
  # The guard's own shell is the one that armed first. A load inside a subshell of it (a function run in $(...)) must
  # not arm the trap there: that subshell's end is not the guard's end, and the trap would print a false refusal into
  # the captured text. The guard's own trap, in its own shell, stays armed and still refuses an undecided exit.
  _KYKLOS_GUARD_SHELL_DEPTH="${_KYKLOS_GUARD_SHELL_DEPTH:-$BASH_SUBSHELL}"
  [ "$BASH_SUBSHELL" -gt "$_KYKLOS_GUARD_SHELL_DEPTH" ] && return 0
  builtin trap - RETURN
  builtin trap _guard_on_exit EXIT
  # Stopped from outside (the hook's time limit) is not a broken install: the refusal says it was stopped.
  builtin trap '_KYKLOS_GUARD_STOPPED=1; exit 0' TERM INT HUP
}

# trap -> while a guard runs, a library cannot replace or clear the guard's EXIT trap or set a RETURN trap: those two
# are ignored (with a note on stderr); every other trap is set as asked. The guard's own trap is set with builtin trap.
trap() {
  local _t_arg
  for _t_arg in "$@"; do
    case "$_t_arg" in
      EXIT|exit|0|SIGEXIT|RETURN|return)
        printf '[kyklos] %s: a library tried to set an %s trap; ignored so the guard still decides\n' "${_KYKLOS_GUARD_WHAT:-a kyklos guard}" "$_t_arg" >&2
        return 0 ;;
    esac
  done
  # shellcheck disable=SC2064  # the caller's own arguments are passed through unchanged
  builtin trap "$@"
}

# guard_event_is_tool EVENT -> 0 when EVENT is a tool-call event, where a guard that cannot run refuses; 1 for every
# other event (Stop, SubagentStop, UserPromptSubmit, SessionStart, ...), where it lets the turn through with the text.
# An empty or unknown event counts as a tool call: refusing is the safe answer for a guard that never said its event.
guard_event_is_tool() {
  case "${1:-}" in
    Stop|SubagentStop|UserPromptSubmit|SessionStart|SessionEnd|Notification|PreCompact) return 1 ;;
    *) return 0 ;;
  esac
}

# guard_event_from_input JSON -> set the guard's event from the hook input's hook_event_name, for a guard registered
# on several events. Read with sed, so it works when every other library is missing; no event in the input keeps the
# event given to guard_arm.
guard_event_from_input() {
  local _gefi_event
  _gefi_event="$(printf '%s' "${1:-}" | tr -d '\n' | sed -nE 's/.*"hook_event_name"[[:space:]]*:[[:space:]]*"([A-Za-z]+)".*/\1/p' | head -n 1)"
  [ -n "$_gefi_event" ] && _KYKLOS_GUARD_EVENT="$_gefi_event"
  return 0
}

# guard_broken_install WHY -> print the broken-install answer of the guard for its event, and mark the guard decided:
# on a tool call the block decision; on any other event a systemMessage that lets the turn through, so a broken install
# never traps the session. The text names what failed and the repair the owner does. The caller exits 0.
guard_broken_install() {
  # [RiskMitigation RA-11] A refusing guard that cannot load a library refuses, naming the file, instead of exiting 1
  # and failing open. [RiskMitigation RA-12] A guard armed in nudge mode lets the command through with the text, so an
  # advice never turns into a refusal of every command; test-broken-install.sh BI-MODE checks each guard's mode.
  # [RiskMitigation RA-13] This is the one writer of the broken-install text, and the text names only the guard, the
  # reason and the library path, never a setting's value or a secret.
  local why="${1:-it ended before it decided}" who="${_KYKLOS_GUARD_WHAT:-a kyklos guard}" r j
  if [ "${_KYKLOS_GUARD_MODE:-refuse}" = nudge ] && guard_event_is_tool "${_KYKLOS_GUARD_EVENT:-}"; then
    r="[kyklos] broken kyklos install: the Kyklos install is broken, so $who did not run its check: $why. This command was let through UNCHECKED, because this check only advises and never refuses; tell the owner. Repair: relaunch the container so the kyklos plugin is installed again (or reinstall the plugin)."
    printf '%s\n' "$r" >&2
    j="$(_guard_json_text "$r")"
    printf '{"systemMessage":"%s","hookSpecificOutput":{"hookEventName":"%s","additionalContext":"%s"}}' \
      "$j" "$(_guard_json_text "${_KYKLOS_GUARD_EVENT:-PreToolUse}")" "$j"
  elif guard_event_is_tool "${_KYKLOS_GUARD_EVENT:-}"; then
    case "${_KYKLOS_GUARD_MODE:-refuse}" in
      refuse|nudge) ;;
      *) why="$why (it was armed in the unknown mode '${_KYKLOS_GUARD_MODE}', read as refuse)" ;;
    esac
    r="BLOCKED (broken kyklos install): the Kyklos install is broken, so $who cannot run its check: $why. Until it can, it refuses every command it checks, because it cannot tell a safe one from one it must stop. ${_KYKLOS_GUARD_STILL_WORKS:-Edit and Write still work, so a library can be repaired in place.} Repair: relaunch the container so the kyklos plugin is installed again (or reinstall the plugin), and report a library that keeps breaking to the kyklos owner."
    printf '[kyklos] %s\n' "$r" >&2
    printf '{"decision":"block","reason":"%s"}' "$(_guard_json_text "$r")"
  else
    r="[kyklos] broken kyklos install: the Kyklos install is broken, so $who did not run its check: $why. This ${_KYKLOS_GUARD_EVENT} was let through UNCHECKED, so the session can go on; tell the owner. Repair: relaunch the container so the kyklos plugin is installed again (or reinstall the plugin)."
    printf '%s\n' "$r" >&2
    printf '{"systemMessage":"%s"}' "$(_guard_json_text "$r")"
  fi
  _KYKLOS_GUARD_DECIDED=1
}

# _guard_on_exit -> the EXIT trap: nothing when the guard decided; otherwise print the guard's broken-install answer for
# its event (guard_broken_install) and exit 0 (a hook's decision is read only from a 0 exit).
_guard_on_exit() {
  [ "${_KYKLOS_GUARD_DECIDED:-0}" = 1 ] && return 0
  local why="${REQUIRE_LIB_PROBLEM:-}" r
  if [ "${_KYKLOS_GUARD_STOPPED:-0}" = 1 ]; then
    if ! guard_event_is_tool "${_KYKLOS_GUARD_EVENT:-}" || [ "${_KYKLOS_GUARD_MODE:-refuse}" = nudge ]; then
      guard_broken_install "it was stopped before it decided (it ran past the hook's time limit)"
      exit 0
    fi
    r="BLOCKED: ${_KYKLOS_GUARD_WHAT:-a kyklos guard} was stopped before it decided (it ran past the hook's time limit), so this command is refused this time. Retry it; if it keeps happening, split the command (a long script it runs is read in full)."
    printf '[kyklos] %s\n' "$r" >&2
    printf '{"decision":"block","reason":"%s"}' "$(_guard_json_text "$r")"
    _KYKLOS_GUARD_DECIDED=1
    exit 0
  fi
  [ -n "$why" ] || why="it ended before it decided (a library it loads ended the shell while loading)"
  guard_broken_install "$why"
  exit 0
}

# guard_load PATH [NAME...] -> require_lib PATH NAME... (lib/require-lib.sh, loaded here first when needed), then
# re-arm the trap. Return require_lib's status; REQUIRE_LIB_PROBLEM names what failed.
guard_load() {
  local _gl_rc
  if ! declare -F require_lib >/dev/null; then
    # shellcheck source=require-lib.sh
    . "$_GUARD_PROLOGUE_DIR/require-lib.sh" 2>/dev/null   # sibling-load-ok: the declare -F test below refuses when it did not load
    guard_arm
    declare -F require_lib >/dev/null \
      || { REQUIRE_LIB_PROBLEM="cannot load $_GUARD_PROLOGUE_DIR/require-lib.sh"; return 1; }
  fi
  require_lib "$@" 2>/dev/null; _gl_rc=$?
  guard_arm
  return "$_gl_rc"
}

# guard_load_optional PATH [NAME...] -> guard_load for a library the guard can decide without (an audit trail, an
# override, a nicer message): a failed load returns 1 and leaves no REQUIRE_LIB_PROBLEM behind; a load that ends the
# shell is still refused by the trap.
guard_load_optional() { guard_load "$@" && return 0; REQUIRE_LIB_PROBLEM=""; return 1; }

# guard_done -> the guard decided (it allows, or it printed its block): exit 0 without the trap's block.
guard_done() { _KYKLOS_GUARD_DECIDED=1; exit 0; }

# guard_refuse -> the guard cannot decide (a library it needs did not load): print the block decision and exit 0.
guard_refuse() { _guard_on_exit; }
