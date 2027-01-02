---
name: ssdlc-story-proof
description: The FINAL gate for a ssdlc-story. Before a story may be marked Done / merged, evaluate every Quality Dimension of its kind and record a verdict for each in the story's `## Proof` table. Distinct from per-story Acceptance Criteria (which define WHAT to deliver); this defines HOW WELL. A story with any UNPROVEN dimension cannot be auto-closed — only the user may override. Invoke at Finish, and whenever asked to prove/close a story.
---

# ssdlc-story-proof — the story's final quality gate

Acceptance Criteria define **what** a story delivers; the Quality Dimensions below define **how well** it is
engineered. This gate is the last step of the [`ssdlc-story`] **Finish** workflow: a story is not Done until its
`## Proof` table is filled and passes.

## Where the proof lives

The story tool stores the proof (an issue note on the GitLab backend, the `## Proof` section of `tasks.md` on the
local backend); read and write it only through `story proof`.

**Start with the draft: `story proof <id> --draft [--branch "<deliverable>"]`** (the bridge's `proof_draft` verb). The
bridge fills every row its evidence proves (Test Discipline, Non-Duplication, Documentation, Adversarial Review,
Completeness: tokens, the content ledger's Test Discipline verdict, verified reviews, the cited change and its pipeline, the changed tests, the
spec), with links and spec-item citations. A row whose evidence is missing, unreadable or stale stays `UNPROVEN` with
`OPEN (proof_draft): <what is missing>`; the judgement rows (Security Posture, Defense in Depth, Poka-Yoke, ...) stay
open with a prompt of what to judge. Then:

1. Get what a row is missing and run `--draft` again; never type a drafted row yourself.
2. Write ONLY the open rows, with `story proof <id> --set 'Dimension=VERDICT|evidence|metrics'`. The bridge refuses to
   overwrite a drafted row, and refuses a citation of an item the draft found no evidence for.

**Draft before the final review**, on the pushed branch: the draft lists every spec item no test names yet, so the
missing tags ride in the same review round.

**A use case is proved only by a test that names it.** In a story with tests, a `UC<n>` or `FM<n>` counts only when a
running test carries its id; a test run, pipeline, host run record or screenshot never stands in for it. A
documentation, analysis or data-only story with no test passes `story` to the bridge's `doc_build` or
`host_app_screenshot` run, whose host tool receipt names the items its pages or capture script name
(`UC1 (tool receipt): doc_build run <id>`).

**A check only a person can make is an owner check.** Mark the item on its own spec list entry with
`(real environment: person)`. It is covered only by a note whose first line reads
`Owner check <item>: <what was observed>`, followed by `- [ ] I saw this`, ticked by an owner account; never by an
agent's tick, a test or a review. The draft names the note to post. When the evidence is something you can read yourself
(a closed story, a stored proof, the history), the owner may delegate the check instead: a note the owner writes whose
first line reads `Owner delegates <item>: <what you may verify>`. It is a delegation and nothing else; never write it
for the owner. Verify, then post `Agent check <item> per note <delegation note>: <what you verified, and where>` after
the work's last push. That covers the item while no `Owner check <item>:` note is posted after the delegation. When
the owner rewords the delegation, post the agent check again.

**A run only a consumer project's pipeline can make is a consumer run.** Mark the item on its own spec list entry with
`(real environment: consumer <group/project> job <job name>)`. It is covered only by a passing run of that job, in that
project, that started after the deliverable's merged head was committed; the draft reads it and names the run to make.

**A check only a development container can make is a container run.** Mark the item on its own spec list entry with
`(real environment: container ...)` (or a mark starting with a development container). Add a check suite to the story's
change (`test-*.sh` or under `tests/`, or a Pester `*.Tests.ps1`) whose check label names the item and that prints `ok
<label>` or `FAIL <label>`. In the container, at a clean checkout holding the delivered change, run `story container-run
<id> <suite>`. The newest recorded run of the delivered suite covers the item when it exited 0, printed a passing line
naming it, and its commit holds the delivered change as the draft reads it; a line marked skipped never counts. A mark
that is none of `host`, `person`, `container ...` or
`consumer ...` is read as a CI job name.

**An item the owner set aside needs no evidence.** A spec item (the `FAIL-HARD` and `FAIL-OPEN` lines included) whose box an owner account unticked in the tracker
(`- [ ] R7 ...`) stays in the spec, but no row cites it and every rendering shows it as `ignored by the owner`.
`proof_discipline_get` lists `Set aside` items and `Unticked, still required` ones with the reason. Never delete an
item yourself: ask the owner (`story ask`) to untick it, with exactly one answer box naming every item, such as
`- [ ] Set aside R2, AC1` (a note with a second box is refused; for separate choices, post separate asks). An owner
account's tick of that box sets the named items aside once their boxes are unticked, by you or by the owner, as long
as no box of them is ticked after the answer. Never post the box ticked: a box ticked at posting never counts.
GitLab names only the last editor of a note, so never edit an answered ask: your edit makes the answer yours, and it
no longer counts.

**Every verified review round counts.** An item an earlier verified round checked keeps that cover unless a later
round's finding names it (or an unsettled later finding names no item).

**Offer the owner only options the close can read.** For open review findings: one more review round; for a finding
that names no spec item, a settling note (`Finding F<n> of review round <r> moved to #<issue>`, `... accepted` with
`- [ ] accept this finding` ticked by an owner account, or `... fixed in <commit>`; shapes in
[`ssdlc-adversarial-review`]); or the `proof-override` label with a named cause. Never an option no gate reads.

**Matching rule (what the draft counts as evidence; the bridge's scanner, documented here only).** Test files are the
cited deliverables' changed files under a `test` / `tests` folder or a folder ending in `.Tests`, or named `*Test.cs` /
`*Tests.cs`, a partial `*Tests.<Part>.cs`, a `test-*.sh` suite or a Pester `*.Tests.ps1`. In C#, a running (not
skipped) `[Test]`, `[TestCase]`, `[Fact]`, `[Theory]`, `[TestMethod]`... method counts by its name, or a string literal
in `[Category]`, `[Trait]` or `[Property]` on the method or an enclosing class. In a shell suite, the label of a check
it calls. In Pester, an `It` block not marked `-Skip` or `-Pending`, or a `-Tag` on it or its `Describe` / `Context`.
The item is an exact upper-case token with no letter or digit touching it (an underscore is fine): `UC<n>`, `FM<n>`,
`AC<n>`, `CT<n>`, `R<n>`, `RA-<n>`, `FAIL-OPEN`, `FAIL-HARD` (`AC1_band_starts_at_edge` counts; `SampleAC3Strips`, `ac4` and
`AC_1` do not). An older story's lettered id (`R7b`, read as `R7B`) is an item too; a spec write refuses a new one, so
number new items plainly. Doc comments, `//` comments, `[Description]`, `[TestCase]` arguments and helper methods never count. A
range in a proof citation or spec section (`R1 to R4`, `UC5-UC8`; same prefix, ascending, at most 50) names every item
in it; a test name never does. A verified adversarial review covers the `AC`, `R`, `CT`, `FAIL-` and `RA-` items its
`Checked, no finding` section names; use cases and failure modes need a test, except in a kind with no tests.
What to cite as `--branch`: `group/project!<n>` (a merge request); `group/project@<commit>` (a commit not yet on the
trunk stands for its whole branch, a commit on the trunk for itself); `group/project@<branch>` (a pushed story branch,
for a draft before the merge); or the bare `group/project`, which drafts every trunk commit carrying the story's
`Refs: #<id>` trailer (cite commits instead when another issue of that project has the same number). A citation without
a project names the story's own project; in a companion topology cite each change in the project that holds its files
(the managed policy, "Project structure"). Several deliverables: repeat `--branch` or separate them in one value. Each
file is read at the newest cited commit that touched it (by git ancestry); a deleted file is no evidence. A citation
that resolves to nothing keeps the Completeness row open. `story close` and `story set` take ONE `--branch` value.

`story proof <id> --write` (the empty canonical table from `proof_emit_table` in `proof-dimensions.sh`) remains for a
project whose bridge story stack is not in mode `on`. Either way the table is generated, never hand-authored: fill
evidence and flip verdicts only, never remove, rename or merge a row. The four columns are
`Quality Dimension | Verdict | Evidence | Metrics`. The kind's set is a **minimum**: the story-proof guard **blocks a
missing or duplicated required dimension** (a merged row blocks too); an **extra row is accepted**, noted, and never
counts toward the required set.

## The Quality Dimensions (every dimension of the canonical list for a development story)

1. **Completeness** — every behaviour/feature in the story has *at least* one POSITIVE and one NEGATIVE
   *named* automated test (NUnit/xUnit/JUnit/Playwright/bUnit/…) asserting it.
2. **Feature Availability** — every planned feature is reachable through its public interface, exercised
   end-to-end. Unit-mocking alone is not enough.
3. **Input Validation** — every public/exported entry point validates its parameters and rejects malformed
   input without propagating it inward; a test asserts the rejection.
4. **Robustness** — invalid, boundary, rare, improbable and unexpected inputs/conditions are tested, not just
   the happy path.
5. **Resilience** — transient/environmental failures (network, I/O, filesystem, dependencies) are handled and
   recovered from. Where a retry is the mechanism it must be *configurable* (attempts, backoff) and
   *short-circuitable* (disablable for tests); a test injects the failure and asserts the recovery.
6. **Security Posture** — walk the change's attack surface (inputs and trust boundaries, secrets, deserialization,
   auth paths, dependency and injection risk, least privilege) and for each ask "is there a control, and where?".
   **Reasoning-signal**: cite each control at `file:line` with the threat it handles, or "searched `<surface>`, found
   no new threat, why". A named test asserting a rejection is the strongest finding.
