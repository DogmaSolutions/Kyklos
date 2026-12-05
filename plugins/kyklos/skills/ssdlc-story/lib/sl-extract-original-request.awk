# sl-extract-original-request.awk — externalized from story-lib.sh: an inline multi-line awk is mis-counted by kcov as 0-hit
# bash phantom lines.
# Returns ONLY the FIRST `## Original request` section: once grabbing, ANY subsequent `## ` heading ends
# it — INCLUDING a second `## Original request` (a doubly-damaged body). The old form re-triggered its own start
# rule on the second heading and grabbed both, so a damaged body's canonical-extraction itself carried the dup.
# A heading inside fenced code is a sample, not a section, as the bridge's StoryBodyLayout.OriginalRequest reads it: the
# fence rule is sl-fence.awk's, loaded first with its characters
# (awk -v boundary=<request-path-boundary.txt> -f sl-chars.awk -f sl-fence.awk -f sl-extract-original-request.awk).
    fence != ""                       { if (fence_closes($0, fence)) fence = ""; if (grab) print; next }
    (fence = fence_opener($0)) != ""  { if (grab) print; next }
    grab && /^##[[:space:]]/          { exit }      # any next section (incl. a 2nd Original request) ends the block
    /^##[[:space:]]+Original request/ { grab=1; print; next }
    grab                             { print }
