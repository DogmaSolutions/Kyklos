# Completeness

[← Back to the README](https://github.com/DogmaSolutions/Kyklos/blob/main/README.md) · [← The Proof Table](PROOF.md)

**Completeness** asks one question: *is everything the story promised actually shown working?* A story's specification
declares numbered items: requirements (`R1`), use cases (`UC1`), failure modes (`FM1`), fail-open and fail-hard choices
(`FAIL-OPEN`, `FAIL-HARD`), risk items (`RA-01`) and acceptance criteria (`AC1`). The Completeness row proves that each of
them is backed by evidence the [Bridge](COMPONENTS.md#kyklos-bridge) can find on its own: a named automated test that would fail if the item broke, a
tool receipt, a verified [adversarial review](ADVERSARIAL_REVIEW.md), or the [risk register](PROOF_DIMENSION_RISK_ASSESSMENT.md). It is the one row every story kind carries, and the row
the `Kyklos Bridge` drafts itself from the remote, merged state of the work.

## What it checks

- **Every acceptance criterion is shown.** Each `AC<n>` of the section `## Acceptance criteria` must be cited in the
  Completeness row's metrics.
- **Every declared item is accounted for somewhere.** Whatever row is meant to prove it (requirements in
  [Feature Availability](PROOF_DIMENSION_FEATURE_AVAILABILITY.md), use cases in [Test Discipline](PROOF_DIMENSION_TEST_DISCIPLINE.md),
  failure modes in [Robustness](PROOF_DIMENSION_ROBUSTNESS.md), fail-open and fail-hard choices in
  [Resilience](PROOF_DIMENSION_RESILIENCE.md), risk items in [Risk Assessment](PROOF_DIMENSION_RISK_ASSESSMENT.md)), each item
  must be cited as a metric key in **some** PROVEN row. When the story's kind has no row for an item family (an analysis
  story has no Feature Availability row, for example), Completeness answers for those items too. The `CT` items of a
  [Contract section](PROOF_DIMENSION_CONTRACT.md#the-contract-section-of-the-story) are the exception: only the Contract row
  answers for them, and a story whose Proof Discipline does not tick Contract is not asked for them.
- **The deliverable is real.** The work the story cites (a merge request, a pushed branch or commits) is on the remote, and its
  pipeline is green. The pipeline judged is the newest one of the deliverable's commit when it is green; otherwise the newest
  green pipeline of that same commit (a later run of the same commit, such as a push of it to another branch, can fail or
  still be running without hiding the green one); otherwise the newest, which keeps the row open. The CI coverage evidence of
  a commit is read by the same rule when no pipeline is named.
- **Behaviour is shown both ways.** For a development story, each behaviour has a test that shows it working and one that shows
  it refusing what it should refuse. This is the judgement half of the row: no program can tell a positive test from a negative
  one, so the reviewer and the [adversarial review](PROOF_DIMENSION_ADVERSARIAL_REVIEW.md) judge it.

**Supported languages and tools.** The tools find a specification item named by a test in **C#** (the name or the
`Category`, `Trait` or `Property` tag of a running NUnit, xUnit or MSTest test) and in a **bash** suite (the label of a check
call), as well as in review notes and in the receipt of a manual built with `doc_build`. A test in any other language names no
item for the tools. The item numbers (`R1`, `UC2`, `AC3`) and the story's section headings
are fixed English; the text of each item may be in any language. See [Supported languages and tools](SUPPORT_MATRIX.md).

## How it is checked

Completeness is an **evidence row**: the [Bridge](COMPONENTS.md#kyklos-bridge) fills it with `proof_draft` (the story tool's `story proof <id> --draft`), and
the agent never types it by hand.

```mermaid
---
config:
  htmlLabels: false
  themeCSS: ".edgeLabel rect { opacity: 1 }"
---
flowchart TD
    A["Agent: story proof id --draft,<br/>cites the deliverable"] --> B["Bridge proof_draft"]
    B --> C{"Cited deliverable on the remote?"}
    C -->|"no"| O1["Row stays UNPROVEN: OPEN,<br/>cite the merge request,<br/>branch or commit"]
    C -->|"yes"| D{"Deliverable's pipeline green?"}
    D -->|"no"| O2["Row stays UNPROVEN: OPEN, the<br/>pipeline must be green"]
    D -->|"yes"| E["Scan the changed test files, tool<br/>receipts, the newest verified<br/>review, the risk register"]
    E --> F{"Every AC item, and every<br/>orphan item of the kind,<br/>named by evidence?"}
    F -->|"no"| O3["Row stays UNPROVEN, naming the<br/>items no evidence names"]
    F -->|"yes"| P["Row PROVEN with one metric<br/>per item and its source"]
    P --> R["Signed draft record stored<br/>on the story: rows proved,<br/>items uncovered"]
    O3 --> R
    R --> W["Later hand writes: proof_set<br/>refuses to change a drafted row<br/>or to cite an uncovered item"]
    W --> Z["Close: story_close, or the Stop<br/>rule through proof_validate"]
    Z --> G{"Closability, evidence<br/>text, correlation, spec<br/>complete, Remote Truth"}
    G -->|"all pass"| CL["Story closes"]
    G -->|"any finding"| RF["Close refused, every<br/>finding listed at once"]
```

**Step by step.**

1. **Where the evidence comes from.** `proof_draft` reads the story's specification (the issue description), the deliverable the
   agent cites (`group/project!<n>` for a merge request, `group/project@<commit>`, `group/project@<branch>`, or the bare project
   path, which takes every trunk commit carrying the story's `Refs: #<id>` trailer), the files that deliverable changes, its
   pipeline, the host tool receipts of the story (from a [`doc_build`](PROOF_DIMENSION_DOCUMENTATION.md#manuals-built-by-the-bridge-the-doc_build-receipt) or `host_app_screenshot` run made for it), the newest
   [adversarial review](ADVERSARIAL_REVIEW.md) note and the story's [risk register](PROOF_DIMENSION_RISK_ASSESSMENT.md). It reads them through the Bridge's one GitLab reader, which tells an
   answer it could not read from a real "no": a deliverable whose state is unknown is reported as unknown and never guessed.
   The Bridge reads them in the story's **own** repository, whatever repository the agent's session sits in. The texts of
   the changed files are read from the host's local copy of that repository at the commit GitLab names (GitLab only
   confirms the commit is on the server, and a large diff it leaves out is rebuilt from the two local texts); when the
   local copy lacks that commit, the file is reported unread with the `git fetch` to run, never read from an older copy.
   A project with no local copy on the host is read from GitLab.
2. **What counts as a test naming an item.** Only the changed test files count (files under a `test` or `tests` folder or a
   folder ending in `.Tests`, files named `*Test.cs`, `*Tests.cs` or a partial `*Tests.<Part>.cs`, `test-*.sh` shell suites, and Pester `*.Tests.ps1` files).
   In C# only a test that runs counts (a method marked `[Test]`, `[TestCase]`, `[Fact]`, `[Theory]`, `[TestMethod]` and similar,
   not skipped): its method name, or a string in `[Category]`, `[Trait]` or `[Property]` on the method or its class. In a shell
   suite, the label of a check it calls. In a Pester file, the name of an `It` block not marked `-Skip` or `-Pending`, or a
   `-Tag` value on it or on its `Describe` or `Context` block. The item must appear as an exact upper-case token with no letter or digit touching it
   (an older story's lettered id such as `R7b` keeps its one letter, read as `R7B`; a new spec cannot add one):
   `AC1_band_starts_at_edge` and `[Property("Spec", "FAIL-OPEN")]` name their items; `SampleAC3Strips`, `ac4` and `AC_1` do
   not. Comments, descriptions and test-case arguments never count. The scanner lives in the Bridge
   (`TestSourceScanner`, `SpecItemCoverage`).
3. **What else can cover an item.** A host tool receipt whose inputs name it; the newest adversarial review whose token the
   Bridge verifies, for `AC`, `R`, `CT`, `FAIL-` and `RA-` items its `Checked, no finding` section names, unless the item is named in a finding,
   under a `Not checked` label or heading, or in a bullet or paragraph that says `(not checked)` or another fixed not-checked phrase (use cases and failure
   modes need a test); the risk register, for `RA-` items. A kind with no tests (documentation, analysis, operations) is the
   exception: there, the review also covers use case and failure mode items. Other wording is not read: a line that says
   an item holds is not read for words such as "never" or "open".
   The review's cover is decided item by item. A finding takes the cover only from the items its own bullet names, and
   only items the spec declares and the review may cover count (an id inside a file path, a use case of a story with
   tests or an undeclared id names nothing). A finding that names no such item cannot be tied to any, so it takes the
   cover from every item until a note on the story settles it: `Finding F<n> of review round <r> moved to #<issue>`,
   where the issue is an open story of the story's own project and not the story itself, or `Finding F<n> of review
   round <r> accepted` with its box `- [ ] accept this finding` ticked by one of the owner accounts (the Bridge setting
   `Agile:Acceptance:OwnerAccounts`; GitLab's record names who ticked: the last editor of an edited note, the author only
   of a note never edited), or `Finding F<n> of review round <r> fixed in <commit>` when a merge request of the story's
   own branch carries that commit, the commit came after that review (outside the head the review names, or received by
   the remote after the review note) and it changes the file of the finding's location (the close still needs the next review round
   for code changed after the review). An open row says why each settle note it did not take settles nothing. A report whose
   findings section cannot be read covers nothing.

   **An item only a person can check.** Some items cannot be proved by a test, for example "no firewall prompt appears". The
   specification marks such an item `(real environment: person)` on its own line. After the work is delivered, the agent posts
   a note on the story that says what there is to see, and the owner confirms it by ticking its box:

   ```
   Owner check UC5: no Windows firewall prompt appears when the application starts

   - [ ] I saw this
   ```

   Only a tick by one of the owner accounts counts, as GitLab records it; a tick by the agent covers nothing. The note must be
   newer than the last push of the delivered work, so a later change needs a new check. For each item, the newest ticked
   note decides. No test and no review can take the place of this check.

   **An item proven in a consumer project's pipeline.** A shared CI template or a released tool is proven where it is used:
   in the pipeline of a project that consumes it, where no test of the story's own repository runs. The specification marks
   such an item `(real environment: consumer <group/project> job <job name>)` on its own line, for example
   `- [x] **UC5** — the template runs on a real runner (real environment: consumer group/app job generate-sbom)`. The draft
   reads the time the deliverable's merged head was committed and the jobs of that project's newest pipelines updated after
   it; the item is covered only by a run of that very job (its name compared exactly) that passed and started after that
   time. A run of another job or project, a failed run, a run that started before the change was delivered, or pipelines that
   cannot be read cover nothing, and the row says which of these it found and the run to make. No test and no review can
   take the place of this run.

   **An item checked in a development container.** Some checks can only run in a development container, such as "a plain
   restore passes in a fresh container from the launcher's image", or a check against the real GitLab through the Bridge
   the container uses. The specification marks such an item with a mark that starts with the word `container` standing
   alone (not `container-build`) or with a development container, for example `(real environment: a fresh development container from the launcher's image)`. The story's own
   change then holds a small check suite (a shell script named `test-*.sh` or placed under a `tests` folder, or a Pester
   `*.Tests.ps1` file) whose check labels name the item, for example `ok "AC1 a plain restore passes"`. Inside the
   container, at a clean checkout that holds the delivered change, the agent runs `story container-run <story> <suite>`: it
   runs the suite there and has the Bridge record the run. The item is covered only when the newest recorded run of that
   suite, at the delivered content, exited 0 and printed a passing check line naming the item, and its commit holds the
   delivered change as the draft reads it (after a squash merge, the squash commit). A line that starts with `ok` or `PASS`
   reports a pass, one that starts with `not ok`, `FAIL` or `BAD` a failure, and a line that says it was skipped (`# SKIP`,
   `# TODO`, or the word skipped) neither. Anything else (a failed or skipped check, other content, a modified checkout, a commit without the delivered
   change) leaves the item open, and the row names the command to run again. The container reports the exit status itself,
   and whether the container was fresh is the story's own claim: the row shows the container's start time and age.

   **A mark the proof does not read.** Any other mark is read as part of a CI job's name. When no test of the story names
   the item, or only a shell or Pester suite does (they write no test report a job could carry), the row says so and lists
   the marks the proof reads: `host`, `person`, `container ...`, `consumer <group/project> job <name>`, or part of a CI job's
   name.
4. **The signed draft record.** Next to the proof, the Bridge stores a record of the rows it proved and of the items no evidence
   covers. It signs that record with the proof signing key: HMAC-SHA256 over `proof-draft:` + story + project + a generation
   number + the record. Each new draft gets the next generation, and only the signed record with the highest generation counts,
   so an older record posted again changes nothing.
5. **Hand writes.** The agent writes the open rows with `story proof <id> --set 'Dimension=VERDICT|evidence|metrics'` (the
   Bridge verb `proof_set`). The Bridge refuses, with nothing written: a change to a row the draft proved; a row citing an item
   the signed record lists as uncovered; a PROVEN or NOT_PERTINENT row whose evidence cell is empty, a dash, a placeholder or a
   bare `n/a`, `TBD`, `todo` or `none`. A PROVEN row whose text names items of its own dimension that no PROVEN row cites
   as a metric key is written, with a warning: the close counts only metric keys, so the warning names each key to add and
   the evidence the draft holds for it (for example `R1 (review): <link to the review round that checked it>`), or says the
   draft holds none.
6. **The close.** [`story close <id>`](WORKFLOW.md#how-the-close-checks-the-rules) (the Bridge verb `story_close`) and the plugin's [Stop rule](HOOKS_AND_SKILLS.md#forced-productivity) (which asks the
   Bridge's `proof_validate`, see [How a hook decides](HOOKS_AND_SKILLS.md#how-a-hook-decides)) run the same gates: every required row present exactly once and none
   UNPROVEN; real evidence text in every row; every `AC` item cited inside a formal `<kbd>AC1 (tool):</kbd>` label of the
   Completeness row, prose not counting; every declared item cited as a metric key in some PROVEN row; the specification
   complete, with no template placeholder left; the cited deliverable merged on the remote ([Remote Truth](WORKFLOW.md#rule-1-the-deliverable-is-on-the-remote-and-merged)). Every finding is
   listed at once.

**Keys and secrets involved.** The draft record and the [review token](ADVERSARIAL_REVIEW.md#how-the-review-token-is-made-and-checked) are signed with the [proof signing key](PROOF_DIMENSION_TEST_DISCIPLINE.md#signatures-the-key-and-when-they-are-checked)
`KYKLOS_PROOF_HMAC_KEY`, which the [`Kyklos Launcher`](COMPONENTS.md#kyklos-launcher) keeps in the Windows Credential Manager and hands only to the Bridge process
(see [Secrets](SECRETS.md) and [the signed copy](PROOF.md#the-bridges-signed-copy-of-the-section)). The GitLab token the Bridge
uses to read the remote and to write the proof note stays on the host; the agent's container has none that can call the API.

**What a failure causes.** A record or review token that does not verify counts as absent: its items are uncovered, and the row
stays UNPROVEN until a new draft is made from real evidence. Without a signing key, the record is stored unsigned, and every
unsigned record counts together, so a planted record can only add refusals, never remove one. When the Bridge does not answer at
a Stop and this session closed a story, the Stop is refused: the message names the story whose proof cannot be judged and asks to
start the Bridge, and the next Stop asks again. Stories closed earlier do not hold the session; a raw close of the issue or a raw write of a [proof table](PROOF.md#the-proof-table-1) is refused before it runs.

**Impact on the user.** None in the normal case: the agent fills the missing evidence and drafts again. A person is needed only
to waive a gap on purpose (see [When it is not pertinent](#when-it-is-not-pertinent)).

## Metrics enforced

- One metric per acceptance criterion, its label naming the item and the evidence: `<kbd>AC1 (test):</kbd> tests/CsvExportTests.cs` (the changed test file whose running test names `AC1`).
- For an item family the kind has no row for, one metric per item in this row, with its source (`test`, `tool receipt`,
  `review`, `risk register`).
- When drafted: `<kbd>Deliverable (remote):</kbd>` the cited deliverables and their state, and `<kbd>Pipeline (ci):</kbd>` the
  pipeline address and its green status. When a green pipeline was read over newer ones of the same commit, the metric
  goes on with `; newer pipelines of the same commit, not green, read past:` and each one's address and status, for
  example `https://gitlab.example.com/group/project/-/pipelines/902 (failed)`, so the reader sees them.

An item cited only in the evidence text, or only inside another row's prose, does not count: the close reads the `<kbd>` labels.

## Why it exists

A requirement nobody tested is a requirement nobody knows is met. An agent is very good at writing a convincing summary
("all acceptance criteria are covered") and much less reliable at noticing that the third criterion has no test at all. The
numbered items turn "is it complete?" into a lookup a program can make.

**A realistic use case.** A story adds a CSV export with three acceptance criteria. The agent writes tests for the header and
the row format, opens the merge request and drafts the proof. The draft answers: `Completeness: OPEN (proof_draft): no evidence
names AC3`. `AC3` was "an empty result writes only the header line". The agent had covered it in its head, never in a test.
It adds `AC3_empty_result_writes_only_the_header`, the test fails (the export wrote nothing at all), the agent fixes the code,
pushes, and the next draft proves the row. Without the gate, the bug would have shipped with a PROVEN table.

## An analysis story

An analysis story's deliverable is an answer to the requester's question, not a change, and only a reader can tell
whether an answer answers. So for a story whose body carries the [analysis skeleton](AGILE.md), the draft never marks
Completeness PROVEN: it leaves the row open, quoting the story's question and its stated premises, and the agent writes
the row:

- the question, quoted, and for each part of it where the deliverable answers it (the link of the note that holds the
  answer, or the path of the document);
- for each premise the requester stated as fact, `kept` when the answer rests on it as stated, or the link of the story
  note that questioned it. When a source seems to contradict a premise, the agent first checks it itself (reads the source
  again, runs the command); it asks on the story only when it stays unsettled and the answer changes what is built, and
  meanwhile goes on with the work that does not depend on it.

A part of the question left unanswered, or a premise replaced by the agent's own reading without a note, keeps the row
UNPROVEN. The draft keeps the row the agent wrote, and the [adversarial review](ADVERSARIAL_REVIEW.md) checks it against
the request, which its brief quotes first.

## Practical examples

**PROVEN** (drafted by the [Bridge](COMPONENTS.md#kyklos-bridge)):

| Quality Dimension | Verdict   | Evidence                                                                                                         | Metrics |
|-------------------|-----------|------------------------------------------------------------------------------------------------------------------|---------|
| Completeness      | ✅ PROVEN | Drafted by proof_draft: the deliverable is on the remote, its pipeline is green, and evidence names every declared spec item of the kinds this story's proof set cannot hold in their own rows, and every acceptance criterion. | <kbd>Deliverable (remote):</kbd> group/project!42 (Shipped)<br><kbd>Pipeline (ci):</kbd> &lt;pipeline address&gt; (success)<br><kbd>AC1 (test):</kbd> CsvExportTests.cs<br><kbd>AC2 (test):</kbd> CsvExportTests.cs<br><kbd>AC3 (test):</kbd> CsvExportTests.cs |

**UNPROVEN, and what fixes it:**

| Quality Dimension | Verdict     | Evidence                                                                                 | Metrics |
|-------------------|-------------|------------------------------------------------------------------------------------------|---------|
| Completeness      | ❌ UNPROVEN | OPEN (proof_draft): the deliverable's pipeline is failed (&lt;pipeline address&gt;); it must be green. | – |

Fix the failing job, push, and draft again. Other open texts name their own fix: a deliverable that is not on the remote
(push it and cite it), or items no evidence names (add a test whose name carries the item, then draft again). Typing PROVEN
into the row does not work: [`proof_set`](#how-it-is-checked) refuses to change a drafted row.

**NOT_PERTINENT:** in practice never. A story with a specification declares acceptance criteria, and the close demands each of
them cited in a PROVEN row; a NOT_PERTINENT Completeness row leaves them uncited and the close refuses it.

## When it is not pertinent

Completeness is required for every kind: development, operations, analysis and documentation. It cannot be waived by the agent.
Only the owner can lift it, in two ways, both recorded on the story:

- **Per story, in advance:** untick it in the story's [Proof Discipline](PROOF.md#the-owners-proof-discipline). The row is then
  not judged, and neither are the specification items only this row had to cite.
- **At the close, as an exception:** apply the [`proof-override`](WORKFLOW.md#the-owners-proof-override-label) label from an owner account. The label waives nothing unless
  the story also names the cause of the gap, on a line `Override cause: <reference>` pointing to an open story or triage item
  that removes it. See the [overrides](WORKFLOW.md#overrides) section of [the workflow](WORKFLOW.md).

## Related pages

[The Proof Table](PROOF.md), [Feature Availability](PROOF_DIMENSION_FEATURE_AVAILABILITY.md),
[Robustness](PROOF_DIMENSION_ROBUSTNESS.md), [Resilience](PROOF_DIMENSION_RESILIENCE.md),
[Test Discipline](PROOF_DIMENSION_TEST_DISCIPLINE.md), [Adversarial Review](PROOF_DIMENSION_ADVERSARIAL_REVIEW.md),
[What Kyklos assumes about the agent](PROOF_AGENT_ASSUMPTIONS.md), [The Kyklos workflow](WORKFLOW.md),
[Storages](STORAGES.md), and [the README](https://github.com/DogmaSolutions/Kyklos/blob/main/README.md) for the full list.
