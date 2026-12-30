---
name: sync-stories
description: Compare every open story of the projects you work on with the real state of the code, work still on branches and with helpers included, and bring the stories up to date. Corrects the description, the spec items, the tasks and the status and phase labels, asks the person to untick items that no longer apply, and leaves a dated note on every story checked. Use when the person asks whether the stories or their requirements are still up to date, or when you have reason to think they drifted (a long pause, a large change that replaced earlier work). Invoke as /kyklos:sync-stories [projects or stories].
argument-hint: "[projects or stories]"
---

# sync-stories — the stories say what is true today

Scope given, if any: `$ARGUMENTS`
**Nothing given means every open story of every project you work on,** parked and blocked ones included.

A story that describes yesterday's code sends the next reader the wrong way: work is done twice, or a proof is built for
something that no longer exists. The purpose is that **each story matches what the code really does and what is really left.**

**Follow the intention below as closely as you can; how you carry it out is yours,** by the rules and checks of your project.

## Check each story

1. **Read all of it:** the description, every spec item (requirements, use cases, failure modes, fail-open and fail-hard,
   poka-yoke, enforcement, anti-circumvention, acceptance criteria, risk assessment), the tasks, the status and phase labels,
   the branch field, and the newest notes.
2. **Read the code it speaks of:** the trunk, the open branches and merge requests, and what your helpers are writing now; ask a
   helper about work it has not committed. **Judge from the code and its tests,** never from the story's own words, a
   commit title or memory.
3. **Decide for each item:** still true; built, or not yet; replaced by something else (name it); no longer applicable; or moved
   to another story. Open that story and see that it really holds the item.

## Bring it up to date

- **Correct what is wrong** through the story tool: texts, tasks, status, phase, branch. Mark a task as done only when you saw
  the result. Where an item's wording is outdated, keep the original words and add a dated remark at the end of its line.
- **Read the description again right before you write it,** and keep a copy of the old text: someone else may have changed it.
- **Never delete or untick a spec item yourself once the story is past Design.** When one no longer applies, ask the person on
  the story to untick it: one ask per story with all its items, why each no longer applies, and what happens if it stays,
  with exactly one answer box `- [ ] Set aside <ids>` naming every item, for the owner to tick.
  Such an ask blocks the story, so when other work on it can go on, finish that first and name the items in your note.
- **Never make a story look better than it is.** Something promised and not built stays open and is named. Work you find
  missing is recorded, not started here.
- **A story a helper or another agent is working on is theirs to change:** give them what you found.

## Leave a note on every story you checked

Also when nothing changed. Keep it short, and start it with `Story sync <date>:` followed by **up to date** or by what you
changed. Then say what you compared it with, what is left, and what could not be checked. If the round is interrupted, these notes
show where to go on; do not check the same story twice in one round.

## The round

Take the stories in the order work is chosen. With many of them, share them out among the helpers you may have, each story to
one helper. A project you cannot read is reported, never counted as up to date.

At the end tell the person, in a few sentences and one table: how many stories were checked, which changed and how, which wait for
their untick (with links), and which could not be checked. Then go on with your work.
