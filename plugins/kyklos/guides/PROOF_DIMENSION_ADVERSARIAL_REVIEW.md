# Proof dimension: Adversarial Review

[← Back to the README](https://github.com/DogmaSolutions/Kyklos/blob/main/README.md) · [← The Proof Table](PROOF.md)

**Adversarial Review** is the last row of the [Proof Table](PROOF.md), and the only one every story kind carries. It
records that an independent reviewer tried to break the change (see [Adversarial reviews](ADVERSARIAL_REVIEW.md) for how
the reviewer works) and that the review on record is the real one: the report was signed by the
[Kyklos Bridge](COMPONENTS.md) with a key the agent never sees, it is posted on the story, it is the review the proof
presents, and, for code that coverage measures, it is newer than the last change of that code. The agent can never mark
this row NOT_PERTINENT.

## What it checks

- **A review ran.** A fresh reviewer (a new agent, preferably on a different model than the author's, given the
  specification and the system, not the author's notes) attacked the change: correctness, mismatches with the
  requirements, conflicts with neighbouring features, tests that cannot fail, duplication, documentation drift,
  performance and security, plus the callers of what changed, other stories that touched the same files, the real
  behaviour of external systems and behaviour under load. It wrote at least one new test meant to break the change.
- **Its report follows the template**, so every review has the same structure: a summary with the counts, the
  mechanisms considered (per changed check, the platform mechanism looked for and the verdict), the findings
  (each `F<n>` classified *blocker*, *major* or *minor*, with its location and fix), hygiene items, the new adversarial
  tests (each *expected to FAIL* when it reproduces a finding, or *expected to PASS*), and optionally what was checked
  without a finding.
- **No risk item is left unchecked.** A declared risk item the newest review lists as not checked, which no earlier
  verified round covered and the spec does not mark `(real environment: <where>)`, keeps the row open by name; the close
  refuses with `review-unchecked-risk`. Past four review rounds the row ends with a warning and the findings per round
  (the verdict does not change).
- **No finding is left open.** Every finding, minor included, is fixed or rebutted with evidence, and the next round reviews it, for at most
  **3 rounds**; whatever remains is put to a person, never silently dropped.
- **The review on record is authentic and current**: signed by the [Bridge](COMPONENTS.md#kyklos-bridge) over exactly the posted report, and (for code
  that coverage measures) newer than the last change of that code the remote received.

**Supported languages.** The review reads the diff whatever its programming language, and the signed token covers any file.
"Code that coverage measures" means C# and bash; the reviewer's breaking test runs through the Bridge for C# on .NET, in the
agent's container for bash, and with the project's own tools for any other language. See
[Supported languages and tools](SUPPORT_MATRIX.md).

## How it is checked

### Minting, posting and verifying the review token

```mermaid
---
config:
  htmlLabels: false
  themeCSS: ".edgeLabel rect { opacity: 1 }"
---
sequenceDiagram
    participant R as Reviewer agent (container)
    participant B as Kyklos Bridge (host, holds the key)
    participant T as Issue tracker (the story)
    R->>B: advreview_mint(story, report)
    B->>B: refuse if no story number,<br/>empty, over 512 KB,<br/>off-template, or no signing key
    B->>T: read the story's spec and notes
    B->>B: review gate: refuse a clean claim<br/>with open items, a round without<br/>its class matrix or repeat design note
    B->>B: body = "advreview:" + story +<br/>":" + SHA-256(report)<br/>token = HMAC-SHA256(key, body)
    B->>B: keep body and token for the story<br/>(Bridge state folder, per project)
    B-->>R: token (64 hex characters)
    R->>B: advreview_post(story,<br/>report, token)
    B->>B: refuse a malformed token, an<br/>off-template report,<br/>a line that would run a tracker<br/>quick action, a non-story
    B->>T: note "Adversarial review (round N)"<br/>with a hidden marker<br/>and the token line
    B-->>R: note link
    Note over R,T: proof_draft fills the row: Report<br/>= note link, Token = token
    B->>B: story_close: recompute HMAC<br/>over the kept body,<br/>compare with the row's<br/>token in constant time
    B->>T: read the review note's server time,<br/>compare with when the<br/>remote received the code
```

In words:

1. **Minting (`advreview_mint`).** The reviewer hands the [Bridge](COMPONENTS.md#kyklos-bridge) the story's project (`project`, its id or path), the story number and the report text. The Bridge refuses
   a request without a story number, an empty report, a report over 512 KB, and a report that breaks the template (naming
   the line, and showing the template). A Bridge that serves several projects refuses a request that names no project
   (`PROJECT-REQUIRED`, listing them) and one for a project it does not serve (`PROJECT-NOT-SERVED`); the review verbs
   below follow the same rule. It refuses too when it has no signing key: it never answers with a hash anyone
   could compute. It then asks the **review gate**, which reads the story's spec and notes and refuses a report with no
   finding that leaves a spec item on a `Not checked` line (unless the spec marks it `(real environment: <where>)` or an
   previous round, the only one that still verifies, covered it), a round 2 or later without the author's class matrix after the previous round,
   and a round after a repeat in the same mechanism without its design note and design review (see
   [the review gate](ADVERSARIAL_REVIEW.md#the-review-gate-what-a-round-needs-before-it-is-signed)); a story it cannot
   read, or a Bridge without a story stack, gets no token. Otherwise it computes the **bound body** `advreview:<project>/<story>:<SHA-256 of the report>` (with the project's numeric id) and the **token**,
   the HMAC-SHA256 of that body under the [proof signing key](PROOF_DIMENSION_TEST_DISCIPLINE.md#signatures-the-key-and-when-they-are-checked), through the same proof script the other tokens use, so the
   format lives in one place. It keeps the body and the token for the story in its own state folder, per project, and
   answers with the token: 64 lowercase hexadecimal characters.
2. **Posting (`advreview_post`).** The reviewer posts the same report with the token through the Bridge. The Bridge
   refuses a token that is not 64 hex characters, an empty or oversized report, an off-template report, an issue that is
   not a story, and any line of the reviewer's text that the issue tracker would execute as a quick action (a line starting
   with a slash command), naming the line so the reviewer can fix it. It posts one note headed
   `Adversarial review (round N)`, where N is counted from the story's earlier review notes, carrying a hidden marker
   (`<!-- kyklos:adversarial-review story=<id> round=N -->`) and the token line. Each round is its own note, so the history
   of the review loop stays on the story.
3. **Drafting.** [`proof_draft`](PROOF_DIMENSION_COMPLETENESS.md#how-it-is-checked) finds the newest review note on the story, asks the Bridge to check its token, and fills the
   row with two metrics: `Report` (the note's link) and `Token` (the token). If the newest token does not verify, the row
   stays open: *"the newest review note's token does not verify; run the review again"*.
4. **Checking (`advreview_check`, and the close).** The Bridge recomputes the HMAC over the body it kept for the story and
   compares it with the presented token in constant time. Answers: `authentic`; `unauthentic: <why>` or `no-token: <why>`,
   each naming the reason and the next step (a token that is not shaped like one, a newer review that replaced it, a key
   that is neither the current nor the previous one, no review of the story in this Bridge's store, a review left in the
   store used before the products were renamed, or one carried to another project); or `unavailable: <why>`. Called without a token, it checks the newest token it minted for the
   story and says so in the answer, which therefore never equals the bare `authentic` the close accepts for a presented
   token.

**Where the key comes from.** The same proof signing key as every other Kyklos token. By default
(`KYKLOS_PROOF_KEY_SOURCE=host`) it is created by the [Kyklos Launcher](COMPONENTS.md) on first launch (32 random bytes)
and kept in the host's credential store under the name `KYKLOS_PROOF_HMAC_KEY`; with `KYKLOS_PROOF_KEY_SOURCE=secrets-manager`
the Bridge reads it from a shared secrets manager entry (`KYKLOS_PROOF_KEY_SECRET_NAME`), so a review minted on one
workstation verifies on another. The key used before the last change stays valid as the previous key. Either way it is
handed only to the Bridge process, never to the container and never to the builds and tests the Bridge runs. The agent and the reviewer can read the report and the token, but cannot compute a token for another report.
See [Secrets](SECRETS.md) and [Test Discipline](PROOF_DIMENSION_TEST_DISCIPLINE.md#signatures-the-key-and-when-they-are-checked).

**What the signature protects.** A token binds one story to one exact report. Editing the report after minting changes
its SHA-256, so the edited text no longer matches; a token copied from another story names the other story; a hand-typed
64-character value does not verify. Each new mint replaces the body the Bridge keeps for the story, so only the newest
review can be presented: a story cannot close on an older, kinder round.

### What the close applies to this row

```mermaid
---
config:
  htmlLabels: false
  themeCSS: ".edgeLabel rect { opacity: 1 }"
---
flowchart TD
    C["story_close"] --> N{"Row NOT_PERTINENT?"}
    N -- yes --> X1["Refused: can NEVER be NOT_PERTINENT"]
    N -- no --> P{"Row PROVEN with a Report link (URL)<br/>and a Token metric?"}
    P -- no --> X2["Refused: populate it via<br/>the review skill"]
    P -- yes --> V{"Bridge: token authentic<br/>for this story?"}
    V -- no --> X3["Refused: the token does not verify<br/>re-run the review"]
    V -- yes --> K{"Story kind measured by coverage?<br/>(development)"}
    K -- no --> OK["Row holds"]
    K -- yes --> F{"Review note newer than<br/>every story commit<br/>changing covered code, as<br/>the remote received it,<br/>contained in the reviewed<br/>head, or only adding tests<br/>the review asked to keep?"}
    F -- no --> X4["Refused: fresh-review<br/>review the finished work again"]
    F -- yes --> OK
```

- **Never NOT_PERTINENT.** A NOT_PERTINENT row is refused, for every kind.
- **The two metrics.** A PROVEN row needs a `Report` metric linking the review note (a URL) and a `Token` metric (a
  64-character hexadecimal value). The [Bridge](COMPONENTS.md#kyklos-bridge) reads the token from the row exactly as it renders.
- **Authentic.** The Bridge's answer for that token must be exactly `authentic`.
- **Fresh** ([rule 4 of the workflow](WORKFLOW.md#rule-4-the-review-saw-the-finished-code)). For a development story whose
  change touches code that coverage measures (C#, or shell scripts in the folders shell coverage reads), the review is dated
  by the first note that carries the presented token, and each commit of the story by when the remote received it, read
  from the merge request that carried it. Both are times the server records; neither is a commit date the author writes.
  A fix pushed after the review needs a new review before the close. A code commit that reached the trunk without a merge
  request has no such time, and the close refuses it. One exception covers work reviewed before it was pushed: when the
  review report names the commit it reviewed (`Reviewed head: ` followed by the full 40-character commit id in
  backticks, on a line of its own and written once; a report that writes it inside a sentence is refused at signing;
  the token signs the report), that commit is a commit
  of a merge request of the story's own branch, and the remote answers that it contains a commit pushed after the review,
  that commit counts as reviewed. The squash commit of such a merge request counts as reviewed when the head contains the
  request's own head; a merge commit does not (it also brings the target side and any conflict resolutions, which the
  review never saw). A commit on top of the reviewed head is still late, and an answer the remote cannot give refuses.
  A review without the line keeps the time rule. A line that starts with the label but goes on in words (prose about the
  head inside a finding) is not a head line.
- **A review of the merged result.** Once a merge request of the story's own branch has merged, the review may name a
  trunk commit as its reviewed head: a commit the trunk holds that contains the commit where that merge request landed
  (its merge or squash commit, or its own head when it merged by fast-forward). Only a merge request whose source branch
  names the story counts, and it is looked for among the newest 500 merged into that trunk: work that reached the trunk
  through another branch (a hotfix branch, say) or that merged before those 500 gets no such cover. Such a review saw the story's change together with the trunk it merged into, which is
  the result the policy asks to prove, and no merge request head can show it. It counts as a review of the delivered
  work it contains, and the items its report names as checked keep that cover when the proof draft runs again. A trunk
  commit from before that merge, or one that does not contain the delivered work, vouches for nothing; when the remote
  cannot tell, the review lends no cover until it can.
- **The tests the review asked to keep** need no new review. A report that names its reviewed head lists the reviewer's new
  tests under `### New adversarial tests`. A later commit that only adds tests of that list counts as reviewed when all of
  this holds:
  - every file the commit changes is a C# file in a test folder (`test`, `tests`, or a folder whose name ends in `Test` or
    `Tests`), and none is moved or deleted;
  - the commit removes no line, and a file that was there before is the same as before once the added tests are taken out
    (each from its attributes to the end of its body); only a `using` directive or a blank line may be added elsewhere;
  - every test it adds is on the list, and it adds at least one;
  - no added line holds a word that can switch a test off (`Ignore`, `Skip`, `Explicit`, `Inconclusive` and their forms) or a
    preprocessor condition (`#if`), and every test that was in the file still runs.

  Everything else needs a new review as before: a commit that changes an existing test (a kept one too), one that also
  touches any other file, a shell or Pester test (their test names cannot be read), and a diff that GitLab leaves out or
  that cannot be read whole. The refusal says which of these it was.

  **What this does not check:** the Bridge compares the names of the test methods, not their class or content, because a
  reviewer often writes the test in a class of their own. It does not compare the added test with what the reviewer had in
  mind, and it does not judge a new helper file; a helper method added to an existing file needs a new review. A weak test under a listed
  name passes here; the next review, or a person, has to notice it.
- **Where the check runs.** In the Bridge, at [`proof_set`](PROOF_DIMENSION_COMPLETENESS.md#how-it-is-checked), when the agent ends its turn after a close, and at
  [`story_close`](WORKFLOW.md#how-the-close-checks-the-rules). The check acts on the story's own repository and project; a story in a project the Bridge does not serve
  is refused (`PROJECT-NOT-SERVED`).

**What a failure causes.** The close is refused with the reason, and the review runs again: a new round, a new note, a new
token. A token that fails because the Bridge has no key, or is unreachable, is reported as `unavailable`, never as a pass.
No person is needed, except when findings remain after the third round: then a person decides whether to allow
more rounds or to accept the residual risk, and that decision is recorded.

**An optional hardening.** With the Bridge setting `Agile:Proof:AdversarialAgentHardening=on` (off by default), the
Bridge's comment verbs refuse any note that begins with one of its reserved markers, so no one can post a note that looks
like a review note. See [The Proof Table](PROOF.md).

## Metrics enforced

| Metric | Rule |
|--------|------|
| `Report` | **required**: a link (URL) to the review note on the story |
| `Token` | **required**: the 64-character token the [Bridge](COMPONENTS.md#kyklos-bridge) minted for that report; it must verify |
| `Rounds` | how many review rounds ran (at most 3 before a person decides) |
| `Open findings (any severity)` | must be 0 at or above the story's Blocking Severity (default `Minor`: every finding; see [the owner's Proof Discipline](PROOF.md#the-owners-proof-discipline)) |
| `Below the blocking severity` | written by the draft: the newest review's open findings below the story's Blocking Severity, and its open hygiene items below `Hygiene`, which hold nothing and are listed so they are never hidden |
| one metric per specification item the review covers | the review covers the items its *Checked, no finding* section names (`R`, `AC`, `FAIL-`, `RA-`; for documentation, analysis and ops stories also use cases and failure modes), item by item: an item named in a finding or marked not checked is not covered, and a finding that names no item takes the cover from every item until a note settles it (moved to an open story, or accepted by the owner's tick; see [Completeness](PROOF_DIMENSION_COMPLETENESS.md#how-it-is-checked)) |

## Why it exists

The author is the worst judge of their own work, and an agent reviewing its own change mostly confirms what it already
believes. A second agent with no access to the author's reasoning, ideally a different model with different blind spots,
finds what the author cannot. But a review only counts if it is real: an agent under pressure to finish can write
"reviewed, no findings" in a row. The token makes that impossible: no review note signed by the [Bridge](COMPONENTS.md#kyklos-bridge), no PROVEN row.

**A realistic case.** The "Retry Export" story is ready; its tests pass. The reviewer's round 1 finds **F1, major**: the
wait between attempts ignores the cancellation token, so stopping the service during a wait leaves the export running for
up to 4 seconds; it adds the test `A_shutdown_during_a_wait_ends_the_export_at_once`, expected to fail. The author fixes
it and pushes. The close is now refused by the freshness check (*"code the tests measure changed after the [adversarial review](ADVERSARIAL_REVIEW.md)
the proof presents"*): the fix itself has not been reviewed. Only the story's own commits count: a merge of the trunk,
which brings other people's work, never makes a review stale. Round 2 reviews the pushed fix, finds nothing, and its token
goes into the row. Had the author instead edited round 1's report to read "no findings", its SHA-256 would no longer match
the body the Bridge kept, and the token would not verify.

## Practical examples

**PROVEN.**

| Quality Dimension | Verdict | Evidence | Metrics |
|---|---|---|---|
| Adversarial Review | ✅ PROVEN | Drafted by proof_draft: the newest adversarial review note on the story and its token, verified by the host. Round 1 found one major (the wait was not cancelled on shutdown), fixed; round 2 clean. | <kbd>Report:</kbd> link to the note "Adversarial review (round 2)"<br><kbd>Token:</kbd> `3f9c…` (64 hex characters)<br><kbd>Rounds:</kbd> 2<br><kbd>Open blockers or majors:</kbd> 0 |

**UNPROVEN, and what fixes it.**

| Quality Dimension | Verdict | Evidence | Metrics |
|---|---|---|---|
| Adversarial Review | ❌ UNPROVEN | OPEN (proof_draft): no adversarial review note is on the story; run the ssdlc-adversarial-review skill (a fresh reviewer, advreview_mint then advreview_post), then run proof_draft again. | – |

The fix is exactly what the reason says: start a fresh reviewer, let it mint and post its report, draft again.

**NOT_PERTINENT** is never accepted for this row, on any story kind.

## When it is not pertinent

Never. A documentation, analysis or ops story is reviewed too (its review is not held to the freshness timing, which only
concerns code that coverage measures). Only a person can waive the row: by unticking it in the story's
[Proof Discipline](PROOF.md#the-owners-proof-discipline) or with the [`proof-override`](WORKFLOW.md#the-owners-proof-override-label) label and its named cause; both are
recorded on the story. See [Overrides](WORKFLOW.md#overrides).

## Related pages

[Adversarial reviews](ADVERSARIAL_REVIEW.md), [The Proof Table](PROOF.md), [Test Discipline](PROOF_DIMENSION_TEST_DISCIPLINE.md),
[Completeness](PROOF_DIMENSION_COMPLETENESS.md), [The Kyklos workflow](WORKFLOW.md), [Secrets](SECRETS.md),
[Hooks and skills](HOOKS_AND_SKILLS.md), and [the README](https://github.com/DogmaSolutions/Kyklos/blob/main/README.md) for the full list.
