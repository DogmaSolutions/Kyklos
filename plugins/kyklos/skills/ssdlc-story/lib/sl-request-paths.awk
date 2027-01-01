# sl-request-paths.awk -- the file and folder paths an original request names (the request check of `story structure`;
# the bridge's StoryRequestScope.PathsIn reads the same cases, tests/fixtures/request-scope-cases.txt). Input: the
# `## Original request (verbatim)` section. Output: one line per path, in order, once per compared form:
# <path> TAB <1 when a mention follows a limiting word on its line, else 0>.
# With -v check=1 it prints instead the problem line of each path the spec drops: the spec's text that may keep a path
# comes in the file named by the environment variable STORY_REQUEST_KEPT_FILE (a spec may pass the 128 KiB one
# environment string may hold), else in the environment variable STORY_REQUEST_KEPT; never -v, which would read its
# backslashes as escapes.
# A path is a code span with no space that holds a slash or ends in a known file extension (the list in BEGIN, the same
# as the bridge's StoryRequestScope.FileExtensions, so Story.Id or v1.2 is not a path), or a bare word that holds a slash
# and starts with ./ ../ / ~/, ends with a slash, or ends in a file extension; a web address (://) is never a path. Lines
# inside a fenced code block (pasted logs or code) are skipped, by the fence rule of sl-fence.awk, which is loaded first:
# awk -v boundary=<request-path-boundary.txt> -f sl-chars.awk -f sl-fence.awk -f sl-request-paths.awk. Words end, and a
# code span holds a space, at every white-space character of the boundary file (sl-chars.awk), as the bridge's \S+ and
# char.IsWhiteSpace decide; a carriage return is removed, as the bridge removes it. The spec keeps a path only by
# naming it whole (kept_whole): "library" does not keep lib/, nor does the longer path src/lib/; the characters of that
# rule come from the boundary file, and a missing or unreadable one stops the reader (exit 2). Kept in a file: an inline multi-line awk is mis-counted by kcov as 0-hit bash phantom lines.
BEGIN {
    n_ext = split("md markdown txt rst adoc cs csx csproj sln slnx props targets fs fsproj vb vbproj json jsonc yml yaml xml xaml config editorconfig gitignore gitattributes toml ini sh bash zsh ps1 psm1 psd1 bat cmd awk py rb pl php js mjs cjs ts tsx jsx vue css scss less html htm cshtml razor sql go rs java kt kts gradle swift c h cpp hpp cc dart lua ipynb csv tsv lock nupkg dll exe pdb png jpg jpeg gif svg ico pdf docx xlsx pptx zip tar gz tgz tf hcl proto graphql resx runsettings trx", ext_list, " ")
    for (i = 1; i <= n_ext; i++) known_ext[ext_list[i]] = 1
    load_boundary(boundary)
}
function has_ext(t) { return t ~ /\.[A-Za-z0-9][A-Za-z0-9]?[A-Za-z0-9]?[A-Za-z0-9]?[A-Za-z0-9]?[A-Za-z0-9]?$/ }
# known_ext_of(t) -> 1 when t ends in a known file extension. It never calls match(), whose RSTART and RLENGTH the caller's
# span loop still reads.
function known_ext_of(t,    n, parts) {
    n = split(t, parts, ".")
    return n > 1 && (tolower(parts[n]) in known_ext)
}
# --- the boundary rule: does the spec name a requested path whole? Its characters live once, as data, in
# skills/ssdlc-story/data/request-path-boundary.txt (-v boundary=<file>), which the bridge's StoryRequestBoundary embeds and reads
# too; this reader keeps no character list of its own. The file's header states rules 1 to 3, read directly below.
# Characters are compared as UTF-8 byte strings (the reader runs under LC_ALL=C): a non-ASCII character is the whole
# sequence of its bytes, so a no-break space and an accented letter that share a last byte are told apart.
function load_boundary(file,    line, tab, set, n, items, i, r, a, b, c, got, need, nneed) {
    if (file == "") boundary_fail("no boundary file given (-v boundary=<request-path-boundary.txt>)")
    while ((got = (getline line < file)) > 0) {
        sub(/\r$/, "", line)
        if (line == "" || substr(line, 1, 1) == "#") continue
        tab = index(line, "\t"); if (tab == 0) boundary_fail("a line without a tab: " line)
        set = substr(line, 1, tab - 1); bval[set] = substr(line, tab + 1)
        if (set == "fold-case" || set == "non-ascii") continue
        n = split(bval[set], items, " ")
        for (i = 1; i <= n; i++) {
            if (items[i] == "name") { bnames[set] = 1; continue }
            r = index(items[i], "..")
            a = code_point(r ? substr(items[i], 1, r - 1) : items[i]); b = r ? code_point(substr(items[i], r + 2)) : a
            for (c = a; c <= b; c++) { bin[set, utf8(c)] = 1; blist[set, ++bcount[set]] = utf8(c) }
        }
    }
    if (got < 0) boundary_fail("cannot read " file)
    close(file)
    nneed = split("fold-case reads-as name non-ascii white-space non-ascii-keeps leading-dot-slash rooted before-blocks before-slash after-blocks after-blocks-when-name-follows after-file-blocks", need, " ")
    for (i = 1; i <= nneed; i++) if (!(need[i] in bval)) boundary_fail("no " need[i] " line in " file)
    if (bval["fold-case"] != "ascii") boundary_fail("fold-case must be ascii, the only case folding both readers share")
    if (bval["non-ascii"] != "name" && bval["non-ascii"] != "keeps") boundary_fail("non-ascii must be name or keeps")
    if (bcount["reads-as"] != 2 || bcount["leading-dot-slash"] != 2) boundary_fail("reads-as and leading-dot-slash each name exactly two characters")
    non_ascii_name = (bval["non-ascii"] == "name")
    reads_from = blist["reads-as", 1]; reads_as = blist["reads-as", 2]
    dot = blist["leading-dot-slash", 1]; slash = blist["leading-dot-slash", 2]
}
function boundary_fail(why) {
    if (!boundary_failed) printf "sl-request-paths.awk: the boundary file: %s\n", why > "/dev/stderr"
    boundary_failed = 1; exit 2
}
# code_point, utf8, char_at and char_before come from sl-chars.awk, loaded first.
# without_quote_marks(t) -> t without its leading white space and block-quote marks, as the bridge's ^\s*(?:>[ \t]?)*
# removes them: every white-space character of the boundary file first, then each > with at most one space or tab after it.
function without_quote_marks(t) {
    t = white_trimmed_start(t)
    while (substr(t, 1, 1) == ">") {
        t = substr(t, 2)
        if (substr(t, 1, 1) == " " || substr(t, 1, 1) == "\t") t = substr(t, 2)
    }
    return t
}
# is_name(ch) -> 1 when ch is a name character: an ASCII one of the name set, or a non-ASCII one the file does not list as
# white space or as keeping.
function is_name(ch) {
    if (ch == "") return 0
    if (length(ch) == 1 && ord[ch] < 128) return (("name", ch) in bin)
    return non_ascii_name && !(("white-space", ch) in bin) && !(("non-ascii-keeps", ch) in bin)
}
# in_set(set, ch) -> 1 when the set holds ch: one of its characters, or any name character when it lists `name`.
function in_set(set, ch) {
    if (ch == "") return 0
    if ((set, ch) in bin) return 1
    return (set in bnames) && is_name(ch)
}
# compared(t) -> rule 1: ASCII letters in lower case (tolower folds ASCII only under LC_ALL=C), the reads-as character
# read as its partner, every other character as written.
function compared(t,    out, i) {
    t = tolower(t); out = ""
    while ((i = index(t, reads_from)) > 0) { out = out substr(t, 1, i - 1) reads_as; t = substr(t, i + length(reads_from)) }
    return out t
}
# norm(p) -> the compared form of a requested path: without a leading ./ nor a trailing slash.
function norm(p,    f) {
    f = compared(p)
    while (substr(f, 1, 2) == dot slash) f = substr(f, 3)
    while (f != "" && substr(f, length(f)) == slash) f = substr(f, 1, length(f) - 1)
    return f
}
# keeps_before(t, at, rooted) -> rule 2 for a mention starting at byte at of t: a character of before-blocks blocks it,
# except a slash (before-slash) before a rooted path, or one that ends a leading ./ whose dot itself stands where rule 2
# keeps.
function keeps_before(t, at, rooted,    ch, d) {
    if (at <= 1) return 1
    ch = char_before(t, at)
    if (!in_set("before-blocks", ch)) return 1
    if (!in_set("before-slash", ch)) return 0
    if (rooted) return 1
    d = at - length(ch) - 1
    return d >= 1 && substr(t, d, 1) == dot && keeps_before(t, d, rooted)
}
# keeps_after(t, end, folder) -> rule 3 for a mention whose next byte is end: a character of after-blocks blocks it, so
# does one of after-blocks-when-name-follows before a name character, and one of after-file-blocks after a file.
function keeps_after(t, end, folder,    ch) {
    if (end > length(t)) return 1
    ch = char_at(t, end)
    if (in_set("after-blocks", ch)) return 0
    if (in_set("after-blocks-when-name-follows", ch) && is_name(char_at(t, end + length(ch)))) return 0
    return folder || !in_set("after-file-blocks", ch)
}
# kept_whole(kept, path) -> 1 when the compared spec text <kept> names the requested <path> whole: some mention of its
# compared form keeps it by rule 2 before and rule 3 after, as the bridge's StoryRequestBoundary.Names decides. A
# requested folder is one written with a trailing slash.
function kept_whole(kept, path,    key, rooted, folder, from, at, f) {
    key = norm(path)
    if (key == "") return 1
    rooted = in_set("rooted", char_at(key, 1))
    f = compared(path); folder = (substr(f, length(f)) == slash)
    from = 1
    while ((at = index(substr(kept, from), key)) > 0) {
        at += from - 1
        if (keeps_before(kept, at, rooted) && keeps_after(kept, at + length(key), folder)) return 1
        from = at + 1
    }
    return 0
}
function has_slash(t) { return index(t, "/") > 0 || index(t, "\\") > 0 }
function web(t) { return index(t, "://") > 0 }
function limited(before) {
    before = " " tolower(before) " "
    return before ~ /[^a-z0-9_](only|except|excluding|exclude|without|not|never|outside)[^a-z0-9_]/
}
function add(path, pos,    k) { n_line++; at[n_line] = pos; ps[n_line] = path }
function emit(line,    i, j, t, key, lim) {
    # order this line's paths by where they start
    for (i = 2; i <= n_line; i++) for (j = i; j > 1 && at[j] < at[j-1]; j--) {
        t = at[j]; at[j] = at[j-1]; at[j-1] = t; t = ps[j]; ps[j] = ps[j-1]; ps[j-1] = t
    }
    for (i = 1; i <= n_line; i++) {
        key = norm(ps[i]); lim = limited(substr(line, 1, at[i] - 1))
        if (!(key in seen)) { seen[key] = ++n_out; out[n_out] = ps[i]; outlim[n_out] = lim }
        else if (lim) outlim[seen[key]] = 1
    }
    n_line = 0
}
{
    line = $0
    gsub(/\r/, "", line)
    line = without_quote_marks(line)
    if (fence != "") { if (fence_closes(line, fence)) fence = ""; next }
    if ((fence = fence_opener(line)) != "") next
    if (line ~ /^##[ \t]+Original request/) next
    n_line = 0; rest = line; off = 0; scan = line
    while (match(scan, /`[^`]+`/)) {
        span = substr(scan, RSTART + 1, RLENGTH - 2); pos = off + RSTART
        if (!has_white(span) && !web(span) && (has_slash(span) || known_ext_of(span))) add(span, pos)
        blank = sprintf("%" RLENGTH "s", "")
        rest = substr(rest, 1, pos - 1) blank substr(rest, pos + RLENGTH)
        off += RSTART + RLENGTH - 1; scan = substr(scan, RSTART + RLENGTH)
    }
    off = 0; scan = white_blanked(rest)
    while (match(scan, /[^ ]+/)) {
        word = substr(scan, RSTART, RLENGTH); pos = off + RSTART
        sub(/^[(\["'`]+/, "", word); sub(/[,.;:!?)\]"'`]+$/, "", word)
        if (has_slash(word) && !web(word) && (word ~ /^(\.\/|\.\.\/|\/|~\/)/ || word ~ /[\/\\]$/ || has_ext(word))) add(word, pos)
        off += RSTART + RLENGTH - 1; scan = substr(scan, RSTART + RLENGTH)
    }
    emit(line)
}
# kept_text() -> the spec's text: the whole file STORY_REQUEST_KEPT_FILE names (an unreadable file fails the check,
# exit 2), else the environment variable STORY_REQUEST_KEPT.
function kept_text(    file, line, text, lines, status) {
    file = ENVIRON["STORY_REQUEST_KEPT_FILE"]
    if (file == "") return ENVIRON["STORY_REQUEST_KEPT"]
    while ((status = (getline line < file)) > 0) text = text (lines++ ? "\n" : "") line
    if (status < 0) { kept_failed = 1; return "" }
    close(file)
    return text
}
END {
    if (boundary_failed || chars_failed) exit 2
    if (check != 1) { for (i = 1; i <= n_out; i++) printf "%s\t%d\n", out[i], outlim[i]; exit }
    kept = compared(kept_text())
    if (kept_failed) exit 2
    for (i = 1; i <= n_out; i++) {
        if (kept_whole(kept, out[i])) continue
        printf "the original request names a %s the spec drops: %s\n", (outlim[i] ? "scope limit" : "source"), out[i]
    }
}
