# sl-marker-line.awk -- whether a body carries a spec marker (awk -v marker='<!-- spec:analysis -->') as a line of its own,
# the bridge's StoryBodyTemplate.CarriesMarker: a marker line (is_marker_line of sl-marker.awk) outside fenced code
# (sl-fence.awk); both are loaded first. A marker quoted inside a sentence, in inline code or in a fenced
# sample marks nothing. Exits 0 when the marker line is there, 1 when it is not. Kept in a file: an inline multi-line
# awk is mis-counted by kcov as 0-hit bash phantom lines.

# A carriage return is dropped before the line is read, as the bridge drops it (StorySpecMarkdown.Read), so a CRLF body
# and a body with a stray carriage return read the same on both sides.
{
    gsub(/\r/, "")
    if (fence != "") { if (fence_closes($0, fence)) fence = ""; next }
    if ((fence = fence_opener($0)) != "") next
    if (is_marker_line($0, marker)) { found = 1; exit }
}

END { if (reader_stopped()) exit 2; exit found ? 0 : 1 }
