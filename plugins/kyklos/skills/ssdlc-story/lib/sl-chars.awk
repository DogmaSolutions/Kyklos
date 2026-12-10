# sl-chars.awk -- the characters the story tool's awk readers of request and spec text share, loaded before every other
# reader file (awk -v boundary=<request-path-boundary.txt> -f sl-chars.awk -f sl-fence.awk ...). It reads the white-space
# set of the shared boundary file skills/ssdlc-story/data/request-path-boundary.txt, the same set the bridge's readers use through
# \s, \S, Trim and char.IsWhiteSpace (StoryRequestBoundaryTests compares the file with the runtime), so a word of a
# request ends, a code span holds a space, a line starts and a line's trailing white space is trimmed on the same
# characters on both sides. Characters are compared as UTF-8 byte strings (the readers run under LC_ALL=C). A missing or
# unreadable boundary file, or one without a white-space line, stops the reader (exit 2, chars_failed set), never a
# silent fallback to space and tab. Kept in a file: an inline multi-line awk is mis-counted by kcov as 0-hit bash phantom
# lines.
BEGIN {
    for (chars_i = 1; chars_i < 256; chars_i++) ord[sprintf("%c", chars_i)] = chars_i
    load_white_space(boundary)
}
function load_white_space(file,    line, got, found, n, items, i, r, a, b, c) {
    if (file == "") chars_fail("no boundary file given (-v boundary=<request-path-boundary.txt>)")
    while ((got = (getline line < file)) > 0) {
        sub(/\r$/, "", line)
        if (index(line, "white-space\t") != 1) continue
        found = 1
        n = split(substr(line, length("white-space\t") + 1), items, " ")
        for (i = 1; i <= n; i++) {
            r = index(items[i], "..")
            a = code_point(r ? substr(items[i], 1, r - 1) : items[i]); b = r ? code_point(substr(items[i], r + 2)) : a
            for (c = a; c <= b; c++) white[utf8(c)] = 1
        }
    }
    if (got < 0) chars_fail("cannot read " file)
    close(file)
    if (!found) chars_fail("no white-space line in " file)
}
function chars_fail(why) {
    if (!chars_failed) printf "sl-chars.awk: the boundary file: %s\n", why > "/dev/stderr"
    chars_failed = 1; exit 2
}
# code_point(item) -> the number of a U+XXXX item of the boundary file; any other item stops the reader.
function code_point(item,    h, v, i) {
    if (item !~ /^U\+[0-9A-Fa-f]+$/) chars_fail("an item that is not U+XXXX: " item)
    h = toupper(substr(item, 3)); v = 0
    for (i = 1; i <= length(h); i++) v = v * 16 + index("0123456789ABCDEF", substr(h, i, 1)) - 1
    return v
}
# utf8(c) -> the UTF-8 bytes of code point c.
function utf8(c) {
    if (c < 128) return sprintf("%c", c)
    if (c < 2048) return sprintf("%c%c", 192 + int(c / 64), 128 + c % 64)
    if (c < 65536) return sprintf("%c%c%c", 224 + int(c / 4096), 128 + int(c / 64) % 64, 128 + c % 64)
    return sprintf("%c%c%c%c", 240 + int(c / 262144), 128 + int(c / 4096) % 64, 128 + int(c / 64) % 64, 128 + c % 64)
}
# char_at(t, i) -> the character (its UTF-8 bytes) that starts at byte i of t; "" past the end.
function char_at(t, i,    b, w) {
    if (i < 1 || i > length(t)) return ""
    b = ord[substr(t, i, 1)]
    w = (b >= 248) ? 1 : (b >= 240) ? 4 : (b >= 224) ? 3 : (b >= 192) ? 2 : 1
    return substr(t, i, w)
}
# char_before(t, i) -> the character that ends just before byte i of t; "" at the start.
function char_before(t, i,    j, k) {
    if (i <= 1) return ""
    j = i - 1; k = 0
    while (j > 1 && k < 3 && ord[substr(t, j, 1)] >= 128 && ord[substr(t, j, 1)] < 192) { j--; k++ }
    return substr(t, j, i - j)
}
# white_blanked(t) -> t with every white-space character replaced by as many plain spaces as it has bytes, so every byte
# position stays where it was and a split on the plain space splits on every white-space character of the file.
function white_blanked(t,    out, i, ch) {
    out = ""
    for (i = 1; i <= length(t); i += length(ch)) {
        ch = char_at(t, i)
        out = out ((ch in white) ? sprintf("%" length(ch) "s", "") : ch)
    }
    return out
}
# has_white(t) -> 1 when t holds a white-space character (the bridge's text.Any(char.IsWhiteSpace)).
function has_white(t) { return index(white_blanked(t), " ") > 0 }
# white_trimmed_start(t) -> t without its leading white space (the bridge's ^\s* and TrimStart).
function white_trimmed_start(t,    ch) {
    while ((ch = char_at(t, 1)) != "" && (ch in white)) t = substr(t, length(ch) + 1)
    return t
}
# white_trimmed_end(t) -> t without its trailing white space (the bridge's TrimEnd).
function white_trimmed_end(t,    ch) {
    while ((ch = char_before(t, length(t) + 1)) != "" && (ch in white)) t = substr(t, 1, length(t) - length(ch))
    return t
}
