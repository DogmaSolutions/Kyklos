---
name: ssdlc-adversarial-review
description: Run a MANDATORY, unfakeable adversarial self-review of the current story's work before its Proof Table is built and before it closes. Use before closing ANY story (the `ssdlc-story-proof` "Adversarial Review" dimension requires it), or whenever asked to adversarially review the work-so-far. Runs the review over the story diff, posts the findings as a GitLab comment, and mints a content-bound token that the close gate verifies — a review cannot be faked. If it finds anything, it drives a phase-enforced review+fix loop (bounded).
---

# ssdlc-adversarial-review — the mandatory pre-close self-review

The **doer** for the [`ssdlc-story-proof`] **Adversarial Review** dimension (which is only the *auditor*). Before a
story's Proof Table is built and before it may close, you MUST step back and adversarially review your own work — and
that review must be **unfakeable** (a token proves it ran) and **phase-enforced** (findings force a fix loop, no
skipping to close). The row is DEFAULT-ON and can NEVER be NOT_PERTINENT.

## The review — take a step back and try to break your own work

> Before we proceed further, take a step back, and make a full adversarial review of what we have done so far in this
> story. Focus on finding:
>
> - **Correctness issues** — logic errors, wrong results on real inputs, off-by-one, mishandled nulls/empties.
> - **Feature misalignments** — the implementation does not match what the story's requirements/AC actually asked for.
> - **Incongruences or conflicts with adjacent features** — a change that contradicts or breaks a sibling capability.
> - **Testing holes** — behaviour that no test can FAIL on; uncovered branches; a test that passes even when broken.
> - **Code duplications that should be refactored** — the same logic/constant re-implemented (semantic, not textual).
> - **Bad practices and bad smells** — fragile constructs, hidden coupling, magic values, silent failure paths.
> - **Missed opportunities in the application of good practices** — where a cleaner idiom / poka-yoke was available.
> - **Documentation misalignments** — docs/README/comments that no longer match the behaviour.
> - **Performance defects** — needless O(n²), repeated work, unbounded growth, per-item subprocess spawns.
> - **Obvious security vulnerabilities** — injection, missing validation, secret exposure, fail-open auth.

Start from the **story's actual diff** (what THIS story changed), then follow it into the system around it. Be
genuinely adversarial: for each changed unit ask "how do I break this?", not "does it look right?". Defects that
escape a review are usually outside the lines it read, so the review also covers:

- **Blast radius** — every caller and user of each changed function, endpoint, file format, setting or message, and
  every other story that changed the same files since this branch started (what would the combination break?).
- **Real external behaviour** — each assumption about a system the code talks to (GitLab, the operating system,
  Windows line endings and paths, a browser engine, a build tool, a runner under load) is checked against that
  system's real, captured behaviour, never against what the code's own fake assumes.
- **Conditions** — the target environment the spec names, a busy machine, stale or concurrent data, a restart in the
  middle.