7. **Defense in Depth** — for each control ask **"if this were bypassed, what still stops the attack?"**; name the
   fallback layer, or state there is none and why. Annotate each redundant layer `[CySec] Hardens …`.
   **Reasoning-signal**: the per-control bypass-to-fallback reasoning, citing the layers.
8. **Observability / Diagnosability** — for each failure path the change adds, name the signal it emits (an
   exception logged or surfaced with operation, inputs summary and cause, never swallowed; for a service, a health,
   metric or log line). An `[Observability]` tag is optional. **Reasoning-signal**: each failure path and its signal at
   `file:line`, or "no new failure path, why".
9. **Thread Safety** — behaviour under multi-threading, parallel invocation, concurrent access and shared-state
   mutation is tested.
10. **Configurability** — configuration is defaulted, loaded, validated and overridable; tests prove each,
   including how invalid configuration is rejected.
11. **Test Discipline** — the bridge's Test Discipline verdict is `authentic`: the share of the story's changed lines
    (for C#, its statements) that a passing run executed, on the host or in CI, reaches the story's changed-line floor; the project's `COVERAGE_THRESHOLD`
    holds for CI (see [`measuring-test-coverage`]); and each test would FAIL if its behaviour broke. The row also cites
    the evidence the managed policy's Testing section requires. A story with no
    executable behaviour marks the row NOT_PERTINENT. Coverage is the **floor**; settings live in
    `.claude/standards.env`:
    - **C.R.A.P. score** — the KyklosBridge computes it (`get_coverage`; `crap.sh` forwards a cobertura report) and
      gates on `CRAP_THRESHOLD`, at close and in CI. Cite the max CRAP and the worst method.
    - **Mutation score** — whether a run is required, and what the row states, is decided by `mutation-due.sh check`
      (the managed policy, Testing); cite the score and level of a run. A story whose Proof Discipline asks a
      `Mutation Level` (`proof_discipline_get`) needs a run at that level or higher: run the tool (for .NET
      `get_mutation level=<level>`), then `mutation_attach id=<story> level=<level> content=<report JSON in base64>`.
      The close reads only the signed receipt note (refusals `MUTATION-NONE`, `MUTATION-LEVEL`, `MUTATION-UNVERIFIED`,
      `MUTATION-SCORE`, `MUTATION-CANNOT-TELL` name the next step); the score is judged only under an owner's
      `Min Mutation Score` line.
    - **Blocking Severity** — the Proof Discipline's Adversarial Review item carries
      `  * Blocking Severity (Blocker|Major|Minor|Hygiene): Minor` (no line reads as `Minor`). An open finding holds
      the close, and removes the review's cover from its items, only at or above that value
      (Hygiene < Minor < Major < Blocker); lower ones are listed under `Below the blocking severity`. An unreadable
      value refuses the close; only the owner's signed edit counts. Never ask to raise it: fix the finding.
    - **Workflow** — the last item of the Proof Discipline, `* **Workflow**`, holds two lines the owner sets per story
      (a new story gets the project's defaults, `KYKLOS_PROOF_WORKFLOW_CLOSING` and `KYKLOS_PROOF_WORKFLOW_REOPENING`):
      `  * Closing (OnMergeCompletedInTrunk|OnProofComputedLocally): OnMergeCompletedInTrunk` and
      `  * Reopening (OnRedCI|Never): OnRedCI`. With `OnMergeCompletedInTrunk` (the default) the close waits for the
      merge, as always. With `OnProofComputedLocally` the story closes once the proof is complete and its merge request is
      open, armed to merge when its pipeline succeeds, and its head pipeline ran on its head commit and is running,
      pending or passed (a quiet push leaves a skipped one: start a pipeline first): push, arm, then `story_close` (or
      `story close`) citing the merge request (or branch). The close posts a note naming the merge request and pipeline,
      and the bridge follows the merge request's current head pipeline: if it fails or is canceled on the head commit, or the merge request is closed
      unmerged, `OnRedCI` reopens the story (doing, Implementation) with a note naming the failed jobs, and `Never` only
      posts the note; a pipeline a newer push canceled, or a skipped one, reopens nothing. After such a reopen, fix the
      cause, record the root cause (`story_reopen_root_cause`) and close again. An unreadable value refuses the close;
      only the owner's signed edit counts, and every read brings an older section to the full structure (each missing
      line at its default, every value and tick kept).
12. **Non-Duplication** — the story introduces no duplicated constants or logic, and resolves duplication its work
    exposes: a duplication detector as pre-filter, a **semantic** triage, centralizing per the architecture, as a
    **global** pass. (See *Deduplication discipline*.)
13. **Documentation** — every doc the story **impacts** (a) **EXISTS**, (b) is **COHERENT** with the shipped
    behaviour, (c) is **COMPLETE** to its required level, and (d) is **PROPER FOR ITS AUDIENCE** (no internal hints in
    a consumer-facing file). PERTINENT when the story changes an external contract (public API/CLI, config, CI
    consumer-contract) or user-facing behaviour; a purely internal refactor is `NOT_PERTINENT` **with a reason**. The
    [`update-docs`] skill is the **doer**; this dimension **audits** it. **Tool-signal**.
14. **Poka-Yoke** — every **footgun** the code introduces (a misusable API, an order-dependent call, an unchecked
    invariant, a silent-failure path) carries the **highest-rung guard**: (1) **impossible by design** >
    (2) **fail-closed at the boundary** > (3) **fail loudly at runtime** > (4) **documented convention**. The
    [`poka-yoke`] skill is the **doer**. **Tool-signal**: cite the guard and rung; `NOT_PERTINENT` **with a reason**
    when there is no footgun.
15. **Performance** — the code the story writes, above all its hot paths and public surface, got a **proportionate**
    effort on speed and memory use, and no optimisation cost stability, robustness, determinism or reliability. A cache
    is added only when risk-free, with dedicated tests for determinism, fragility and concurrency; measurement tests are
    optional and run only when invoked explicitly, never in CI. No metric and no benchmark framework is required. The
    [`performance`] skill is the **doer**. **Reasoning-signal**: what was reviewed, what was optimised (and the test that
    keeps it correct) or why nothing was; `NOT_PERTINENT` **with a reason** when no code path's speed matters. A story
    whose Proof Discipline was written before this dimension existed (its section has no `Performance` line) does not
    owe the row.
16. **Risk Assessment** — the change is measured against the story's **`risk-assessment.md`** register (`RA-##`
    items, from the [`ssdlc-risk-assessment`] doer): **(a)** it adds no risk the register does not list (else add a
    new `RA-##`, or stop the story); **(b)** each listed security risk is **mitigated** and the code carries
    **`[RiskMitigation RA-##]`**. `UNPROVEN` until the register exists and both hold; the doer states when it may be
    `NOT_PERTINENT`. **Review-signal**: cite the `RA-##` items and annotation locations.
