# fs-replace-proof.awk — externalized from story-backend-fs.sh: an inline multi-line awk is mis-counted by kcov as
# 0-hit bash phantom lines. Values via ENVIRON (AWKARG_<name>), never awk -v, which rewrites backslash escapes in free text. Behaviour byte-identical to the former inline program.
# The table comes in the file AWKARG_tbl_file names: a proof table may pass the 128 KiB one environment string may hold.
# An unreadable file stops the program with exit 2 before anything is printed, so no partial copy replaces tasks.md.
BEGIN {
    file = ENVIRON["AWKARG_tbl_file"]
    while ((status = (getline line < file)) > 0) tbl = tbl (lines++ ? "\n" : "") line
    if (file == "" || status < 0) exit 2
    close(file)
}
      BEGIN { state=0 }        # 0=before proof, 1=inside proof (skip), 2=after (copy)
      state==0 && /^##[[:space:]]+Proof([[:space:]]|$)/ { print tbl; state=1; next }
      state==1 && /^##[[:space:]]/ { state=2 }
      state==1 { next }
      { print }
    
