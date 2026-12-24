# sl-marker.awk -- the one rule for a spec marker standing as a line of its own, the bridge's
# StoryBodyTemplate.CarriesMarker read on one line: after at most three spaces, followed by nothing but white space. A
# marker quoted inside a sentence or in inline code marks nothing. Functions only: loaded after sl-chars.awk
# (white_trimmed_end) by every reader that asks whether a line is a marker (sl-marker-line.awk, sl-extract-header.awk,
# gl-insert-metadata-bullet.awk). The two skeleton markers come in as -v spec_marker=... -v analysis_marker=...
# (story-lib.sh's STORY_SPEC_MARKER and STORY_ANALYSIS_MARKER). Kept in a file: an inline multi-line awk is mis-counted
# by kcov as 0-hit bash phantom lines.

# Without the two markers no line could ever read as one, and a reader would run past the spec: it stops with exit 2
# (a broken install) instead. A reader with an END that answers asks reader_stopped() there, since an END runs after the exit
# and its own exit code or output would otherwise replace the stop.
BEGIN {
    if (spec_marker == "" || analysis_marker == "") {
        print "sl-marker.awk: spec_marker and analysis_marker are required (-v)" > "/dev/stderr"
        sl_marker_unset = 1
        exit 2
    }
}

# reader_stopped() -> 1 when a loaded rule file stopped the reader in BEGIN (the markers missing here, or the boundary
# file unreadable in sl-chars.awk), else 0. An END block exits 2 on it and prints nothing.
function reader_stopped() {
    return sl_marker_unset || chars_failed
}

# is_marker_line(line, marker) -> 1 when the line is <marker> on a line of its own, else 0. A carriage return is dropped
# first, as the bridge drops it, so a CRLF body reads the same on both sides.
function is_marker_line(line, marker,    t) {
    gsub(/\r/, "", line)
    t = white_trimmed_end(line)
    match(t, /^ */)
    return marker != "" && RLENGTH <= 3 && substr(t, RLENGTH + 1) == marker
}

# is_skeleton_marker_line(line) -> 1 when the line is one of the two skeleton markers on a line of its own (the bridge's
# StoryBodyTemplate.IsSkeletonMarkerLine), else 0.
function is_skeleton_marker_line(line) {
    return is_marker_line(line, spec_marker) || is_marker_line(line, analysis_marker)
}
