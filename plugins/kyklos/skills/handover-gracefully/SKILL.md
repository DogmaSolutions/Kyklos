---
name: handover-gracefully
description: The session stops as soon as it is convenient. Let running tasks finish, save what can be saved, collect the helpers' handover notes into one global note, then say when the session can stop. Use when the person says, in any words, that the session should end when convenient. Invoke as /kyklos:handover-gracefully.
---

# handover-gracefully — the session stops when it is convenient

This session will stop as soon as it is convenient for you and all your subagents, helpers and forks. The purpose is to
**waste neither work in flight nor AI credits.**

**Follow the intention below as closely as you can; how you carry it out is yours,** by the rules and checks of your project
and by your judgement. It is best effort: what cannot be done in reasonable time, or is not allowed, you leave out and name.
Do not spend more on the way out than it saves: no extra checks, no polishing, no long reports.

- **Let running tasks finish** (tests, proofs, bridge calls, adversarial and design reviews): interrupting them wastes
  what they already cost. Start nothing new after them.
- **Scratchpads and worktrees will be lost** unless their content is committed or saved somewhere that lasts. Commit and
  push the pending work of every branch, unfinished work included, and say what is unfinished. Put results that are not code on
  their story or in the repository.
- **Tell every helper to do the same,** then to give you a short handover note and end.
- **Write one global handover note** that covers your own work and all of theirs: what is done and where, what is not, what
  you learned, the next step. Put it where the next session will find it.
- **After the note, take no new work.** Stop your monitors and timers.

When a task keeps you waiting for long, tell the person which one. When everything is idle, tell them in a few sentences what was saved, where the note is and what could not be saved,
and end with: **Safe to stop.** What could be saved is saved, and nothing is running. May I consider this session closed?

If a hook sends you back to open work after that, do not take it: the person asked you to stop.

Additional instructions from the person, if any: $ARGUMENTS
