---
name: story-residuals-split
description: Move the unfinished part of a story (its residuals) into a new story, word for word, so the old story closes normally on what it delivered and the rest is done next. The bridge verb story_residuals_split unticks the moved items in the old story under a record only the bridge can sign, so the proof and the close stop asking for them without an override and without a tampering refusal. Use when the person asks to split a story, to move what is left of it elsewhere, or when a story grew too large to close in one go. Invoke as /kyklos:story-residuals-split <story>.
argument-hint: "<story: a link, #1234 or <project>#1234>"
---

# story-residuals-split — close what is done, move what is left

Story given: `$ARGUMENTS`
**Nothing given means: ask which story.** Never guess one.

A story that holds both finished and unfinished work cannot close until all of it is proven, and only the owner may
untick a spec item: an untick by the agent leaves the item required. This skill moves the unfinished items into a new
story with the bridge's help. The bridge is the one that unticks them, and it records the move, so the old story closes
normally and nothing is lost: the new story holds every moved line word for word and is worked once the old one has
closed.

**Follow the intention below as closely as you can; how you carry it out is yours,** by the rules and checks of your project.

## 1. Find the story

Resolve what was given to one story with your own tools: a GitLab link, `#1234` (the project you work in) or `<project>#1234` (a
project by its id). Read it (`story_get` or `story_read`), and check it is an open story. If it is not, say so and stop.

## 2. Choose the residuals

Read the story's spec and tasks, and the evidence it already has (`proof_draft` on its branch, the merged work, the
tests). Choose which items can move: requirements not yet met, use cases and failure modes without a test, acceptance
criteria not yet shown, tasks not done. It is your judgement, item by item, and it need not be all of them. Keep in the
old story what is done or nearly done, and whatever the delivered part needs to stand on its own. Never move a spec item
whose line is already unticked in the old story: the owner set it aside there, or it waits for the owner's answer, and
moving it would make it required again; the bridge refuses such a split and names the item. Open tasks do move: their
box means "not done". Keep the old story's own finishing tasks (its proof, its runs in the real environment, its close)
in the old story: the new story waits on the old one's close, so it could never do them. Say why for each item you move.

## 3. Create the new story

Create it with `story_new`:

- **Title:** the old story's short name (its title before the first colon), then the rest of a title, ending with
  ` - Residuals Split`. Example: `Big Story: does many things` becomes `Big Story - Residuals Split`.
- **Spec:** copy each moved line **word for word**, with its original identifier (`R5`, `UC3`, `FM2`, `AC4`, ...), into
  the same section of the new story; moved tasks go under `## Tasks`. The bridge compares the copy with the old story,
  and a line whose text differs refuses the whole split. Do not renumber, merge or reword the moved items. You may add
  what the new story needs on top (its user story, its risk register), under identifiers the old story does not use.
- Leave the dependency to the bridge: it blocks the new story on the old one.

## 4. Split

Call `story_residuals_split` with `old` = the old story and `new` = the new story (each as a number, `#N`, `P#N` or the
issue's link, and `project` as usual). The bridge:

1. reads the new story's items and tasks and checks each against the old story, word for word;
2. unticks those lines in the old story (a line with no box gets an unticked one), and records the split in a signed
   note on the old story, which is what makes the proof and the close set those items aside;
3. posts a note on the old story naming the new one, and a note on the new story naming the old one;
4. starts the new story if it was To-do and blocks it on the old one (`status::blocked-on-issue`); the block lifts when
   the old story closes.

The answer names the link of the signed record and of each note; give those links in your report. On a long story the
split can answer `pending` with a `jobId`: collect its answer with `get_job_result`, and do not call the split again
meanwhile (the same call only joins the running one).

A refusal changes nothing and says why: fix the copy or the title and call it again. An answer that names steps
**NOT done** (a note or the block could not be written) is completed by calling the verb again with the same stories.

## 5. Finish the old story

Go on with the old story as usual: its proof draft now shows the moved items as moved to the new story, and it closes
on what it delivered. The new story waits on it, then comes back as started work.

## Report to the person

Give the new story's link, the items moved and why, what stayed in the old story, and the bridge's answer.
