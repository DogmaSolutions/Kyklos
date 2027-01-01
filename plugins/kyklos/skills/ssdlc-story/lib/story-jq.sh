#!/usr/bin/env bash
# story-jq.sh -- the one way the story tool hands a named value to jq.
#
# A value given to a program on its command line (jq's --arg and --argjson) is capped by the kernel: one argument may
# not exceed 128 KiB on Linux, and all of them together not the system's argument limit. Past the cap the program
# never starts ("Argument list too long"), and a caller that read only its output saw an empty answer: a story audit
# reported "every open story is consistent" because the list of open stories was too long to pass. story_jq writes
# every named value to a private temporary file and hands jq the file, so no size is too large and any story_jq call
# is safe whatever its flags; a value that is not one JSON document, or any failure of jq, is an error that names the
# call, never an empty answer. The story suite's test-story-no-big-argv.sh refuses a bare jq given a named value.
#
# Sourced by the story tool and its libraries; defines functions only. bash, coreutils and jq.

# story_jq [jq options] [--arg|--text NAME VALUE]... [--argjson|--json NAME VALUE]... FILTER [FILE...]
# Runs jq with the given options, filter and input (standard input or the files); options may come before or after
# the filter, as with jq. Each --arg/--text value is bound to $NAME as a string, byte for byte; each --argjson/--json
# value is bound to $NAME as the one JSON document it holds (an error when it holds none or more than one). Both reach
# jq from files (--rawfile, --slurpfile), never from the command line. --args and --jsonargs are refused: their values
# would be command-line arguments. A filter read from a file (-f) cannot take a JSON value.
# Prints jq's output and returns jq's exit code; on a failure prints "[story] jq failed (exit N) reading <names>" on
# standard error. -e and --exit-status are refused: an answer is checked with json_test or json_read. It runs in a subshell, so its
# temporary folder is removed on every path, a signal included, and the caller's own traps are untouched.
story_jq() (
  tmp="" opts=() bind="" names="" filter="" have_filter=0 from_file=0 n=0 rc=0 file="" files=()
  trap '[ -z "$tmp" ] || rm -rf -- "${tmp:?}"' EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  tmp="$(mktemp -d 2>/dev/null)" || { echo "[story] jq: no temporary folder for the call's values" >&2; exit 2; }
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --json|--argjson|--text|--arg)
        [ "$#" -ge 3 ] || { echo "[story] jq: $1 needs a name and a value" >&2; exit 2; }
        n=$((n + 1)); file="$tmp/v$n"
        printf '%s' "$3" > "$file" || { echo "[story] jq: could not write the value of $2" >&2; exit 2; }
        case "$1" in
          --json|--argjson)
            opts+=(--slurpfile "$2" "$file")
            bind+="(if (\$$2 | length) == 1 then \$$2[0] else error(\"story_jq: the JSON value $2 is not one JSON document\") end) as \$$2 | " ;;
          *) opts+=(--rawfile "$2" "$file") ;;
        esac
        names+="${names:+, }$2"
        shift 3 ;;
      --args|--jsonargs) echo "[story] jq: $1 would put its values on the command line; bind each value by name instead" >&2; exit 2 ;;
      --slurpfile|--rawfile) [ "$#" -ge 3 ] || { echo "[story] jq: $1 needs a name and a file" >&2; exit 2; }; opts+=("$1" "$2" "$3"); shift 3 ;;
      --indent|-L) opts+=("$1" "$2"); shift 2 ;;
      -f|--from-file) from_file=1; opts+=("$1" "$2"); shift 2 ;;
      --exit-status) echo "[story] jq: an answer is checked with json_test or json_read, never jq's exit status" >&2; exit 2 ;;
      --) shift; while [ "$#" -gt 0 ]; do
            if [ "$from_file" -eq 0 ] && [ "$have_filter" -eq 0 ]; then filter="$1"; have_filter=1; else files+=("$1"); fi; shift
          done ;;
      --*) opts+=("$1"); shift ;;
      -?*) case "$1" in *e*) echo "[story] jq: an answer is checked with json_test or json_read, never jq's exit status ($1)" >&2; exit 2 ;; esac
           opts+=("$1"); shift ;;
      *) if [ "$from_file" -eq 0 ] && [ "$have_filter" -eq 0 ]; then filter="$1"; have_filter=1; else files+=("$1"); fi; shift ;;
    esac
  done
  if [ -n "$bind" ] && [ "$have_filter" -eq 0 ]; then
    echo "[story] jq: a JSON value needs the filter given on the command line" >&2; exit 2
  fi
  if [ "$have_filter" -eq 1 ]; then
    # jq-exit-flag-ok: the options above never hold -e or --exit-status: story_jq refuses both before this call.
    jq "${opts[@]}" "$bind$filter" "${files[@]}" || rc=$?
  else
    # jq-exit-flag-ok: the options above never hold -e or --exit-status: story_jq refuses both before this call.
    jq "${opts[@]}" "${files[@]}" || rc=$?
  fi
  [ "$rc" -eq 0 ] || echo "[story] jq failed (exit $rc)${names:+ reading $names}" >&2
  exit "$rc"
)
