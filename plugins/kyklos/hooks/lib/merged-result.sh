#!/usr/bin/env bash
_KYKLOS_LOAD_PROBLEM_MERGED_RESULT=""
# merged-result.sh - the one rule for "may a branch behind its target arm auto-merge or be merged through the API".
# Source it; it defines functions only.
declare -F require_lib_into >/dev/null || . "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/require-lib.sh" 2>/dev/null   # sibling-load-ok: without it the next load fails and names require-lib.sh
# shellcheck source=/dev/null
require_lib_into _KYKLOS_LOAD_PROBLEM_MERGED_RESULT "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/branch-trunk.sh" branch_trunk_integration branch_trunk_kind 2>/dev/null \
    || _KYKLOS_LOAD_PROBLEM_MERGED_RESULT="${_KYKLOS_LOAD_PROBLEM_MERGED_RESULT:-cannot load ${BASH_SOURCE[0]%/*}/require-lib.sh: the file is missing or failed to load}"  # branch_trunk_kind / branch_trunk_integration
# shellcheck source=/dev/null
require_lib_into _KYKLOS_LOAD_PROBLEM_MERGED_RESULT "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/control-switch.sh" kyklos_control_off 2>/dev/null \
    || _KYKLOS_LOAD_PROBLEM_MERGED_RESULT="${_KYKLOS_LOAD_PROBLEM_MERGED_RESULT:-cannot load ${BASH_SOURCE[0]%/*}/require-lib.sh: the file is missing or failed to load}"  # kyklos_control_off: the one switch reader
#
# GitLab CE has no merged-results pipelines: a merge request pipeline tests the branch head, not the merge into the
# current target. A branch that contains the target's current head lands exactly what its pipeline tested. A branch
# behind its target is still admitted when the target's new work (its net diff since the fork point) and the branch's
# work touch DIFFERENT files: neither side then changes a file the other side's tested state relies on directly.
# Build-wide files (the CI definition and its includes, the MSBuild and NuGet configuration, project and solution files,
# the SDK and tool pins, analyzer and test-run settings) affect every file, so a build-wide change on the TARGET side
# counts as overlapping with everything; one the branch made itself ran in the branch's own pipeline and does not. A
# target-side file whose content is identical on the branch head (a merge that brings what the branch already holds)
# never counts.
#
#   merged_result_build_wide <path> [branch-files]
#                                         rc 0 when <path> is a build-wide file for a branch that changed
#                                         [branch-files] (newline-separated; none: a branch that changed no weights reader)
#   merged_result_overlap <target-files> <branch-files>
#                                         prints the overlapping paths (one per line, sorted, unique); rc 0 when there
#                                         are none (the two sides are disjoint), rc 1 otherwise. Each argument is a
#                                         newline-separated list of paths relative to the repository root.
#   merged_result_git_verdict <repo> <target-commit> [head]
#                                         rc 0 when <head> (default HEAD) contains <target-commit>, or its merge with
#                                         <target-commit> yields exactly its own tree (the tree rule), or the files the
#                                         target changed since the fork point that still differ on <head> are disjoint
#                                         from the branch's;
#                                         rc 1 on overlap (prints the overlapping paths); rc 2 when it cannot be
#                                         decided (prints the reason). Renames count under both names.
#   merged_result_target_choice <repo> <branch> <known-targets> <ambiguous> <creating> <default-branch>
#                                         which trunk the branch's merge request lands on ("decided" + one ref), or
#                                         "strict" + the candidates when it cannot be told apart; rc 1 when none

