# sl-has-heading.awk -- exit 0 when the input holds a heading (level 1 to 3, up to three spaces before the hashes, white
# space after them) whose title starts with one of the words in -v keys="<key>|<key>..."; exit 1 otherwise. A key and a
# heading are compared by their letters and digits only, in lower case, as the bridge's StorySpecCompleteness.Section
# compares them, so "## Use cases" does not start with "Use cases to test" and "## Poka yoke" starts with "Poka-yoke".
# The input is the visible lines of a body (sl-visible-lines.awk). Used by story_body_is_analysis.
# Kept in a file: an inline multi-line awk is mis-counted by kcov as 0-hit bash phantom lines.
function key(t) { t = tolower(t); gsub(/[^a-z0-9]/, "", t); return t }
BEGIN { nk = split(keys, k, "|"); for (i = 1; i <= nk; i++) k[i] = key(k[i]); found = 0 }
match($0, /^ ? ? ?#+[ \t]+/) {
    h = substr($0, RSTART, RLENGTH); gsub(/[^#]/, "", h)
    if (length(h) > 3) next
    title = key(substr($0, RSTART + RLENGTH))
    for (i = 1; i <= nk; i++) if (k[i] != "" && index(title, k[i]) == 1) { found = 1; exit }
}
END { exit(found ? 0 : 1) }
