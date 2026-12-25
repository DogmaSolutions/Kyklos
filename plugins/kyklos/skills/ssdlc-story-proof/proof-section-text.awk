# Externalized from proof_section_text (inline multi-line awk = kcov phantom lines). Print the body of
# the markdown `## <prefix>...` section: start after the header whose text begins with `pre` (is exactly `pre` for "## Contract"), stop at the next `## `.
function opens(line) {
    if (pre != "## Contract") return index(line, pre) == 1
    sub(/[[:space:]]+$/, "", line)
    return line == pre
}
/^##[[:space:]]/ { if (inx) exit; if (opens($0)) { inx=1; next } }
inx { print }