**Check against the request, not only the spec.** When the story holds the requester's own words (an `## Original
request (verbatim)` section, or the issue text a person wrote), read them first and check two things before anything
else: that the spec keeps the request's question, scope, named sources of truth and stated premises, and that the
deliverable answers that question. A spec item or a conclusion that reframes, narrows or contradicts the request, or
that replaces a premise the requester states as fact with the author's own reading, is at least a **major** finding,
quoting the request's sentence. A spec that the deliverable meets is not enough when the spec itself drifted from the
request.

**Write the report for a person.** The owner reads the report, often without the code open. After the counts on the
summary's first line, add one or two plain sentences on what you reviewed and what you think of it. Write each finding so it is understood without
opening the file: what goes wrong, in which situation, what it would cost, and what the fix is, in full sentences; the
`file:line`, the class and the ids are references next to that explanation, never a replacement for it. Say what a
term or an abbreviation means the first time. The template's lines and tags stay exactly as they are; the words
inside them are for people (the policy's "Write for people" rule; nothing checks it).

**Every finding names its class, not only its instance.** A defect found once is usually one case of a mistake made
more than once. For each finding, name the class in general words (the kind of mistake, e.g. "a refused connect is
read as 'not open' after the caller cancelled", "a test depends on which drives the machine has"), then search the
story's diff AND the code around it for every other occurrence of that class, and list them in the finding: each
place found (`file:line`), or the places searched and that no other was found. The fix the finding asks for is the fix
of the class (one chokepoint where possible), never only the line that was reported. A review that reports one
instance and leaves its siblings for the next round is incomplete: it is why reviews take many rounds.

**Who reviews.** Wherever the Workflow below says "you", the review is run by a fresh reviewer (a new agent, preferably
on a different model than the author) given the spec and the system, not the author's notes. The fresh reviewer writes
the report and runs `advreview` itself (step 2), so the token and the comment come from the reviewer's run; the author
fixes the findings and requests a new review. **What it must produce:** when the diff has testable behaviour, at least
one NEW test that tries to break the change and is kept (whether it passes or exposes a defect); a review made of
reading alone is not complete. A diff with no testable behaviour (policy text, documentation) states why no test
applies in the report. A kept test committed on a reviewer branch with the story's `Refs:` trailer blocks the author's close (Trunk Reach)
until it is merged or cherry-picked onto the story branch, or the reviewer branch is deleted; a probe that is not meant
to be kept carries no `Refs:` naming the story, or its branch is deleted after the review.

## Workflow — the review+fix LOOP (phase-enforced, bounded)

0. **Draft the proof first.** Before the author asks for the final review, it runs `story proof <id> --draft` on the
   pushed branch (see [`ssdlc-story-proof`]). The draft names every use case, failure mode or other spec item that no
   test names yet; the author adds or tags those tests now, so they are part of the code this review reads. A use case
   is proved only by a test that names it: a run, a pipeline or a host record never replaces that test, and the
   reviewer does not accept one in its place.
1. **Get the brief, run the host evidence it names as missing, and hand it to the fresh reviewer unchanged.** The bridge
   verb `advreview_brief` (`project`, `id`) answers the brief for the next round: the risk items, failure modes, use cases
   and data changes first, each with the evidence the bridge recorded for it (a test, a host run, a tool receipt) or "no
   recorded evidence: check it by reading or it stays open"; every earlier round with its findings, the items it checked
   and left not checked, its repeats in the same mechanism and the class matrix and design notes posted after it; the
   whole story diff, every file once in path order; and the instructions. After a review round it also ends with the
   class matrix skeleton for that round: the note to post before the next round, with one line per finding and per
   check that round's `### Mechanisms considered` section named, where the author replaces each `<fill>` part (a line
   for a check the commits since that round's reviewed head did not change may be deleted: the gate does not ask for it). Before round 1, run the host tests, builds or
   database checks for the items the brief shows without evidence, so the reviewer, which cannot run them, gets their
   results. A risk item the newest review leaves not checked keeps the Adversarial Review row open, by name.
   **Run the review** over the story diff; write EVERY finding to a report file in the **review template** below (one
   finding per bullet, with its severity, file:line and why). The bridge refuses a report that does not follow it,
   before any token is minted, and its refusal names the line and repeats the template.
   ```
   ### Summary
   <n> findings (<b> blocker, <m> major, <k> minor), <h> hygiene items, <t> new adversarial tests. <free text>

   ### Mechanisms considered
   - `<check>` — looked for: <the platform mechanism that could do this job>; verdict: <used | not available, why | hand-written kept, why; captured: `<test name>`>
     (one bullet per changed check; `- none — <why no check changed>` for a diff that changes no check)

   ### Findings
   - **F1** · blocker · `path/to/file.cs:42` — what is wrong, why it matters; class: <the kind of mistake>; other
     occurrences: `path/a.cs:10`, `path/b.cs:7` (or: none, searched <where>); the fix for the whole class
   - **F2** · major · `path/to/file.sh:7` — ...
     (an indented line continues the bullet above)

   ### Hygiene
   - **H1** · `path/to/file.cs:10` — ...

   ### New adversarial tests
   - **T1** · expected to FAIL · `TestName` — what it locks

   ### Noted for later
   (optional, confirming round) a new minor or hygiene observation, free text, not a finding

   ### Checked, no finding
   (optional) what was checked and found sound
   Not checked: <ids> — why (optional, one line for what you did not check)
   ```
   - **`### Mechanisms considered` is required.** For every check or behaviour the diff changes, name the platform
     mechanism that could do the job (an analyzer or compiler rule, the tool's own parser, the finished model, the real
     interface) instead of hand-written code, and the verdict: `used`, `not available` with why, or `hand-written kept`
     with why. A `hand-written kept` verdict must name, after `captured:`, the backticked test that runs the reader over
     the real tool's captured output (how GitLab stores a note, a grammar, a naming rule); without it the bridge refuses
     the report, and a copied grammar or naming rule with no such test is a finding. A diff that changes no check writes
     the single line `- none — <why no check changed>`.
   - Name each spec item you checked (`R1`, `AC1`, `FAIL-HARD`, `RA-01`, ...) in `### Checked, no finding`: the review
     covers what it names, whatever words the line uses. On a documentation, analysis or ops story it also covers `UC1`
     and `FM1`; on a story with tests those stay proved by tests.
   - **The cover is decided item by item.** A finding takes the cover only from the items its own bullet (with its
     continuation lines) names: items the spec declares and the review may cover (`R`, `AC`, `FAIL-`, `RA-`; on a
     documentation, analysis or ops story every declared item); ids joined by a slash or a comma (`R1/AC2`) each count. An
     id inside a file name or path (`src/R1.cs`, `docs/AC2/x.md`), a use case on a
     story with tests, or an id the spec does not declare names nothing. A finding that names no such item cannot be
     tied to any, so it takes the cover from every item until a note on the story settles it. Name the items a finding
     is about, outside the location, so the rest keep their cover.
   - Anything you did not check goes under a `Not checked` label in `### Checked, no finding`: `Not checked: <ids> - why`
     (a colon, a dash or nothing after the label; an optional bullet, number, quote mark or emphasis before it), with
     the ids on the line, on the lines that follow, or in bullets under it; or a `Not checked` heading of any level
     with the ids under it. A label with no id on its line takes the next list or paragraph whole, blank lines
     included. Or put `(not checked)` next to the ids: every id in that bullet or paragraph loses its cover. A bullet
     (with its wrapped lines) or a paragraph (up to a blank line) that names an id and says `not checked`, `not
     examined|verified|tested|reviewed|covered`, `did not|didn't|haven't check|examine|verify|test|read|run|review`,
     `was/is/left unchecked`, `skipped`, `deferred`, `out of scope` or `out of time` loses it for every id in it, so
     keep such words out of units that name an id you did check. Other words ("never", "open", "missing") are ordinary prose and take nothing away. An item named in a
     `### Findings` bullet loses its cover too, even once that finding is settled.
   - **Severity:** `blocker` (must be fixed before the merge), `major` (a real defect or gap), `minor` (small, low
     impact). Findings are listed blocker first, then major, then minor, numbered F1, F2, ... in that order, so a
     search for `· blocker ·` finds every blocker.
   - **Severity follows how it happens in practice.** A `blocker` or `major` finding states, on an indented continuation line
     `How it happens: <the way>`, a concrete way it is reached in normal use or through an ordinary mistake (a wrong
     input, a missed step, a busy machine, a restart, a stale file), plausible for this project. The threat model is
     mistakes, not hostile agents. A case that needs deliberate forgery, a chain of several unlikely faults, or has no
     path you can describe is a `### Hygiene` item, which never removes cover and never blocks at the default Blocking
     Severity; every finding, `minor` included, holds up the close until it is fixed or rebutted, so `minor` is for a real gap of small impact, not
     for an improbable one. The owner may change that line per story with the `Blocking Severity` line of the Adversarial
     Review item of its Proof Discipline (`Blocker`, `Major`, `Minor` the default, or `Hygiene`; read it with
     `proof_discipline_get`): only an open finding at or above that value holds the close, a finding below it (and below `Hygiene`
     a hygiene item) is listed on the proof as below the blocking severity, and at `Hygiene` every hygiene item holds the close too. Grade the severity
     as it happens in practice whatever the value is: the value is the owner's, never a reason to grade a finding down.
     A real exposure and a check that fails open by accident still count in full. Report odd inputs and
     edge cases, but do not inflate them: a review whose findings cannot happen costs rounds and teaches nothing. A spec
     item that no check can realistically prove is a problem of the spec, reported as a `minor` finding naming the item.
   - **Judge the author's rebuttals.** The author may answer an earlier finding with a rebuttal in its class matrix note
     (step 3). Read each one against its evidence: when it holds, do not repeat the finding and name its items in
     `### Checked, no finding`; when it does not, repeat the finding and say why the rebuttal fails.
   - A list section with no item holds the single line `- none`; the counts in the summary's first line must equal
     the lines listed. A new test is `expected to PASS` when it already holds and is kept as a guard.
   - A line indented with spaces or a tab continues the bullet above it. A bold item number (`**F2**`) or a severity
     tag (`· blocker ·`) appears only in the leading tag of its own bullet: anywhere else (a continuation, the rest of
     the bullet line, a quote, another list form, a comment, fenced code, the Summary or Checked text) it is refused,
     so every item a search finds is counted. Name another item without bold (F2). A lone carriage return or a Unicode
     line or paragraph separator starts a new line. Code inside a list section is fenced and indented under its item;
     a heading is not allowed inside a list item, nor indented anywhere; in the Summary and Checked sections a fence is
     free text, and a `#` line inside a fence is not a heading. Item numbers start at 1 with no leading zero, and every
     backticked path or name holds visible text.
   - Do not add a title: the posted note gets its heading from the bridge, `Adversarial review (round N) — STORY-<id>`,
     with the round counted from the story's earlier review notes (also in the hidden marker
     `<!-- kyklos:adversarial-review story=<id> round=N -->`). A note counts when it starts with that marker and carries
     the review token line (CRLF line ends included), so a comment that quotes the marker does not. The round is a
     reading aid, not a lock: two reviews posted at the same moment, a deleted review note, or a comment that copies a
     whole review note's marker and token line can shift or repeat a number; the token is the proof.
   - The template is enforced by the bridge (at mint and at post). A bridge older than the template mints and posts any
     report, and the helper's fallback for a bridge without `advreview_post` posts it unchecked; follow the template
     anyway, so the note reads alike once the bridge is updated.
   - **Items the owner set aside are information only.** The brief lists, at the end of its section 1, the items whose
     box an owner account unticked. You may say one is not satisfied, as a `minor` finding that names only that item;
     never `blocker` or `major`. Such a finding never makes the round count as not clean and is never a reason for another
     round (the class matrix needs no fix for it), and a clean claim may leave such an item not checked. A finding that
     names any other item, or no item, counts as usual.
   - **No clean claim with open items.** A report with no finding is refused at mint while it leaves a spec item the
     review may cover (`R`, `AC`, `FAIL-`, `RA-`; every declared item on a story without tests) on a `Not checked` line,
     unless the spec marks that item `(real environment: person)` on the item's own list entry (a mark in prose counts
     for nothing; a check only a person can make) or an earlier verified review round covered it and no later finding
     names it. The bridge keeps only the newest signed report, so at mint only the PREVIOUS round verifies and can lend
     that cover. Check the item, report what is wrong as a finding, or mark it in the spec. The bridge reads the story's
     spec and notes for this; a story it cannot read or whose spec is empty, or a bridge without a story stack, mints no
     token (the refusal says why).