17. **Contract** — *only when the story's Proof Discipline ticks it*, whatever the story's kind: a new story has the line
    while the project declares a contract graph file and `KYKLOS_CONTRACT_PROOF_SUSPENDED` is not `1`. The evidence states
    how **each requirement** of the story relates to the contract: the nodes it fulfils in whole or in part, the ones it
    may affect and whether any is violated, or the searches that found none. Cite node ids, never their text. The
    [`contract-impact-check`] skill is the **doer**: it writes the story's `## Contract` section, whose every `CT<n>` item a
    PROVEN row cites as a metric. Only this row answers for the `CT` items. **Reasoning-signal**; `NOT_PERTINENT` **with a reason** when no
    requirement touches the contract.

18. **i18n** — *development stories only.* Every user-facing string the story **added or changed** (GUI text,
    validation, exception and API messages) is promoted into the project's **existing, centralized** i18n resources,
    **deduplicated** in the project's scope. Excluded: log messages, strings that drive business logic, script files,
    agent-facing messages. The [`ssdlc-i18n`] skill is the **doer**. PROVEN requires three whole-number metrics —
    `<kbd>Candidates ({tool}):</kbd> N<br><kbd>Promoted ({tool}):</kbd> P<br><kbd>Ignored ({tool}):</kbd> I` — with
    `P + I = N`, and the Evidence naming why each ignored candidate was ignored. Never `NOT_PERTINENT` on a development
    story: with no user-facing strings, prove it with all three at 0, citing the scanner.
