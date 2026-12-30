---
name: ssdlc-adversarial-review
description: Run a MANDATORY, unfakeable adversarial self-review of the current story's work before its Proof Table is built and before it closes. Use before closing ANY story (the `ssdlc-story-proof` "Adversarial Review" dimension requires it), or whenever asked to adversarially review the work-so-far. Runs the review over the story diff, posts the findings as a GitLab comment, and mints a content-bound token that the close gate verifies — a review cannot be faked. If it finds anything, it drives a phase-enforced review+fix loop (bounded).
---

# ssdlc-adversarial-review — the mandatory pre-close self-review

The **doer** for the [`ssdlc-story-proof`] **Adversarial Review** dimension (the proof skill is only the *auditor*).
Before a story's Proof Table is built and before it closes, its work gets an adversarial review that is **unfakeable**
(a bridge-signed token proves it ran) and **phase-enforced** (findings force a fix loop). The row can NEVER be
NOT_PERTINENT.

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

Start from the **story's actual diff**, then follow it into the system around it. For each changed unit ask "how do I
break this?", not "does it look right?". The review also covers:

- **Blast radius** — every user of each changed function, endpoint, file format, setting or message, and every other
  story that changed the same files since this branch started.
- **Real external behaviour** — each assumption about an outside system (GitLab, the operating system, a build tool),
  checked against its real, captured behaviour, never against the code's own fake.
- **Conditions** — the target environment the spec names, a busy machine, stale or concurrent data, a restart.