2. **Mint the token + post the report** — do NOT hand-craft either, and never hand the report text to the author or the
   coordinator to carry. The reviewer posts its own report with two bridge verbs that take the report text as a
   parameter, so no file is needed: `advreview_mint` (`project`, `story`, `report`) has the **KyklosBridge** mint the
   content-bound token with its host-only signing key, kept under the story's own project (a bridge serving several
   projects refuses a call without `project` with `PROJECT-REQUIRED`), then `advreview_post` (`iid`, `report`, `token`, `project`)
   posts the report **plus the token** as a GitLab comment on the story with the bridge's own token (so the container
   needs no GitLab token) and answers `{note_id, url}`; the comment's browser link is that `url`. The two values the
   Proof row needs are that `url` (Report) and the token. An unreachable or keyless bridge refuses the mint, and
   nothing is posted.
   The helper `advreview <story-id> <report-file>` (on PATH through the plugin's `bin/`; the script itself is
   `skills/ssdlc-adversarial-review/advreview`) makes the same two calls from a report file and prints
   `Report=<comment-url>` and `Token=<token>`; it is the fallback for a shell that cannot call the verbs (an older bridge
   without `advreview_post` makes it post with the container's token and say so on the direct-token fallback
   ledger). Its settings (the GitLab API, the token variable and the story's project) come from the environment, else from the
   workspace's `.claude/standards.env`; the story project falls back to `STORY_GITLAB_PROJECT`, so a repository that
   declares its story backend needs nothing more.
3. **If the report has findings** (anything relevant to fix):
   - the story goes back to Implementation (`story phase <id> Implementation --reason "<the findings>"`) — you may
     NOT skip phases.
   - **fix ALL the findings you do not rebut (below), each as a whole class.** For every such finding, search the code yourself for every
     occurrence of the class it names (the review's list is a start, not the limit), fix them all, preferably at one
     chokepoint, and add a test that would catch the class, not only the reported line. In the note that announces
     the fix, list per finding the occurrences found and fixed and where you searched. Only after they are fixed does
     the workflow resume — then go back to step 1 (a fresh review over the new diff). Each iteration posts its OWN
     comment.
   - **You may push back.** A finding is a claim to verify, not an order. When you can show, with evidence (code, a
     test, a captured run, the spec's own words), that a finding is wrong, cannot happen in practice, or asks for
     something the spec does not, do not "fix" it: write its class matrix line as `- F<n> · class: <the class claimed> ·
     sweep: rebuttal: <the evidence>`. The next fresh reviewer judges the rebuttal and drops the finding when it holds.
     Fixing an impossible finding adds code nobody needs and teaches the next review to ask for more.
   - **Post the class matrix before the next round.** From round 2 on, `advreview_mint` refuses the report until a note
     posted after the previous review (with `story_note`) holds the author's class matrix:
     ```
     Class matrix after review round <r>

     ### Fixes
     - F<n> · class: <the kind of mistake> · sweep: <where searched; siblings found and fixed>

     ### Input classes
     - `<check>` · <input class or boundary> · test `<test name>` · failed by: <commit id or host run id, 7 to 40 hex | mutation report link>
     ```
     `### Fixes` lists every finding of round `<r>` (or `- none`); `### Input classes` has at least one line per changed
     check, including every check round `<r>`'s `### Mechanisms considered` section named that the commits since its
     reviewed head changed (or `- none` when no check changed); an indented line continues the line above. A named check
     counts as changed when a line one of those commits added or removed, outside a `test` or `tests` folder, names it
     (the file it names, the last part of a dotted name, the word or the phrase); the refusal names the commit and the
     line behind each check it asks for. This needs a `Reviewed head:` line in both review reports: without it, or when
     the commits cannot be read in full, every check round `<r>` named is asked for, and the refusal says so. Reviewers
     therefore always write the `Reviewed head:` line. The newest such note counts; the refusal names the missing
     finding, check or malformed line and repeats the template.
   - **A repeat in the same mechanism is redesigned, not patched.** When a finding of round `<r>` is in the same file as
     a finding of an earlier round and names the same spec item (or neither names one), the posted note carries a line
     `Repeat in mechanism: F<n> repeats round <k> F<m> (`<path>`)` under its heading (for the reader; it is not part of
     the signed report). The next mint is refused until, after that review, the author posted a note whose first line is
     `Design note for the repeat in review round <r>`, with one bullet `- F<n> · Authoritative source: <the tool's own
     parser, the finished model or the real interface>` per repeated finding (other lines may explain the redesign),
     and an independent design review of it (`designreview_post`) was posted after that note. The repeats are
     recomputed from the reports themselves, so removing the line changes nothing.
   - **A confirming round reads only the fix's diff.** Any round after the first of a slice confirms the round before
     it. The review gate already carries the items the newest earlier round verified forward (its checked items no
     finding of it names, while its token verifies). `advreview_brief` lists them as `Carried forward from round <n>:
     <ids>` with the diff to read (the commits after that round's `Reviewed head:`). A confirming reviewer:
     1. first verifies, item by item, that each finding of round `<n>` is really fixed;
     2. reads only that diff, writes every other item as `Not checked: <ids> — round <n> checked them`, and checks again
        any carried item the diff touches;
     3. reports a new finding only when it is a blocker or a major with a stated `How it happens:`;
     4. writes any new minor or hygiene observation as free text (no item numbers, no severity tags) in one optional
        `### Noted for later` section, placed before `### Checked, no finding`. It is not a finding: it does not count in
        the summary and does not make the round unclean; the coordinator moves it to a later story.
   - **A loop is shown where it happens.** A slice is meant to need at most two review rounds: every gate is green
     before the review, and after it only blocker and major findings with a practical path are fixed. From the third
     round after the newest merge of the story's branch (every round of the story before its first merge), the posted
     review note ends with a `Round warning:` line after its token line, `advreview_post` answers it as `warning`, and
     `advreview_brief` opens with it. It is a warning only: nothing is refused because of it.
4. **The loop stops** only when a review finds **nothing relevant to fix**, OR after **3** iterations in this story.
   If the third iteration still has residual findings, STOP and surface the residual to the user — never silently
   close. Offer the user only options the close gate can read: one more review round (fix, then a fresh review); for
   a finding that names no spec item, settling it with a note (below); or the owner's `proof-override` label with a
   named cause. Never offer "accept the review with its findings", "cite a run instead" or any other choice no gate
   reads: the close refuses it after the user agreed.
   **Settling a finding** (only a finding that names no spec item needs it; one that names items keeps taking their
   cover). Post one note on the story whose first line is exactly one of:
   - `Finding F<n> of review round <r> moved to #<issue>` — the finding is now the work of that issue, which must be an
     OPEN issue of the story's own project, carrying the `story` label, and not the story itself; the draft reads the
     issue from the tracker. A target in another project (`group/project#45`) settles nothing.
   - `Finding F<n> of review round <r> accepted`, followed by the box `- [ ] accept this finding` — the owner accepts
     it by ticking the box. Only a tick by one of the owner accounts (`Agile:Acceptance:OwnerAccounts`) counts, read
     from GitLab's own record: the last editor of an edited note, the author only of a note never edited. An agent's
     tick, an edited note whose last editor GitLab does not name, or no owner account configured accepts nothing.
     Ask the owner for the tick as a tickable note, with the finding's text and why it is theirs. Write that note, and
     any answer to a review that asks the owner to decide, for a person who has not read the review: what the finding
     says in plain words, why it is the owner's call, and what each choice changes, before any id or file reference.
   - `Finding F<n> of review round <r> fixed in <commit>` (7 to 40 hexadecimal characters) — the finding was fixed by
     that commit. It settles only when a merge request of the story's own branch carries the commit, the commit came
     after that review (not contained in the head the review names, or, with no head named, received by the remote
     after the review note) and it changes the file of the finding's location (its `path:line`); the draft reads all of
     it from the tracker. It settles the finding's
     hold on the review's cover in the draft only: the close still needs the next review round for code changed after
     the review, which confirms the fix.
   Before moving a finding to an issue, ask the bridge's `fold_advice` verb with the finding's summary and files: when
   an open story already owns its class, fold it there with `story_fold` (it becomes that story's next requirement)
   and move the finding to that story, instead of opening a new one.
   A note for another round, for a finding the report does not list, or written before the review settles nothing.
   On a story whose Blocking Severity is `Hygiene`, a hygiene item is settled the same way with its own number
   (`Finding H<n> of review round <r> accepted`, `... moved to #<issue>`, `... fixed in <commit>`).
   **Name the head you reviewed.** Put one line ``Reviewed head: `<full 40-character commit id>` `` in the report (for
   example under the summary). The token signs the report, so the line proves the commit existed when the review was
   minted. At the close, a story commit the remote received after the review still counts as reviewed when that head is a
   commit of a merge request of the story's own branch and contains it; a commit on top of the head is still late. After
   the story merged, a review of its merged result counts the same way: the head may be a trunk commit that contains the
   commit where one of the story's merge requests landed (a trunk commit from before that merge vouches for nothing). Write
   the full id once: a short id or two head lines name no head, and the time-only rule applies, as for a report without
   the line.
   An optional reason may follow the line after a colon or a dash. Then run `proof_draft` again: an open row says why
   each settle note it did not take settles nothing.
5. **Fill the Proof row** from the FINAL (clean) run's helper output:
   `story proof <id> --set 'Adversarial Review=PROVEN|clean self-review, N iteration(s)|<kbd>Report:</kbd> <comment-url><br><kbd>Token:</kbd> <token><br>'`
   The close gate has the bridge re-verify the Token with its key (MCP tool `advreview_check`, under the story's
   project); a hand-typed Token, a token of another project's story, a missing Report link, an unreachable bridge or a
   bridge too old to key review tokens by project (`BRIDGE-TOO-OLD`) refuses the close.

## Why it can't be faked

The token is bound to the exact findings-report content and HMAC-signed with a key that only the bridge holds: the
container can neither compute it from the report nor check it, so both the mint and the close-time check go through
the bridge. A plain hash of the report (what a container could compute) never verifies. So the row is physically
un-fillable without a real skill run over a real report — the mistake (closing without a genuine adversarial review)
is made impossible, not merely requested.

## Design reviews — the reviewer posts its own report with `designreview_post`

A review of a written design (a story's description or spec, before any code) is a design review. It has no diff, no
token and no Proof row of its own; its report is a note on the story. The same rule holds as for a code review: **the
reviewer posts its own report, and the coordinator never carries the text.** What keeps a report unaltered is that
the author never handles it; the verb claims no detection (any agent holding the bridge can call it).

- The reviewer calls the bridge verb **`designreview_post`** (`iid`, `report`, `project`) with the report text. It posts
  the text exactly as sent (trimmed of leading and trailing whitespace only; the bridge adds nothing), mints no token and
  touches neither the code review note, its token nor its round count. It answers `{note_id, url}`.
- The report follows the design review shape (the bridge refuses anything else, naming the line and repeating the
  template): an optional first line `<!-- kyklos:design-review story=<n> round=<k> -->`, the heading
  `## Independent design review (round <k>) <any text>`, any preamble, `### Summary` (free text), `### Findings`
  (`- **F<n>** · <blocker|major|minor> · <location> — <text>`, or the single line `- none` for a clean round), optionally
  `### Hygiene`, `### New adversarial tests <any text>` (``- **T<n>** `<name>` — <text>``), optionally
  `### Checked, no finding` (what you did not check goes on a `Not checked: <ids> — why` line there, as in a code
  review).
- The round is the design review notes the bridge's account already posted on the story, plus one. A report whose marker
  or heading names another round is refused with `DESIGN-ROUND-MISMATCH`, naming the expected round: renumber the marker
  and the heading and post again. A refusal `DESIGN-OFF-TEMPLATE` names the offending line; an issue that is not a story is
  `NOT-A-STORY`.
- A line that starts, in its first column and outside fenced code, with a slash and a command GitLab recognises
  (`/close`, `/label`, `/assign`, ...) is refused as `DESIGN-OFF-TEMPLATE`, in a code review report too: GitLab runs
  such a line as a quick action and strips it from the note. Rewrite the line (never escape it); a slash line inside a
  fence, an indented one, or one starting with an unknown word such as a path (`/mnt/foo`) is fine.
- **VERB-UNAVAILABLE.** The verb missing from the reviewer's tool list, or any unknown-tool or no-such-tool answer, in
  particular the bridge's `unknown tool: designreview_post`, means "verb unavailable" (an older bridge, or a reviewer
  without the bridge). It is not a failure of the report: the reviewer **returns its report text** as its final answer,
  and the coordinator then posts it with the line "transcribed by the coordinator from the reviewer's returned text"
  under the heading. Any other refusal is the reviewer's to fix and post again; never answer a refusal by sending the
  text through the coordinator.
- The agent prompt for a design review therefore says: "post your report yourself with `designreview_post`; on
  `unknown tool: designreview_post`, return the report text instead; the coordinator never carries it."

### What the design reviewer checks, and what it never does

Most refused closes start in the design: a goal the story cannot reach, or a test scenario nobody can reproduce. A
review that asks for more than the change needs costs as much. The agent prompt for a design review carries this part
in full:

- **Threat model: ordinary mistakes, not hostile agents** (policy `tier1.threat-model-mistakes`). A finding is
  `blocker` or `major` only with a stated practical path, on an indented line `How it happens: <the way>` (a wrong
  input, a missed step, a busy machine, a restart, a stale file). A contrived or improbable case (deliberate forgery, a
  chain of unlikely faults, no path you can describe) is `minor` or goes under `### Hygiene`, and never holds up the
  code.
- **Reachability first.** Every requirement and acceptance criterion can be achieved with the project's real tools,
  permissions and environment, and closed by this story alone: no wait on another team's release, an outage or a
  person's hardware, unless the spec names that part as an owner step.
- **Every use case and failure mode names a check that can run deterministically** where the story says it is proven
  (its CI or the named host), with fake clocks or explicit waits for a state instead of real timing races. A forged
  record, a real outage or a claim to prove that something never happens is not a test scenario.
- **An item that fails these is a finding against the spec**: `major` when it would stop the close, naming the item
  and a realistic replacement (a narrower criterion, a check that can run, or moving the item to an owner step).
- **No nitpicks.** Wording, style and taste are not findings.
- **No over-engineering.** Never propose a new gate, setting, switch, mode, mechanism or abstraction unless a stated
  practical failure needs it; prefer the smallest change that removes the failure.
- **No footguns.** Before proposing anything, check that it adds no new blocking condition, no manual step the agent
  cannot do, no state that can stay stuck, and no opt-in control (new controls ship on by default). A proposal that
  adds one says so, and why it is worth it.
- **Bounded.** One round, plus at most one confirming round. The author answers each finding in the story's
  description (fixed, or rebutted with evidence); the next reviewer judges each rebuttal and does not repeat a finding
  whose rebuttal holds.

**When a design review blocks.** Its findings block nothing by themselves: `designreview_post` only posts a note, with
no token and no Proof row. The bridge requires a design review in one case only: after a code review round repeats a
finding in the same mechanism, the next code review round is minted only once a repeat design note and a design review
posted after it exist. Only that a design review was posted is checked, not that it found nothing, so it never sticks
on its own findings. A design review before every piece of code is a choice a team may make, not a Kyklos rule.