19. **Adversarial Review** — see the [`ssdlc-adversarial-review`] skill (always the last row). The row stays open while
    the newest verified review leaves a declared `RA-NN` item on a `Not checked` line that no earlier verified round
    covered and the spec does not mark `(real environment: person)`; `proof_set` refuses a hand-written PROVEN row and
    the close refuses with `review-unchecked-risk`. Past 4 review rounds the row ends with a warning (verdict unchanged).

## Why these are forcing functions, not metrics (and why security is three, not one)

Each dimension forces a distinct mode of reasoning, so never merge rows. Security is three on purpose: **Security
Posture** keeps it in view, **Defense in Depth** forces layered reasoning, **Risk Assessment** brings domain knowledge
and the regulatory record. For the soft rows the written finding *is* the analysis, so a bare verdict is never enough.

## Verdicts

Each dimension gets exactly one verdict. A dimension that genuinely does not apply is `NOT_PERTINENT` **with a
reason** — never left blank, and never `UNPROVEN` as a shortcut.

| Verdict         | Glyph | Meaning                                                                                | Required evidence          |
|-----------------|-------|----------------------------------------------------------------------------------------|----------------------------|
| `PROVEN`        | ✅    | A *named* test asserts the dimension AND was run & passed locally at least once         | the test name(s) + evidence |
| `UNPROVEN`      | ❌    | No *named* test proves it yet                                                          | the gap/finding (optional) |
| `NOT_PERTINENT` | ∅     | The dimension genuinely does not apply to this story                                   | **the reason (required)**  |

