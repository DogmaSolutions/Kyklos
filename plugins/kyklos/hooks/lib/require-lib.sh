#!/usr/bin/env bash
# require-lib.sh -- load a shell library and confirm it loaded completely.
#
# A library loaded with `[ -f lib ] && . lib` fails silently: a syntax error stops the load part-way, the functions
# after it stay undefined, and every check written as `command -v fn && check` is then skipped. For a close gate that
# means a broken library closes stories it should refuse. require_lib makes that failure visible so the caller can
# refuse instead.

# require_lib PATH [NAME...] -> load PATH into the caller's shell; return 0 when the file exists, loading it succeeded
# and every NAME is defined afterwards: a plain NAME is a function, `var:NAME` a variable that must be set and not
# empty. Otherwise print the reason on stderr, keep it in REQUIRE_LIB_PROBLEM (for a caller that must quote it in a
# refusal while staying in its own shell) and return 1. REQUIRE_LIB_PROBLEM is cleared on success.
# Top-level plain assignments in PATH stay global (bash only makes `local`/`declare` without -g local to this function).
# [RiskMitigation RA-03] a library that stops loading part-way is reported, so a close gate refuses instead of skipping its check.
require_lib() {
  local _rl_lib="$1" _rl_fn _rl_rc _rl_var
  shift
  REQUIRE_LIB_PROBLEM=""
  [ -f "$_rl_lib" ] || { _require_lib_fail "cannot load $_rl_lib: the file is missing"; return 1; }
  # A load's exit status is its LAST command's, so a definition that failed earlier would be masked by the ones after
  # it. A function definition fails only where a read-only function of that name exists; so before the load, every
  # read-only function the library also defines (by its text) is a definition that cannot be made, wherever it stands
  # in the file. (An ERR trap cannot count it: callers load inside an `if`, where bash runs no ERR trap.)
  local _rl_ro _rl_bad=""
  while read -r _ _ _rl_ro; do
    [ -n "$_rl_ro" ] || continue
    grep -qE "^[[:space:]]*(function[[:space:]]+)?${_rl_ro}[[:space:]]*(\\(\\)|\\{)" "$_rl_lib" 2>/dev/null && _rl_bad="$_rl_bad $_rl_ro"
  done < <(declare -Fr 2>/dev/null)
  [ -z "$_rl_bad" ] || { _require_lib_fail "cannot load $_rl_lib: loading it failed (its definition of${_rl_bad} cannot be made: a read-only function of that name exists)"; return 1; }
  # shellcheck source=/dev/null
  . "$_rl_lib"; _rl_rc=$?
  # A library that reports why it failed (a sibling it loads is missing) leaves the reason in REQUIRE_LIB_PROBLEM.
  # [RiskMitigation RA-01] a library whose sibling failed to load fails here with that reason, so the guard refuses
  # instead of running with a missing check (fail closed on a broken install).
  [ "$_rl_rc" -eq 0 ] || { _require_lib_fail "cannot load $_rl_lib: loading it failed (exit $_rl_rc)${REQUIRE_LIB_PROBLEM:+: $REQUIRE_LIB_PROBLEM}"; return 1; }
  for _rl_fn in "$@"; do
    case "$_rl_fn" in
      var:*) _rl_var="${_rl_fn#var:}"
             [ -n "${!_rl_var:-}" ] 2>/dev/null \
               || { _require_lib_fail "cannot load $_rl_lib: $_rl_var is not set after loading"; return 1; } ;;
      *)     declare -F "$_rl_fn" >/dev/null \
               || { _require_lib_fail "cannot load $_rl_lib: $_rl_fn is not defined after loading"; return 1; } ;;
    esac
  done
  return 0
}
# require_lib_into VAR PATH NAME... -> the checked load of a library by another library: require_lib PATH NAME..., and
# when it fails keep its reason in the caller's load-problem variable VAR (the first reason wins) instead of stopping,
# so the caller still defines every function of its own and reports VAR at the end of its file. Return require_lib's
# status; nothing is printed. NAME... are the functions the caller uses: a library that loads without an error but
# defines nothing (emptied, or cut short by a partial update) fails here, where a bare `. PATH` reads as loaded.
# [CySec] CWE-636 (not failing securely): a check whose helper library did not load is never read as "nothing to
# check"; the caller's guard refuses as a broken install instead. [RiskMitigation RA-01]
require_lib_into() {
  local _rli_var="$1"
  shift
  require_lib "$@" 2>/dev/null && return 0
  [ -n "${!_rli_var:-}" ] || printf -v "$_rli_var" '%s' "$REQUIRE_LIB_PROBLEM"
  return 1
}
# shellcheck disable=SC2034  # REQUIRE_LIB_PROBLEM is read by the caller (lib/guard-prologue.sh)
_require_lib_fail() { REQUIRE_LIB_PROBLEM="$1"; printf '%s\n' "$1" >&2; }

# require_story_seam SEAM [FUNCTION...] -> load the story-backend seam (skills/ssdlc-story/lib/story-backend.sh) into
# the caller's shell. Return 0 only when require_lib succeeds for SEAM and FUNCTION... AND the seam recorded no library
# it failed to load: the seam keeps loading past such a failure and records it in STORY_LIB_LOAD_FAILED, so its own exit
# status cannot tell. Otherwise return 1 with the reason in STORY_SEAM_PROBLEM ("cannot load <what> completely"). A
# STORY_LIB_LOAD_FAILED inherited from the environment is cleared first, so only this load is judged. Every caller that
# loads the seam (the story tool and the hooks) goes through here, so none of them can miss the recorded failure.
require_story_seam() {
  local _rss_seam="$1" _rss_rc
  shift
  STORY_LIB_LOAD_FAILED=""; STORY_SEAM_PROBLEM=""
  require_lib "$_rss_seam" "$@"; _rss_rc=$?
  if [ -n "${STORY_LIB_LOAD_FAILED:-}" ]; then
    STORY_SEAM_PROBLEM="cannot load $STORY_LIB_LOAD_FAILED completely"; return 1
  fi
  [ "$_rss_rc" -eq 0 ] || { STORY_SEAM_PROBLEM="cannot load $_rss_seam completely"; return 1; }
  return 0
}
