# sl-visible-lines.awk -- the lines of a body a reader sees, each without its HTML comments; fenced code is dropped. The
# rule is sl-rendered.awk's (the bridge's StorySpecMarkdown.Read):
# awk -v boundary=<request-path-boundary.txt> -f sl-chars.awk -f sl-fence.awk -f sl-rendered.awk -f sl-visible-lines.awk.
# Used where the story tool looks for a heading by a pattern (story_body_is_analysis), so a heading inside fenced code or a
# comment is not one. Kept in a file: an inline multi-line awk is mis-counted by kcov as 0-hit bash phantom lines.
rendered($0) { print visible }
