# sl-rendered.awk -- the one "what a reader sees" rule of the story tool's awk readers of a spec, loaded after sl-fence.awk
# and before each reader (awk -v boundary=<file> -f sl-chars.awk -f sl-fence.awk -f sl-rendered.awk -f <reader>.awk). It
# reads a body as the bridge's
# StorySpecMarkdown.Read does: a fence line and every line inside a fence are dropped (a fence never opens inside an HTML
# comment), and HTML comments are removed, also across lines, so a heading or a path written only inside a comment is not
# read; an unclosed comment hides the rest of the text. Inline code can neither open nor close a comment: its angle
# brackets are blanked only to find the comments, and the visible text keeps them as written, so a placeholder such as
# `<n>` in code reads the same here as in the request. Kept in a file: an inline multi-line awk is mis-counted by kcov
# as 0-hit bash phantom lines.

# rendered(line) -> 1 when the line is visible, with its visible text (comments removed) in the global `visible`; 0 for a
# fence line or a line inside a fence. Carries the open fence in `fence` and the open comment in `in_comment`.
function rendered(line) {
    if (fence != "") { if (fence_closes(line, fence)) fence = ""; return 0 }
    if (!in_comment && (fence = fence_opener(line)) != "") return 0
    visible = without_comments(line)
    return 1
}

# without_comments(line) -> the line without its HTML comments, carrying an open comment over in `in_comment`. The
# comments are found in the text whose code brackets are blanked (same length, so its offsets are the line's), and the
# kept parts are cut from the line as written.
function without_comments(line,    text, out, at) {
    text = code_brackets_blanked(line); out = ""
    while (text != "") {
        if (in_comment) {
            at = index(text, "-->")
            if (at == 0) return out
            text = substr(text, at + 3); line = substr(line, at + 3); in_comment = 0
            continue
        }
        at = index(text, "<!--")
        if (at == 0) { out = out line; break }
        out = out substr(line, 1, at - 1); text = substr(text, at + 4); line = substr(line, at + 4); in_comment = 1
    }
    return out
}

# code_brackets_blanked(t) -> t with the < and > inside each inline code span replaced by spaces.
function code_brackets_blanked(t,    out, span) {
    out = ""
    while (match(t, /`[^`]*`/)) {
        span = substr(t, RSTART, RLENGTH); gsub(/[<>]/, " ", span)
        out = out substr(t, 1, RSTART - 1) span; t = substr(t, RSTART + RLENGTH)
    }
    return out t
}
