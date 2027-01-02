# The Proof Table

[← Back to the README](https://github.com/DogmaSolutions/Kyklos/blob/main/README.md)

On this page: [The Proof Table](#the-proof-table-1) · [The owner's Proof Discipline](#the-owners-proof-discipline) ·
[The Bridge's signed copy of the section](#the-bridges-signed-copy-of-the-section) · [Example](#example)

The dimensions, one page each: [Completeness](PROOF_DIMENSION_COMPLETENESS.md) ·
[Feature Availability](PROOF_DIMENSION_FEATURE_AVAILABILITY.md) · [Input Validation](PROOF_DIMENSION_INPUT_VALIDATION.md) ·
[Robustness](PROOF_DIMENSION_ROBUSTNESS.md) · [Resilience](PROOF_DIMENSION_RESILIENCE.md) ·
[Security Posture](PROOF_DIMENSION_SECURITY_POSTURE.md) · [Defense in Depth](PROOF_DIMENSION_DEFENSE_IN_DEPTH.md) ·
[Observability](PROOF_DIMENSION_OBSERVABILITY.md) · [Thread Safety](PROOF_DIMENSION_THREAD_SAFETY.md) ·
[Configurability](PROOF_DIMENSION_CONFIGURABILITY.md) · [Test Discipline](PROOF_DIMENSION_TEST_DISCIPLINE.md) ·
[Non-Duplication](PROOF_DIMENSION_NON_DUPLICATION.md) · [Documentation](PROOF_DIMENSION_DOCUMENTATION.md) ·
[Poka-Yoke](PROOF_DIMENSION_POKA_YOKE.md) · [Performance](PROOF_DIMENSION_PERFORMANCE.md) ·
[Risk Assessment](PROOF_DIMENSION_RISK_ASSESSMENT.md) · [Contract](PROOF_DIMENSION_CONTRACT.md) ·
[i18n](PROOF_DIMENSION_I18N.md) · [Adversarial Review](PROOF_DIMENSION_ADVERSARIAL_REVIEW.md)

What the checks assume about the agent, and the optional hardening against a **deliberately hostile** one:
[What Kyklos assumes about the agent](PROOF_AGENT_ASSUMPTIONS.md).

Languages: the table's headings, dimension names and verdict words are fixed English words the tools read; the evidence
under them may be in any language. The rows backed by measuring tools (Test Discipline, the i18n scan, the test names that
cite specification items) read C# on .NET fully and bash scripts for coverage and test names; for other programming
languages those rows rest on the evidence the agent cites. Each dimension's page says what its own check supports, and
[Supported languages and tools](SUPPORT_MATRIX.md) has the full list.

## The Proof Table

Every story ends with a **Proof Table**: one row per quality dimension, in four columns: **Quality Dimension**, **Verdict** (PROVEN, NOT_PERTINENT with a reason, or UNPROVEN), **Evidence** (what was
checked, where, and how) and **Metrics**. The table lives on the story, where reviewers can read it. The agent cannot close a story while any required row is UNPROVEN; only a person can [override](WORKFLOW.md#overrides) that,
and the override is recorded: the whole table with `proof-override`, or [one dimension or one metric](WORKFLOW.md#narrower-override-labels-one-dimension-or-one-metric) with a narrower label such as `test-discipline-proof-override` or `crap-score-proof-override` (the Contract row has [no label of its own](PROOF_DIMENSION_CONTRACT.md#when-the-row-cannot-be-settled)).

**Every dimension carries metrics**: short, labelled figures, each naming the tool that produced it, for example `Story lines (ledger): covered or limited 42 of 42 story lines` or `Duplication (jscpd): 0 clones`. On the tool-gated rows
([Test Discipline](PROOF_DIMENSION_TEST_DISCIPLINE.md), [Non-Duplication](PROOF_DIMENSION_NON_DUPLICATION.md), [Documentation](PROOF_DIMENSION_DOCUMENTATION.md), [Risk Assessment](PROOF_DIMENSION_RISK_ASSESSMENT.md), [i18n](PROOF_DIMENSION_I18N.md), [Adversarial Review](PROOF_DIMENSION_ADVERSARIAL_REVIEW.md)) a PROVEN verdict without them is refused; on every row a verdict without evidence text is refused (a
NOT_PERTINENT row carries its reason instead). Every item of the story's specification (each requirement, use case, failure mode and acceptance criterion) must also appear as its own metric in the row
that proves it, so nothing in the specification can be left silently unproven. Each dimension's page says exactly what its row must carry and which program checks it.

**Four rows are drafted from the remote state**: [Completeness](PROOF_DIMENSION_COMPLETENESS.md), Test Discipline, Non-Duplication and Documentation read the cited deliverable on the remote (its changed files, its commit,
its pipeline), so they cannot be proven while the change exists only on the agent's machine. The close then requires the deliverable merged into the trunk and every commit naming the story on
the trunk. The test evidence is every passing run any source recorded for the story's content; a trunk that moved meanwhile never invalidates it. See [The Kyklos Workflow](WORKFLOW.md).

**Which rows are mandatory depends on the story's kind**, its [`kind::`](STORAGES.md#gitlab-storage-the-ssot-for-team-projects) label (see [Storages](STORAGES.md)); the `type::` label is informational and plays no part. A row outside a kind's set is not required, and a lighter table can never be used for a development story. When the kind
cannot be read, the full development set applies (and a story adopted without a kind is given `development`, see [Storages](STORAGES.md#adoption-of-existing-issues)): an error can only raise the bar.

The table below lists, for every dimension, the **metrics** its row must carry, and for every story kind whether those metrics are **mandatory**:
✅ = the row and all its metrics are mandatory; 🟡 = the row is mandatory, the marked metrics are optional; – = the row is not required for that kind.

| Dimension                                                         | Metrics the row must carry                                                                                                | Development |                                                       Ops                                                       | Analysis | Documentation |
|-------------------------------------------------------------------|---------------------------------------------------------------------------------------------------------------------------|:-----------:|:---------------------------------------------------------------------------------------------------------------:|:--------:|:-------------:|
| [Completeness](PROOF_DIMENSION_COMPLETENESS.md)                   | one metric per requirement, use case, failure mode and acceptance criterion, naming the test (or document) that proves it |     ✅      |                                                       ✅                                                        |    ✅    |      ✅       |
| [Feature Availability](PROOF_DIMENSION_FEATURE_AVAILABILITY.md)   | one metric per requirement, naming the end-to-end test that reaches it through the public interface                       |     ✅      |                                                       ✅                                                        |    –     |       –       |
| [Input Validation](PROOF_DIMENSION_INPUT_VALIDATION.md)           | the rejection tests of each entry point                                                                                   |     ✅      |                                                       ✅                                                        |    –     |       –       |
| [Robustness](PROOF_DIMENSION_ROBUSTNESS.md)                       | one metric per failure mode, plus the boundary and edge-case tests                                                        |     ✅      |                                                       ✅                                                        |    –     |       –       |
| [Resilience](PROOF_DIMENSION_RESILIENCE.md)                       | the failure-injection tests and the retry or recovery settings they cover                                                 |     ✅      |                                                       ✅                                                        |    –     |       –       |
| [Security Posture](PROOF_DIMENSION_SECURITY_POSTURE.md)           | the controls added or touched, each with its formal reference ([CWE](KB.md#standards-catalogues-and-references), OWASP, IEC 62443, CAPEC)                              |     ✅      |                                                       ✅                                                        |    –     |       –       |
| [Defense in Depth](PROOF_DIMENSION_DEFENSE_IN_DEPTH.md)           | for each control, the fallback layer (or the reason there is none)                                                        |     ✅      |                                                       ✅                                                        |    –     |       –       |
| [Observability](PROOF_DIMENSION_OBSERVABILITY.md)                 | the failure paths added and the signal each one emits                                                                     |     ✅      |                                                       ✅                                                        |    –     |       –       |
| [Thread Safety](PROOF_DIMENSION_THREAD_SAFETY.md)                 | the concurrency tests, and the repeat-under-load count of each timing-dependent test file                                 |     ✅      |                                                       ✅                                                        |    –     |       –       |
| [Configurability](PROOF_DIMENSION_CONFIGURABILITY.md)             | the configuration tests, including the refusal of invalid configuration                                                   |     ✅      |                                                       ✅                                                        |    –     |       –       |
| [Test Discipline](PROOF_DIMENSION_TEST_DISCIPLINE.md)             | the share of changed lines a passing run executed, on the [Bridge](COMPONENTS.md#kyklos-bridge) or in CI (`Story lines`: from the Bridge's signed [content ledger](PROOF_DIMENSION_TEST_DISCIPLINE.md#the-content-ledger-what-the-bridge-records-after-every-passing-run), for C# and shell scripts alike), highest [CRAP score](WORKFLOW.md#glossary) when C# changed, the mutation statement (whether mutation testing ran, or why it was not required) |     ✅      | 🟡 coverage and CRAP figures optional when the deliverable cannot be tested, or testing it would be destructive |    –     |       –       |
| [Non-Duplication](PROOF_DIMENSION_NON_DUPLICATION.md)             | clones found and duplicated share, **the attached duplication report**                                                    |     ✅      |                                                       ✅                                                        |    –     |       –       |
| [Documentation](PROOF_DIMENSION_DOCUMENTATION.md)                 | the documents updated, the audience-lint findings                                                                         |     ✅      |                                                       ✅                                                        |    –     |      ✅       |
| [Poka-Yoke](PROOF_DIMENSION_POKA_YOKE.md)                         | each footgun introduced and the rung of its guard                                                                         |     ✅      |                                                       ✅                                                        |    –     |       –       |
| [Performance](PROOF_DIMENSION_PERFORMANCE.md)                     | what was reviewed for speed and memory, each optimisation and the test that keeps it correct, each cache and its determinism and concurrency tests (no fixed metric) |     ✅      |                                                       ✅                                                        |    –     |       –       |
| [Risk Assessment](PROOF_DIMENSION_RISK_ASSESSMENT.md)             | the register items (at least one for every story type except `docs` and `test`; a waiver line alone does not satisfy the close), and the mitigations marked in code against those claimed (a missing `[RiskMitigation RA-nn]` marker is reported as a warning) |     ✅      |                                                       ✅                                                        |    –     |       –       |
| [Contract](PROOF_DIMENSION_CONTRACT.md)                           | how each requirement of the story relates to the contract, citing its nodes by id (no fixed metric); only a story whose Proof Discipline ticks Contract has the row, which needs a project that declares a [contract](CONTRACTS.md) | ✅ when ticked | ✅ when ticked | ✅ when ticked | ✅ when ticked |
| [i18n](PROOF_DIMENSION_I18N.md)                                   | candidates, promoted and ignored texts (promoted + ignored = candidates)                                                  |     ✅      |                                                        –                                                        |    –     |       –       |
| [Adversarial Review](PROOF_DIMENSION_ADVERSARIAL_REVIEW.md)       | the rounds run, the open findings of any severity (must be 0), the review note; the review is the control relied on against a deliberately hostile change ([what Kyklos assumes about the agent](PROOF_AGENT_ASSUMPTIONS.md)) |     ✅      |                                                       ✅                                                        |    ✅    |      ✅       |

Adversarial Review is in every kind's set and the agent can never waive it. The draft keeps it open while the newest
review left a risk item of the story on a `Not checked` line that no earlier verified round covered (the close then
refuses, naming the items), and past four review rounds it ends with a warning that lists the findings per round, so a
review loop that does not converge is seen early; the warning never changes the verdict. As for every row, only a person can override it, and the override is recorded. Why the review, and not signing alone, is
what Kyklos relies on against an agent acting deliberately against you is explained in [What Kyklos assumes about the agent](PROOF_AGENT_ASSUMPTIONS.md).

**What makes the table trustworthy:** the mechanical rows cannot be filled by typing. Their evidence (the content ledger facts of Test Discipline, the tool tokens, the
[review token](ADVERSARIAL_REVIEW.md#how-the-review-token-is-made-and-checked)) is signed by the `Kyklos Bridge` with a key the agent cannot read and bound to the exact content it judged, so a later change makes it stale and a forged one does not verify. Where a
row needs an **attached file** (the duplication report for Non-Duplication), the row must link exactly that attachment. How
the Test Discipline evidence is recorded and checked, for C# and for shell scripts, is on its [page](PROOF_DIMENSION_TEST_DISCIPLINE.md).


## How "proven, not asserted" works

 The agent never marks its own homework. Test coverage, duplication scans, documentation checks and reviews produce signed tokens and attached reports.  
 A claim without its token is refused.

```mermaid
---
config:
  htmlLabels: false
  themeCSS: ".edgeLabel rect { opacity: 1 }"
---
flowchart LR
    W["Agent's work"] --> T["A tool measures it\non the host: \ntests and coverage,\nduplication scan,\ndocumentation pass,\nadversarial review"]
    T --> S["The Kyklos Bridge signs\nthe result with a\nkey only it holds"]
    S --> N["Token and report\nattached to the story"]
    N --> C{"At the close:\ntoken re-computed\nover the current files,\nchange merged\non the remote?"}
    C -->|"yes"| D["Story closed"]
    C -->|"no"| X["Close refused,\nreasons listed"]
```

Each token is a keyed hash (HMAC-SHA256) of what the tool measured, made with a key kept in the operating system's credential store and given only to the [Bridge](COMPONENTS.md#kyklos-bridge), so the agent cannot produce
one by hand, and a file changed after its measurement no longer matches. The rules of the close are in [the workflow](WORKFLOW.md), the rows in [the Proof Table](#the-proof-table), and the rare
exceptions a person may grant in [Overrides](WORKFLOW.md#overrides).

## The owner's Proof Discipline

Every story's header holds a **Proof Discipline** section, filled when the story is created or adopted, from its kind and the
values in force:

```markdown
# Proof Discipline

* [ ] **i18n**
* [x] **Test Discipline**
  * Max CRAP Score: 50
  * Min Coverage: 85%
  * Min Changed-Line Coverage: 100%
* [x] **Documentation**
```

A dimension added after the section existed, today **Performance** and [**Contract**](PROOF_DIMENSION_CONTRACT.md), is written only when it is required. A story whose
section has no line for it was written before it and does not owe its row (no open row is added to its proof); the owner
can still require it by adding `* [x] **Performance**` to the section. Every story created or adopted later carries Performance ticked when its kind requires it, and Contract
ticked, whatever its kind, only while the project declares a [contract file](CONTRACTS.md).

Test Discipline has two coverage lines, but only one floor applies to a story:

- **`Min Coverage`** sets no floor on a story that has a `Min Changed-Line Coverage` line: changing it there
  never changes how many changed lines must run. It is a floor only on an older story without that line, as described below.
- **`Min Changed-Line Coverage`** is the floor of the story's changed executable lines: the share of them that a passing
  test ran, as the [content ledger](PROOF_DIMENSION_TEST_DISCIPLINE.md#the-content-ledger-what-the-bridge-records-after-every-passing-run)
  shows it. A new story is written with the project's default, the Bridge setting `Agile:Proof:ChangedLineCoveragePercent`
  (default `100`). The value written is the floor in force, also when it is the default: it is never read as absent.

A story written before the `Min Changed-Line Coverage` line existed has no such line and keeps the reading it had: every
changed line must run, unless the owner changed its `Min Coverage` line, which then applies to the changed lines too.
The close's verdict, the drafted Test Discipline row and `proof_discipline_get` name the floor applied to the changed lines
and why, for example `floor 100 % (the story's Min Changed-Line Coverage line)`. When the section cannot be read, every
changed line is required and the verdict says why.

Under Test Discipline the owner may also set a **`Mutation Level`** (and, optionally, a **`Min Mutation Score`**):

```markdown
* [x] **Test Discipline**
  * Max CRAP Score: 50
  * Min Coverage: 85%
  * Mutation Level: standard
  * Min Mutation Score: 60%
```

- The level is one of `none`, `basic`, `standard`, `advanced`, `complete`, in any case, with the synonyms `off`/`no`
  (none), `low` (basic), `medium`/`default` (standard), `high` (advanced) and `full`/`max`/`all` (complete). A higher level
  asks for more. With a level other than `none`, the story closes only once a mutation report at that level or higher is
  attached to it (see [Test Discipline](PROOF_DIMENSION_TEST_DISCIPLINE.md#the-mutation-level)).
- A new story gets the line only while mutation testing is on for the project (`KYKLOS_MUTATION_SUSPENDED` is not `1`), with
  the project's default, the setting `KYKLOS_PROOF_MUTATION_LEVEL` (empty means `none`). While mutation testing is suspended
  for the project, the line asks for nothing.
- `Min Mutation Score` is judged only when the line is present; without it the score is shown, never judged.
- Both lines are optional for ever: a story without them, every story written before they existed included, asks for no
  mutation report. An unreadable value (`basci`) is named and changes nothing. Raising the level tightens; lowering it is
  a relaxation only the owner can make, like a lower coverage floor.
- A Bridge older than these lines reads them as unreadable lines: it names them and refuses nothing. Update the Bridge
  before using them.

Under Adversarial Review the owner sets the **`Blocking Severity`**: how severe an open review finding must be before it
holds the close. The line carries its allowed values after its name:

```markdown
* [x] **Adversarial Review**
  * Blocking Severity (Blocker|Major|Minor|Hygiene): Minor
```

- The values are ordered `Hygiene` < `Minor` < `Major` < `Blocker`. An open finding (one no note has settled) holds the
  close, and takes the review's cover from the spec items it names, only when its severity is at or above the value:
  - `Blocker`: only blockers hold the close.
  - `Major`: majors and blockers hold it.
  - `Minor` (the default): every finding holds it.
  - `Hygiene`: every finding and every hygiene item hold it, so a hygiene item must be settled too, with the same notes as a
    finding (for example `Finding H1 of review round 3 accepted`).
- A finding below the value, and below `Hygiene` every open hygiene item, holds nothing and is never hidden: the Adversarial
  Review row lists the newest review's open ones under `Below the blocking severity`, for example
  `F3 (minor), H1 (hygiene): open, below the blocking severity Major`.
- A new or adopted story is written with `Minor`. A story without the line, every story written before it existed
  included, reads as `Minor`, so nothing changes until the owner changes the value. The value is matched in any letter case.
- A value that cannot be read (`Mnior`, a number, a second line) is never replaced by a more lenient one: the Adversarial
  Review row stays open and the close is refused, both naming the allowed values, until the owner writes one of them.
- Only the owner's change counts, as for every other line: an agent's edit is put back to the signed value, and the
  owner's change is shown on the Adversarial Review row with the original value, the new value, who decided and when.
  Raising the value (`Major`, `Blocker`) lets more findings through, so only the owner can make it.
The last item of the section, **`Workflow`**, decides when the story may close and what a red pipeline after the close
does. It has no tick box; its two lines carry their allowed values after their names:

```markdown
* **Workflow**
  * Closing (OnMergeCompletedInTrunk|OnProofComputedLocally): OnMergeCompletedInTrunk
  * Reopening (OnRedCI|Never): OnRedCI
```

- **`Closing`**:
  - `OnMergeCompletedInTrunk` (the default): the story closes only once every merge request or branch it cites is merged
    on the trunk, as always.
  - `OnProofComputedLocally`: the story may close as soon as its proof is complete, before the merge. Every unmerged merge
    request or branch it cites must then have an open merge request, armed to merge when its pipeline succeeds, whose
    head pipeline ran on its head commit and is running, pending or passed. The close is refused, naming what is missing,
    when a merge request is not open, not armed, has no pipeline yet, cannot be read, or its head pipeline failed, was
    canceled or skipped (a quiet push leaves a skipped one: start a pipeline first) or ran on an older commit. The owner's
    override never lets such a close through unwatched. A cited commit must still be on the trunk. The `story close`
    command follows the same setting, so it closes such a story before its merge too; its Trunk Reach check then counts
    the commits the armed merge request's pushed head holds as reached, and still refuses any other commit naming the
    story (one never pushed, or on another branch).
- **`Reopening`** (used only after a close before the merge):
  - `OnRedCI` (the default): when the merge request's current head pipeline (whichever push started it) fails on its
    head commit, or the merge request is closed without merging, the Bridge reopens the story (status doing, phase
    Implementation) and posts a note naming the pipeline, its failed jobs and what to fix. A head pipeline canceled on the
    head commit reopens it the same way, since nothing then proves that commit; a pipeline that a newer push canceled, or a
    skipped one, never does, and the watch goes on until the merge.
  - `Never`: the Bridge only posts that note; the story stays closed.
- The close before the merge posts a note naming each merge request and pipeline it rests on. Each Bridge keeps the list
  of watched merge requests in its own state folder, one file per Bridge and per project it serves, so a restart resumes
  the watch and two Bridges on one account never follow each other's stories; it asks the remote every few minutes, never
  acts on a read that failed, and a merge request it cannot follow never holds back the others. A merge ends the watch
  quietly. A Bridge that cannot keep the list refuses the close before the merge.
- A new story gets the project's defaults, the settings `KYKLOS_PROOF_WORKFLOW_CLOSING` and
  `KYKLOS_PROOF_WORKFLOW_REOPENING` (see [Install and configure](INSTALL_AND_CONFIG.md)). The values are matched in any
  letter case. A value that cannot be read refuses the close, naming the allowed values, until the owner writes one of them.
- Only the owner's change counts, as for every other line. `OnProofComputedLocally` and `Never` are the lenient values, so
  only the owner can choose them; an agent's edit is put back to the signed value.

Every read of an open story brings its section to the current full structure: each dimension, line, kind or Workflow line
it lacks is added with the value a new story of its kind starts with, and every value and tick it holds is kept. That
write changes the section alone: never a label, an assignee or another part of the story. A section with a line that
cannot be read is left as it is, so that line keeps refusing until the owner fixes it.

Under Documentation the section lists one tick box per **documentation kind** the project knows:

```markdown
* [x] **Documentation**
  * [x] **Developer onboarding**
  * [x] **User web documentation**
  * [ ] **User manual**
  * [ ] **Configuration reference**
  * [ ] **Changelog and release notes**
  * [ ] **API reference**
  * [ ] **Operations runbook**
```

- A new story gets one line per kind of the project's catalogue (the setting `KYKLOS_PROOF_DOCUMENTATION_KINDS`; empty
  means the seven built-in kinds above), ticked as the catalogue's default says. A kind of story without the
  Documentation row (analysis) gets none.
- For each ticked kind, a proven Documentation row must cite a changed file of that kind, or carry the agent's line
  `Kind <name>: not affected, <reason>`; see [the per-kind check](PROOF_DIMENSION_DOCUMENTATION.md#per-kind-check). An
  unticked kind asks nothing.
- The owner ticks or unticks a kind like any other line of the section; the agent can ask for a change with
  `proof_discipline_ask` and the subject `Documentation: <kind>`. Unticking the whole Documentation line disables every
  kind with it.
- A story without kind lines, every story written before they existed included, is judged as before. A line that names a
  kind the catalogue does not know, or a kind with no paths, asks nothing and is named. The project's opt-out,
  `KYKLOS_PROOF_DOCUMENTATION_KINDS_CHECK=false`, keeps the lines but judges the row without them.
- A Bridge older than these lines reads them as unreadable lines: it names them and refuses nothing.

The section belongs to the owner of the project, and it applies to that one story. Unticking a dimension disables it, ticking one
requires it, and writing a number changes a threshold, relaxed or tightened. The [Bridge](COMPONENTS.md#kyklos-bridge) alone reads it. An agent can read it and
ask for a change, and cannot change it: an edit by the agent's own account is no change, and the section is restored.

A disabled dimension needs no evidence. A threshold relaxed past the last measured result satisfies the dimension at once, with
no new run, as long as the code is still the code that was measured. Every change is shown in the row it touches, with the
original value, the new value, who decided and when, so a reader never takes it for a measured pass. A change that cannot be
verified counts as no change.

### How a change of the section is judged

The issue tracker records **who** edited a story's description, but not **which part** of it. So the [Bridge](COMPONENTS.md#kyklos-bridge) judges the section by
comparing it with its own signed copy (next section) and by reading the tracker's list of description edits:

```mermaid
---
config:
  htmlLabels: false
  themeCSS: ".edgeLabel rect { opacity: 1 }"
---
flowchart TD
    A["A verb reads the story:<br/>proof_get, proof_validate,<br/>proof_draft, story_close,<br/>proof_discipline_get"] --> B{"Signing key present,<br/>edits and the Bridge's<br/>own account readable?"}
    B -->|"no"| N["No change counts: the story owes<br/>the strictest of creation values,<br/>signed copy and section"]
    B -->|"yes"| C{"Section equal to the signed copy?"}
    C -->|"yes"| U["Section in force as signed"]
    C -->|"no, or removed"| D{"Every description edit since<br/>the copy made by a<br/>configured owner account?"}
    D -->|"yes"| O["Owner's change: in force,<br/>recorded with original value,<br/>new value, who and when; a new<br/>signed copy is written"]
    D -->|"no"| R["Refused: what asks less than<br/>the copy is put back, what<br/>asks more stays; one notice on<br/>the story names why"]
    U --> G["The close gates judge the<br/>table through this ruling"]
    O --> G
    R --> G
    N --> G
```

- **Who counts as the owner:** the accounts listed in the Bridge setting [`Agile:Acceptance:OwnerAccounts`](WORKFLOW.md#bridge-owner-settings). With the list empty,
  no change of the section is the owner's, and every change is refused.
- **What the agent can do:** read the section with `proof_discipline_get` (it says whether the reading is verified and lists the
  owner's decisions), and ask with `proof_discipline_ask`, which posts one tickable comment on the story naming what is asked,
  the measured value, the value wanted and why. A tick changes nothing by itself: only the owner's edit of the section decides.
  No verb writes the section, and a specification text that carries it is refused.
- **When it is judged:** every time a verb that judges or shows the proof loads the story, and again before every save of the
  story, which puts the section back exactly as the ruling says, so no write of the story can change it.
- **A refusal never loosens anything.** When the change cannot be told to be the owner's, the Bridge keeps whatever asks more:
  a tightening that sits in the section stays in force, and only what asks less than the copy is undone.
- **What the user does.** Nothing, in the normal case. To relax or tighten one story, the owner edits the section in the story's
  header from an account listed in `Agile:Acceptance:OwnerAccounts`. When the Bridge says an owner's last word cannot be read
  (an owner edited, then the agent's account edited after the copy was made), the close is refused until an owner edits the
  section again.

The logic lives in the Bridge, in `ProofDisciplineJudge` (the ruling) and `ProofDisciplineDesk` (reading, keeping and signing it).

### The Bridge's signed copy of the section

Next to each story, the [Bridge](COMPONENTS.md#kyklos-bridge) keeps one **note** that holds a signed copy of its Proof Discipline section. You will see it in the
story's notes: it opens with a short text saying what it is, with a link to this section, and the data it holds is folded away under a small
"Signed record" heading, written indented so you can read it. Only the signature matters to the Bridge, never the layout.

- **What it is:** the Bridge's own record of what the section said when it last accepted it. The Bridge needs it to tell a change
  made by the owner from any other change, because the issue tracker records who edited the story's description, and the
  Bridge compares that with the copy.
- **What it records:** who changed the story's proof requirements, to what, and when.
- **Nobody needs to act on it.** Do not edit it or delete it. To change the section, edit it in the story's header, as described
  above. A note that only looks like the copy, or an old copy posted again, is ignored: only a copy that carries the Bridge's
  signature for this story counts, and when several do, the newest one counts.

- **The spec item ids, once the story is past design:** when the story enters Implementation, the copy also records the
  set of item ids the description declares then (requirements, use cases, failure modes, acceptance criteria, risk items,
  fail-open choices), never their text. Ids added later are never added to that set, so whoever added one can remove it
  again. An id leaves the set only through an edit by an owner account; an id whose token is gone from the whole description
  after edits by other accounts only stays owed, and the close names it with its fix. A story moved back to Design drops the
  set, and it is recorded again at the next entry to Implementation. A story whose phase cannot be read (it carries no phase
  label) keeps the set: the answer says the phase could not be read, and nothing is judged on it until the phase reads
  again. When the Bridge's item reader changes version, the first ruling after the upgrade signs the set again under the new
  reader, and an id whose token is gone from the whole description is still judged as a removal, so an upgrade never lets a
  removal made before it pass unseen. Whatever the Bridge cannot judge for certain is reported and never blocks; see
  [Troubleshooting](TROUBLESHOOTING.md#story-close-blocked-signed-spec-items-no-longer-declared).

- **Items the owner set aside:** each line that declares an item may open with a task box (`- [x] R7 ...`); new stories
  and `story_spec_set` write a ticked box on every new item line, the `FAIL-HARD` and `FAIL-OPEN` lines included. A box
  means required: a new item written unticked (`- [ ] R7 ...`) is stored ticked, and `story_spec_set` names it in its answer
  ("a new item is required until the owner unticks it"); an item that still held the template's `<FILL: ...>` text counts
  as new, so the spec that replaces the skeleton stores its first items ticked too. An item line written without a box gets
  a ticked one, so the owner always has a box to untick, and `story_fold` writes the requirement it adds ticked. A line that
  moves its item to another story or records it as dropped (`- R47 — moved to story <n>`, `... — moved to #<n>`,
  `**Moved to ...**`, `- R12: dropped ...`, `- R12 was dropped ...`) keeps no box, since a ticked box would say required;
  a line that moves only the rest of its item (`— rest moved to #902`) is an ordinary required item. An unticked box of an item the story already has is never
  changed, so an owner's untick is never undone; a new item written on the line of such an item keeps that line's unticked box, stays required, and
  `story_spec_set` names it so it can be put on a line of its own. Ticked, or no box at all, the item is required. When an
  owner account unticks the box in the tracker, the item stays in the spec, the close requires no evidence for it, and every
  rendering of the proof shows it on its row as `ignored by the owner`, with who unticked it and when, never as proven. The
  untick counts only when the tracker's own note of it (`marked the checklist item ... as incomplete`) names an owner
  account; an untick by any other account, a box changed together with its text, no owner account configured, or a
  description history that cannot be read leaves the item required and is reported, never refused. The adversarial review
  treats a set-aside item as information only: a finding that names only such items is never blocker or major, never a
  reason for another round, and does not stop a clean claim; a finding on any other item counts as usual. The owner's
  untick needs no new review, test run or token. Once a story is past Design, an item is never deleted to drop it: put
  the line back and ask the owner to untick it (`story_spec_set` warns when its text drops a signed item, and still saves).

- **Boxes added on every read:** older stories declare items on lines with no box. Every time the bridge reads a story, a
  spec item line with no box gets a ticked one, and the bridge stores it with the next write it makes to that story anyway
  (never with a write of its own). This changes no answer: a box-less item is already required, an unticked box is never
  touched, and a line that moves or drops its item, a line in fenced code and a line outside the spec sections keep no box.
  A damaged box that hid its item from the close (`- [ ]R1`, `- [x]R1`, `- [] R1`, `- [ x] R1`) is written as a proper box:
  a clear tick or untick is kept, and an ambiguous box is ticked, so the item counts as required again. Every other line
  comes back exactly as it was, its own line end included (Windows and Unix line ends may be mixed). The repair reads only
  the Markdown, the item identifiers and the section headings, which stay in English whatever language the story is
  written in; the item text may be in any language.

- **Items moved by a residuals split:** the skill `story-residuals-split` moves the unfinished items of a story, word for
  word, into a new story, and calls the bridge verb `story_residuals_split`. The bridge unticks those lines in the old
  story and records the move in a note only it can sign (the agent writes under the same account as the bridge, so the
  account of an untick could not tell the two apart). The proof and the close of the old story then show each moved item as
  `moved to #<n> by a residuals split`, require no evidence for it, and never show it as proven. A record that does not
  verify (another key, another story, an edited id or text) counts for nothing, and a moved line ticked again after the
  split is required again. The owner's untick works as before.

**How the signature works.**

```mermaid
---
config:
  htmlLabels: false
  themeCSS: ".edgeLabel rect { opacity: 1 }"
---
flowchart LR
    K["Credential Manager on the<br/>host: KYKLOS_PROOF_HMAC_KEY"] -->|"Launcher hands it to the<br/>Bridge process only"| BR["Kyklos Bridge"]
    S["Story header: Proof<br/>Discipline section"] --> BR
    E["Tracker: list of description<br/>edits, with account"] --> BR
    BR -->|"HMAC-SHA256 over<br/>'proof-discipline:' + the copy's data"| N["Note on the story, marked<br/>kyklos:proof-discipline,<br/>data plus mac field"]
    N -->|"read back and verified on<br/>every judged load"| BR
```

- **Where the key lives.** The signing key is the [proof signing key](PROOF_DIMENSION_TEST_DISCIPLINE.md#signatures-the-key-and-when-they-are-checked), `KYKLOS_PROOF_HMAC_KEY`. The [`Kyklos Launcher`](COMPONENTS.md#kyklos-launcher) creates it on
  the first launch that needs it (32 random bytes), stores it in the **Windows Credential Manager** under that name, verifies it
  by reading it back, and hands it only to the Bridge process through its environment. It never reaches the agent's container,
  and the Bridge removes it from the environment of every build and test it starts. The Bridge reads it from the environment
  variable named by the setting `Agile:Proof:HmacKeyEnvironmentVariableName` (default `KYKLOS_PROOF_HMAC_KEY`). If the
  credential store cannot keep the key, the launch is refused, because a key that changes at every launch would make every
  ledger fact, token and copy signed before it unverifiable; the one way past is the project's explicit, logged launch parameter
  [`KYKLOS_ALLOW_UNPERSISTED_HMAC`](WORKFLOW.md#launcher-opt-outs). See [Secrets](SECRETS.md).
- **What is signed.** The copy's data is one JSON object: the story, the project, an **anchor** (the number of the newest
  description edit the copy accounts for), the section as it was at creation, the section last accepted, and the owner's
  decisions (each with subject, original value, new value, who and when). The Bridge computes HMAC-SHA256, keyed with the
  signing key, over the text `proof-discipline:` followed by that JSON, and stores the result as the object's `mac` field. The
  prefix makes sure a signed record of another kind (a proof draft record, a [review token](ADVERSARIAL_REVIEW.md#how-the-review-token-is-made-and-checked)) never verifies as a copy.
- **When it is checked.** Every time the Bridge judges the section (see the diagram above): the Bridge reads the story's notes,
  keeps only the copies whose `mac` verifies under its key **and** that name this story of this project, and takes the one
  with the highest anchor. The comparison of the signature is made in constant time.
- **What a failed check causes.** A copy that does not verify is no copy: it is ignored, never trusted. If no valid copy is left,
  the Bridge judges the section against the values the story had at creation and treats any difference as unverified, so it
  counts as no change: the story owes the strictest values it can find, and no dimension is relaxed. A replayed older copy
  loses to the current one, because its anchor is lower. Without a signing key, nothing verifies, and the same strict reading
  applies.
- **How it affects the workflow and the user.** An honest workflow never notices it. The only effect a person can see is that
  a change made from the wrong account, or a section an agent edited, is put back, with one notice on the story naming why. No
  override is needed or offered: the owner simply makes the change again from an owner account.

## Example

A realistic, complete [Proof Table](#the-proof-table-1) of a small development story ("Retry Export": a failed upload is retried with growing waits):

| Quality Dimension    | Verdict          | Evidence                                                                                                                                                                                                    | Metrics                                                                                                                                                                                                                        |
|----------------------|------------------|-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Completeness         | ✅ PROVEN        | R1 by `A_failed_upload_is_retried_three_times_with_growing_waits` (positive) and `A_fourth_failure_stops_the_export_with_the_last_error` (negative); UC1, FM1 and AC1 by their named tests.                 | <kbd>R1 (named tests):</kbd> pass<br><kbd>UC1 (The_second_attempt_succeeds_and_both_attempts_are_logged):</kbd> pass<br><kbd>FM1 (Every_attempt_failing_writes_nothing_partial):</kbd> pass<br><kbd>AC1 (UC1 test):</kbd> pass |
| Feature Availability | ✅ PROVEN        | Reached through the public `export` command; the end-to-end test runs the command against a local test server that fails once.                                                                              | <kbd>R1 (The_export_command_retries_a_failed_upload):</kbd> pass                                                                                                                                                               |
| Input Validation     | ✅ PROVEN        | `RetryOptions` rejects attempts outside 0–10 and a negative wait at start-up (`RetryOptionsValidator.cs:18`).                                                                                               | <kbd>Rejection tests (RetryOptionsValidatorTests):</kbd> 4 pass                                                                                                                                                                |
| Robustness           | ✅ PROVEN        | Boundaries 0 and 10 attempts, a zero wait, a server that closes the connection in the middle of an upload.                                                                                                  | <kbd>FM1 (named test):</kbd> pass<br><kbd>Boundary tests:</kbd> 6 pass                                                                                                                                                         |
| Resilience           | ✅ PROVEN        | The retry itself is the recovery: attempts and back-off are settings; tests inject a timeout and a reset connection and assert recovery; a test setting disables waits.                                     | <kbd>Failure-injection tests:</kbd> 3 pass<br><kbd>Retry settings covered:</kbd> 2/2                                                                                                                                           |
| Security Posture     | ✅ PROVEN        | Attack surface: the upload URL and credentials. The URL is validated against the allowed scheme before the first attempt (`UploadTarget.cs:27`, `[CySec]` CWE-918); no secret is logged in a retry message. | <kbd>Controls (with reference):</kbd> 1 (CWE-918)<br><kbd>Secrets in log lines:</kbd> 0                                                                                                                                        |
| Defense in Depth     | ✅ PROVEN        | If the URL check were bypassed, the HTTP client's allow-list still refuses other hosts (`HttpSetup.cs:40`, `[CySec] Hardens`).                                                                              | <kbd>Controls with a fallback layer:</kbd> 1/1                                                                                                                                                                                 |
| Performance          | ✅ PROVEN        | Hot path: none; the retry runs once per failed upload. The waits are asynchronous, so no thread is held, and the upload stream is reused, not copied, between attempts. | – |
| Observability        | ✅ PROVEN        | Each failed attempt logs the attempt number, the wait and the cause; the final failure is surfaced with the export id.                                                                                      | <kbd>Failure paths with a signal:</kbd> 2/2                                                                                                                                                                                    |
| Thread Safety        | ⬜ NOT_PERTINENT | The retry runs inside one export; no shared state is added.                                                                                                                                                 | –                                                                                                                                                                                                                              |
| Configurability      | ✅ PROVEN        | `MaxAttempts` and `FirstWait` have defaults, are validated, and can be overridden per environment; an invalid value stops the start-up.                                                                     | <kbd>Configuration tests:</kbd> 5 pass (2 refusals)                                                                                                                                                                            |
| Test Discipline      | ✅ PROVEN        | Content ledger at the story head: every changed C# line ran under a passing Bridge run. The timing-dependent test file ran 5 times under CPU load (`run_tests` repeat 5, load 4). Mutation: not required (no security-sensitive code changed). | <kbd>Story lines (ledger):</kbd> covered or limited 42 of 42 story lines<br><kbd>CRAP (max, get_coverage):</kbd> 12.0<br><kbd>Repeat under load (UploadRetryTests):</kbd> 5/5<br><kbd>Mutation:</kbd> not required (no security-sensitive code changed) |
| Non-Duplication      | ✅ PROVEN        | jscpd over the 3 changed files: no clone; the existing back-off helper was reused instead of a new one.                                                                                                     | <kbd>Duplication (jscpd):</kbd> 0 clones, 0%<br><kbd>Report:</kbd> `jscpd-report.json` (attached)                                                                                                                              |
| Documentation        | ✅ PROVEN        | The README's export section documents the two new settings; the audience lint is clean.                                                                                                                     | <kbd>Docs updated (update-docs):</kbd> 1<br><kbd>Audience lint:</kbd> 0 findings                                                                                                                                               |
| Poka-Yoke            | ✅ PROVEN        | Footgun: a retry loop with no limit. Guard: the attempts are a validated range, so an unbounded loop cannot be configured (rung: refused at the boundary).                                                  | <kbd>Footguns introduced:</kbd> 1<br><kbd>Guard rung:</kbd> refused at the boundary                                                                                                                                            |
| Risk Assessment      | ✅ PROVEN        | RA-01 (a retry storm against the server) mitigated by the capped attempts and growing waits, marked `[RiskMitigation RA-01]` in `UploadRetry.cs:22`; RA-02 (no new public exposure) process-only.           | <kbd>Register items:</kbd> 2<br><kbd>Mitigations marked:</kbd> 1/1                                                                                                                                                             |
| i18n                 | ✅ PROVEN        | The new user-facing error message is in the resources (English and Italian); the two log lines are excluded by rule.                                                                                        | <kbd>Candidates (scanner):</kbd> 3<br><kbd>Promoted (scanner):</kbd> 1<br><kbd>Ignored (scanner):</kbd> 2                                                                                                                      |
| Adversarial Review   | ✅ PROVEN        | Round 1 found one major (the wait was not cancelled on shutdown), fixed; round 2 clean. Token verified by the Bridge.                                                                                       | <kbd>Rounds:</kbd> 2<br><kbd>Open blockers or majors:</kbd> 0<br><kbd>Review note:</kbd> round 2, clean                                                                                                                        |

**Tally: 17 PROVEN · 1 NOT_PERTINENT**

## Related pages

[What Kyklos assumes about the agent](PROOF_AGENT_ASSUMPTIONS.md), [Adversarial reviews](ADVERSARIAL_REVIEW.md), [The Kyklos workflow](WORKFLOW.md), [Hooks and skills](HOOKS_AND_SKILLS.md),
[Stories and epics](AGILE.md), [Secrets](SECRETS.md), and [the README](https://github.com/DogmaSolutions/Kyklos/blob/main/README.md) for the full list.