# The rule as one awk program (one process for any number of paths, so a large change set never runs past the hook's
# time limit). Run it with LC_ALL=C: tolower then folds ASCII letters only, exactly like the bridge.
#   bw(p)  - 1 for a file whose change can break any other file of the build: the CI definition (.gitlab-ci.yml, any
#            *.gitlab-ci.yml, a root ci/ folder, any .gitlab/ folder), the MSBuild and NuGet configuration, project
#            and solution files, the SDK and tool pins (global.json, dotnet-tools.json, any .config/ folder), analyzer
#            and test-run settings, .editorconfig and .gitattributes; the root ci/ folder's balance-only data (the
#            Windows and launcher test shard weights, ci/windows-test-weights.tsv and ci/launcher-test-weights.tsv, each
#            with its own readers rd and rdl; the shell tests keep no shared table, each suite carries its weight) is not: a stale weight only makes a shard slower,
#            unless the branch changed a file that reads the weights (rd below; the planner, its suites, the run
#            settings, the CI file with its shard settings, every reader ci/data-file-checks.tsv lists for them): that
#            branch was tested against the old weights, so for it they are build-wide again (note reads the branch).
#            Nor is a root ci/ data file exactly one script reads (the public publish's owner list,
#            ci/public-face-owners.txt; MergedResult.OneReaderDataFiles), unless the branch changed a file naming it (ro
#            below: its reader, the CI files, its suites, this rule). The table
#            tests/fixtures/merged-result-one-reader.tsv pins the list to the one reader the CI check
#            (ci/data-file-checks.py check, D5) counts.
#            Nor is a CI test suite under ci/tests/ (a suite or its library: no build input), unless the branch changed
#            the CI definition or a root ci/ file outside it (rci), what those suites judge.
#            A CI file included from elsewhere is not seen:
#            keep included CI files under ci/ or .gitlab/, or name them *.gitlab-ci.yml. MergedResult.IsBuildWide in the
#            bridge is the same list; the case table tests/fixtures/merged-result-build-wide.tsv holds both to it.
#   key(p) - two paths are taken for one file (a case-insensitive checkout) when their keys match: ASCII letters
#            lowered and every non-ASCII byte dropped. Dropping is deliberately coarse (src/É.cs and src/Ö.cs share a
#            key): an over-match refuses, never admits. MergedResult.SameFileKey in the bridge computes the same key.
_MERGED_RESULT_AWK_LIB='
function key(s) { s = tolower(s); gsub(/[\200-\377]/, "", s); return s }
function rd(p) {
    return key(p) ~ /^(\.gitlab-ci\.yml|kyklos\.runsettings|ci\/windows-test-shards\.py|ci\/linux-test-shard\.sh|ci\/refresh-windows-test-weights\.sh|ci\/windows-test-oversize\.tsv|ci\/tests\/test-windows-shard-plan\.sh|ci\/tests\/test-windows-test-shards\.sh|ci\/tests\/test-linux-test-shard\.sh|bridge\/src\/dogmasolutions\.continuousintegration\/mergedresult\.cs|bridge\/tests\/dogmasolutions\.continuousintegration\.tests\/mergedresulttests\.cs|bridge\/tests\/kyklosbridge\.tests\/repositorytestshardstests\.cs|plugins\/kyklos\/hooks\/lib\/merged-result\.sh|plugins\/kyklos\/hooks\/tests\/test-merged-result\.sh|ci\/refresh-test-weights-mr\.sh|ci\/weights-tables-frozen\.sh|ci\/tests\/test-refresh-test-weights-mr\.sh|ci\/tests\/test-weights-tables-frozen\.sh)$/
}
function rdl(p) {
    return key(p) ~ /^(\.gitlab-ci\.yml|ci\/windows-test-shards\.py|ci\/tests\/test-launcher-test-shards\.sh|ci\/tests\/test-windows-shard-plan\.sh|bridge\/src\/dogmasolutions\.continuousintegration\/mergedresult\.cs|bridge\/tests\/dogmasolutions\.continuousintegration\.tests\/mergedresulttests\.cs|plugins\/kyklos\/hooks\/lib\/merged-result\.sh|plugins\/kyklos\/hooks\/tests\/test-merged-result\.sh)$/
}
function ro(p) {
    return key(p) ~ /^(\.gitlab-ci\.yml|\.gitlab\/ci\/export-control\.yml|ci\/check-break-glass\.sh|ci\/publish-public-marketplace\.sh|ci\/publish-public-release\.sh|ci\/check-minor-version-bump\.sh|ci\/publish-bridge-nuget-org\.sh|ci\/tests\/test-break-glass\.sh|ci\/tests\/test-publish-public-marketplace\.sh|ci\/tests\/test-publish-public-release\.sh|ci\/tests\/test-publish-bridge-nuget-org\.sh|ci\/tests\/test-publish-adversarial-round2\.sh|bridge\/src\/dogmasolutions\.continuousintegration\/mergedresult\.cs|bridge\/tests\/dogmasolutions\.continuousintegration\.tests\/mergedresulttests\.cs|plugins\/kyklos\/hooks\/lib\/merged-result\.sh|plugins\/kyklos\/hooks\/tests\/test-merged-result\.sh|plugins\/kyklos\/tests\/test-no-skip-checks-offer\.sh)$/
}
# rci(p) - what the suites under ci/tests/ judge: the CI definition (.gitlab-ci.yml, the root .gitlab/ folder) and a
# root ci/ file outside those suites.
function rci(p,   k) { k = key(p); return k ~ /^(\.gitlab-ci\.yml$|\.gitlab\/|ci\/)/ && k !~ /^ci\/tests\// }
# note(p) - reads one file the branch changed into the flags bw decides with. Every program that calls bw reads the
# branch through it, so a flag cannot be set in one of them and forgotten in another. [RiskMitigation RA-01]
function note(p) {
    if (p == "") return
    if (rd(p)) reads = 1
    if (rdl(p)) readsl = 1
    if (ro(p)) readso = 1
    if (rci(p)) readsci = 1
}
function bw(p,   l, b) {
    l = tolower(p); b = l; sub(/.*\//, "", b)
    # A CI test suite is no build input: a trunk change to one is build-wide only for a branch that changed what the
    # suites judge (readsci). Like the data files, it is exempt from the root ci/ rule alone: a name, extension or folder
    # rule below still makes it build-wide (MergedResult.IsBuildWide in the bridge decides the same).
    if (l ~ /^ci\// && (l !~ /^ci\/tests\// || readsci) \
        && (l != "ci/windows-test-weights.tsv" || reads) \
        && (l != "ci/launcher-test-weights.tsv" || readsl) && (l != "ci/public-face-owners.txt" || readso)) return 1
    if (l ~ /(^|\/)\.gitlab\// || l ~ /(^|\/)\.config\//) return 1
    if (b ~ /^(global\.json|dotnet-tools\.json|nuget\.config|packages\.lock\.json|directory\.build\.rsp|\.editorconfig|\.gitattributes)$/) return 1
    if (b ~ /\.gitlab-ci\.ya?ml$/) return 1
    if (b ~ /\.(props|targets|sln|slnx|slnf|csproj|fsproj|vbproj|sqlproj|wixproj|vcxproj|dcproj|shproj|proj|projitems|runsettings|ruleset|globalconfig)$/) return 1
    return 0
}'

# A file list this long may have been cut, and is refused as undecidable (the bridge applies the same cap).
MERGED_RESULT_MAX_FILES=1000

# merged_result_build_wide <path> [branch-files] -> rc 0 for a build-wide file (bw above, for a branch that changed
# branch-files).
merged_result_build_wide() {
    LC_ALL=C awk "$_MERGED_RESULT_AWK_LIB"' NR == FNR { note($0); next }
        { exit !bw($0) }' <(printf '%s\n' "${2:-}") <(printf '%s\n' "$1")
}

# _merged_result_shared_paths <branch-files> <target-files> -> the target's paths whose key the branch shares, and its
# build-wide paths. First file: the branch (its keys kept); second: the target.
_merged_result_shared_paths() {
    LC_ALL=C awk "$_MERGED_RESULT_AWK_LIB"' NR == FNR { seen[key($0)] = 1; note($0); next }
        (key($0) in seen) || bw($0) { print }' <(printf '%s\n' "$1") <(printf '%s\n' "$2")
}

# [RiskMitigation RA-01] One decision for every enforcement point: a path both sides changed, or any build-wide path
# the target changed while the branch changed anything, is an overlap.
# [CySec] Integrity of the shared trunk (CWE-841, improper enforcement of a behavioural workflow): only changes on
# disjoint, non-build-wide files may land without a pipeline over their merge result.
merged_result_overlap() {
    local target="$1" branch="$2" out
    target="$(printf '%s\n' "$target" | sed '/^$/d' | sort -u)"
    branch="$(printf '%s\n' "$branch" | sed '/^$/d' | sort -u)"
    { [ -n "$target" ] && [ -n "$branch" ]; } || return 0
    out="$(_merged_result_shared_paths "$branch" "$target" | sed '/^$/d' | LC_ALL=C sort -u)"
    [ -z "$out" ] && return 0
    printf '%s\n' "$out"
    return 1
}

# merged_result_git_verdict <repo> <target-commit> [head] -> rc 0 admit, 1 overlap (prints paths), 2 undecidable.
# A branch behind its target is admitted first by the tree rule (merged_result_tree_check: its merge with the target
# yields exactly its own tree), else by the file rule (merged_result_decide); a refusal names, on its last line, why the
# tree rule did not admit it.
# [RiskMitigation RA-02] Every read that fails is undecidable, never admitted (fail closed).
merged_result_git_verdict() {
    local r="$1" target="$2" head="${3:-HEAD}" mb tfiles="" bfiles="" dfiles="" fail="" rowd="" tree out rc
    git -C "$r" cat-file -e "$target^{commit}" 2>/dev/null \
        || { printf 'the target head %s is not in this clone (fetch it: git fetch origin)\n' "${target:0:8}"; return 2; }
    git -C "$r" rev-parse --verify -q "$head^{commit}" >/dev/null 2>&1 || { printf 'the branch head %s cannot be read\n' "$head"; return 2; }
    git -C "$r" merge-base --is-ancestor "$target" "$head" 2>/dev/null && return 0
    tree="$(merged_result_tree_check "$r" "$target" "$head")"
    if mb="$(git -C "$r" merge-base "$target" "$head" 2>/dev/null)"; then
        tfiles="$(_merged_result_names "$r" "$mb" "$target")" || fail="the files the target changed cannot be listed$tfiles"
        [ -n "$fail" ] || bfiles="$(_merged_result_names "$r" "$mb" "$head")" || fail="the files the branch changed cannot be listed$bfiles"
        # The files whose content differs between the branch head and the target head (a straight diff, no fork point).
        [ -n "$fail" ] || dfiles="$(_merged_result_names "$r" "$head" "$target")" || fail="the files that differ between the branch and its target cannot be listed$dfiles"
    else
        fail='the branch and its target share no history in this clone (a shallow clone? git fetch --unshallow)'
    fi
    [ -n "$fail" ] || rowd="$(_merged_result_row_disjoint "$r" "$mb" "$target" "$head" "$tfiles" "$bfiles")"
    out="$(merged_result_decide 1 "${tree%%$'\t'*}" "${tree#*$'\t'}" "$fail" "$tfiles" "$bfiles" "$dfiles" "$rowd")"; rc=$?
    [ "$rc" -eq 0 ] || printf '%s\n' "$out"
    return "$rc"
}

# merged_result_decide <behind> <tree-state> <tree-reason> <read-failure> <target-files> <branch-files> <differing-files>
#   [row-disjoint-files]: the weights tables both sides changed whose changed rows are disjoint (an eighth argument,
#   _merged_result_row_disjoint); they never count as an overlap.
#   -> the decision of merged_result_git_verdict over its inputs (MergedResult.Judge in the bridge): rc 0 admits and
#   prints the rule (not-behind, tree-identical, disjoint-files), rc 1 prints the overlapping paths, rc 2 prints why it
#   cannot be decided; unless the tree rule admitted it, a last line says why the tree rule did not. <tree-state> and
#   <tree-reason> are merged_result_tree_answer's; a non-empty <read-failure> means the file lists could not be read.
merged_result_decide() {
    local behind="$1" state="$2" why="$3" fail="$4" tfiles="$5" bfiles="$6" dfiles="$7" rowd="${8:-}" note out rc
    [ "$behind" -gt 0 ] 2>/dev/null || { printf 'not-behind\n'; return 0; }
    # [CySec] CWE-841 "Improper Enforcement of Behavioral Workflow": a branch behind its target lands without a new
    # pipeline only when the merge yields byte for byte the tree its pipeline tested. [RiskMitigation RA-01]
    [ "$state" = identical ] && { printf 'tree-identical\n'; return 0; }
    note="(the tree rule did not admit it: $why)"
    [ -z "$fail" ] || { printf '%s\n%s\n' "$fail" "$note"; return 2; }
    if [ "$(printf '%s\n' "$tfiles" | wc -l)" -ge "$MERGED_RESULT_MAX_FILES" ] || [ "$(printf '%s\n' "$bfiles" | wc -l)" -ge "$MERGED_RESULT_MAX_FILES" ] \
       || [ "$(printf '%s\n' "$dfiles" | wc -l)" -ge "$MERGED_RESULT_MAX_FILES" ]; then
        printf 'a file list reached %s entries, too many to compare here\n%s\n' "$MERGED_RESULT_MAX_FILES" "$note"; return 2
    fi
    # Behind with no file listed for the target is a contradiction the rule does not guess about.
    [ -n "$tfiles" ] || { printf 'the target is ahead of the branch but no file it changed was listed\n%s\n' "$note"; return 2; }
    # A branch behind its target that changes nothing has nothing tested to land; an empty list is not a pass either.
    [ -n "$bfiles" ] || { printf 'no file the branch changed was listed\n%s\n' "$note"; return 2; }
    # A target-side file the branch head already holds identically changes nothing on the merge: it never counts.
    tfiles="$(LC_ALL=C awk "$_MERGED_RESULT_AWK_LIB"' NR == FNR { if ($0 != "") differs[key($0)] = 1; next }
        $0 != "" && (key($0) in differs) { print }' <(printf '%s\n' "$dfiles") <(printf '%s\n' "$tfiles"))"
    # A weights table both sides changed in different rows changes nothing the other side's tests rely on: it never counts.
    [ -z "$rowd" ] || tfiles="$(LC_ALL=C awk "$_MERGED_RESULT_AWK_LIB"' NR == FNR { if ($0 != "") rows[key($0)] = 1; next }
        $0 != "" && !(key($0) in rows) { print }' <(printf '%s\n' "$rowd") <(printf '%s\n' "$tfiles"))"
    out="$(merged_result_overlap "$tfiles" "$bfiles")"; rc=$?
    if [ "$rc" -eq 0 ]; then printf 'disjoint-files\n%s\n' "$note"; else printf '%s\n%s\n' "$out" "$note"; fi
    return "$rc"
}

# The test weights tables: each only balances the shards of one test job (a row per test class), so two branches that
# change different rows of one table do not change each other's tested behaviour. MergedResult.WeightTables in the
# bridge is the same list.
MERGED_RESULT_WEIGHT_TABLES='ci/windows-test-weights.tsv
ci/launcher-test-weights.tsv'

# merged_result_row_keys -> reads a unified diff of one weights table on stdin and prints the rows it changes, one key
#   per line, sorted and unique: the first tab-separated field of every added or removed line, "#" for a comment or an
#   empty line (the table's header). MergedResult.ChangedRowKeys in the bridge reads the same way; the case table
#   tests/fixtures/merged-result-row-keys.tsv holds both to it.
merged_result_row_keys() {
    LC_ALL=C awk '/^(\+\+\+|---) / { next } /^[-+]/ { line = substr($0, 2); if (line ~ /^#/ || line ~ /^[ \t]*$/) print "#"; else { split(line, f, "\t"); print f[1] } }' | LC_ALL=C sort -u
}

# _merged_result_row_disjoint <repo> <fork-point> <target> <head> <target-files> <branch-files> -> prints each weights
#   table both sides changed whose changed rows (merged_result_row_keys of each side's diff since the fork point) share no
#   key, one per line. A table that is build-wide for the branch (it changed one of the table's readers) is never printed,
#   nor one whose diff cannot be read (fail closed: it stays an overlap).
# [CySec] CWE-841 "Improper Enforcement of Behavioral Workflow": only rows neither side's tests read through the other's
# change are let through; the same row on both sides, or an unreadable diff, keeps the file an overlap. [RiskMitigation RA-01]
_merged_result_row_disjoint() {
    local r="$1" mb="$2" target="$3" head="$4" tfiles="$5" bfiles="$6" t tk bk
    while IFS= read -r t; do
        [ -n "$t" ] || continue
        { printf '%s\n' "$tfiles" | grep -cxF -- "$t" >/dev/null && printf '%s\n' "$bfiles" | grep -cxF -- "$t" >/dev/null; } || continue
        merged_result_build_wide "$t" "$bfiles" && continue
        tk="$(git -C "$r" diff -U0 --no-renames "$mb" "$target" -- "$t" 2>/dev/null | merged_result_row_keys; exit "${PIPESTATUS[0]}")" || continue
        bk="$(git -C "$r" diff -U0 --no-renames "$mb" "$head" -- "$t" 2>/dev/null | merged_result_row_keys; exit "${PIPESTATUS[0]}")" || continue
        { [ -n "$tk" ] && [ -n "$bk" ]; } || continue
        [ -z "$(LC_ALL=C comm -12 <(printf '%s\n' "$tk") <(printf '%s\n' "$bk"))" ] && printf '%s\n' "$t"
    done <<< "$MERGED_RESULT_WEIGHT_TABLES"
    return 0
}

# merged_result_tree_check <repo> <target-commit> <head> -> prints "<state><TAB><reason>" (merged_result_tree_answer)
#   for git merge-tree --write-tree <head> <target-commit> over the objects of <repo>, bounded by
#   MERGED_RESULT_TREE_SECONDS (default 60). KYKLOS_MERGED_TREE_RULE=0 (or off, false, no) switches the tree rule off.
#   The merge never runs under the clone's own attribute sources (its .gitattributes, info/attributes,
#   core.attributesFile, the user's and the system's git configuration, which can name a merge driver that turns a
#   conflict clean): it runs in a throwaway bare repository that borrows the clone's objects (an alternate) and whose
#   own info/attributes holds "* merge=text -filter", which outranks every .gitattributes, with the user's and the
#   system's configuration left out; the merged tree is written there, never into the clone. This is the same override
#   the bridge's mirror merges under. Any step that fails is "unavailable" (the file rule then decides).
# [CySec] Prevents CWE-345 "Insufficient Verification of Data Authenticity": no merge attribute or driver from any
# source the clone or its user configures can make a merge look tree-identical.
merged_result_tree_check() {
    local r="$1" target="$2" head="$3" out rc merged branch tc hc common objects
    # The one switch reader; when it did not load, the call fails and the rule stays on (the Launcher's default).
    kyklos_control_off "${KYKLOS_MERGED_TREE_RULE:-}" && { merged_result_tree_answer off '' ''; return 0; }
    tc="$(git -C "$r" rev-parse -q --verify "$target^{commit}" 2>/dev/null)" && hc="$(git -C "$r" rev-parse -q --verify "$head^{commit}" 2>/dev/null)" \
        || { merged_result_tree_answer missing '' ''; return 0; }
    common="$(git -C "$r" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" && [ -n "$common" ] \
        || { printf 'unavailable\tthe git folder of the clone cannot be read\n'; return 0; }
    objects="$common/objects"
    [ -d "$objects" ] || { printf 'unavailable\tthe object folder of the clone cannot be found\n'; return 0; }
    out="$(_merged_result_isolated_merge "$objects" "$hc" "$tc")"; rc=$?
    [ "$rc" -eq 125 ] && { printf 'unavailable\tthe scratch repository for the merge cannot be prepared\n'; return 0; }
    [ "$rc" -eq 124 ] && rc=timeout
    merged="$(printf '%s\n' "$out" | head -1)"
    branch="$(git -C "$r" rev-parse -q --verify "$hc^{tree}" 2>/dev/null)"
    merged_result_tree_answer "$rc" "$merged" "$branch"
}

# _merged_result_isolated_merge <objects> <head> <target> -> git merge-tree --write-tree's output and exit code, run in a
#   new bare repository in a scratch folder that borrows <objects>, with "* merge=text -filter" as its own attributes and
#   no user or system configuration; exit 125 when the scratch repository cannot be prepared. It runs in a subshell
#   whose exit trap removes the scratch folder on every way out: a normal end, a failure, a timeout or an interrupt.
_merged_result_isolated_merge() (
    objects="$1"; head="$2"; target="$3"
    scratch="$(mktemp -d)" || exit 125
    trap 'rm -rf -- "${scratch:?}"' EXIT
    trap 'exit 130' INT TERM HUP
    s="$scratch/merge.git"
    # The user's and the system's configuration (core.attributesFile, merge drivers) never reach the merge.
    isolated=(env -u GIT_DIR -u GIT_WORK_TREE -u GIT_OBJECT_DIRECTORY -u GIT_ALTERNATE_OBJECT_DIRECTORIES -u GIT_CONFIG_PARAMETERS -u GIT_CONFIG_COUNT GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null HOME="$s" XDG_CONFIG_HOME="$s")
    "${isolated[@]}" git init -q --bare "$s" >/dev/null 2>&1 || exit 125
    printf '%s\n' "$objects" > "$s/objects/info/alternates" || exit 125
    { mkdir -p "$s/info" && printf '* merge=text -filter\n' > "$s/info/attributes"; } || exit 125
    "${isolated[@]}" timeout "${MERGED_RESULT_TREE_SECONDS:-60}" git -C "$s" -c core.attributesFile=/dev/null -c merge.renames=true \
        merge-tree --write-tree "$head" "$target" 2>/dev/null
)

# merged_result_tree_answer <merge-tree> <merged-tree> <branch-tree> -> prints "<state><TAB><reason>": the reading of
#   one git merge-tree --write-tree run (MergedTreeAnswer.FromMergeTree in the bridge). <merge-tree> is its exit code,
#   "timeout", "missing" (a head is not in the clone) or "off". State: identical (two equal tree ids), differs, conflict
#   (exit 1), unavailable (any other exit, a missing head, no tree id) or off. Only identical admits a branch.
# [CySec] Prevents CWE-636 "Not Failing Securely": every answer that is not two equal, well-formed tree ids is not
# identical.
merged_result_tree_answer() {
    local mt="$1" merged="$2" branch="$3"
    case "$mt" in
        off) printf 'off\tthe tree rule is switched off for this project (KYKLOS_MERGED_TREE_RULE)\n'; return 0 ;;
        missing) printf 'unavailable\ta head is not in this clone\n'; return 0 ;;
        timeout) printf 'unavailable\tgit merge-tree did not finish within its time limit\n'; return 0 ;;
        1) printf 'conflict\tthe merge with the target conflicts\n'; return 0 ;;
        0) : ;;
        *) printf 'unavailable\tgit merge-tree failed (exit %s)\n' "$mt"; return 0 ;;
    esac
    [[ "$merged" =~ ^[0-9a-f]{40}([0-9a-f]{24})?$ ]] || { printf 'unavailable\tgit merge-tree answered no tree id\n'; return 0; }
    [[ "$branch" =~ ^[0-9a-f]{40}([0-9a-f]{24})?$ ]] || { printf 'unavailable\tthe tree of the branch head could not be read\n'; return 0; }
    if [ "$merged" = "$branch" ]; then printf 'identical\t\n'; else printf 'differs\tthe merge with the target changes the tested tree\n'; fi
}