## Story-type profiles — focus the pertinent dimensions

A **`Story-Type:`** in `requirements.md` selects a profile of **expected-pertinent** and **expected-N/A** dimensions
to pre-seed the table. It is **advisory**: every row must still be `PROVEN` or a justified `NOT_PERTINENT`.

    bash "$CLAUDE_PLUGIN_ROOT/skills/ssdlc-story-proof/story-type-profile.sh" <type>

The script's usage lists the types; an **unknown or absent** type returns the **full set**.

## Story KIND — the row set itself (`kind::`)

The kind selects the **row set itself**:

- **`kind::development`** (the default, also for no `kind::` label): the full set above.
- **`kind::analysis`**: ONLY **Completeness + Adversarial Review**.
- **`kind::documentation`**: ONLY **Completeness + Documentation + Adversarial Review**.
- **`kind::ops`**: the full set **minus i18n**; its **Test Discipline** metrics are OPTIONAL (no coverage %, or
  NOT_PERTINENT, when the technology cannot be tested or testing is destructive); every other row keeps full rigor.

The gates demand exactly the kind's set, both directions. An unreadable kind, or two `kind::` labels, resolves to
`development`. Adversarial Review is in every kind's set. Contract is in no kind's set: a story of any kind owes it on
top, only when its Proof Discipline ticks it.

