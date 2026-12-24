# gl-insert-metadata-bullet.awk — externalized from story-backend-gitlab.sh: an inline multi-line awk is mis-counted by kcov as
# 0-hit bash phantom lines. Values via ENVIRON (AWKARG_<name>), never awk -v, which rewrites backslash escapes in free text. A new bullet goes before the Proof Discipline section, the first `## ` section or a skeleton marker on a line of its own
# (is_skeleton_marker_line of sl-marker.awk, loaded first; the bridge's StoryMetadataHeader.Set): a header bullet that only
# quotes a marker keeps its place.
BEGIN { line = ENVIRON["AWKARG_line"] }
            !ins && /^# Proof Discipline[[:space:]]*$/ { print line; print ""; ins=1 }
            !ins && (/^##[[:space:]]/ || is_skeleton_marker_line($0)) { print line; ins=1 }
            { print }
            END { if (reader_stopped()) exit 2; if (!ins) print line }