# _merged_result_names <repo> <from> <to> -> the paths changed between the two commits, one per line, renames under
# both names, a moved submodule whatever its ignore setting, never quoted (git quotes a path with special characters, which would hide its name from the
# build-wide test). rc 1 when they cannot be listed or a path holds a line break (prints why).
_merged_result_names() {
    local breaks
    breaks="$(git -C "$1" diff -z --no-renames --ignore-submodules=none --name-only "$2" "$3" -- 2>/dev/null | tr -cd '\n' | wc -c; exit "${PIPESTATUS[0]}")" || return 1
    [ "$breaks" -eq 0 ] || { printf ' (a path holds a line break)'; return 1; }
    git -C "$1" diff -z --no-renames --ignore-submodules=none --name-only "$2" "$3" -- 2>/dev/null | tr '\0' '\n'; return "${PIPESTATUS[0]}"
}

# merged_result_target_choice <repo> <branch> <known-targets> <ambiguous> <creating> <default-branch>
#   -> which trunk a branch's merge request lands on, for a caller that is not told (an arm sent as a push option, a glab
#   merge). Prints "decided" or "strict" on the first line, then the target refs (origin/<name>, or the explicit ref
#   given), one per line; prints nothing and returns rc 1 when no target can be named at all.
#     <known-targets>  newline-separated branch names already known to be the target: the push's
#                      merge_request.target option and the target of any open merge request of the branch
#     <ambiguous>      1 when the push names a target the guard cannot read (computed by the shell)
#     <creating>       1 when the push creates the merge request (GitLab then targets the project's default branch
#                      unless a target is named)
#     <default-branch> the project's default branch when known, else empty
#   decided: exactly one target follows, judged by the full rule (disjoint files admitted).
#   strict:  the target cannot be told apart among the refs that follow; the branch must contain the head of each.
#   Order: a known target; the explicit KYKLOS_CHANGE_BASE_REF or CI_MERGE_REQUEST_TARGET_BRANCH_NAME; the default
#   branch of a merge request this push creates; GitFlow naming (hotfix/* and release/* land on the production trunk,
#   feature/* on the integration trunk, else on the production trunk: lib/branch-trunk.sh, the one mapping); the only
#   trunk the clone has. A tie is never broken by a guess.
# [RiskMitigation RA-03] [CySec] A target that cannot be named exactly is never guessed (CWE-636, not failing
# securely): judging against the wrong trunk would admit a change the real target overlaps.
merged_result_target_choice() {
    local r="$1" br="$2" known="$3" amb="${4:-0}" creating="${5:-0}" def="${6:-}" t ref integ
    local -a cands=() prod=() strict=()
    integ="$(branch_trunk_integration "$r")"
    for ref in "origin/$integ" origin/main origin/master; do
        git -C "$r" rev-parse --verify -q "$ref^{commit}" >/dev/null 2>&1 && cands+=("$ref")
    done
    for ref in origin/main origin/master; do
        git -C "$r" rev-parse --verify -q "$ref^{commit}" >/dev/null 2>&1 && prod+=("$ref")
    done
    known="$(printf '%s\n' "$known" | sed '/^$/d' | LC_ALL=C sort -u)"
    if [ "$amb" != 1 ] && [ -n "$known" ] && [ "$(printf '%s\n' "$known" | wc -l)" -eq 1 ]; then
        printf 'decided\norigin/%s\n' "$known"; return 0
    fi
    if [ "$amb" = 1 ] || [ -n "$known" ]; then
        while IFS= read -r t; do [ -n "$t" ] && strict+=("origin/$t"); done <<< "$known"
        strict+=("${cands[@]}")
        printf 'strict\n'; printf '%s\n' "${strict[@]}" | awk '!seen[$0]++'; return 0
    fi
    if [ -n "${KYKLOS_CHANGE_BASE_REF:-}" ]; then
        git -C "$r" rev-parse --verify -q "$KYKLOS_CHANGE_BASE_REF^{commit}" >/dev/null 2>&1 || return 1
        printf 'decided\n%s\n' "$KYKLOS_CHANGE_BASE_REF"; return 0
    fi
    if [ -n "${CI_MERGE_REQUEST_TARGET_BRANCH_NAME:-}" ]; then
        for ref in "origin/$CI_MERGE_REQUEST_TARGET_BRANCH_NAME" "$CI_MERGE_REQUEST_TARGET_BRANCH_NAME"; do
            git -C "$r" rev-parse --verify -q "$ref^{commit}" >/dev/null 2>&1 && { printf 'decided\n%s\n' "$ref"; return 0; }
        done
        return 1
    fi
    [ "${#cands[@]}" -gt 0 ] || return 1
    if [ "$creating" = 1 ]; then
        [ -n "$def" ] && { printf 'decided\norigin/%s\n' "$def"; return 0; }
    else
        if [ "$(branch_trunk_kind "$br" "$r")" = integration ]; then
            git -C "$r" rev-parse --verify -q "origin/$integ^{commit}" >/dev/null 2>&1 && { printf 'decided\norigin/%s\n' "$integ"; return 0; }
            [ "${#prod[@]}" -eq 1 ] && { printf 'decided\n%s\n' "${prod[0]}"; return 0; }
        else
            case "$br" in
                hotfix/*|release/*)
                    [ "${#prod[@]}" -eq 1 ] && { printf 'decided\n%s\n' "${prod[0]}"; return 0; }
                    [ "${#prod[@]}" -gt 1 ] && { printf 'strict\n'; printf '%s\n' "${prod[@]}"; return 0; } ;;
            esac
        fi
    fi
    [ "${#cands[@]}" -eq 1 ] && { printf 'decided\n%s\n' "${cands[0]}"; return 0; }
    printf 'strict\n'; printf '%s\n' "${cands[@]}"
}

# A sibling this library loads did not load: the functions above are still defined (a guard that loads this file bare
# keeps its fallbacks), and the loader is told which file is missing (require_lib quotes REQUIRE_LIB_PROBLEM).
if [ -n "$_KYKLOS_LOAD_PROBLEM_MERGED_RESULT" ]; then
    # shellcheck disable=SC2034  # read by the loader (lib/require-lib.sh), which quotes it in its refusal
    REQUIRE_LIB_PROBLEM="$_KYKLOS_LOAD_PROBLEM_MERGED_RESULT"
    return 1
fi