**Check against the request, not only the spec.** Read the requester's own words first (an `## Original request
(verbatim)` section, or the issue text). A spec item or conclusion that reframes, narrows or contradicts the request's
question, scope, sources or premises is at least a **major** finding, quoting the request.

**Write the report for a person.** After the summary's counts, add one or two plain sentences on what you reviewed and
what you think of it; write each finding so it is understood without opening the file (policy: "Write for people").
The template's lines and tags stay exact.

**Every finding names its class, not only its instance.** Name the kind of mistake, search the diff AND the code
around it for every other occurrence, list them (or where you searched), and ask for the fix of the whole class.

**Who reviews.** Wherever the Workflow below says "you", the review is run by a fresh reviewer (a new agent, preferably
on a different model than the author) given the spec and the system, not the author's notes. The fresh reviewer writes
the report and runs `advreview` itself (step 2), so the token and the comment come from the reviewer's run; the author
fixes the findings and requests a new review. **What it must produce:** when the diff has testable behaviour, at least
one NEW test that tries to break the change and is kept (whether it passes or exposes a defect). A diff with no testable
behaviour (policy text, documentation) states in the report why no test applies. A kept test committed on a reviewer
branch with the story's `Refs:` trailer blocks the author's close (Trunk Reach) until it is merged or cherry-picked onto
the story branch, or the reviewer branch is deleted; a throwaway probe carries no such `Refs:`.

## Workflow — the review+fix LOOP (phase-enforced, bounded)

0. **Draft the proof first.** Before asking for the final review, the author runs `story proof <id> --draft` on the
   pushed branch (see [`ssdlc-story-proof`]) and adds or tags a test for every spec item it names as untested. A use
   case is proved only by a test that names it; the reviewer accepts no run or host record in its place.
1. **Get the brief, run the host evidence it names as missing, and hand it to the fresh reviewer unchanged.**
   `advreview_brief` (`project`, `id`) answers it: each spec item with its recorded evidence (or "no recorded
   evidence"), every earlier round with its findings and notes, the whole story diff, and the instructions; after a
   round it ends with the class matrix skeleton to fill (step 3). Before round 1, run the host tests, builds or
   database checks for items without evidence, so the reviewer, which cannot run them, gets their results.
   **Run the review** and write EVERY finding in the **review template** below; the bridge refuses any other shape
   before minting, naming the line and repeating the template.
   ```
   ### Summary
   <n> findings (<b> blocker, <m> major, <k> minor), <h> hygiene items, <t> new adversarial tests. <free text>
   Reviewed head: `<the full 40-character id of the commit you reviewed>`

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
   Checked: <ids> — what was checked and found sound (one line per group of items)
   Not checked: <ids> — why
   ```
   - **`### Mechanisms considered` is required.** Per changed check, name the platform mechanism that could do the job
     (an analyzer rule, the tool's own parser, the real interface) and the verdict; `hand-written kept` must name, after
     `captured:`, a test over the real tool's captured output, or the bridge refuses the report.
   - **Reviewed head.** Write the line once, with the full 40-character id. A later commit that this head contains
     counts as reviewed, and a commit pushed while you reviewed that it does not contain refuses the close, even though
     it reached the remote before your note; without the line (or with a short id) only the review's time counts.
   - **Cover is decided item by item, by two fixed labels.** Name each spec item you checked (`R1`, `AC1`, `FAIL-HARD`,
     `RA-01`, ...) in `### Checked, no finding` directly after `Checked:` (on a documentation, analysis or ops story `UC` and
     `FM` too), and each you did not directly after `Not checked:`, on that same line, the explanation after a dash. The mint
     refuses an item named there in neither list, or named again in the explanation ("R1 to R5 — except R3"). Write the whole report in English, whatever language the conversation is in. A finding removes cover
     from the items its bullet names, outside a path; one that names no item removes it from every item until a note
     settles it, so name the items. A bullet or paragraph
     that names an id with English words such as `not checked`, `not verified`, `skipped`, `deferred` or `out of scope` removes
     cover from every id in it, so keep such words away from ids you did check.
   - **Severity:** `blocker` (must be fixed before the merge), `major` (a real defect or gap), `minor` (small, low
     impact). Findings are listed blocker first, then major, then minor, numbered F1, F2, ... in that order.
   - **Severity follows how it happens in practice.** A `blocker` or `major` finding states, on an indented line
     `How it happens: <the way>`, a concrete way it is reached in normal use or through an ordinary mistake.
     The threat model is mistakes, not hostile agents (policy `tier1.threat-model-mistakes`); a case with no
     describable path is a `### Hygiene` item, which never removes cover and never blocks at the default Blocking Severity.
     Every finding, `minor` included, holds the close until fixed or rebutted. The owner may set the story's `Blocking
     Severity` (`Blocker`, `Major`, `Minor` the default, or `Hygiene`) in its Proof Discipline (`proof_discipline_get`);
     grade findings as they happen whatever that value is.
     A real exposure and a check that fails open by accident still count in full.
     A spec item no check can realistically prove is a `minor` finding naming the item.
   - **Judge the author's rebuttals.** Read each rebuttal in the author's class matrix (step 3) against its evidence:
     when it holds, drop the finding and name its items in `### Checked, no finding`; when not, repeat the finding and
     say why the rebuttal fails.
   - **Shape rules.** An empty list section holds `- none`; the summary counts equal the lines listed; a kept test
     that already holds is `expected to PASS`. A bold item number (`**F2**`) or severity tag (`· blocker ·`) appears
     only in its own bullet's leading tag; code in a list is fenced and indented under its item. Add no title: the
     bridge adds the heading and the hidden marker `<!-- kyklos:adversarial-review story=<id> round=N -->`.
   - **Items the owner set aside are information only.** For an item whose box an owner unticked (listed in the brief),
     a finding is at most `minor`, names only that item, and never makes the round unclean.
   - **No clean claim with open items.** A report with no finding is refused at mint while it leaves a coverable spec
     item on a `Not checked` line, unless the spec marks that item `(real environment: <where>)` on its own list entry,
     or the PREVIOUS verified round covered it and no later finding names it. Check the item, report a finding, or mark
     it in the spec.
2. **Mint the token + post the report** — do NOT hand-craft either, and never hand the report text to the author or the
   coordinator to carry. The reviewer calls two bridge verbs that take the report text as a parameter, so no file is
   needed: `advreview_mint` (`project`, `story`, `report`) has the **KyklosBridge** mint the content-bound token with
   its host-only key (a bridge serving several projects refuses a call without `project` with `PROJECT-REQUIRED`), then
   `advreview_post` (`iid`, `report`, `token`, `project`) posts the report **plus the token** as a comment on the
   story with the bridge's own GitLab token and answers `{note_id, url}`: the Proof row's Report link and token.
   A mint slower than the bridge's wait answers `pending=true` with a `jobId`: neither a refusal nor a token. Call
   `get_job_result` with that `jobId` until it is no longer pending; its text is the token (or the refusal). The same
   mint asked again while the job runs joins it. Never post before the token is there.
   Fallback for a shell that cannot call the verbs: `advreview <story-id> <report-file>` (on PATH through the plugin's
   `bin/`) makes the same calls, collects a pending mint itself, and prints `Report=<comment-url>` and `Token=<token>`; its settings come from the
   environment, else `.claude/standards.env`. The story's project is `KYKLOS_ADVREVIEW_PROJECT`, else a
   `STORY_GITLAB_PROJECT` you set to another project than the one the session's workspace declares (none declared: not used), else the project of the repository you run
   it in (the bridge's answer, then that repository's `STORY_GITLAB_PROJECT`). It says on stderr which project it chose
   and why: a refusal that a story could not be read then names the project read and GitLab's answer.
3. **If the report has findings:**
   - move the story back: `story phase <id> Implementation --reason "<the findings>"` (no skipping phases).
   - **fix ALL the findings you do not rebut, each as a whole class** (the review's list is a start, not the limit),
     with a test that catches the class. Then go back to step 1: a fresh review, posting its OWN comment.
   - **You may push back.** A finding is a claim to verify, not an order. When you can show, with evidence (code, a
     test, a captured run, the spec's own words), that a finding is wrong, cannot happen in practice, or asks for
     something the spec does not, do not "fix" it: write its class matrix line as `- F<n> · class: <the class claimed> ·
     sweep: rebuttal: <the evidence>`. The next fresh reviewer judges it.
   - **Post the class matrix before the next round.** From round 2 on, `advreview_mint` refuses the report until a note
     posted after the previous review (with `story_note`) holds:
     ```
     Class matrix after review round <r>

     ### Fixes
     - F<n> · class: <the kind of mistake> · sweep: <where searched; siblings found and fixed>

     ### Input classes
     - `<check>` · <input class or boundary> · test `<test name>` · failed by: <commit id or host run id, 7 to 40 hex | mutation report link>
     ```
     `### Fixes` lists every finding of round `<r>` (or `- none`); `### Input classes` has a line per changed check,
     including each check round `<r>` named under `### Mechanisms considered` that a later commit changed (or
     `- none`). The newest such note counts; the refusal names what is missing. Shape rules: each input class line
     names one test; `failed by:` holds only a commit id, a host run id or a mutation report link, nothing after it; no
     prose under the sections (a remark goes on an indented line under its line); only `F<n>` lines (or `- none`) under
     `### Fixes`. `story_note` checks a note whose first line starts with `Class matrix after review round` when it is
     posted and refuses one that breaks the template, naming every line to fix at once; the mint's refusal lists every
     bad line too. **One note instead of two:** pass the matrix to `advreview_brief` as its `matrix` argument (it is
     checked there with the same rules); the reviewer copies it into the report as its last section, headed
     `### Class matrix after review round <r>`, and the mint reads that section first, so no separate note is needed.
   - **A repeat in the same mechanism is redesigned, not patched.** A finding in the same file and spec item as an
     earlier round's gets a `Repeat in mechanism: F<n> repeats round <k> F<m> (`<path>`)` line on the note. The next
     mint is refused until the author posts a note whose first line is `Design note for the repeat in review round
     <r>`, with one bullet `- F<n> · Authoritative source: <the tool's own parser, the finished model or the real
     interface>` per repeat, and a design review (`designreview_post`) is posted after it.
   - **A confirming round reads only the fix's diff.** The brief lists `Carried forward from round <n>: <ids>` and the
     diff after that round's `Reviewed head:`. The confirming reviewer first verifies each finding of round `<n>` is
     fixed; reads only that diff and writes the other items as `Not checked: <ids> — round <n> checked them`; reports
     only a blocker or major with `How it happens:`; and puts any new minor or hygiene observation, as free text, in
     `### Noted for later` (not counted; the coordinator moves it to a later story).
   - **Round warning.** From the third round after the branch's newest merge, the note ends with a `Round warning:`
     line and `advreview_post` answers `warning`; it refuses nothing.
   - **A story too large to read is not reviewed further.** `advreview_post` refuses to record a round on a story that
     already holds 40 notes, or whose current slice (counted as above) already holds 5 recorded review rounds (bridge
     settings `KYKLOS_BRIDGE_STORY_SIZE_MAX_NOTES` and `KYKLOS_BRIDGE_STORY_SIZE_MAX_ROUNDS`;
     `KYKLOS_BRIDGE_STORY_SIZE_LIMIT=off` turns it off). Nothing is posted, and the refusal names the counts. The way out:
     create a successor story (`story new`), move the open items to it unchanged (each line kept in the old story and
     marked "moved to" the successor), then review and record there. `advreview_brief` opens with a `Story size:` line
     when the next post would be refused: read it before reviewing.
4. **The loop stops** only when a review finds **nothing relevant to fix**, OR after **3** iterations in this story.
   If the third still has findings, STOP and surface them to the user — never silently close. Offer only options the
   close gate reads: one more round, settling a finding that names no spec item with a note (below), or the owner's
   `proof-override` label with a named cause.
   **Settling a finding** (only one that names no spec item needs it). Post one note whose first line is exactly one of:
   - `Finding F<n> of review round <r> moved to #<issue>` — an OPEN issue of the story's own project with the `story`
     label, not the story itself (a target in another project settles nothing).
   - `Finding F<n> of review round <r> accepted`, followed by the box `- [ ] accept this finding` — only a tick by an
     owner account (`Agile:Acceptance:OwnerAccounts`), as GitLab records it, counts; an agent's own tick never does. Write that note, and
     any answer to a review that asks the owner to decide, for a person who has not read the review: the finding in
     plain words, why it is the owner's call, and what each choice changes, before any id or file reference.
   - `Finding F<n> of review round <r> fixed in <commit>` (7 to 40 hex) — a commit after the review, in a merge request
     of the story's branch, that changes the finding's file; the next round still confirms the fix.
   Before moving a finding to an issue, ask the bridge's `fold_advice` verb with the finding's summary and files: when
   an open story already owns its class, fold it there with `story_fold` and move the finding to that story.
   With Blocking Severity `Hygiene`, a hygiene item settles the same way (`Finding H<n> ...`). Then run `proof_draft`
   again: an open row says why a settle note did not count.
5. **Fill the Proof row** from the FINAL (clean) run:
   `story proof <id> --set 'Adversarial Review=PROVEN|clean self-review, N iteration(s)|<kbd>Report:</kbd> <comment-url><br><kbd>Token:</kbd> <token><br>'`
   The close gate has the bridge re-verify the Token (`advreview_check`, under the story's project); a hand-typed
   Token, another story's token, a missing Report link, an unreachable bridge or `BRIDGE-TOO-OLD` refuses the close.

## Why it can't be faked

The token is HMAC-signed over the exact report with a key only the bridge holds, so the container can neither compute
nor check it: the mint and the close-time check both go through the bridge, and a plain hash never verifies.

## Design reviews — the reviewer posts its own report with `designreview_post`

A review of a written design (a story's description or spec, before any code) is a design review. It has no diff, no
token and no Proof row; its report is a note on the story. As for a code review, **the reviewer posts its own report,
and the coordinator never carries the text.** The verb claims no detection (any agent holding the bridge can call it).

- The reviewer calls **`designreview_post`** (`iid`, `report`, `project`): it posts the text as sent, mints no
  token, and answers `{note_id, url}`.
- The report shape (anything else is refused, naming the line): an optional first line
  `<!-- kyklos:design-review story=<n> round=<k> -->`, the heading `## Independent design review (round <k>) <any
  text>`, any preamble, `### Summary` (free text), `### Findings` (`- **F<n>** · <blocker|major|minor> · <location> —
  <text>`, or `- none`), optionally `### Hygiene`, `### New adversarial tests <any text>` (``- **T<n>** `<name>` —
  <text>``), optionally `### Checked, no finding` (with `Not checked: <ids> — why` as in a code review).
- The round is the design review notes already posted on the story, plus one; another number is refused with
  `DESIGN-ROUND-MISMATCH` (renumber and post again). `DESIGN-OFF-TEMPLATE` names the offending line; an issue that is
  not a story is `NOT-A-STORY`.
- A line starting in column one, outside a fence, with a slash command GitLab knows (`/close`, `/label`, ...) is
  refused as `DESIGN-OFF-TEMPLATE`, in a code review report too, because GitLab would run it as a quick action. Rewrite
  it, never escape it; a path such as `/mnt/foo` is fine.
- **VERB-UNAVAILABLE.** The verb missing from the reviewer's tool list, or any unknown-tool or no-such-tool answer, in
  particular `unknown tool: designreview_post`, means "verb unavailable": the reviewer **returns its report text** as
  its final answer, and the coordinator posts it with the line "transcribed by the coordinator from the reviewer's
  returned text" under the heading. Any other refusal is the reviewer's to fix; never route it through the coordinator.
- The agent prompt for a design review therefore says: "post your report yourself with `designreview_post`; on
  `unknown tool: designreview_post`, return the report text instead; the coordinator never carries it."

### What the design reviewer checks, and what it never does

The agent prompt for a design review carries this part in full:

- **Threat model: ordinary mistakes, not hostile agents** (policy `tier1.threat-model-mistakes`). A finding is
  `blocker` or `major` only with an indented line `How it happens: <the way>`. A contrived case goes under
  `### Hygiene`.
- **Reachability first.** Every requirement can be met with the project's real tools and closed by this story alone,
  unless the spec names that part as an owner step.
- **Every use case and failure mode names a check that runs deterministically** where the story is proven. A forged
  record, a real outage or proving that something never happens is not a test scenario.
- **An item that fails these is a finding against the spec**: `major` when it would stop the close, naming the item
  and a realistic replacement.
- **No nitpicks.** Wording, style and taste are not findings.
- **No over-engineering.** No new gate, setting, mode or abstraction unless a stated practical failure needs it.
- **No footguns.** A proposal adds no blocking condition, manual step, stuck state or opt-in control, or says why.
- **Bounded.** One round, plus at most one confirming round; the author answers each finding in the description
  (fixed, or rebutted with evidence).

**When a design review blocks.** Its findings block nothing by themselves. The bridge requires one only after a code
review round repeats a finding in the same mechanism (step 3): the next code round is minted once the design note and a
design review posted after it exist, whatever that review found.
