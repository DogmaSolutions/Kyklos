# sl-section-text.awk -- the content lines of the sections whose heading (level 1 to 3, up to three spaces before the
# hashes) starts with one of the words in -v keys="<key>|<key>..."; a key and a heading are compared by their letters and
# digits only, in lower case, as the bridge's StorySpecCompleteness.Section compares them. A section runs to the next
# heading of the same or a higher level. Used by the request check of `story structure`.
# It reads only what a reader sees, as the bridge's StorySpecMarkdown.Read does: fenced code is dropped and HTML comments
# are removed (sl-rendered.awk, on the fence rule of sl-fence.awk), so a heading or a path inside either is not read:
# awk -v boundary=<request-path-boundary.txt> -f sl-chars.awk -f sl-fence.awk -f sl-rendered.awk -f sl-section-text.awk.
# Kept in a file: an inline multi-line awk is mis-counted by kcov as 0-hit bash phantom lines.
function key(t) { t = tolower(t); gsub(/[^a-z0-9]/, "", t); return t }
BEGIN { nk = split(keys, k, "|"); for (i = 1; i <= nk; i++) k[i] = key(k[i]) }
{
    if (!rendered($0)) next
    line = visible
    if (match(line, /^ ? ? ?#+([ \t]|$)/)) {
        h = substr(line, RSTART, RLENGTH); gsub(/[^#]/, "", h); lvl = length(h)
        if (lvl <= 3) {
            title = key(substr(line, RSTART + RLENGTH))
            hit = 0
            for (i = 1; i <= nk; i++) if (k[i] != "" && index(title, k[i]) == 1) hit = 1
            if (hit) { level = lvl; next }
            if (level > 0 && lvl <= level) level = 0
        }
    }
    if (level > 0) print line
}