**Completeness of an analysis story answers the requester's question.** `proof_draft` leaves the row open and quotes
the Question and Stated premises. Write it yourself:
- quote the question, and for each part cite where the deliverable answers it (note link or document path);
- for each stated premise, write `kept`, or link the story note that questioned it (the `story ask`);
- a part left unanswered, or a premise replaced without a note, keeps the row UNPROVEN.

## Writing the evidence for a person

Write each judgement row's evidence so the owner understands it on the first read, without the code open: the
conclusion in one plain sentence, then the findings, then the references (test, file:line, run, id) beside them, never
a bare list of ids. Drafted rows stay as the tool wrote them. See the managed policy's "Write for people" (Response
style).

## Criteria for a PROVEN verdict

1. **ALWAYS PROVE, NEVER ASSERT.** Never infer a dimension from reading the code — a verdict with no named
   test is not PROVEN.
2. A **named-behavioural-test** dimension is PROVEN **only** when a *named* automated test would FAIL if the property
   were violated **and** it ran and passed at least once. Other classes (criterion 5) still need a real tool result or
   a change-anchored finding, never a bare claim.
3. A blanket sheet of `NOT_PERTINENT` is a **smell**, not a pass — justify each one.
4. The `[CySec]` security annotation is **not** a proof criterion — its absence is a *missed opportunity*
   recorded in the Evidence, never an `UNPROVEN` verdict (see *Security annotations*).
5. **Match the verdict to the dimension's evidence class — there are three:**
   - **Named-behavioural-test**: Completeness, Feature Availability, Input Validation, Robustness, Resilience,
     Thread Safety, Configurability.
   - **Tool-signal**: Test Discipline, Non-Duplication, Documentation (with the audience lint on every
     consumer-facing file), Poka-Yoke, Risk Assessment. PROVEN = the tool or review ran over the scope with a passing
     result and the follow-through is documented.
   - **Reasoning-signal**: Security Posture, Defense in Depth, Observability / Diagnosability, Performance, Contract. PROVEN =
     change-anchored findings, written **findings first, then the verdict**; each links an anchor to what it handles
     (`file:line` control → threat); "searched `<scope>`, found none, here is why" is a first-class result; never
     invent findings. Defense in Depth is shaped per control (bypass → fallback?), not a flat checklist.

