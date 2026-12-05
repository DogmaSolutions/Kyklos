# sl-strip-original-request.awk — the INVERSE of sl-extract-original-request.awk: print the input
# WITHOUT every `## Original request` section (heading through the line before the next `## ` or EOF): the same
# headings sl-extract-original-request.awk reads as the request, so no request line is ever read as part of the spec.
# Used by cmd_requirements to make the spec-write IDEMPOTENT on the tool-owned provenance section: an incoming
# duplicate in the authored spec file is dropped (the adoption-written canonical wins).
# A heading inside fenced code neither starts nor ends a section, as the bridge's StoryBodyLayout.WithoutOriginalRequest
# reads it: the fence rule is sl-fence.awk's, loaded first with its characters
# (awk -v boundary=<request-path-boundary.txt> -f sl-chars.awk -f sl-fence.awk -f sl-strip-original-request.awk).
fence != "" { if (fence_closes($0, fence)) fence = ""; if (skip != 1) print; next }
(fence = fence_opener($0)) != "" { if (skip != 1) print; next }
/^##[[:space:]]+Original request/ { skip=1; next }
/^##[[:space:]]/ { skip=0 }
skip != 1 { print }
