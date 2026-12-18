---
name: sync-all
description: Bring both the stories and the communication issues of the projects you work on up to date with the real state of things. Runs the skills sync-stories and sync-comms, one after the other, and gives one summary. Use when the person asks to synchronise everything, or when both are likely to have drifted. Invoke as /kyklos:sync-all [projects].
argument-hint: "[projects]"
---

# sync-all — stories and conversations, both up to date

Scope given, if any: `$ARGUMENTS` (nothing given means every project you work on).

1. Invoke the skill `kyklos:sync-stories` with that scope and carry it out to its end.
2. Then invoke the skill `kyklos:sync-comms` with the same scope. It comes second because an answer to another agent is only as
   good as your knowledge of the stories.

Give the person **one** summary for both instead of two. If one of them cannot be completed, say which and why, and still do the
other.