## Security annotations — `[CySec]`

The convention is the [`ssdlc-cysec`] skill; backfill with [`ssdlc-cysec-comments`]. A *missing* `[CySec]` comment is
a **missed opportunity** in the Evidence, never an `UNPROVEN`; cite the annotations in Security Posture and Defense in
Depth.

## Deduplication discipline

The discipline is the managed policy's (Coding conventions, *Reuse & duplication*); the [`ssdlc-deduplicate`] skill
performs the pass. The **Non-Duplication** Evidence names the tool, the candidates triaged, and where duplicates went.

## The Metrics column & the Metrics gate

The **Metrics** column pins the *number behind the verdict*. **Never write the metric markup by hand: send structured
entries and let the bridge render them.** Use `story proof <id> --set 'Dimension=VERDICT|evidence'` with one
`--metric 'Item|tool|value[|link]'` per metric (`--metric 'R1|test|Sums_adds'`,
`--metric 'Coverage|get_coverage|97.4%'`); `proof_set` takes
`metrics` as `[{"item":"R1","tool":"test","value":"...","link":"..."}]`. The bridge writes the formal group
(`<kbd>R1 (test):</kbd> value`) the gates read. Write a literal pipe as `\|`.

**The label is free text; only the value is read** (the text after `</kbd>`). The coverage figure is the value of the
first metric whose label names coverage (else an unlabelled `coverage N%`, else the first percentage); a mutation
metric is never read as coverage; the CRAP score is the first metric whose label names CRAP.

The **Metrics gate** is on by default (opt out with `PROOF_METRICS_GATE=off`; `proof_metrics_gate_on` in
`proof-dimensions.sh`). A **PROVEN** **mandatory** dimension (`Test Discipline`, `Non-Duplication`, `Documentation`,
`Risk Assessment`) must fill its Metrics cell. The checks run at `story proof --set` and at the close guard:

- **Mandatory-cell** — an empty (`—`) cell on a PROVEN mandatory dimension is refused.
- **Test Discipline thresholds** — the cell declares the story-line figure (`Story lines`); the judgement is the
  bridge's. CRAP applies, with `PROOF_TD_CRAP_APPLICABLE` unset, when the story's change (else the recent diff, else
  the tree) holds .NET files; `off` opts out a stack that cannot compute it, `on` forces it. The score must be
  ≤ `PROOF_TD_MAX_CRAP`, else `CRAP_THRESHOLD`, else 30; a present CRAP is always thresholded.
- **The Test Discipline verdict (decided by the bridge only)** — one answer, from the content ledger, which every
  source of evidence feeds: host runs, the branch's CI pipelines, bashcov reports (`story attach-coverage`). It judges
  the story's changed C# and shell lines together: `authentic` when the share that a passing run executed reaches the
  changed-line floor of the story's Proof Discipline (`Min Changed-Line Coverage`); `gaps: ...` naming the files and
  lines (run what `test_facts` names, or let the pipeline run; runs add up); `unavailable: ...` naming the cause (fix
  it, never put it to the owner). A trunk that moved after the evidence was recorded asks for no new run. No coverage
  receipt is linked. The CI floor `COVERAGE_THRESHOLD` is a different control.
- **Non-Duplication report-link** — the cell **links** the scan output: attach it with `story attach <report-file>`
  and paste the link it prints.
- **Documentation changed-file link** — the cell **links the changed doc file(s)** in the source repository. When the
  story's Proof Discipline ticks **documentation kinds** (child lines under Documentation, listed with their paths by
  `proof_discipline_get`), the row also needs one `Doc (<kind>)` metric per ticked kind (written by `proof_draft` from
  the changed files; never by hand), or the line `Kind <name>: not affected, <reason>` in the row's evidence. One Bridge
  rule judges it at draft, `proof_set`, `proof_validate` and close; an unknown or unconfigured kind, or the project
  opt-out `KYKLOS_PROOF_DOCUMENTATION_KINDS_CHECK=false`, asks nothing and is named.
