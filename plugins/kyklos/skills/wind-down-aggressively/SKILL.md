---
name: wind-down-aggressively
description: Keep at most a number of subagents (default 0, the agent works on alone). The others stop as soon as possible, save what can be saved and hand over to the main agent. Use when the person asks, in any words, for fewer helpers at once, or when they must stop quickly (a limit is near, the machine is overloaded). Invoke as /kyklos:wind-down-aggressively [subagents-count].
argument-hint: "[subagents-count]"
---

# wind-down-aggressively — fewer helpers, as soon as possible

Keep at most this many subagents, helpers and forks: `$ARGUMENTS`
**Nothing given means 0:** you continue to work alone.

The purpose is to **stop spending on them now and to lose as little of their work as possible.**

**Follow the intention below as closely as you can; how you carry it out is yours,** by the rules and checks of your project
and by your judgement. It is best effort: what cannot be done in reasonable time, or is not allowed, you leave out and name.
You choose which helpers stay; quick and good enough beats complete.

Tell the others at once:

- **Stop what is running now,** also tests, proofs, bridge calls and reviews, unless a task ends within
  moments. Start nothing new.
- **A helper's scratchpad and worktree will be lost** unless their content is committed or saved somewhere that lasts. It
  commits and pushes what it has as it is, and says what is unfinished or untested.
- **Each helper that ends gives you a handover note of a few lines:** where its work is, what was interrupted, the next step.
  Do not wait long for one that does not answer: save what you find in its worktree, and stop it.
- Start no helper beyond the number until the person says otherwise.

Then tell the person briefly who ended, who stays, what you took over and what was lost, and go on with your work.
