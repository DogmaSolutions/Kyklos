# The complete Kyklos (Agile SSDLC-based) workflow

[← Back to the README](https://github.com/DogmaSolutions/Kyklos/blob/main/README.md)

From an idea to a merged, proven change, every step below is either done by a tool or checked by one.

> **[✨ Start]** → (1) Requirements & (2) Design → (3) Implementation → (4) Testing → (5) Deployment & (6) Review → **[🎉 Close]**


**Kyklos behaviour and underlying rules change to fit the needs of the story kind, the project topology, and many other parameters**.

While the phases *(1) Requirements*, *(2) Design* and *(3) Implementation* are almost identical for all scenarios, the phases *(4) Testing*, *(5) Deployment* and *(6) Review* are handled differently to
guarantee the maximum level of trust in the final result for that specific scenario.

> In the charts below, you will realize how in *Kyklos* the workflow is more focused on the **Quality Assurance** area.  
> The *(4) Testing*, *(5) Deployment* and *(6) Review* phases are more decision-driven and contain many more steps than *(1) Requirements*, *(2) Design* and *(3) Implementation*.  
> **This is by design, and it's exactly what an Agile SSDLC workflow entails.**

**Languages.** The workflow itself (stories, phases, branches, merge requests, reviews, the close) works for a project in any programming language. The checks that measure code do not: the host builds and test runs, line coverage, the CRAP score and mutation testing are complete for C# on .NET (NUnit, xUnit or MSTest; coverlet; Stryker.NET), line coverage also covers bash scripts (bashcov), and code in other languages is not measured. Stories and the Proof Table use fixed English headings and words, and the agent's instructions and every message are in English. See [Supported languages and tools](SUPPORT_MATRIX.md).

## Glossary

Before we start, let's clarify some terms used in the diagrams below:

- [**Code coverage**](https://en.wikipedia.org/wiki/Code_coverage) counts which lines the tests executed. Kyklos judges the lines the story itself changed, measured on the real host or in CI:
  the share of them a passing test ran must reach the story's floor. Coverage is treated as a floor; whether the tests can actually fail is checked separately.
- [**CRAP score**](https://testing.googleblog.com/2011/02/this-code-is-crap.html) (Change Risk Anti-Patterns) combines a method's complexity with how well it is tested:
  `CRAP = complexity² × (1 − coverage)³ + complexity`, with coverage expressed as a fraction between 0 and 1. A simple, well-tested method scores low; a
  complex, untested one scores very high. Any method above the project's ceiling (for example 35) fails the gate, so complex code has to be either simplified or tested.
- [**Mutation testing**](https://en.wikipedia.org/wiki/Mutation_testing) deliberately introduces small faults into the code (flip a comparison, drop a line) and checks that at least one test fails for
  each. It measures whether the tests really check
  behaviour, not just run it. Because it is expensive, Kyklos requires it only for changes to security-sensitive code (code annotated as a security control), once per story before the merge; a
  project's policy can suspend it.
- **Risk assessment**: each story keeps a numbered [risk register](PROOF_DIMENSION_RISK_ASSESSMENT.md) (see [Storages](STORAGES.md)), judged against the regulations the project declared (for
  example [IEC 62443-4-1](https://www.isa.org/standards-and-publications/isa-standards/isa-iec-62443-series-of-standards) secure development
  practice, [NIS2](https://eur-lex.europa.eu/eli/dir/2022/2555/oj) risk management, the
  [EU Cyber Resilience Act](https://eur-lex.europa.eu/eli/reg/2024/2847/oj)). Each mitigating piece of code carries a marker naming its risk item, and security controls are annotated with a formal
  reference ([CWE](https://cwe.mitre.org/), [OWASP Top 10](https://owasp.org/www-project-top-ten/), IEC 62443, [CAPEC](https://capec.mitre.org/)), so
  the control inventory can be listed with a single search.
- **Adoptable and adopted stories**: an issue without the `story` label is not a story, so it is neither adoptable nor adopted. An issue with the label is
  *adopted* only when all four hold: the words a person wrote are quoted verbatim, the description follows the story template, the type, kind, severity,
  phase and (while it is open) status labels are applied, and it is attached to an epic. Until then it is *adoptable*, for example a story someone created by
  hand in GitLab. `story adopt` completes only what is missing and keeps everything the story already has: content that does not fit the template is kept
  word for word in a quoted section, and the agent restructures the story from it. Adoption sets the status to "to do", never "in progress", because adopting
  a story does not start it; running it again on an adopted story changes nothing. Until a story is adopted, the tools refuse to change it and name what it
  lacks, and the next-work list and the health check show it as work to adopt.
- **Commits and merge requests**: all the work of a story happens on its own `feature/story-<id>-<slug>` branch, in commits that follow [Conventional Commits](https://www.conventionalcommits.org/) and
  name the story. The trunk is never
  edited directly: the branch is pushed with a merge request that is created already *armed* (set to merge automatically as soon as the pipeline is green), and CI merges it into the trunk only when the pipeline is green. Arming is refused unless the branch
  already contains the trunk's current head (or the trunk's new commits touch none of the branch's files), so what the pipeline tested is what lands. A repository with no pipeline merges the
  request through the [Bridge](COMPONENTS.md#kyklos-bridge) once it is mergeable; a project where the agent may not push has a person push it (see the diagrams below).
  Only the push that arms the merge request runs the pipeline: a push that only saves work (a backup, a review fix, a merge of the trunk) carries `-o ci.skip`, and a commit
  already pushed that way gets its pipeline from the Bridge's `ci_pipeline_trigger` (see Quiet push in [Hooks and skills](HOOKS_AND_SKILLS.md)).
- **Documentation generation**: before the review, a documentation pass finds every document the change affects (README, user manual, API and configuration references) and brings it up to date; a
  lint then checks that each document suits its audience, so a public document never carries internal details.
- **[Adversarial review](ADVERSARIAL_REVIEW.md)**: a fresh reviewer, preferably on a different model, tries to break the change. Findings send the work back to development; the loop runs at most **3 rounds** (see [Adversarial
  reviews](ADVERSARIAL_REVIEW.md)). For code that coverage measures, the review on record must be newer than the last change of that code the remote received, so it runs on the pushed change.
- **[Design review](#design-reviews-what-they-check-when-they-block)**: a fresh reviewer, preferably on a different model, reads the story's written design in the Design phase, before any
  code, and posts its own report on the story. It checks that every goal can be reached and every test scenario can be reproduced. It is advisory: its findings block nothing by themselves, and it
  is required in one case only, after a code review round repeats a finding in the same mechanism (see [Design reviews](#design-reviews-what-they-check-when-they-block)).
- **Proof generation**: at the end, the [Bridge](COMPONENTS.md) assembles the story's [*Proof Table*](PROOF.md) from the evidence it holds (the content ledger's Test Discipline verdict, tool tokens, the [review token](ADVERSARIAL_REVIEW.md#how-the-review-token-is-made-and-checked), the pipeline) and
  leaves only the judgement
  rows to the agent; the close verifies every token before the story can be closed. The deliverable must be merged into the trunk on the remote and every commit naming the story must be
  on the trunk; the test evidence is every passing run any source recorded for the story's content, never thrown away because the trunk moved (see the diagrams below).
- **Legal frameworks**: the risk assessment and the security annotations are judged against the frameworks the project declares. Kyklos supports [**IEC
  62443-4-1**](https://www.isa.org/standards-and-publications/isa-standards/isa-iec-62443-series-of-standards) (secure product development
  lifecycle), the [**NIS2 Directive**](https://eur-lex.europa.eu/eli/dir/2022/2555/oj) (cybersecurity risk management and incident handling) and the [**EU Cyber Resilience
  Act**](https://eur-lex.europa.eu/eli/reg/2024/2847/oj) (security requirements for products with digital elements), with controls
  referenced to [**CWE**](https://cwe.mitre.org/), [**OWASP Top 10**](https://owasp.org/www-project-top-ten/), **IEC 62443** and [**CAPEC**](https://capec.mitre.org/).

# Agile story SSDLC workflow

A story is not done when its code works on the agent's machine, and not even when its branch is pushed.  
In *Kyklos* a story closes only when its change is **merged into the trunk on the remote** (the shared Git server, for example [GitLab](https://about.gitlab.com/)), and the evidence for the close is
taken from that merged state.  
This page explains the rules the close applies, which rows of the [Proof Table](PROOF.md) depend on them, and how the flow works in each kind of project.

## The cardinal rules the workflow applies

The workflow is enforced by [hooks](HOOKS_AND_SKILLS.md#how-a-hook-decides), [skills](HOOKS_AND_SKILLS.md#how-the-agent-knows-what-to-do-skills) and driven through the [`Kyklos Bridge`](COMPONENTS.md), which **checks every rule below mechanically**. A fact the Bridge cannot read (the remote does not answer, a history cannot be read)
refuses the close: it is never read as "fine". The only way past rules 1 to 4 (below) is an [*override label*](#the-owners-proof-override-label) that a **person** applies on the story (see [Overrides](#overrides) for every kind of override), and that override is recorded; the conditions
listed under *Other close conditions* cannot be overridden at all.

### Rule 1: The deliverable is on the remote, and merged

The workflow names the story's **deliverable**: the merge request, the commit or the branch that carries the change. It may live in the story's own project or in another one (written
`group/project!<number>` for a merge request, `group/project@<commit>` for a commit). Every item named must be **merged into a trunk on the remote**:

- a commit that exists only in a local checkout is refused ("push it");
- a branch or commit that is pushed but whose merge request has not merged yet is refused ("wait until it merges");
- a merge request that is still open is refused, and when it is stuck the refusal says why.

Being pushed is not enough: a story closed while its merge request was still open would record "done" for work that never shipped.

### Rule 2: No commit of the story is left behind

Every commit whose message names the story in its `Refs:` line must be reachable from the trunk: `develop` or `main` in a [GitFlow](https://nvie.com/posts/a-successful-git-branching-model/)
repository (a hotfix lands on `main` first), `main` in a [trunk-based](https://trunkbaseddevelopment.com/) one. The check fetches from the remote first, then looks at every local branch, every remote
branch and every worktree, and in a companion topology (see [Project topologies](TOPOLOGIES.md)) it checks the nested source repository. Code is judged by one rule in every repository, the companion included: a C# file stays code unless no project can build it (a probe kept with handover notes is no code), and scripts and their tests are code wherever they live. So a companion's own commits naming the story are judged by the close gates (fresh review, coverage, Test Discipline) like any other work, each dated by the push that brought it to the companion's trunk. A companion that declares no nested source, or a companion story whose own commits change no code and that cites no source deliverable, is refused rather than passed.  
A change that reached the trunk through a rebase, a cherry-pick or a squash merge counts as reached. A commit that was abandoned on purpose is settled by deleting its branch.
A story whose Proof Discipline closes it before its merge (`Closing: OnProofComputedLocally`, see [PROOF.md](PROOF.md)) counts the commits held by the pushed head of an armed merge request of its own branch as reached, since that merge request carries them to the trunk; a commit that was never pushed, or sits on another branch, is still refused.

This catches the fix that was committed, named after the story, and then forgotten on a branch nobody merged.

### Rule 3: Every source of evidence adds up

The close asks for reasonable effort on the purpose of the story, not certifiable perfection, so valid evidence is never thrown away:

- **[Test Discipline](PROOF_DIMENSION_TEST_DISCIPLINE.md)** has one answer, the [content ledger](PROOF_DIMENSION_TEST_DISCIPLINE.md#the-content-ledger-what-the-bridge-records-after-every-passing-run)'s verdict. Every source writes to it: the Bridge's runs on the host and the CI pipelines of the branch.
  Each is optional and at least one is needed; when both exist their facts add up, a line counting as run when any passing run ran it. The sources never disagree.
- **A fact holds for the content it measured.** The trunk moving, another story merging or time passing never invalidates it, and nothing is measured again on the trunk. Only a change of a
  line's own content (an edit, or a merge that resolved a conflict in it) or of the tests that ran it asks for a new run, and the answer names the file.
- **The other tool tokens** ([Non-Duplication](PROOF_DIMENSION_NON_DUPLICATION.md), [Documentation](PROOF_DIMENSION_DOCUMENTATION.md)) are judged over the files the cited deliverable changes, as the remote reports them.
- **Merge safety is a separate question**, answered at the merge: the merge request's pipeline runs on the combined result, and when another story changed the same files the two merge one
  at a time (rule 5).

### Rule 4: The review saw the finished code

For a development story whose change touches code that the coverage run measures, the [adversarial review](ADVERSARIAL_REVIEW.md) on record must be **newer than the moment the remote received the
last change to that code**. That moment is taken from the merge request that carried the commit, a time the server records and the author cannot set.

Two consequences:

- a fix pushed after the review needs a new review before the close, unless the review report names the commit it reviewed (`Reviewed head:` with the full commit id), that commit belongs to the story's own merge request, and it contains the later commit: work reviewed before it was pushed then counts as reviewed. With such a head, a commit pushed while the review was running that the head does not contain needs a review too, even though the remote received it before the review note;
- such code must reach the trunk **through a merge request**: a code commit that arrived on the trunk without one has no recorded arrival time, and the close refuses it.

### Rule 5: A merge request merges itself, and only on the merged result

Where the repository has a pipeline, the agent never merges by hand:

- the merge request is created **armed** ("merge when the pipeline succeeds"), and the server merges it once the pipeline is green; a hand merge of an armed, merged or closed request is refused;
- arming is refused unless the branch already contains the trunk's current head, merging the trunk's current head into it changes no file (the tree rule: no new pipeline is needed then), or the trunk's new commits touch none of the branch's files and no build-wide file (the CI definition, build and
  package configuration, project and solution files, tool versions). A trunk file the branch already holds with the same content does not count, and a build-wide file the branch changed itself
  was tested by its own pipeline. A merge request pipeline tests the branch, not the branch merged into today's trunk, so this rule makes sure that what the pipeline tested is what lands;
- arming is also refused when the change touches C# code or shell scripts and the [Test Discipline](PROOF_DIMENSION_TEST_DISCIPLINE.md) verdict for the branch head is not `authentic` (the same verdict the close reads). When arming is refused for one of these reasons, the merge request is created
  unarmed, and the agent arms it once the reason is fixed.

Arming the merge request, retrying a failed job and closing the story are the agent's own steps; the agent does not hand them to the person. When the person says something that shifts a duty ("I'll merge these", "don't push"), the agent records it on the story as valid for this item only, unless the person says explicitly that it is a standing rule; an earlier statement never outranks the current policy.

### Other story close conditions

The story close also refuses a story that never left the Requirements or Design phase, a reopened story with no note explaining why the earlier proof passed, and a fix story that does not record the
rule it violated and where else the same mistake was looked for.

### How the close checks the rules

The agent closes a story with the story tool (`story close <id>`), which hands the request to the [Bridge](COMPONENTS.md)'s close verb. The Bridge gathers every fact first, then judges every gate, and answers with one list of findings: an empty list is the only green light.

```mermaid
---
config:
  htmlLabels: false
  themeCSS: ".edgeLabel rect { opacity: 1 }"
---
flowchart TD
    A["Agent runs story close"] --> B["Bridge resolves the story's<br/>project and repository"]
    B -->|"project not served"| X1["Refused: PROJECT-NOT-SERVED"]
    B --> C["Bridge reads the facts: story,<br/>notes, label history, cited<br/>deliverables on the remote, trunk<br/>history, tokens, content ledger"]
    C -->|"a fact cannot be read"| X2["Refused, naming the fact"]
    C --> D{"Owner's proof-override label<br/>granted, with a named cause?"}
    D -->|"no"| E["Judge rules 1 to 4 and the proof<br/>gates: Remote Truth, Trunk Reach,<br/>tokens re-hashed with the host<br/>key, Test Discipline verdict,<br/>fresh review, phase walk"]
    D -->|"yes"| F["Those gates are waived and<br/>the waiver is recorded"]
    E --> G["Judge the gates no override<br/>lifts: phase past Design,<br/>reopen root cause,<br/>fix-the-class record"]
    F --> G
    G -->|"any finding"| X3["Close refused: the story stays<br/>open, every finding listed"]
    G -->|"no finding"| H["Story closed, the proof<br/>note and the close record<br/>stay on the issue"]
```

- **Where the facts come from.** The deliverable, its merge request, its pipeline and the story's notes and label history are read from the tracker (for example GitLab) with the story token the Bridge holds on the host (see [Secrets](SECRETS.md)); the agent's container never holds that token. The trunk history is read from the repository after a `git fetch` (a failed fetch refuses). The tool tokens are re-computed from the files in the host's copy of the project; Test Discipline is the content ledger's verdict for the story's changed lines.
- **How the tokens are checked.** Every token is an HMAC-SHA256 (a keyed hash) of a text the Bridge builds: for the file tokens, the sorted list of `path:hash` lines of the files the token covers; for the [review token](ADVERSARIAL_REVIEW.md#how-the-review-token-is-made-and-checked), `advreview:<story>:<hash of the report>`. The key, [`KYKLOS_PROOF_HMAC_KEY`](PROOF_DIMENSION_TEST_DISCIPLINE.md#signatures-the-key-and-when-they-are-checked), lives in the operating system's credential store and reaches only the Bridge process, so a token cannot be made by hand. At the close the Bridge re-computes each token over the current files and compares the two in constant time. The computation lives in `bridge/src/DogmaSolutions.ProjectManagement.Agile.Ssdlc/ProofTokenBinding.cs`; the close decision in `StoryCloseEvaluator.cs` beside it.
- **What a failure causes.** A refused close changes nothing: the story stays open in its phase, the refusal names every finding, and the [Stop rules](HOOKS_AND_SKILLS.md#forced-productivity) keep the agent working on it (an open story is open work). A token that no longer matches (a file changed after it was measured) needs a new measurement; a deliverable not yet merged needs the merge; a missing review needs a review.
- **Draft the proof before the final review.** The agent drafts the [Proof Table](PROOF.md) on the pushed branch before it asks for the final [adversarial review](ADVERSARIAL_REVIEW.md). The draft names every use case or other item of the specification that no test names yet, so the missing test is written while the code still moves and goes into the same review round, instead of turning up at the close.
- **A use case is proved only by a test that names it** (in a story that has tests; a documentation, analysis or data-only story keeps its tool receipt). A test run, a green pipeline or a record of a run on the host never replaces that test, because none of them says which test exercised the use case. A run in the real environment is welcome extra evidence on top of the named test, never instead of it. Two items have no test of the story's own to name them, and the specification marks each on its line: a check only a person can make (`(real environment: person)`, covered by the owner's ticked note) and a run in a consumer project's pipeline (`(real environment: consumer <group/project> job <job name>)`, covered by a passing run of that job after the change was delivered; see [Completeness](PROOF_DIMENSION_COMPLETENESS.md)).
- **What the user does.** Usually nothing: the agent fixes what the findings name. A person is needed for an item only a person can check, which the owner confirms by [ticking a note](PROOF_DIMENSION_COMPLETENESS.md#how-it-is-checked), and for a genuine exception, through the owner's [override label](#the-owners-proof-override-label), never through a switch the agent sets. The agent offers the user only options the close can read: for a review that still has findings, one more review round, [a note that settles one finding](PROOF_DIMENSION_COMPLETENESS.md#how-it-is-checked) (moved to an open story, fixed in a named commit, or accepted by the owner's tick), or the override label; never "accept the review as it is" or "cite the run instead", which the close would refuse after the user agreed.

The repository the rules judge is always the **item's own** repository: the Bridge maps the repository's origin address to one of the projects it serves (a renamed project's old address is accepted with a warning that names the command to repoint it). A command run in a repository the Bridge does not serve (a scratch clone, another team's repository) is **not judgeable**: the Bridge answers `PROJECT-NOT-JUDGEABLE` or `PROJECT-NOT-SERVED` and never judges it as another project. A rule that needs the Bridge's answer to decide, such as arming a merge request or merging on a green pipeline, then refuses and says why.

## Design reviews: what they check, when they block

Many stories that fail to close were designed that way: a goal the story cannot reach with the tools it has, or a test scenario nobody can reproduce. A design review catches this before any
code is written. A fresh reviewer, preferably on a different model from the author, reads the story's description and spec in the Design phase and posts its report on the story itself, with the
[Bridge](COMPONENTS.md#kyklos-bridge) verb `designreview_post`. The author never carries the report, so it reaches the story as the reviewer wrote it. A reviewer without that verb returns its
report, and the author posts it with a line saying it was transcribed.

```mermaid
---
config:
  htmlLabels: false
  themeCSS: ".edgeLabel rect { opacity: 1 }"
---
flowchart TD
    A["Requirements and Design:<br/>the spec and the approach<br/>are written"] --> B{"Design review?<br/>Optional, advisory"}
    B -->|"yes"| C["A fresh reviewer posts<br/>its report on the story"]
    C --> D["The author fixes or rebuts<br/>each finding in the description"]
    D --> E["Implementation"]
    B -->|"no"| E
    E --> F["Adversarial review round<br/>on the code"]
    F --> G{"A finding repeats an earlier<br/>one in the same mechanism?"}
    G -->|"no"| H["Fix and review again,<br/>or clean: on to the close"]
    G -->|"yes"| I["The author posts a design note<br/>naming the authoritative source"]
    I --> J["Design review of that note:<br/>required here, only its<br/>posting is checked"]
    J --> K["The next review round<br/>can be minted"]
```

**When it blocks.** A design review is advisory. Its report is a note on the story: it has no token and no row in the [Proof Table](PROOF.md), and its findings block nothing by themselves.
The Bridge requires one in a single case. When a code review round finds a defect in the same mechanism as an earlier round (see [Adversarial reviews](ADVERSARIAL_REVIEW.md)), the next code
review round is minted only after the author posted a design note naming the authoritative source the redesign uses, and a design review was posted after that note. Only that the design review
was posted is checked, not that it found nothing, so a design review can never hold a story on its own findings. Running a design review before every piece of code is a choice a team may make;
Kyklos does not require it.

**What the design reviewer checks.** The reviewer's instructions (the `ssdlc-adversarial-review` skill) say, in short:

- **Ordinary mistakes, not attackers.** A finding is serious (*blocker* or *major*) only when the reviewer states a practical way it happens, such as a wrong input, a missed step, a busy machine
  or a restart. A contrived or improbable case is *minor* or a hygiene note and never holds up the code.
- **Every goal is reachable.** Each requirement and acceptance criterion can be met with the project's real tools, permissions and environment, by this story alone. A part that waits on another
  team's release, an outage or a person's hardware must be named as a step for the owner.
- **Every test scenario is reproducible.** Each use case and failure mode names a check that runs the same way every time where the story is proven (its CI or a named machine), using fake clocks
  or waits for a state instead of timing races. A forged record, a real outage or a promise that something never happens is not a test scenario.
- **A spec item that fails these is a finding**, serious when it would stop the close, and the finding proposes a realistic replacement: a narrower criterion, a check that can run, or an owner step.
- **No nitpicks and no over-engineering.** Wording, style and taste are not findings. The reviewer does not propose a new gate, setting, switch, mode or abstraction unless a stated practical failure
  needs it, and prefers the smallest change that removes the failure.
- **No new traps.** Before proposing anything, the reviewer checks that it adds no new blocking condition, no manual step the agent cannot do, no state that can get stuck and no control that is off
  by default. A proposal that adds one says so and why it is worth it.
- **Bounded.** One round, plus at most one confirming round.

**How the author answers.** The author answers every finding in the story's description: fixed (the spec changed), or rebutted with evidence. The next reviewer judges each rebuttal and does not
repeat a finding whose rebuttal holds. The story authoring guidance (the `ssdlc-story` skill) asks the author for the same thing up front: only goals that can be reached and scenarios that can be
reproduced.

## Which Proof Table rows depend on the remote

The [Bridge](COMPONENTS.md#kyklos-bridge) drafts part of the [Proof Table](PROOF.md) itself, from the evidence it holds ([`proof_draft`](PROOF_DIMENSION_COMPLETENESS.md#how-it-is-checked)). Four of the drafted rows read the cited deliverable **on the remote**, so they cannot be
proven while the change exists only on the agent's machine:

| Row                                                         | What it needs from the remote                                                                                                                                               |
|-------------------------------------------------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| [**Completeness**](PROOF_DIMENSION_COMPLETENESS.md)         | the cited deliverable is on the remote; when it has a pipeline, that pipeline is green; the tests (or the review) name every item of the specification                      |
| [**Test Discipline**](PROOF_DIMENSION_TEST_DISCIPLINE.md)   | the files the deliverable changes, read from the remote; the content ledger's verdict over their changed lines, from every source of evidence (rule 3) |
| [**Non-Duplication**](PROOF_DIMENSION_NON_DUPLICATION.md)   | the Non-Duplication token over the files the deliverable changes, and the attached duplication report                                                                       |
| [**Documentation**](PROOF_DIMENSION_DOCUMENTATION.md)       | the changed documents, linked at the deliverable's commit on the remote; the Documentation token when source code changed too                                               |

The [**Adversarial Review**](PROOF_DIMENSION_ADVERSARIAL_REVIEW.md) row depends on the remote too, through rule 4. The other rows are judgements the agent writes with its evidence; the close still applies rules 1 to 5 to the whole story.

A row the Bridge cannot prove stays open, with the reason: for example *"no cited deliverable is on the remote"*. So an agent that says "these rows can only be proven once the code is on the
remote" is right.

## Overrides

Every check in Kyklos is **on by default**, and a check that cannot run refuses instead of passing. That is what makes the evidence trustworthy, but real projects meet real exceptions: a
release merge that must touch a trunk, a coverage tool that cannot measure one line, a repository with no issue tracker. For those moments Kyklos offers **overrides**. Each kind is built
around the same three promises:

- **Someone accountable decides.** The strongest overrides can only be granted by a person (the project's owner), through an act the agent cannot imitate. The weaker ones can be set by the agent, but only for one command, and the use is recorded.
- **It is visible.** Every override names itself in the answer that it lifted, and leaves a trace that can be listed later.
- **It is bounded.** It lifts one named check, for one story, one command or one project, and never the checks that protect against losing work or leaking secrets.

This section lists **every** kind of override the product offers, from the strongest to the weakest. The table is the summary; each kind is explained below with its use case and an example.

| Kind | What it lifts | Who may grant it | How | How long it lasts | How it is audited |
|---|---|---|---|---|---|
| [Owner's `proof-override` label](#the-owners-proof-override-label) | most close gates of one story | a person other than the closing agent | a label on the story, plus an `Override cause:` line | while the label stays on the story | the tracker's label history, the cause line, `override_audit` |
| [Narrower `<dimension>-proof-override` and `<metric>-proof-override` labels](#narrower-override-labels-one-dimension-or-one-metric) | the findings of one proof dimension, or of one Test Discipline metric, of one story | a person other than the closing agent | a label on the story, plus an `Override cause:` line | while the label stays on the story | the tracker's label history, the cause line, the close's answer, `override_audit` |
| [`push-override` and `merge-override` labels](#the-push-override-and-merge-override-labels) | the push rule, or the merge-on-green rule, for one story's branch | a person other than the agent | a label on the story | while the label stays on the story | the tracker's label history; the answer names it |
| [`proof-grandfather` label](#the-proof-grandfather-label) | the format rules of a migrated, historical close | a person other than the agent | a label on the story | permanent for that story | the tracker's label history |
| [The owner's tick on a note](#the-owners-tick-on-a-note) | one finding of an [adversarial review](ADVERSARIAL_REVIEW.md) the owner accepts, or one item only a person can check | an owner account | ticking the note's box | that finding of that review round; for an item, until the delivered work is pushed again | the note and the tracker's record of who ticked it |
| [One-shot override markers](#one-shot-override-markers) | one refusal of one rule, for one command | the agent itself | `override-marker.sh set <name> <scope>` | one use, at most 10 minutes (`automerge-coverage-ok` holds longer, see below) | the message of the hook that spent it, in the session transcript |
| [Inline escapes](#inline-escapes-for-raw-api-writes) | the raw-write rules for an existing issue or a proof note | the agent itself | `AGENT_MSG_RAW_OK=1` or `PROOF_RAW_OK=1` on the command | one command | the escape audit log |
| [Greppable opt-out switches](#greppable-opt-out-switches) | a whole check, for one project | the person (the agent only after the person confirms) | a line in `.claude/standards.env`, or the [launcher](COMPONENTS.md#kyklos-launcher) configuration | until the line is changed back | Claude Code's confirmation dialog, an audit note on the story |
| [The owner's Proof Discipline](#the-owners-proof-discipline) | a dimension or a threshold of one story | the project owner | editing the story's [Proof Discipline](PROOF.md#the-owners-proof-discipline) section | that story | the Bridge's signed copy; the row shows the change |
| [Bridge owner settings](#bridge-owner-settings) | proof rules for every story the Bridge serves | the person who owns the host | the project's configuration in the Launcher, or the environment of a Bridge started by hand | until changed back | the configuration's change history |
| [Launcher opt-outs](#launcher-opt-outs) | a launch or Bridge start check | the person at the launcher | the launcher configuration or its `appsettings.Production.json` | until changed back | the launch output, the Bridge or launcher log |

```mermaid
---
config:
  htmlLabels: false
  themeCSS: ".edgeLabel rect { opacity: 1 }"
---
flowchart TD
    R["A check refuses"] --> Q1{"Is the refusal right?"}
    Q1 -->|"yes"| FIX["Fix the cause: no override"]
    Q1 -->|"no: a defect of the check,<br/>or a genuine exception"| Q2{"What is being decided?"}
    Q2 -->|"a story's close gates"| L1["The owner applies<br/>proof-override and names the cause"]
    Q2 -->|"a push or a merge of a story branch"| L2["The owner applies<br/>push-override or merge-override"]
    Q2 -->|"one command a rule misreads"| M["The agent sets the one-shot<br/>marker the refusal names"]
    Q2 -->|"a check that does not fit<br/>the project at all"| S["The person sets the opt-out<br/>switch, confirmed in Claude<br/>Code's dialog"]
    Q2 -->|"a threshold of one story"| PD["The owner edits the<br/>story's Proof Discipline"]
    L1 --> T["The trace stays on the story"]
    L2 --> T
    M --> T2["The hook's message names<br/>the spent override"]
    S --> T3["An audit note is posted on<br/>the story being worked"]
    PD --> T4["The Proof Table row shows old<br/>value, new value, who and when"]
```

### How an override reaches a rule

The rules are enforced in two places, and an override is read where the rule is:

- **In the container, by hooks.** The plugin registers many separate [hooks](HOOKS_AND_SKILLS.md#how-a-hook-decides) (`plugins/kyklos/hooks/hooks.json`), each with its own rule. Claude Code runs all those that match an
  event (before a tool call, after it, when the agent wants to stop, when a session starts, when the person sends a prompt). Each hook decides by itself and asks the
  [Bridge](COMPONENTS.md#kyklos-bridge) only for a fact the Bridge holds: a pipeline's state, a merge request, the [Test Discipline](PROOF_DIMENSION_TEST_DISCIPLINE.md) verdict, a story.
- **In the Bridge, by the close.** `story close` and the other story verbs apply the [close gates](#how-the-close-checks-the-rules), and read the owner's label on the story at that moment.

A one-shot marker belongs to one hook's rule. The hook looks for it only when it would otherwise refuse, so a marker is not spent by a command its rule accepts anyway. Each hook decides
alone, though: when **another** rule refuses the same command, the marker of the first one is already spent and must be set again for the next try.

```mermaid
---
config:
  htmlLabels: false
  themeCSS: ".edgeLabel rect { opacity: 1 }"
---
sequenceDiagram
    participant Agent
    participant A as Hook of rule A
    participant B as Hook of rule B
    participant Bridge
    Agent->>A: tool call, for example git push
    Agent->>B: the same tool call
    A->>A: would refuse, finds its<br/>marker and spends it
    A-->>Agent: passes, naming the spent marker
    B->>Bridge: asks for a fact, when<br/>its rule needs one
    Bridge-->>B: the fact, or no answer
    alt rule B is satisfied
        B-->>Agent: passes: the command runs
    else rule B refuses
        B-->>Agent: refuses: the command does not run,<br/>and rule A's marker is spent
    end
```

**When the Bridge does not answer,** each hook behaves in its own way. A rule that reads only the command or the local repository (the [GitFlow](https://nvie.com/posts/a-successful-git-branching-model/) branch rules, the commit message, the critical-path `rm`) works as usual.
The rules that need a fact do this:

| Rule | Without the Bridge's answer |
|---|---|
| Arming or merging a merge request | refused, when the rule needs the merge request, its project or its Test Discipline verdict from the Bridge |
| Merging a story branch locally on a green pipeline | refused: a pipeline that cannot be read is never read as green |
| Closing a story issue through the raw API | refused as "cannot verify" |
| A commit on a story branch, when the check that its story is adopted fails for a passing reason (a network error) | allowed, with a warning; a refused token or an unknown issue refuses the commit |
| A feature-scale commit, when neither the container nor the Bridge can read the stories | refused; `story-start-ok` lifts it once |
| The end of a turn, for a story this session closed whose proof the Bridge must judge | refused: start the Bridge and stop again |
| The end of a turn, when neither the container nor the Bridge can read the stories | refused; `backlog-ok` lifts it once |
| The end of a turn, when the open work itself cannot be read | the open-work rule lets the agent stop and says so |
| The end of a turn with work known to be open | refused with the message that the Bridge is down: get it restarted, or stop and tell the person. The hook keeps trying for 10 seconds by default before it calls the Bridge down, and names a slow Bridge apart from a stopped one |

Builds, tests, `story close` and every other Bridge verb are not possible until the Bridge answers again.

### The owner's `proof-override` label

**What it overrides.** The close gates of one story: the [proof table](PROOF.md#the-proof-table-1) checks (an UNPROVEN row, the metrics and spec correlation, the [review token](ADVERSARIAL_REVIEW.md#how-the-review-token-is-made-and-checked)), the specification checks, the remote rules 1 to 4
([Remote Truth](#rule-1-the-deliverable-is-on-the-remote-and-merged), [Trunk Reach](#rule-2-no-commit-of-the-story-is-left-behind), the tool tokens, the Test Discipline verdict, the fresh review) and the [phase-walk](AGILE.md#how-the-phases-are-enforced) check. It **never** lifts three gates: a story still in Requirements or Design, a
reopened story with no note explaining why the earlier proof passed, and a fix story that does not record the rule it violated and where else the mistake was looked for. The
[Adversarial Review](PROOF_DIMENSION_ADVERSARIAL_REVIEW.md) row can be waived only this way, never by the agent.

**Who may apply it.** A person. The [Bridge](COMPONENTS.md#kyklos-bridge) reads the story's label history and honours the label only when its **latest** event is an *add* by a tracker user **other than** the account
that closes the story. An agent cannot write a label event under another user's name, so it cannot grant itself the exception. The label name is fixed in the code
(`OwnerOverride.Label` in the Bridge, `plugins/kyklos/hooks/lib/owner-labels.sh` in the plugin), so it cannot be pointed at a label someone applied for another reason. Do not let a second
agent account (for example a privileged [Infrastructure session](INFRASTRUCTURE_SESSION.md)) apply it: "another user" is not the same as "a person".

**How.** Two steps, both on the story's issue:

1. **the agent names the cause** of the gap (the Named Cause rule), in a note or in the [Test Discipline](PROOF_DIMENSION_TEST_DISCIPLINE.md) row, with a line that starts with `Override cause:`. Either:
   - `Override cause: <reference>`, naming the **open** story or triage item that removes the cause of the gap. It must not be the story itself and it must be a story or a triage item; a story must mention the overridden story in its description or in a note (a link between the two counts), while an open triage item needs no mention. Who created the item and who wrote the line or the mention play no part, so the agent creates the item and writes both; or
   - `Override cause: accepted <figure>%`, for a genuine gap that no open item will remove, at a figure no higher than the story measured. The agent writes it too, in a note or in the Test Discipline row: the Bridge checks neither its author nor whether its note was edited, because the label is the authority and the figure is read as it stands at the close and can never exceed what the story measured. A story whose kind measures no coverage (documentation, analysis, operations) writes `Override cause: accepted`, with no figure.
2. **the owner applies the `proof-override` label.** The label is the authority of the override, so this is the one step the agent asks the owner for, pointing to the cause line and the gap it covers.

A label with no valid cause waives nothing, and the refusal says why ("the owner's proof-override label is on the story, but it waives nothing yet: ..."). The rule lives in
`bridge/src/DogmaSolutions.ProjectManagement.Agile.Ssdlc/OverrideCause.cs`.

**How long it lasts.** As long as the label stays on the story; the close reads it at the moment of the close. Removing the label withdraws the exception.

**How it is audited.** The tracker keeps the label event (who, when). The cause line stays in the story's notes. The Bridge verb `override_audit` lists every use of the label across
the projects it serves, each with its named cause and that cause's state; a use whose cause item was closed is marked `CAUSE-CLOSED` (check that its fix really removed the gap), and a use with
no cause `NO-CAUSE`.

**Use case.** A story changed a method on a code path that only runs on an operating system the project's CI has no runner for. The Test Discipline evidence cannot reach those lines, the
team has an open story to add that runner, and the owner decides the story should not wait for it.

**Example.** The agent writes this note on the story, then asks the owner to apply the label:

```markdown
Override cause: https://gitlab.example.com/acme/shop/-/issues/212 (adds the macOS runner that measures the platform-only lines)
```

The agent runs [`story close <id>`](#how-the-close-checks-the-rules), and the close passes with the waiver recorded in its answer.

**Do not use it** to skip a review that found real defects, to close a story whose change never merged, or to make a red pipeline look green. Those are the failures the gates exist to catch:
a gate's real condition is fixed, not hidden. Setting `Agile:Proof:NamedCauseRequired` to `false` in the Bridge settings drops the named-cause requirement; it is an owner opt-out for a team that
tracks its gaps elsewhere, not a convenience.

### Narrower override labels: one dimension or one metric

**What they override.** `proof-override` waives the whole proof table. A narrower label waives less: only the findings of **one** proof dimension, or of **one** metric of the
[Test Discipline](PROOF_DIMENSION_TEST_DISCIPLINE.md) row, so an override granted for one known gap never also lets through an unrelated shortfall nobody looked at.

| Label | Waives |
|---|---|
| `<dimension>-proof-override`, one per [proof dimension](PROOF.md#the-proof-table-1): `completeness-proof-override`, `feature-availability-proof-override`, `input-validation-proof-override`, `robustness-proof-override`, `resilience-proof-override`, `security-posture-proof-override`, `defense-in-depth-proof-override`, `observability-proof-override`, `thread-safety-proof-override`, `configurability-proof-override`, `test-discipline-proof-override`, `non-duplication-proof-override`, `documentation-proof-override`, `poka-yoke-proof-override`, `performance-proof-override`, `risk-assessment-proof-override`, `i18n-proof-override`, `adversarial-review-proof-override` | every finding of that dimension and its metrics: its verdict, its metrics, the spec items its row must cite, its tool token, its NOT_PERTINENT check (for Completeness also a spec item no proven row cites; for Adversarial Review also the review token, the newest-round, fresh-review and unchecked-risk checks) |
| `crap-score-proof-override` | the C.R.A.P. score: a missing score, or a score above the story's `Max CRAP Score` |
| `changed-line-coverage-proof-override` | the coverage of the story's changed lines: a missing story-line figure, or the content ledger's verdict over the changed lines |
| `mutation-level-proof-override` | the mutation report the story's `Mutation Level` asks for |

A threshold the owner changed in the story's [Proof Discipline](PROOF.md#the-owners-proof-discipline) and the last measurement leaves unmet belongs to its Test Discipline metric: a
C.R.A.P. ceiling to `crap-score-proof-override`, a missing or stale measurement to `changed-line-coverage-proof-override`, and both to `test-discipline-proof-override`.

The Contract row has no override label of its own, because only stories of a project with a [contract](CONTRACTS.md) have that row. Two ways out work: `proof-override`, or an owner account that
unticks Contract in the story's [Proof Discipline](PROOF.md#the-owners-proof-discipline). A label made up for it waives nothing, and the close answers with these two.

A narrower label never lifts a gate that judges no dimension: the specification checks, Remote Truth, the changed files that cannot be read, the phase walk, the named cause and
the other problems of the Proof Discipline section (a line that cannot be read, a spec item removed without the owner). Those are lifted only by `proof-override`, which keeps its
behaviour unchanged.

**Who may apply them, and how.** Exactly as for [`proof-override`](#the-owners-proof-override-label): the label counts only when its latest event is an *add* by a tracker user other than
the closing account, and only when the story names the cause of its gap with an `Override cause:` line.

**What the close says.** The close names every finding a narrower label waived, with the label that waived it (`waived by crap-score-proof-override: [metrics-format] Test Discipline: ...`).
A tool-gated dimension (Test Discipline, Non-Duplication, Documentation) that `proof-override` or its own dimension label waives is not checked at all: the close does not ask the Bridge to
judge its token, and the waived finding says so (`waives this dimension, so its token was not checked`). The outcome is the same as with the token checked; a metric label (`crap-score-proof-override`,
...) waives no dimension whole, so the token is still checked.
An override label that waives nothing is named too, with the reason: a name that is not in the list (for example a misspelled `crap-proof-override`), a label for a dimension the story's
kind does not prove (an analysis story has no Test Discipline row), a label the closing account added itself, or a label without a named cause. Fail-hard: a finding no granted label
clearly covers refuses the close as usual. The list of label names lives once, in `ProofOverrideLabels` in the Bridge; the close, the proof check and `override_audit` all read it. The story tool creates
every one of them in the project, with the colour of `proof-override`, from its label catalog (`_GL_KNOWN_LABELS` in the GitLab story backend), so the owner can apply them; a
test fails when a label the Bridge reads is missing from that catalog.

**How it is audited.** `override_audit` lists every use of every override label, each with its named cause; a use of a narrower label ends with `| label: <name>`.

**Example.** A story's change raises the C.R.A.P. score of one method above the ceiling, and a separate story already splits that method. The agent writes
`Override cause: <that story>` on the story and asks the owner for `crap-score-proof-override`. The close passes over the score and names the label; a coverage shortfall on the same story is
still refused.

### The `push-override` and `merge-override` labels

**What they override.** `push-override` lifts the push rule for the branch of one story: the agent may push that story's branch although the session is not allowed to push. `merge-override` lifts the merge-on-green rule: a local merge of that story's `feature/*` or `hotfix/*` branch into a trunk
without a successful pipeline.

**Who may apply them.** A person, exactly as for [`proof-override`](#the-owners-proof-override-label): the latest event of the label must be an add by a user other than the agent. The story is found from the branch name
(`feature/story-<id>-...` or `hotfix/story-<id>-...`); a branch that names no story cannot use them.

**How.** Apply the label on the story's issue, then the agent repeats the push or the merge.

**How long.** While the label stays on the story. Remove it once the exceptional push or merge is done.

**Audit.** The label history; the answer says "ALLOWED by a USER-applied 'push-override' label on the story issue" (or `'merge-override'`).

**Use case.** A project session without push rights must publish a story branch today, the [push-authorised session](INFRASTRUCTURE_SESSION.md) is down, and the owner decides the agent may push this one branch.

**Do not use them** as a standing permission. A session that should push routinely is configured for it (`KYKLOS_CI_MONITOR=1` for its own branches, or `KYKLOS_ALLOW_PUSH=1` for the
push-authorised session, see [Git](GIT.md)).

**The deprecated self-set form.** The markers [`push-ok`](#one-shot-override-markers) and `merge-ok` (below) do the same for one command, but they count **only** when the project switched off the hardening with
`KYKLOS_HARDEN_OVERRIDE=off`. While the hardening is on (the default), they are ignored and the refusal says so.

### The `proof-grandfather` label

**What it overrides.** For a story migrated from an older tracker, whose close date is recent only because it was imported, the close is graded under the tolerant historical rules (older
table format, no "shown in the reply" check). An UNPROVEN row and a missing proof still refuse. **Who:** a person, with the same authorship check as above. **How:** apply the label. **How long:**
permanently, for that story. **Audit:** the label history. **Use case:** importing a backlog of finished stories from a previous system. **Do not use it** for new work.

### The owner's tick on a note

**What it settles.** Two things a machine cannot decide, each through a note on the story with one box to tick:

- **One finding of an adversarial review** that the owner accepts as it is. The note's first line is `Finding F<n> of review round <r> accepted`, followed by the box `- [ ] accept this finding`.
- **One item only a person can check**, which the specification marks `(real environment: person)`. The note starts with `Owner check <item>: <what there is to see>`, followed by the box
  `- [ ] I saw this`.

**Who.** Only an account listed in [`Agile:Acceptance:OwnerAccounts`](#bridge-owner-settings) (empty by default, which accepts nothing). A tick by an agent account counts for nothing.

**How.** The agent posts the note; the owner ticks its box. The [Bridge](COMPONENTS.md#kyklos-bridge) reads from the tracker's own record who edited the note last, and that must be an owner account.
[Completeness](PROOF_DIMENSION_COMPLETENESS.md#how-it-is-checked) explains what each note covers.

**How long.** An accepted finding is that finding of that review round. An owner check must be newer than the last push of the delivered work, so a later change needs a new check.

**Audit.** The note and the tracker's record of its edits stay on the story.

**Do not use it** to accept a real defect because fixing it takes time: fix it, or move it to an open story.

### One-shot override markers

**What they are.** A marker lifts **one refusal of one named rule, for one command**. It exists for the narrow case where a rule refuses something that is right: a release merge on a
trunk, a deliberate manual repair of the story mirror, a command shape a rule misreads.

**Who may set them.** The agent itself. That is why each is limited so tightly, and why the refusal text, not the agent, decides which marker applies: a rule that offers no marker cannot be
lifted this way.

**How.** In a **separate** command, before the command the rule would refuse:

```bash
bash plugins/kyklos/hooks/lib/override-marker.sh set <name> <scope>
```

`<scope>` is the repository the override is meant for (its top folder), or `global` for a rule that is not about one repository. The command writes a small file in
the container's Kyklos state folder, bound to **the agent that set it** (taken from the session, never from the command line) and to that scope. Then the agent repeats the
command.

**How long.** One use. It is spent only by the same agent, in the same scope, and only by a rule that would otherwise refuse (see [how an override reaches a rule](#how-an-override-reaches-a-rule)). An
unspent marker expires after `KYKLOS_OVERRIDE_TTL_SECONDS` (600 seconds, 10 minutes, by default). A marker set by another agent (a subagent sharing the container) is left alone and named.

One marker lasts longer: once `automerge-coverage-ok` is spent, the same agent may arm the same story again without setting it anew while the code it covered is unchanged, for at most
a day by default.

**Audit.** The hook that spent it says so (for example "OVERRIDDEN once (`<name>` spent)"), and that message stays in the session transcript. Some hooks also write a line to `escape-audit.log` in the state
folder.

| Marker | Rule it lifts | Realistic use | Not for |
|---|---|---|---|
| `gitflow-ok` | the GitFlow rule (no edit or commit on `main`, `master` or `develop`; branch name prefixes; inline commit subject form); the story-first rule (a `feature/*` commit not linked to a story); and the [Stop rule](HOOKS_AND_SKILLS.md#forced-productivity) that refuses an unclosed branch | finishing a release or hotfix merge on a trunk by hand, as GitFlow prescribes | everyday work on a trunk |
| `slnx-ok` | the push check that wants a green full-solution build recorded for the pushed commit | a push that only changes files no solution builds, which the rule cannot tell apart | skipping the build to save time |
| `story-start-ok` | the rule that refuses a feature-scale commit (`feat`, `fix`, `refactor`, `perf`) with no story in progress, or with an unreachable story tracker | a one-line fix the owner asked for while the tracker is down | building a feature outside a story |
| `build-without-story-ok` | the rule that refuses a Bridge build or test run with no ready story | a build to diagnose the environment before any story starts | coding without a story |
| `build-execution-ok` | the rule that refuses a local `dotnet build` or `dotnet test` when the project builds through the Bridge | checking the container's own SDK once | replacing host runs with container runs |
| `automerge-coverage-ok` | the coverage half of the arm rule: arming a merge request whose C# change no [Test Discipline](PROOF_DIMENSION_TEST_DISCIPLINE.md) evidence covers | a change to the coverage tooling itself, which cannot measure itself; **it also needs an [`Override cause:`](#the-owners-proof-override-label) line**, and the user's decision | arming untested code |
| `script-lint-ok` | the formal check of pushed scripts (encoding, line endings, quoting, parse errors) | a finding in a third-party script the project vendors unchanged | pushing a broken script; CI checks it again anyway |
| `mirror-edit-ok` | the rule against hand edits of the generated `Stories/` mirror | repairing a mirror file the story tool cannot regenerate | writing stories by hand |
| `source-readonly-ok` | the rule against commits in a nested source declared read-only for the agent | one commit the owner asked the agent to make there | routine work in that source |
| `tool-first-ok` | the rule against raw API calls that change a story issue's lifecycle labels | an operation on a plain issue that happens to carry a story-like label | changing a story's status or phase by hand |
| `epic-api-ok` | the rule against raw writes of the milestone ([epic](AGILE.md)) API | a one-time data repair of a milestone the epic commands cannot express | moving stories between epics (use `story set <id> epic=<E0N>`) |
| `inbound-ok` | the Stop rule that keeps the agent working while a message waits for its reply | the message was answered somewhere the rule cannot see | ignoring a message |
| `backlog-ok` | the Stop rule that checks the In-progress invariant, when neither the container nor the Bridge can reach the tracker (the rule reads the stories through the Bridge first, and its refusal names the configuration fix) | a tracker outage at the end of a session | an inconsistent backlog, or a configuration gap the refusal names |
| `ask-user-ok` | the rule that refuses a question to the user when unblocked work exists | a question only the user can answer that the rule misjudged | handing routine decisions to the user |
| `story-mr-target-ok` | the [develop-only rule for merge requests](GIT.md#which-trunk-a-merge-request-targets): in a repository that declares its integration trunk, a `feature/*` branch's merge request must target that trunk, and a hotfix aimed at `main` must not carry its unreleased commits | one request the owner decided should land elsewhere | sending story work to `main` by habit |
| `push-ok`, `merge-ok` | the push rule, and the merge-on-green rule | **only** with `KYKLOS_HARDEN_OVERRIDE=off`; otherwise ignored (use the labels above) | everything, by default |

Example: a hotfix branch has merged into `main`, and the release manager asked the agent to merge `main` back into `develop` locally.

```bash
bash plugins/kyklos/hooks/lib/override-marker.sh set gitflow-ok /work/my-library
git -C /work/my-library merge --no-ff main
```

The second command passes once, and its answer names the spent `gitflow-ok`. The next commit on `develop` is refused again.

Some refusals offer **no** marker on purpose: creating an issue through a raw API call (issues are created only with `story new` or `agent-msg new`), the critical-path `rm` rule, and the
close gates of a story (only the owner's label lifts those).

### Inline escapes for raw API writes

Two rules accept a variable on the command itself instead of a marker, for deliberate administrative repairs:

- `AGENT_MSG_RAW_OK=1` lifts the rule against raw API writes to an **existing** issue (a note, a label) made with `curl`, `wget`, `glab` or a script. It never admits creating an issue.
- `PROOF_RAW_OK=1` lifts the rule against writing a proof note by a raw API call (for example bulk-repairing many stories' notes after a migration).

Both last for that one command, and every use is written to the escape audit log (the session transcript and a log in the Kyklos state folder). **Do not use them** to post a proof the
proof tool would refuse: the proof tool's own checks are the point.

**No normal step needs them.** Every note an agent writes in a normal workflow has a named command: a question to the owner is
`story ask <id> --file <file> --searched "<what was looked at>"` (it posts the note and blocks the story on it in one step, and prints the note's link), any other note
on a story is `story note <id> --file <file>`; a reply on a coordination issue is `agent-msg reply`;
the proof, the risk register, the review reports, the reason a story was reopened and a block each have their own story command or Bridge verb. A permission checker (for
example an agent's automatic permission mode) reads a command carrying an escape as switching off a safety control and may refuse it, so an escape is kept for
one-off repairs no command covers. A turn whose closing message asks the owner something about a story or issue ends only once a note was posted on that item in the session (or the
message links a note on it): the Stop hook `story-ask-guard` refuses it otherwise, names the item and the `story ask` command, and lets the same refusal through after two
identical stops in a row (a stop that passes in between starts the count again) so it never holds an agent whose note cannot be posted. Only a question that names the
item in the question sentence itself (or in a parenthesis right after its question mark) counts, written the way the project writes its items (`#<n>`, `story <n>`,
`issue <n>`); a status line followed by a generic "Do you want me to continue?", a question the message answers itself and a bare number are never read as an ask.

### Greppable opt-out switches

**What they are.** Every check that can be switched off has exactly one named switch, read by one shared reader (`plugins/kyklos/hooks/lib/control-switch.sh`). The rule for every switch is the
same: an unset, empty, misspelled or unknown value keeps the check **on**; only `off`, `0`, `false` or `no` turns it off. So a typo can never disable a check, and a search for `=off` in
`.claude/` finds every check a project turned off.

**Who may set them.** The person. The agent can type the line, but the **Ask First** rule catches it: any edit, command or inline assignment that turns a control off (or switches on a grant such
as `KYKLOS_ALLOW_PUSH`) makes Claude Code show its own permission dialog, naming the switch, its old and new value. Only when the person confirms does the change stand, and the [Bridge](COMPONENTS.md#kyklos-bridge) then posts
one audit note on the story being worked, with the switch, both values and the reason the agent gave. A change that slipped past the question is put back at once. Ask First's own off-switch,
`KYKLOS_ASK_FIRST=off`, is read only from the environment the [launcher](COMPONENTS.md#kyklos-launcher) starts the session with, never from a file the agent can edit.

**How.** A line in the project's `.claude/standards.env` (the plugin's [`standards.env.sample`](../standards.env.sample) lists them with their defaults), or a value in the
project's launcher configuration. Switches marked *launcher* below are read only from the session's environment, so only the launcher configuration sets them. Two switches,
`KYKLOS_TRUNK_REACH` and `KYKLOS_TRUNK_REACH_ABANDONED`, count only from the `.claude/standards.env` **committed on the trunk**, so an uncommitted edit does nothing.

**How long.** Until the line is changed back. They are read again at every event, so no restart is needed.

**Audit.** The confirmation dialog, the audit note on the story, the file's own history in git, and, for several switches, an escape audit line every time the disabled path is taken.

**Use case.** A small bootstrap repository with no issue tracker sets `KYKLOS_REQUIRE_REFS=0`, because no commit can cite an issue there.

**Do not use them** to get one command through (use the marker the refusal names), or to silence a check that is right.

The checks and their switches:

| Switch | Check it turns off | Default |
|---|---|---|
| **Source control** | | |
| `KYKLOS_REQUIRE_REFS` | the `Refs: #<id>` footer on every commit (only for a repository with no tracker) | on (`1`) |
| `KYKLOS_TRIAGE_REFS` | the refusal of a new commit that cites a triage list, or is made on a story branch numbered after one ([Commit blocked: triage buffer](TROUBLESHOOTING.md#commit-blocked-triage-buffer)) | on |
| `KYKLOS_STORY_FIRST` | the refusal of a `feature/*` commit not linked to a story | on |
| `KYKLOS_REPO_MODEL_REQUIRED` | the refusal of a branch or commit in a repository that declares no [topology](TOPOLOGIES.md) | on |
| `KYKLOS_MR_AUTOMERGE` | the rule that a story merge request is created armed and never merged by hand | on |
| `KYKLOS_STORY_MR_TARGET` | the [develop-only rule for merge requests](GIT.md#which-trunk-a-merge-request-targets) in a repository that declares its integration trunk (each use is audited) | on |
| `KYKLOS_MERGE_GREEN` | the refusal of a local merge of a story branch into a trunk without a green pipeline | on |
| `KYKLOS_MERGED_TREE_RULE` (*launcher*) | the tree rule of [rule 5](#rule-5-a-merge-request-merges-itself-and-only-on-the-merged-result): with it off, a branch behind its trunk is judged only by the files the trunk's new commits touch | on |
| `KYKLOS_PUSH_QUEUE` | queuing a push while the person declared the remote unavailable | on |
| `KYKLOS_PUBLIC_PUSH_GUARD` | the refusal of a push that carries agent artifacts into a public source | on |
| `KYKLOS_SOURCE_READONLY_GUARD` | the refusal of commits in a nested source declared read-only | on |
| `KYKLOS_HARDEN_OVERRIDE` | the hardening that ignores the self-set [`push-ok`](#one-shot-override-markers) and `merge-ok` markers | on |
| `SCRIPT_LINT` | the formal check of pushed scripts | on |
| `KYKLOS_RIGHT_TREE` | the refusal of a Bridge run started from another working tree than the one the Bridge serves (it becomes a warning) | on |
| **Story discipline** | | |
| `KYKLOS_STORY_START_GUARD` | `block` (default), `nudge` (warn only) or `off`: work with no story in progress | `block` |
| `KYKLOS_STORY_BEFORE_CODING` | the refusal of a Bridge build or test with no ready story | on |
| `KYKLOS_STRUCTURE_GATE` | the refusal of work on a story missing its required sections | on |
| `KYKLOS_COMMIT_GATE` | the git commit check that a ready story is in progress for a feature-type commit (feat, fix, refactor, perf; it fires on every commit, whoever runs it, and a docs, style, test, build, ci, chore or revert commit needs no story) | on |
| `KYKLOS_STORY_CLOSE_GUARD` | the refusal of a raw API close of an unproven story | on |
| `KYKLOS_TRUNK_REACH` | [Trunk Reach](#rule-2-no-commit-of-the-story-is-left-behind) (rule 2); committed on the trunk only | on |
| `KYKLOS_ADOPTION_COHERENCE_CHECK` | the refusal of a story in progress with no phase | on |
| `KYKLOS_EPIC_GATE` (*launcher*) | the refusal of raw milestone writes | on |
| `STORY_OWN_LANE` | the refusal to write to another user's story | on |
| `STORY_MIRROR_GIT_HYGIENE`, `KYKLOS_MIRROR_AUTOCOMMIT` | keeping the committed `Stories/` mirror in step | on |
| **Proof** | | |
| `KYKLOS_TOOL_GATE_TEST_DISCIPLINE`, `KYKLOS_TOOL_GATE_NON_DUPLICATION`, `KYKLOS_TOOL_GATE_DOCUMENTATION` | the requirement that a PROVEN [Test Discipline](PROOF_DIMENSION_TEST_DISCIPLINE.md), [Non-Duplication](PROOF_DIMENSION_NON_DUPLICATION.md) or [Documentation](PROOF_DIMENSION_DOCUMENTATION.md) row carries a fresh tool token | on |
| `KYKLOS_ADVREVIEW_GATE` | the [Adversarial Review](PROOF_DIMENSION_ADVERSARIAL_REVIEW.md) token check | on |
| `PROOF_METRICS_GATE`, `PROOF_METRICS_CORRELATION` | the metrics every row must carry, and their correlation with the specification | on |
| `PROOF_NOTPERTINENT_VERIFY` | the check that a NOT_PERTINENT Test Discipline or Non-Duplication row really has nothing to measure | on |
| `PROOF_TD_CRAP_APPLICABLE` | the CRAP figure in the Test Discipline row | on |
| `KYKLOS_PROOF_TOOL_MINT` | having the Bridge make the signed Non-Duplication and Documentation tokens: with it off, the container writes an unsigned token, which the close still refuses | on |
| `PROOF_OPERATIVE_GATE` | the pipeline citation a change to the workflow's own controls needs | on |
| `PROOF_REOPEN_ROOTCAUSE`, `PROOF_FIX_CLASS` | the reopen explanation and the fix-the-class record (the switch exists for a broken check, never for a story) | on |
| `KYKLOS_AUTOMERGE_COVERAGE`, `KYKLOS_AUTOMERGE_LEDGER` | the coverage evidence needed to arm a merge request, and its content-ledger path | on |
| **Momentum** | | |
| `CONTINUE_GUARD`, `CONTINUE_GUARD_DIRECTIVE`, `CONTINUE_GUARD_WATCH_HOLD` | the Stop rule that keeps the agent working while work is open (see [Forced productivity](HOOKS_AND_SKILLS.md#forced-productivity)) | on |
| `CONTINUE_GUARD_STALE_NUDGE` | at the end of a turn, names each open story (Blocked ones included) whose newest commit or merge request is newer than its newest note, and what to post; it never blocks (see [Forced productivity](HOOKS_AND_SKILLS.md#forced-productivity)). It reads at most `CONTINUE_GUARD_NUDGE_READ_MAX` stories (default 20) within `CONTINUE_GUARD_NUDGE_TIME_BUDGET` seconds (default 15) per stop | on |
| `KYKLOS_BLOCKER_CHECK` | the re-check of a blocked story's recorded blocker at every Stop | on |
| `KYKLOS_ASK_USER_GUARD` | the refusal of a needless question to the user | on |
| `KYKLOS_STORY_ASK_CHECK` | the refusal of a closing question to the owner about a story or issue with no note posted on it | on |
| `KYKLOS_AWAITING_CI_SLOT_FREE` | freeing the work slot of a story that only waits for CI | on |
| **Safety** | | |
| `KYKLOS_RM_CRITICAL_PATH_GUARD` | the immediate refusal of an `rm` on a critical path or on a path that expands a shell variable without the `:?` guard | on |
| `KYKLOS_PIPED_SCRIPT_GUARD` | the refusal of a download piped into an interpreter | on |
| `KYKLOS_SHARED_REPO_STATE_GUARD` | the refusal of a command that takes from, or rewrites, a list every worktree of a repository shares, when the repository has more than one worktree: a `git stash pop`, `apply`, `drop` or `branch <name>` in any form other than the safe ones (the options `--index`, `-q`, `--quiet`, and exactly one literal older entry, `stash@{N}` or `N` with N at least 1): no entry, `stash@{0}`, `refs/stash`, `stash@{now}`, another option, `--` or a computed entry (each git call is judged in the repository it acts on, from the folder the shell runs it in; a folder or repository the check cannot tell, such as after `cd -` or an `export GIT_DIR=...`, is refused), a `git stash clear` and a `git worktree prune`. Three values: `block` refuses it, `nudge` only warns and lets the command run, `off` says nothing and leaves an audit record | `block` |
| `KYKLOS_TEST_RUN_BOUND_GUARD` | the refusal of a test run started from the shell without a `timeout <limit>` (the refusal shows the corrected command; the limit is `KYKLOS_TEST_RUN_LIMIT`, default `60m`) | on |
| `KYKLOS_TEST_HOST_REAPER` | ending, at every end of turn, the test hosts without a `timeout` of their own (of at most 2 hours, not yet spent) that have run longer than `KYKLOS_TEST_RUN_LIMIT`, each reported with its command and its starter | on |
| `KYKLOS_BORDER_CONTROL` | the refusal of internal references written into another repository (the refusal of private tracker identifiers in a repository shaped like a source clone stays on: it cannot be switched off). Not a switch, and narrower: a repository whose `.claude/standards.env` names its disclosure scan's reviewed allow list in `KYKLOS_DISCLOSURE_ALLOW_LIST` (a path relative to its root) has the lines that list admits written without a refusal, so the write check and the scan agree | on |
| `KYKLOS_ASK_FIRST` (*launcher*) | the Ask First confirmation itself | on |
| **Notices only** (they inform, never refuse) | | |
| `KYKLOS_BRIDGE_HEALTH_CHECK`, `KYKLOS_BRIDGE_FYI`, `KYKLOS_API_SCOPE_SURFACE`, `KYKLOS_OPERATING_MODE_SURFACE`, `KYKLOS_TOOL_CATALOG`, `KYKLOS_FETCH_LATEST`, `KYKLOS_FORK_ETIQUETTE`, `KYKLOS_MUTATION_TIMING`, `KYKLOS_SHARED_CHECKOUT_WARN`, `IDLE_WORK_NUDGE` | the matching start-up or progress notice | on |
| `KYKLOS_DOCTOR_SURFACE` | the [doctor report at session start](HOOKS_AND_SKILLS.md#the-health-report-at-session-start): the session's health checks and the Bridge's doctor findings put into the session, for the agent to report first (off brings back the separate token-scope and story-mirror notices) | on |

**Grants** work the other way round: they are off by default and switching one on **widens** what the agent may do, so Ask First asks about switching them on. They are `KYKLOS_ALLOW_PUSH`
(the [push-authorised session](INFRASTRUCTURE_SESSION.md)), `KYKLOS_CI_MONITOR` (the closed loop: the agent pushes its own `feature/*` and `hotfix/*` branches), `KYKLOS_CI_SELF_DRIVE`, `KYKLOS_CI_DIRECT_TOKEN`,
`KYKLOS_AUTOMERGE_PROBE`, `KYKLOS_MUTATION_SUSPENDED` (with the CI variable `MUTATION_SUSPENDED=true`: no mutation run is due for the project),
`KYKLOS_CONTRACT_PROOF_SUSPENDED` (new stories get no [Contract](PROOF_DIMENSION_CONTRACT.md) row, even with a contract file declared), `PROOF_RAW_OK`, `PROOF_TOOL_HOST_CHECK`,
`KYKLOS_SOURCE_READONLY_ALLOW_BRANCH` and `KYKLOS_SOURCE_READONLY_ALLOW_VERBS` (one owner-sanctioned branch, and the verbs `commit`, `cherry-pick` and `rebase`, on which a read-only source may
be written) and `KYKLOS_TRUNK_REACH_ABANDONED` (commits deliberately abandoned, which Trunk Reach skips). `KYKLOS_CONFIG_SECRET_ALLOW_KEYS` is a list of the same kind: configuration keys whose
value is known to hold no secret although the key names one, each use audited. The list of grants is kept in `control-switch.sh`, and the inventory of controls is derived from the code that
reads them, so a new check is listed the moment it is written.

**Limits** in the same file tune a rule without switching it off:

- `KYKLOS_MAX_IN_PROGRESS` (default 8): the most stories that may be In-progress at once. All but one need a story branch of their own. The branch is looked for in the
  workspace's repository, in its declared source folder, and in every repository cloned inside the workspace at the first or second level.
- `KYKLOS_PROOF_VERIFY_TIMEOUT_SECONDS` (default 600, from 1 to 3600): how long a gate waits for the Bridge to check a signed token. A large change can take minutes.
- `KYKLOS_PROOF_VERIFY_BUDGET_SECONDS` (default 3600, from 1 to 3600): the total time one gate waits for all such checks. It can only make a gate refuse sooner, never later.

### The owner's Proof Discipline

Every story carries a **[Proof Discipline](PROOF.md#the-owners-proof-discipline)** section in its header: which dimensions it must prove and with which thresholds (for example *Max CRAP Score: 50*, *Min Changed-Line Coverage: 100%*). The project
owner may untick a dimension, tick one, or change a threshold, for that story only. The [Bridge](COMPONENTS.md#kyklos-bridge) alone reads the section; an edit by the agent's own account is no change, and the section is
restored. A relaxed threshold that the last measurement already meets satisfies the row at once, as long as the code is still the code that was measured, and the row shows the original value,
the new value, who decided and when, so nobody mistakes it for a measured pass. The Bridge keeps a signed copy of the section to tell the owner's edit from any other. See
[The owner's Proof Discipline](PROOF.md#the-owners-proof-discipline).

**Use case.** A story that only renames user-visible labels has no meaningful [CRAP score](#glossary); the owner unticks the CRAP threshold for it. **Do not use it** to lower a floor below what the code
reaches because tests are missing.

### Bridge owner settings

These settings decide proof rules for **every** story a [Bridge](COMPONENTS.md#kyklos-bridge) serves. They are set on the host, out of the agent's reach, so changing them is an act of the person who owns the host.
With the [Launcher](COMPONENTS.md#kyklos-launcher), the project's configuration has a field for two of them: `KYKLOS_OWNER_ACCOUNTS` (`Agile:Acceptance:OwnerAccounts`) and
`KYKLOS_BRIDGE_ADVERSARIAL_AGENT_HARDENING` (`Agile:Proof:AdversarialAgentHardening`). The others keep their default there. A Bridge you start by hand takes any of them as an environment
variable, with `__` in place of `:` (for example `Agile__Proof__CrapApplicable=false`).

| Setting | Default | What changing it does |
|---|---|---|
| `Agile:Proof:NamedCauseRequired` | `true` | `false`: an override no longer needs an [`Override cause:`](#the-owners-proof-override-label) line |
| `Agile:Proof:FullSpecRequired` | `true` | `false`: a story may leave Requirements with spec sections empty |
| `Agile:Proof:AskSearchedRequired` | `true` | `false`: a story may be blocked on the person without a `searched:` line in the reason saying what the agent looked at first |
| `Agile:Proof:CrapApplicable` | `true` | `false`: the project has no computable [CRAP score](#glossary) (the metric leaves the proof) |
| [`Agile:Proof:AdversarialAgentHardening`](PROOF_AGENT_ASSUMPTIONS.md#an-optional-hardening-agileproofadversarialagenthardening) | `off` | `on` adds checks against an agent acting deliberately against the process (reserved note markers, citations the last proof draft found no evidence for). Off by default because Kyklos guards against mistakes, and these checks add friction for an honest agent |
| `Agile:Proof:ChangedLineCoveragePercent` | `100` | the `Min Changed-Line Coverage` a new story starts with |
| `Agile:Proof:ContentLedgerCiFacts` | `true` | `false`: the reports of CI pipelines no longer count as test evidence, only the Bridge's own runs do |
| `Agile:Proof:RefuseUnownedItemRemoval` | `true` | `false`: a signed specification item removed by an account that is not an owner is only reported, and no longer refuses the close |
| `Agile:Acceptance:OwnerAccounts` | empty | the accounts whose [tick on a note](#the-owners-tick-on-a-note) counts; empty accepts nothing. The same accounts make a note an [ask to the owner](NEXT_WORK.md#open-asks-to-the-owner); empty lists no ask |
| `Agile:Asks:StaleAfterDays` | `2` | how many days an [ask to the owner](NEXT_WORK.md#open-asks-to-the-owner) may wait with no tick and no reply before it is shown once as "stale: rewrite or retire" instead of as an open ask; a whole number from 1 to 365, and any other value is refused by the Bridge's settings check |

### Launcher opt-outs

These protect the launch and the [Bridge](COMPONENTS.md#kyklos-bridge) itself. They are set in the [launcher](COMPONENTS.md)'s configuration (per project) or its `appsettings.Production.json` (for the whole launcher), outside the
agent's reach, and each use is shown at launch or logged.

| Setting | Default | What it relaxes | When it is acceptable |
|---|---|---|---|
| `KYKLOS_API_TOKEN_IN_CONTAINER` | unset | `allow\|<reason>` keeps GitLab tokens that can call the API inside the container instead of on the host; the launch shows the line | a session whose own work is administering GitLab, decided by the owner |
| `Launcher:Bridge:AllowUnverifiedBinary` | `false` | starts a Bridge whose release publishes no checksum (a published checksum that does not match is refused anyway); logged as a warning | an emergency with an older release |
| `Launcher:Bridge:RequireAuthenticode` | `false` | `true` *adds* a check: on Windows, the Bridge program must carry a valid code signature | when every release you run is signed |
| `KYKLOS_BRIDGE_REQUIRE_AUTH` | on | `0`: the Bridge starts without its local authentication token instead of refusing | never in a shared setup |
| `KYKLOS_ALLOW_UNPERSISTED_HMAC` | off | the Bridge runs with a temporary [proof signing key](PROOF_DIMENSION_TEST_DISCIPLINE.md#signatures-the-key-and-when-they-are-checked) when the credential store cannot keep one (tokens do not survive a restart) | a machine whose credential store is broken, briefly |
| `KYKLOS_SSDLC_MODE` | on for a GitLab story project that names its story token (`STORY_GITLAB_TOKEN_ENV`), off otherwise | `off` runs no story stack at all | a project that does not use stories |
| [`KYKLOS_MUTATION_SUSPENDED`](#greppable-opt-out-switches) | `0` | `1` suspends [mutation testing](#glossary) for the project (set `MUTATION_SUSPENDED=true` in CI too); the proof states it, new stories carry no `Mutation Level` line and an existing one asks for nothing | a project whose stack has no mutation tool yet |
| [`KYKLOS_CONTRACT_PROOF_SUSPENDED`](#greppable-opt-out-switches) | `0` | `1` leaves the [Contract](PROOF_DIMENSION_CONTRACT.md) row out of new stories although the project declares a contract file; a story that already has the row keeps it | a project that uses the contract graph only to ask questions |
| `KYKLOS_OWN_NAMES` | empty | lets the project's own product names into every repository the session writes, which the border check would otherwise refuse; in its own nested source (every clone in its sources folder: the folder `KYKLOS_SOURCE_DIR` names, a clone inside it, or a clone beside it) in any form, elsewhere never as part of a dotted name (which may be a host name) and never a dotted own name; internal references, hosts and addresses stay refused everywhere | a project whose source, or another repository of the organisation, must name its own product |
| [Corporate policy](POLICY_LEVELS.md#writing-a-corporate-policy) `kyklos:replace` / `kyklos:remove` | none | replaces or removes the **text** of a Kyklos rule; the rule that enforces it stays on (see [Policy levels](POLICY_LEVELS.md)) | an organisation whose process differs, with a written reason |

### What no override lifts

- The [Bridge](COMPONENTS.md#kyklos-bridge) being absent, for what only the Bridge does: builds and tests on the host, and `story close`. What each hook does meanwhile is listed under [how an override reaches a rule](#how-an-override-reaches-a-rule).
- Creating an issue by a raw API call.
- A story still in Requirements or Design, a reopened story without its explanation, a fix story without its fix-the-class record.
- For the [push-authorised session](INFRASTRUCTURE_SESSION.md) (`KYKLOS_ALLOW_PUSH=1`), a forced update or deletion of a trunk, a `release/*` or `support/*` branch, or a tag.
- A token that does not verify: the cure is a new measurement. The owner's label waives the *gate*; it never makes a forged token pass.
- A repository the Bridge does not serve: a rule that needs its pipeline or merge request refuses until the project is added to the Bridge's configuration.

---  


# The scenarios

How the flow works depends on two things the project declares: whether the agent may **push**, and whether the repository has a **CI pipeline**. The [topology](TOPOLOGIES.md) adds a third (see [Project
topologies](TOPOLOGIES.md)).

The agent may push only its own `feature/` and `hotfix/` branches (and, in a trunk-based repository such as a companion, that repository's own trunk), and only where the project lets it watch its
own pipelines through the [Bridge](COMPONENTS.md#kyklos-bridge). Trunks, release and support branches, tags and force pushes are never pushed by the agent. See [Git](GIT.md).

| Scenario                                    | Where the work happens                                                | Who pushes                                                        | What merges it                                                                           | When the story closes                                                                   | Rows that need the remote, merged state                                           | What the project cannot prove                                                                       |
|---------------------------------------------|-----------------------------------------------------------------------|-------------------------------------------------------------------|------------------------------------------------------------------------------------------|-----------------------------------------------------------------------------------------|-----------------------------------------------------------------------------------|-----------------------------------------------------------------------------------------------------|
| [**1. CI, the agent pushes**](WORKFLOW_SCENARIO_1.md)                 | the story branch; builds, tests and coverage on the host              | the agent, its own story branch                                   | the server, through the armed merge request, on a green pipeline                         | after the merge request merged; the agent watches the pipeline and closes only on green | [Completeness](PROOF_DIMENSION_COMPLETENESS.md), [Test Discipline](PROOF_DIMENSION_TEST_DISCIPLINE.md), [Non-Duplication](PROOF_DIMENSION_NON_DUPLICATION.md), [Documentation](PROOF_DIMENSION_DOCUMENTATION.md), [Adversarial Review](PROOF_DIMENSION_ADVERSARIAL_REVIEW.md) | nothing is missing by design                                                                        |
| [**2. CI, a person pushes**](WORKFLOW_SCENARIO_2.md)                  | the story branch, committed locally; tests and coverage on the host   | a person                                                          | the server, through the armed merge request, on a green pipeline                         | only after the person's push and the merge; until then the story waits on the person    | the same                                                                          | nothing about the change can be proven before the push                                              |
| [**3. No CI pipeline**](WORKFLOW_SCENARIO_3.md)                       | the story branch; tests and coverage on the host                      | as in 1 or 2                                                      | the agent, through the Bridge, as soon as the server reports the merge request mergeable | after the merge                                                                         | the same, without pipeline evidence                                               | that the merged result builds and passes on a clean machine: the only test evidence is the host runs |
| [**4. Companion, source pushed by a person**](WORKFLOW_SCENARIO_4.md) | backlog in the companion; code on a story branch in the nested source | the agent pushes the companion; a person pushes the nested source | the source repository's armed merge request, on its green pipeline                       | only after the source change is merged on the source's remote                           | the same, all read from the source repository                                     | nothing about the source change can be proven before the person's push                              |
| [**5. No testable code**](WORKFLOW_SCENARIO_5.md)                     | documents, or an analysis recorded on the story                       | as in 1 or 2, when there are documents to push                    | as in 1 to 4                                                                             | after the documents are merged; an analysis with no files closes on its own evidence    | Completeness and Documentation, when documents changed                            | no coverage or duplication evidence exists, so those rows are not part of these kinds               |

## Related pages

[Stories and epics](AGILE.md), [The Proof Table](PROOF.md), [Adversarial reviews](ADVERSARIAL_REVIEW.md), [Hooks and skills](HOOKS_AND_SKILLS.md), [CI](CI.md), and [the README](https://github.com/DogmaSolutions/Kyklos/blob/main/README.md) for the full list.