- **Proof↔story correlation** (`PROOF_METRICS_CORRELATION`) — every identifier declared in a story section (`UC#`,
  `FM#`, `AC#`) appears in the Metrics cell of its correlated PROVEN dimension. Declared means a line that opens with
  the id or an id list (`R3, R4`, `R3/R4`, `R3 and R4`), after optional markup (heading, bullet, number, table pipe,
  checkbox, emphasis) and a label word such as `Requirement`; an id inside a line is not declared. If the reader cannot
  run, the close is refused.

`NOT_PERTINENT`/`UNPROVEN` verdicts and non-mandatory dimensions are never gated.

## Closing rule (enforced)

- A story with **any `UNPROVEN` row cannot be auto-closed** (marked Done / merged). The
  `kyklos-story-proof-guard` Stop hook blocks it.
- **Only the user may override**; the agent never self-authorizes. On the local backend, a
  `Proof-Override: <who/why>` line under `## Proof`. **On the GitLab backend, an override label applied by the user**
  (a note line is ignored there; authorship is verified, fails closed): `proof-override` waives the UNPROVEN and
  tool-gate checks of the whole table, never the proof note's existence; a narrower `<dimension>-proof-override` (for
  example `test-discipline-proof-override`) or `<metric>-proof-override` (`crap-score-proof-override`,
  `changed-line-coverage-proof-override`, `mutation-level-proof-override`) waives only the findings of that dimension or
  metric.
  - **Named Cause.** The label waives nothing without a line starting `Override cause:` (in a note or the Test
    Discipline row), which **the agent writes itself**:
    - `Override cause: <reference>` — an OPEN story or triage item, not this story, that removes the gap (a story
      must mention the overridden story), said in plain words;
    - `Override cause: accepted <figure>%` — a genuine gap, at a figure no higher than the story measured, saying
      what the remaining lines are and why they stay uncovered.

    The same holds for the one-shot `automerge-coverage-ok` override. The bridge decides (`proof_validate`; no answer,
    no override). Run `proof_validate`, then **ask the owner to apply the narrowest label that covers the gap**: the
    metric label when only one Test Discipline metric falls short, the dimension label when one dimension does,
    `proof-override` only when the gap spans several dimensions or a gate that names no dimension. Cite the cause note
    and the gap.
- The clean path is not to override but to turn each `UNPROVEN` into `PROVEN` (write the missing named test)
  or a justified `NOT_PERTINENT`.
- **SHOW the proof — do not merely save it.** At a close (or when asked to prove, close or gate), show the proof
  **in your reply** with its tally (`N PROVEN · M NOT_PERTINENT · K UNPROVEN`): the managed policy's Response style,
  "Surface the deliverable" and "Show the proof as the tool renders it".
- **One record, two renderings — both from the tool.** GitLab holds the full table; in the terminal name the story
  (`#<id>` / `STORY-<NNN>`) and paste `story proof <id> --format text` (= `--format compact`; also between
  `story close`'s `=== Proof … ===` markers, or `proof_get` with `format` `text`) exactly as printed. The full form
  only on request: `--format full`, or `proof_get` with `format` `full`.
  **This is HARD-ENFORCED**: the `kyklos-story-proof-guard` Stop hook blocks a close marked Done this session unless
  the transcript, after the story's id, contains EVERY dimension of the rendered proof (table rows, or numbered
  `**Dimension** — VERDICT` entries); a tally alone, a missing dimension or merged rows do not count. It skips stories
  closed earlier and fails open if it cannot read the transcript.

## When to invoke

- At a story's **Finish** step, before flipping its `Status` to Done or merging its branch.
- Whenever the user asks to "prove", "close", or "gate" a story.
- After a compaction, if the ACTIVE story is near completion — re-read its `## Proof` before closing.
