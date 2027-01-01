# Adversarial reviews

[← Back to the README](https://github.com/DogmaSolutions/Kyklos/blob/main/README.md)

Before a story closes, a **fresh reviewer** attacks the change: a new agent, preferably running on **a different model** than the one that wrote the code, given the specification and the system, not
the author's notes. It looks for correctness errors, mismatches with the requirements, conflicts with neighbouring features, tests that cannot fail, duplication, bad practices, documentation drift,
performance defects and security holes. It also looks beyond the changed lines: every caller of what changed, other stories that touched the same files, the real behaviour of external systems (not
what a fake assumes), and behaviour under load. It writes at least one new test meant to break the change.

**Languages.** The reviewer reads the diff whatever its programming language, and the token that binds the review to the change covers any file. Its breaking test runs through the Bridge for C# on .NET, or in the agent's container for a bash suite; in another language it runs with the project's own tools, and Kyklos does not measure it. See [Supported languages and tools](SUPPORT_MATRIX.md).

**Where it sits:** in phases *(5) Deployment* and *(6) Review* of the [workflow diagram](WORKFLOW.md): after the tests and their [Test Discipline](PROOF_DIMENSION_TEST_DISCIPLINE.md) evidence, the documentation pass and the risk assessment. A review that is not a *clean bill* sends the work back to development (the red path in the diagram). The review is posted on the story with its token,
and the close verifies that token (see the [Proof Table](PROOF.md)): a story cannot close on a review that never ran, or on a report edited after it was signed.

**It must see the finished code:** for a development story whose change touches code that coverage measures, the review on record must be **newer than the moment the remote received the last
change to that code** (the time the merge request carrying it received it, recorded by the server). In practice the review runs on the change once it is pushed with its merge request, and a fix
pushed after the review needs a new review before the close (see [The Kyklos Workflow](WORKFLOW.md)). When the review names the head it reviewed (`Reviewed head:`), that head decides instead of the
clock, for every commit of the story's work: a commit pushed later that the head contains counts as reviewed, and a commit the remote received while the review was running, before its note, that the head
does not contain was never seen by the review, so the close names those commits and asks to have them reviewed (a short confirming review naming a head that contains them). Once the story's own branch has
merged, the head may also be a trunk commit that contains where that merge request landed: such a review of the merged
result covers the delivered work it contains (see [The Adversarial Review dimension](PROOF_DIMENSION_ADVERSARIAL_REVIEW.md)). A review that names no head
keeps the time rule; when whether the named head is the story's own work cannot be read, the close refuses until it can. Documentation, analysis and ops stories are not held to this timing, but still need their review.

**Loops:** each finding is classified *blocker*, *major*, *minor* or *hygiene*. Every finding must be fixed or rebutted with evidence, and the next round reviews it; a hygiene item is listed only, at the default Blocking Severity (a story whose owner set the `Blocking Severity` line of its [Proof Discipline](PROOF.md#the-owners-proof-discipline) to `Hygiene` holds its close on every open hygiene item too, until it is fixed or settled with a note). The loop ends when a review finds nothing relevant to
fix, or after **3 rounds**; whatever is left is listed for the people to decide, never silently dropped. If findings remain after the last round (any severity: each holds up the close until it is fixed or rebutted), the story cannot close on its own: a person can allow more review rounds, or accept the residual risks and let the workflow continue, and that decision is recorded. Each round is posted on the story as its own numbered note.

**Severity follows how a finding happens in practice.** The threat model is mistakes, not hostile agents. A *blocker* or *major* finding states, on an indented line `How it happens:`, a concrete way it is reached in normal use or through an ordinary mistake (a wrong input, a missed step, a busy machine, a restart). A case that needs deliberate forgery, a chain of several unlikely faults, or has no path anyone can describe is a *hygiene* item: it is listed, but at the default Blocking Severity it never removes the review's cover and never blocks (a story whose owner set the `Blocking Severity` line of its [Proof Discipline](PROOF.md#the-owners-proof-discipline) to `Hygiene` holds its close on every open hygiene item too). Every finding, *minor* included, holds up the close until it is fixed or rebutted, so *minor* is for a real gap of small impact, not for an improbable one. A real exposure and a check that fails open by accident still count in full.

**The author may push back.** A finding is a claim to verify, not an order. When the author can show with evidence that a finding is wrong or cannot happen, it writes a rebuttal instead of a fix, in its class matrix line (`- F<n> · class: <the class claimed> · sweep: rebuttal: <the evidence>`). The next fresh reviewer judges the rebuttal: when it holds, the finding is not repeated and its items regain their cover; when it does not, the finding stays and the reviewer says why.

A realistic review report (the format the [Bridge](COMPONENTS.md) accepts and signs):

```markdown
### Summary

2 findings (0 blocker, 1 major, 1 minor), 1 hygiene items, 2 new adversarial tests. The retry is
correct for the documented failures, but a shutdown during a wait leaves the export running for up
to 4 seconds. Verdict: findings

### Mechanisms considered

- `upload retry wait` — looked for: the runtime's cancellable delay; verdict: used
- `retry options reader` — looked for: the configuration binder's own validation; verdict: not available, the
  options are read from a command line the binder does not see

### Findings

- **F1** · major · `src/Export/UploadRetry.cs:31` — the wait between attempts ignores the
  cancellation token, so stopping the service during a wait does not stop the export. Fix: pass the
  token to the delay and treat cancellation as a final, non-retried outcome.
- **F2** · minor · `src/Export/RetryOptions.cs:12` — `MaxAttempts = 0` is accepted but means "never
  upload"; the documentation says it means "no retry". Fix: define 0 as one attempt, or reject it.

### Hygiene

- **H1** · `tests/Export/UploadRetryTests.cs:88` — the test sleeps 2 s; a fake clock would make it
  fast and deterministic.

### New adversarial tests

- **T1** · expected to FAIL · `A_shutdown_during_a_wait_ends_the_export_at_once` — locks F1.
- **T2** · expected to PASS · `A_server_error_after_the_last_attempt_is_reported_once`.
```

**Mechanisms considered** is required: for every check or behaviour the change adds or alters, the reviewer names the
platform mechanism that could do the job (an analyzer or compiler rule, the tool's own parser, the finished model, the
real interface) and the verdict: `used`, `not available` with why, or `hand-written kept` with why. A `hand-written kept`
verdict names, after `captured:`, the test that runs the hand-written reader over the real tool's captured output; the
Bridge refuses one without it, and a copied grammar or naming rule with no such test is a finding. A change with no
check writes the single line `- none — <why no check changed>`.

*Expected to FAIL* means the test reproduces a finding: it fails until the fix is made, and then keeps the fix from regressing (T1 above). *Expected to PASS* means it checks behaviour that must already work.

## The brief: where each round looks

Before a round, the agent asks the Bridge for the round's brief (`advreview_brief`) and hands it to the fresh reviewer
unchanged. The brief opens with the requester's own words: the story's *Original request (verbatim)* section, quoted, or
a line saying the story has none, so the reviewer reads the request before the spec. An analysis story without one has
no user story to judge against: its brief quotes the story's *Question (verbatim)* and *Stated premises* sections in
their place. Its first instruction is to check
that the spec keeps the request's question, scope, named sources of truth and stated premises, and that the deliverable
answers that question: a spec item or conclusion that reframes, narrows or contradicts the request is at least a major
finding, quoting the request's sentence. Then the brief lists the story's risk items, failure modes, use cases and data changes, each with the
evidence the Bridge recorded for it (a test that names it, a run on the host, a tool receipt). With none, a requirement,
acceptance criterion, fail marker or risk item reads "no recorded evidence: check it by reading or it stays open", while a
use case or failure mode reads "no recorded evidence: needs a test that names it (a review cannot cover it)", followed by
the story's changed test files that do not name it yet, since only a test covers those (a story with no tests, such as a
documentation story, lets the review cover every item). An item whose line carries `(real environment: <where>)` never asks
for a reading either: it needs its test and a passing run of it there, or the owner's check when the mark says `person`; then every earlier round, with its findings, the items it checked and left not
checked, its repeats in the same mechanism and the class matrix and design notes posted after it; then the whole change,
every file once in path order, so the review covers it evenly rather than the newest commit first; and the instructions:
probe every input class of every changed check, fill *Mechanisms considered*, report a copied grammar that has no test
over the real tool's output, and check that every earlier fix closed its whole class. Evidence the reviewer cannot
produce itself (host runs, database checks) is run by the agent before round 1. A risk item the newest review leaves on a
`Not checked` line, which no earlier verified round covered, keeps the [Adversarial Review row](PROOF_DIMENSION_ADVERSARIAL_REVIEW.md)
open and the close refuses, naming it.

## The review gate: what a round needs before it is signed

Before it signs a report, the Bridge reads the story (its spec and its notes) and refuses the token, naming the reason
and the next step, when:

- **An item stands on no label.** Every specification item named under *Checked, no finding* stands directly
  after `Checked:` or `Not checked:`, on the same line, with the explanation after a dash. Agents write review reports in English; should one be
  written in another language all the same, the two labels alone decide, so an unchecked item never counts as checked.
- **A clean claim leaves spec items open.** A report with no finding that lists a requirement, acceptance criterion,
  fail marker or risk item of the story on a `Not checked` line is refused, unless the spec marks that item
  `(real environment: <where>)` on the item's own line (`person` for a check only a person can make, or the environment
  its test must pass in: no review covers either; the mark counts only on the list entry that declares the item, never in
  prose) or an earlier verified round covered it and no later finding names it.
  Every earlier round whose token verifies can give that cover, so a round 3 clean claim can lean on round 1 as well as
  on round 2.
- **The previous round's fixes have no class matrix.** From round 2 on, the author must first post a note
  `Class matrix after review round <r>`: per finding of that round the class of the mistake and the sweep that covered
  its siblings, and per changed check each input class, the test that covers it and the run that made that test fail
  (a commit or host run id, or a mutation report link). Every finding of round `<r>` must appear, and every check its
  *Mechanisms considered* section named that the commits since its reviewed head changed: a check counts as changed
  when a line one of those commits added or removed, outside test folders, names it, and the refusal names that commit
  and line. Only the story's own code lines count: a comment does not, and neither does a line that a merge merely took over
  from the trunk. That also holds when the story's earlier work was merged and the next part started on a new branch from
  the trunk: the story's own commits count, those already on the trunk too, told by their `Refs:` footer, and other
  stories' commits do not. When either review report has no `Reviewed head:` line, the commits cannot be read in full, or
  a commit on the trunk cannot be told apart because it has no footer, every check the round named must appear. The note keeps the template's shape: each input class line names one test, `failed by:`
  holds only the id or link, a remark goes on an indented line under its line, and `### Fixes` holds only `F<n>` lines
  (or `- none`). The Bridge checks the shape when the note is posted with `story_note` and refuses a note that breaks
  it, naming every line to fix at once; the mint's refusal lists every such line too.
- **A finding repeats an earlier one in the same mechanism.** When a finding of the previous round points at the same
  file as an earlier round's finding and names the same spec item (or neither names one), the round's note says so on a
  `Repeat in mechanism:` line, and the next round needs a design note `Design note for the repeat in review round <r>`
  naming, per repeated finding, the authoritative source the redesign reads (the tool's own parser, the finished model,
  the real interface), and an independent design review of that note posted after it. The repeats are recomputed from
  the reports, never read from the line.
- **The story cannot be read.** A tracker that does not answer, a story with an empty spec, or a Bridge with no story
  stack, signs nothing.

The template check runs first, so a report off the template is refused without reading the tracker.

**A confirming round reads only the fix's diff.** The items the newest earlier round verified are carried forward while
its token verifies, so the review brief lists them (`Carried forward from round <n>`) with the diff to read, the commits
after that round's `Reviewed head:`. The confirming reviewer first verifies, item by item, that each finding of round `<n>` is
really fixed; writes the carried items as `Not checked: <ids> — round <n> checked them` and checks again any of them
the diff touches; reports a new finding only when it is a blocker or a major with a stated `How it happens:`; and writes
any new minor or hygiene observation as free text in one optional `### Noted for later` section, which is not a finding
and does not count in the summary.

**A review loop is shown, never refused.** A slice of work is meant to need at most two review rounds: every gate is
green before the review, and after it only blocker and major findings with a practical path are fixed. From the third
round after the newest merge of the story's branch (every round of the story before its first merge), the posted review
note ends with a `Round warning:` line after its token line, the post answers it as `warning`, and the review brief opens
with it. Nothing is refused because of it.

**A story too large to read is not reviewed further.** A story that already holds 40 notes, or whose current slice
(counted as above) already holds 5 recorded review rounds, has grown past what an agent can read in full, so the Bridge
refuses to post another review round on it. Nothing is posted; the refusal names the counts and the limits, and the way
out: create a successor story titled after the old one with " - Residuals Split", copy the open items into it
unchanged, run `story_residuals_split` with the old and the new story (it unticks the items in the old story under the
Bridge's signed record, the only link between the two stories that the close, the proof draft and the Test Discipline
answer accept), then review and record the round there. The review brief opens with a `Story size:` line when the
next post would be refused, so no review is spent that cannot be recorded. The limits are the Bridge settings
`KYKLOS_BRIDGE_STORY_SIZE_MAX_NOTES` and `KYKLOS_BRIDGE_STORY_SIZE_MAX_ROUNDS`, set per project in the Launcher;
`KYKLOS_BRIDGE_STORY_SIZE_LIMIT=off` turns the limit off.

## How the review token is made and checked

A review only counts when the close can tell that it really ran, on this story, and that its report was not edited afterwards. That is the job of the **review token**, and the
[Adversarial Review](PROOF_DIMENSION_ADVERSARIAL_REVIEW.md) row of the [Proof Table](PROOF.md) presents it.

```mermaid
---
config:
  htmlLabels: false
  themeCSS: ".edgeLabel rect { opacity: 1 }"
---
sequenceDiagram
    participant Reviewer as Fresh reviewer
    participant Agent
    participant Bridge
    participant Tracker as Tracker, for example GitLab
    Reviewer->>Agent: report in the template above
    Agent->>Bridge: advreview_mint: project, story and report
    Bridge->>Bridge: checks the template line<br/>by line, refuses a<br/>quick-action line
    Bridge->>Tracker: reads the story's spec and notes
    Bridge->>Bridge: the review gate: open items on a<br/>clean claim, class matrix,<br/>repeat design note
    Bridge-->>Agent: token = HMAC-SHA256 of<br/>"advreview:project/story:SHA-256<br/>of the report", signing key
    Agent->>Bridge: advreview_post: project, story,<br/>report and token
    Bridge->>Tracker: posts the round note with the<br/>report and its token, as the<br/>Bridge's account
    Note over Tracker: the server records when<br/>the note was posted
    Agent->>Bridge: story close
    Bridge->>Tracker: reads the newest review<br/>note and the times the<br/>remote received the code
    Bridge->>Bridge: re-computes the token from the<br/>note's report and compares
    alt token matches, review newer than the last covered code, no open finding
        Bridge-->>Agent: the review gate passes
    else edited report, old review, or open findings
        Bridge-->>Agent: close refused, naming which
    end
```

- **Where things are.** The report is posted as a numbered note on the story (`Adversarial review (round N)`), by the [Bridge](COMPONENTS.md#kyklos-bridge)'s own account: the verb `advreview_mint` signs the report, and `advreview_post` posts it with its token; the [skill](HOOKS_AND_SKILLS.md#how-the-agent-knows-what-to-do-skills)
  `kyklos:ssdlc-adversarial-review` drives it. A note that only quotes the marker of a review note does not count.
- **Which project.** The review verbs take the story's project (`project`: its id or path) besides the story number. A Bridge that serves several projects refuses a call that names none
  (`PROJECT-REQUIRED`, listing the projects it serves), and a call for a project it does not serve (`PROJECT-NOT-SERVED`: that project's tokens are kept by the Bridge that serves it). Nothing is
  minted or checked under a project the call did not mean.
- **The secret.** The token is a keyed hash (HMAC-SHA256) under the [proof signing key](PROOF_DIMENSION_TEST_DISCIPLINE.md#signatures-the-key-and-when-they-are-checked). By default (`KYKLOS_PROOF_KEY_SOURCE=host`) the [`Kyklos Launcher`](COMPONENTS.md#kyklos-launcher) creates that key on first use and keeps it in the operating
  system's credential store; with `KYKLOS_PROOF_KEY_SOURCE=secrets-manager` the Bridge reads it from a shared secrets manager, so several workstations sign and verify with the same key (see
  [where the key comes from](SECRETS.md#the-proof-signing-key-where-it-comes-from)). Either way only the Bridge process holds it; the agent's container and the builds the Bridge runs never receive it. Without the key no token is
  made and none verifies.
- **How the signature is computed.** The Bridge hashes the report text with SHA-256 and signs the text `advreview:<project>/<story>:<that hash>`, where `<project>` is the project's numeric id.
  Changing one character of the report, or presenting the token on another story or another project, gives a different value. The computation lives in the plugin's proof script
  (`plugins/kyklos/hooks/lib/proof-tool-gate.sh`), which the Bridge runs, so the format exists in one place.
- **Every round stays verifiable.** The Bridge keeps the signed text of every round it minted for a story, so a newer round never makes an earlier round's token stop verifying: the draft
  reads the cover of every verified round together, and a narrow follow-up round does not take away what a fuller earlier round covered. A round whose token the Bridge cannot verify (minted by
  another Bridge, or before every round was kept) covers nothing, and the open row names that round and the Bridge's answer. One case is not kept: a review carried over from the
  older store layout, which named no project, verifies only until the next round is minted for that story (as before every round was kept).
- **The close is judged on the newest round.** Because every round's token verifies, a verifying token alone does not show that it is the latest review. The close and the proof check
  therefore also require that the token in the Adversarial Review row belongs to the story's newest review round (each round dated by the first note that carries its token). A row
  left on an earlier round is refused, naming the newer round and whether it lists findings: settle what that round lists, then let the draft cite the newest round's token.
- **When it is checked.** When the proof is written ([`proof_set`](PROOF_DIMENSION_COMPLETENESS.md#how-it-is-checked) and the proof check), at the close, and by the [Stop rule](HOOKS_AND_SKILLS.md#forced-productivity) that re-grades a story closed in the session. The close also checks the
  timing of rule 4 of [the workflow](WORKFLOW.md#rule-4-the-review-saw-the-finished-code): for a development story, the review must be newer than the moment the remote received the last change of
  the code coverage measures.
- **Free text is checked before it is posted.** A line of the report that would run a tracker command (on GitLab a *quick action*: a line starting with `/` and a letter, such as `/close`,
  outside a fenced code block) is refused, naming the line, because posting it would change the issue. Text the Bridge composes itself never starts a line that way.
- **What a failed check causes.** The close is refused and names the cause: no review on record, a report that no longer matches its token, a review older than the last pushed code, or open
  findings (of any severity, until each is fixed, rebutted or settled). The fix is a new review round (or the fix, then a review), not an edit of the note.
- **Impact on the user.** None while the loop converges. After the third round with findings still open, the story cannot close on its own: a person decides, either allowing more rounds
  or accepting the residual risk, and only the owner's [`proof-override` label](WORKFLOW.md#the-owners-proof-override-label), with a named cause, waives the row.

## Related pages

[The Proof Table](PROOF.md), [The Kyklos workflow](WORKFLOW.md), [Hooks and skills](HOOKS_AND_SKILLS.md), and [the README](https://github.com/DogmaSolutions/Kyklos/blob/main/README.md) for the full list.
