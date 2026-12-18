---
name: wind-down-gracefully
description: Keep at most a number of subagents (default 0, the agent works on alone). The others finish their current task, save their work and hand over to the main agent. Use when the person asks, in any words, for fewer helpers, or when your own work no longer needs them. Invoke as /kyklos:wind-down-gracefully [subagents-count].
argument-hint: "[subagents-count]"
---

# wind-down-gracefully — fewer helpers, without wasting what they are doing

Keep at most this many subagents, helpers and forks: `$ARGUMENTS`
**Nothing given means 0:** you continue to work alone.

The purpose is to **waste neither work in flight nor AI credits.**

**Follow the intention below as closely as you can; how you carry it out is yours,** by the rules and checks of your project
and by your judgement. It is best effort: what cannot be done in reasonable time, or is not allowed, you leave out and name.
You choose which helpers stay.

Tell the others:

- **Let running tasks finish** (tests, proofs, bridge calls, adversarial and design reviews): interrupting them wastes
  what they already cost. Start nothing new after them.
- **A helper's scratchpad and worktree will be lost** unless their content is committed or saved somewhere that lasts. It
  commits and pushes its pending work, unfinished work included, and says what is unfinished.
- **Each helper that ends gives you a short handover note:** what is done and where, what is not, what it learned, the next
  step.
- Start no helper beyond the number until the person says otherwise.

Then tell the person briefly who ended, who stays and what you took over, and go on with your work.
