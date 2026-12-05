# sl-fence.awk -- the one fenced-code rule of the story tool's awk readers, loaded before each of them with a second -f
# (awk -f sl-fence.awk -f <reader>.awk). It reads fences as the bridge's FreeTextLines does (CommonMark, which GitLab
# follows), so the shell and the bridge never disagree on which lines are fenced code:
# - a fence opens after at most three spaces with three or more backticks or tildes; a backtick run followed by text that
#   holds another backtick ("```src/foo.cs``` is the file") is inline code and opens nothing;
# - a fence closes only with the same marker, at least as long as the opener, followed by nothing but spaces
#   ("``` trailing words" closes nothing).
# Trailing white space of a line is ignored, as the bridge's TrimEnd ignores it: every white-space character of the shared
# boundary file (white_trimmed_end of sl-chars.awk, loaded first: awk -v boundary=<file> -f sl-chars.awk -f sl-fence.awk
# ...), so a closer followed by a no-break space closes on both sides. Kept in a file: an inline multi-line awk is
# mis-counted by kcov as 0-hit bash phantom lines.

# fence_opener(line) -> the marker run the line opens (for example ``` or ~~~~), or "" when it opens no fence.
function fence_opener(line,    t, m) {
    t = white_trimmed_end(line)
    if (!match(t, /^ ? ? ?(`+|~+)/)) return ""
    m = substr(t, RSTART, RLENGTH); sub(/^ +/, "", m)
    if (length(m) < 3) return ""
    if (substr(m, 1, 1) == "`" && index(substr(t, RSTART + RLENGTH), "`") > 0) return ""
    return m
}

# fence_closes(line, fence) -> 1 when the line closes the fence whose opener run is <fence>, else 0.
function fence_closes(line, fence,    t, m) {
    t = white_trimmed_end(line)
    if (!match(t, /^ ? ? ?(`+|~+)/)) return 0
    m = substr(t, RSTART, RLENGTH); sub(/^ +/, "", m)
    return substr(m, 1, 1) == substr(fence, 1, 1) && length(m) >= length(fence) && substr(t, RSTART + RLENGTH) ~ /^ *$/
}
