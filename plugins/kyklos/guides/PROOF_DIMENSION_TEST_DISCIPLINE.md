# Proof dimension: Test Discipline

[← Back to the README](https://github.com/DogmaSolutions/Kyklos/blob/main/README.md) · [← The Proof Table](PROOF.md)

**Test Discipline** is the row of the [Proof Table](PROOF.md) that answers the question agents most often answer falsely:
*"did the tests really run the code this story changed, and do they pass?"*. Kyklos never takes the agent's word for it.
The [Kyklos Bridge](COMPONENTS.md) runs the tests itself on the host, records which changed lines a passing run executed,
signs that record with a key the agent never sees, and the close of the story asks the Bridge, not the agent. The row also
carries the highest [CRAP score](WORKFLOW.md#glossary) of the changed code, the mutation statement and, for tests that
depend on timing, how many times they passed in a row under CPU load.

The row is mandatory for development stories. For ops stories it is mandatory too, but its coverage and CRAP figures are
optional when the deliverable cannot be tested or testing it would be destructive. Analysis and documentation stories do
not carry it.

## What it checks

1. **The changed lines ran under a passing test run.** Every executable line the story changed (for C#: every statement;
   for shell scripts: every line that holds a command) was executed by a green test run of the [Bridge](COMPONENTS.md#kyklos-bridge), on the exact content
   the story ships. A line no passing run executed is a **gap**; a line whose covering test changed since it ran is
   **expired** and counts as a gap. By default no gap is allowed.
2. **The code is not too complex for its tests.** The highest [CRAP score](WORKFLOW.md#glossary) of the changed methods stays under the project's
   ceiling. CRAP combines complexity and coverage (`complexity² × (1 − coverage)³ + complexity`), so complex code has to be
   either simplified or tested more.
3. **The tests can fail.** Coverage is a floor, not the goal: a test that runs a line without checking anything proves
   nothing. Mutation testing, required for changes near security controls, measures exactly that (see
   [Metrics enforced](#metrics-enforced)).
4. **The tests do not depend on an idle machine.** Every changed test file that depends on timing, threads, child
   processes, the network, file locks or a browser runs several times in a row under CPU load before the close.

**Supported languages and tools.** **C# on .NET** is measured completely: the [Bridge](COMPONENTS.md#kyklos-bridge) runs the
NUnit, xUnit or MSTest tests (on VSTest or Microsoft.Testing.Platform), collects coverage with coverlet (`coverlet.collector`,
or `coverlet.MTP` / `Microsoft.Testing.Extensions.CodeCoverage` on Microsoft.Testing.Platform), computes the CRAP score from
it and runs mutation testing with Stryker.NET. **Bash scripts** (`.sh`, `.bash`) get line coverage with bashcov in the agent's
container, with no CRAP score and no mutation testing. **Every other language** (PowerShell, F#, Visual Basic, JavaScript,
TypeScript, Python, ...) is not measured: its lines are not story lines, and the row rests on the evidence the agent cites; a
JavaScript, TypeScript or Scala change near a security annotation still makes a mutation run due, which the agent runs with
the project's own Stryker tool. The full list is in [Supported languages and tools](SUPPORT_MATRIX.md).

## How it is checked

### The content ledger: what the Bridge records after every passing run

The evidence for C# code is the **content ledger**: a host-side file in which the [Bridge](COMPONENTS.md#kyklos-bridge) writes, after each of its own
passing coverage runs, one fact per source file the run's coverage report names. It has one second source: a CI pipeline
whose reports the Bridge has verified (see [Coverage measured in CI](#coverage-measured-in-ci-coverage_receipt_ci)).

- **What a fact holds:** the file's content identity (its git blob hash, computed with the repository's own clean filters, so
  a Windows checkout with CRLF line ends and the committed LF file have one identity), the executable lines of that
  content, the lines the run executed, the test files the run used (each with its own content hash), the run's id and time,
  and a signature.
- **Keyed by content only.** No branch, commit, path or project is part of the key. A branch switch, a merge of the trunk, a
  rename or a documentation change never loses a fact: the same content keeps its facts.
- **Which runs record facts:** a passing `get_coverage` run (with any test filter, or with `projects`, which measures only the named test projects and is the cheap route: a filter alone still builds and starts every test project; for a large suite it is the default route, and a whole-suite run with the `story` is for small suites or declared test shards, which the Bridge refuses before it starts when the recorded durations of the test projects put it above the run's time limit) and a [`run_tests`](#how-tests-run-on-the-host) run given a `story`,
  which collects coverage in the same pass. A run that is not green records nothing, and so does a run that leaves one of
  the processes it started alive after a short grace (a leftover process could still write into the report).
- **Facts from CI:** [`coverage_receipt_ci`](#coverage-measured-in-ci-coverage_receipt_ci) writes facts for the story's changed
  files from a finished, green pipeline of exactly the tested commit whose expected coverage reports are all present. Each
  is signed like a host fact and its run id names the pipeline and its jobs (`ci-pipeline-<id> (<jobs>)`), so a reader can
  always tell where a fact came from. The setting `Agile:Proof:ContentLedgerCiFacts=false` turns this source off (default on).
- **Where it is:** `content-ledger/facts.jsonl` in the Bridge's state folder (setting `KYKLOS_BRIDGE_STATE_DIR`; on
  Windows by default under `%LOCALAPPDATA%\KyklosBridge`). That folder is on the host and is mounted in no agent container,
  so the agent has no write path to it.
- **Retention and size:** a fact whose content no branch of the repository has referenced for 30 days is dropped (setting
  `Agile:Proof:ContentLedgerRetentionDays`). A ledger file over 128 MiB is not read: every changed line then reads as a gap,
  named, and the next recorded run sets the file aside.

### The answer for a story: `test_facts`

The [Bridge](COMPONENTS.md#kyklos-bridge) verb `test_facts` reads the story's changed files and lines **from git objects** (the story branch head
against its merge base with the trunk), never from the working folder, computes each file's content hash and answers
from the ledger, line by line: **run** (with the tests that ran it), **not executable**, **GAP** or **EXPIRED**, with a
summary per file and for the story. The agent may call it at any time, so it knows exactly which tests to run next: only
the tests that cover the gap lines, never the whole suite again. The Bridge's GUI shows the same answer on its
*Coverage facts* page, so a person can see the situation at a glance.

Lines the coverage tool leaves out on purpose (code marked with an exclusion attribute, generated files, migrations,
files the repository excludes by pattern) are listed with their reason, never silently counted as covered. A C# file that
holds no executable code at all (only interfaces, enums, constants and the like) is decided by a syntax walk of its
content: its lines are not executable, not gaps. The same holds for a file whose types consist only of members the compiler
generates, such as a positional record (`public sealed record Point(int X, int Y);`), a record struct or a record with an
empty body: the coverage report of the Bridge's runs leaves such a file out, and no test can make its generated members
count, so its lines are not executable even when the build's debug symbols or a CI report name a line of it. A real line of
code beside such a type (a method of another type in the same file) still counts, and a file left out of the report for any
other reason (for example a project no test loads) still has every changed line counted as a gap. A file whose current version no run has loaded yet (no fact for its
content) has every changed line counted as a gap, unless the working tree holds a build of exactly that version: then
only the lines the build's portable PDB compiled to code (its sequence points, the lines a coverage run can list) are
gaps, and the other changed lines are not executable. A build counts only when the checksum its PDB recorded equals the
file's bytes, the file in the tree is the version the story head holds, and the assembly beside the PDB records (in its
own `AssemblyConfiguration` attribute, never its folder name) the build configuration the bridge's runs build and
measure (the bridge's `--configuration`, `Release` by default): another configuration compiles other symbols and
optimises otherwise, so its PDB can hold fewer lines than a run lists. Every target framework the file's project builds
(as its last restore lists them in `obj/project.assets.json`) must have such a build, and a line leaves the gaps only when
none of them compiles it. Only the project that holds the file in its own folder decides, through builds of its own
assembly; a file another project also compiles (a linked or shared source file) keeps its changed lines as gaps. A PDB or assembly that cannot be read leaves its file's lines gaps. The bridge reads only the
document table of each PDB under the tree's `bin` folders, and reads further only a PDB that names one of the files; it
reads at most 10000 PDB files and for at most 20 seconds, and past either bound no build decides and every changed line
stays a gap. The *Coverage facts* page says "no run has loaded this version of the file" on its lines, and marks its loading line busy
while it reads.

### Signatures, the key, and when they are checked

```mermaid
---
config:
  htmlLabels: false
---
flowchart TD
    subgraph Host["Host machine (never<br/>mounted in the container)"]
        L["Launcher: first launch creates<br/>KYKLOS_PROOF_HMAC_KEY<br/>(32 random bytes) in the<br/>OS credential store"] --> B["Bridge process environment<br/>(the only process that<br/>receives the key)"]
        B --> R["Test run with coverage<br/>(build, test hosts: key removed<br/>from their environment,<br/>own temporary folder per run)"]
        R -- "green, no process left alive" --> W["Write one fact per file:<br/>blob, executable lines,<br/>lines run, tests<br/>+ HMAC-SHA256 under the key"]
        W --> LED[("content-ledger/facts.jsonl<br/>in the Bridge state folder")]
    end
    subgraph Close["Story close<br/>(story_close in the Bridge)"]
        Q["Read changed lines from git objects<br/>(story head vs merge base)"] --> V{"Each fact's signature<br/>verifies under the key?"}
        LED --> V
        V -- no --> ABS["Fact reads as absent, named:<br/>its lines are gaps"]
        V -- yes --> J{"Changed executable lines run<br/>by a fact whose tests<br/>are unchanged?"}
        ABS --> J
        J -- "all (or the owner's floor)" --> P["authentic: Test Discipline holds"]
        J -- gaps --> G["gaps: file:lines, the<br/>close is refused<br/>run the tests that cover them"]
    end
```

In words:

- **The signing key.** On its first launch for a project the [Kyklos Launcher](COMPONENTS.md) creates the proof signing
  key: 32 random bytes, stored in the operating system's credential store (the Windows Credential Manager) under the name
  `KYKLOS_PROOF_HMAC_KEY`, and read back to make sure it was stored. If it cannot be stored, the Launcher refuses to start
  the project, because a key that is not kept would change on every launch and invalidate every record signed with it; the
  one explicit opt-out is `KYKLOS_ALLOW_UNPERSISTED_HMAC=1`. The Launcher hands the key only to the [Bridge](COMPONENTS.md#kyklos-bridge) process, in its
  environment; the Bridge reads it from the variable the setting `Agile:Proof:HmacKeyEnvironmentVariableName` names (by
  default `KYKLOS_PROOF_HMAC_KEY`). It never reaches the agent's container, and the builds and tests the Bridge runs start
  with it removed from their environment. See [Secrets](SECRETS.md).
- **How a fact is signed.** Each ledger line carries an HMAC-SHA256 (a keyed hash) over every field of the fact. Changing a
  single line number, or the content hash, breaks it.
- **When signatures are checked.** Every time the ledger is read: by [`test_facts`](#the-answer-for-a-story-test_facts), by the Stop check when the agent ends
  its turn after setting the row, when a merge request is armed (the arm needs zero gaps and zero expired lines for
  exactly the branch head, with a clean working tree; see [rule 5 of the workflow](WORKFLOW.md#rule-5-a-merge-request-merges-itself-and-only-on-the-merged-result)),
  and at the close.
- **What a failed check causes.** A line whose signature does not verify, that cannot be read, or that this Bridge
  process neither wrote nor found when it first opened the ledger, reads as **absent** and is named in the answer. Its
  changed lines become gaps. Downstream the close is refused with `gaps: <file>:<lines>`, and the arm of the merge request is
  refused the same way. Nothing else is lost: the agent runs the tests that cover those lines once more on this Bridge,
  which writes fresh, signed facts.
- **Without a key** nothing can be verified: every changed line is a gap, and the Bridge says why.
- **Impact on people.** None in the normal case: the agent re-runs the tests and the close passes. A person is needed only
  to *accept* a gap, never to repair a signature (see [Overrides](#overrides-who-can-accept-a-gap)).

The same signing key also signs the adversarial-review token (see [Adversarial Review](PROOF_DIMENSION_ADVERSARIAL_REVIEW.md))
and the Bridge's copy of the owner's [Proof Discipline](PROOF.md#the-owners-proof-discipline) section.

### Shell scripts: the token and the coverage receipt

Shell scripts are measured with bashcov, which runs inside the agent's container. Their evidence therefore travels a
different, equally sealed path:

1. The agent runs the suites with bashcov and calls `story attach-coverage`, which hands the coverage report to the [Bridge](COMPONENTS.md#kyklos-bridge)
   verb `coverage_receipt`. When CI measures the scripts with bashcov, [`coverage_receipt_ci`](#coverage-measured-in-ci-coverage_receipt_ci)
   takes the reports from the pipeline instead.
2. The Bridge reads the story's changed scripts and their text itself, from the tree it serves (never from what the agent
   claims), builds the **coverage receipt** (a summary, the changed files' line-by-line coverage and the compressed report
   set), posts it as **one comment on the story**, and records the archive's SHA-256 fingerprint, the comment's id and the
   upload's address in the story's **Test Discipline token**.
3. The token is a small file in the Bridge's state folder, kept per project and per story. Its text holds the changed
   files with their change fingerprints and the receipt record, and an HMAC-SHA256 under the same signing key over all of
   it. Editing a recorded file afterwards makes the token stale; changing the receipt record breaks the signature.
4. At the close the Bridge checks the token's signature, that the row links **exactly** the upload the token records, and
   downloads the archive again to confirm its SHA-256 still matches. A row that links another archive, an archive that
   changed, or a comment that was deleted refuses the close (`coverage-receipt`).

The same token and receipt path exists for C# as an opt-out: with the Bridge setting
`Agile:Proof:TestDisciplineSource=token` a .NET coverage run posts a .NET receipt and mints the token instead of writing
ledger facts. The default is `ledger`. The setting `Agile:Proof:CoverageReceiptRequired=false` switches the receipt
requirement off (default on).

On that token path a story is also compared with the trunk commit it started from (its **base**), unless its
[Proof Discipline](PROOF.md#the-owners-proof-discipline) sets `No-Drop Check: off`. The base figure comes
from every trustable source of that commit, line by line: the Bridge's own run of the base and, where the Bridge serves
the project's CI, the coverage reports of a finished, green trunk pipeline of exactly that commit (read as
[`coverage_receipt_ci`](#coverage-measured-in-ci-coverage_receipt_ci) reads a pipeline). When the Bridge's base run cannot be made, the
pipeline alone is the base; the base is unknown only when neither exists. The trunk pipeline is read for the base only
when the story's own figure includes CI evidence, so a figure measured on the host alone is compared with the same base
as without CI. (A base judged on every production file,
because the story changes an existing test, reads the Bridge's own run only.) The base has one of three states. A **known green** base is judged by the no-drop rule: no changed line may lose coverage it had there. A **known
red** base (tests fail there) and an **unknown** base (it could not be measured: no report, no base commit found, a run
cut at a limit) give a **branch-only** token, recorded as such on the receipt and in the token's answer (`base red: ...`
or `base unknown: ...; the token is branch-only`), as long as the story's own run is green and runs every changed line
and the story changes no test (a deleted test can lose coverage of lines the story never touched, which only the
comparison with the base shows).
When the story's run leaves a changed line unrun, an unknown base is refused (`BASE-UNMEASURABLE`, naming the lines) and a
red base is judged by the no-drop rule on the tests that pass there.

### Coverage measured in CI: `coverage_receipt_ci`

Some tests cannot all run on the developer's machine: they run only on another operating system, only in end-to-end
jobs, or the whole suite takes longer than the [Bridge](COMPONENTS.md#kyklos-bridge)'s run limits. For those, the Bridge verb `coverage_receipt_ci`
takes the evidence from the coverage reports a CI pipeline already produced, instead of a host run.

- **Arguments:** `story`; optionally `tree` or `project` (as for `run_tests`: the committed tree whose head the pipeline
  ran), `pipeline` (its id; by default the newest pipeline of the tree's head) and `owner`. It runs as a bridge job.
- **Which pipeline counts:** one that has finished, passed, and ran exactly the tree's head commit, read from the CI
  project the tree's repository belongs to (in a companion layout, the nested source repository), with the Bridge's own
  read-only CI access. The tree must have no uncommitted change.
- **Which files are read:** every job's artifact archive is downloaded, and every file named as a Cobertura report
  (`*cobertura.xml`, `cobertura-coverage.xml`, `coverage.xml`) is read; JUnit result files (`*junit.xml`) name the tests and
  test assemblies that passed. Files are found by name inside the archive, never by a path the caller types.
- **What is refused, by name:** a pipeline still running (wait for it), one that did not pass or ran another commit; an
  archive that cannot be downloaded (expired or removed); a file named as a report that is not readable Cobertura; a job
  that should have left a report and did not (it declared a Cobertura report to the CI system, belongs to a parallel set
  whose other jobs left one, or the host's CI coverage settings list it); a pipeline with no report at all; and the host's
  caps on archive size, file size and report count. A refused pipeline adds nothing. A job that only reported a coverage
  figure and left no report (a gate job that reads the merged report other jobs made and prints its figure) refuses
  nothing: it is named in the answer, and the reports the other jobs left are judged.
- **On a Bridge whose close reads the content ledger (the default):** the reports become ledger facts of the story's
  changed files, a line counting as run when any report ran it. Each fact is keyed by the file's content at the
  pipeline's commit, names the source files of the tests the JUnit results show passed (so it expires when one of them
  changes), is signed with the Bridge's key and marked with the pipeline and its jobs. Nothing is written when a test
  failed or no passed test can be named. [`test_facts`](#the-answer-for-a-story-test_facts) and the close then count those lines exactly as lines
  of a host run. CI facts only ever add: when a file content has any fact of the Bridge's own runs, those alone decide
  which lines are executable and which are expired, so a CI fact can turn a gap into a run line and never a run or
  not-executable line into a gap. A pipeline that cannot be used adds nothing and refuses nothing. `Agile:Proof:ContentLedgerCiFacts=false` turns this off; the verb then refuses, naming the setting.
- **On a Bridge set to the token source:** the reports, together with this Bridge's own green run of the same head when
  there is one, go through the same receipt and token step as a story-bound `get_coverage`: same union per line,
  story-line judgement, C.R.A.P. score and trunk-base comparison; the .NET receipt is posted on the story and the token
  records it.
- **Without asking:** whenever a story's coverage is asked (`test_facts`, the proof draft, the close), the Bridge itself
  looks for the newest pipeline of the story head and folds it in once, after the same checks. A pipeline still running
  is named in the answer ("its coverage will count once it finishes: ask again after it ends"), so the agent waits for it
  instead of starting a long host suite; one that cannot be used is named and ignored. Calling `coverage_receipt_ci` is
  only needed for a pipeline of another commit, or on a Bridge set to the token source.
- **Where a person sees it:** every pipeline read is a step in the Bridge GUI's *Recent steps of this agent*, naming the
  pipeline, its jobs, how many lines it ran and how many of them it added to the host's evidence, or why it was refused.
  Each result (a pipeline folded in, or refused for good) is also one comment on the story, never twice for the same
  pipeline; a pipeline still running gets no comment. The *Coverage facts* page names each run's source (*on this bridge*,
  or *in CI* with the pipeline and its jobs) and can show one source only.
- **Changed shell scripts:** when the story changes shell scripts, the same verb also builds their shell receipt from the
  pipeline's bashcov reports, through the same steps as `story attach-coverage`: the scripts and their text come from the
  Bridge's own tree, a line counts as run when any report ran it, and the receipt is posted on the story and recorded in
  its token. The outcome says so in its own line and field (`Shell receipt: recorded: ...` or `Shell receipt: refused: ...`,
  `shellReceipt`), apart from the proof token's; a pipeline whose reports name none of the changed scripts is refused for
  them, and a run measured with `story attach-coverage` still counts as before. The token keeps one shell receipt, so a
  pipeline's receipt never replaces one already recorded with a higher figure (more changed lines run) for the same
  commit: it is refused, the refusal names the commit the recorded receipt measured, and the recorded one stays, because
  CI evidence only adds. A recorded receipt measured at another commit no longer measures the tree's head and never
  blocks (an abbreviated commit, at least seven characters, is compared by prefix). One whose commit cannot be told (its
  receipt comment names none or too short a one, was deleted or could not be read) is kept, and the refusal says why.

### What the close applies to this row

```mermaid
---
config:
  htmlLabels: false
---
flowchart TD
    S["story_close"] --> K{"Kind exempt?<br/>(documentation, analysis)"}
    K -- yes --> OK["Row not required"]
    K -- no --> NP{"Row NOT_PERTINENT while<br/>the change touched source?"}
    NP -- yes --> X1["Refused: tool-not-pertinent<br/>(not for an ops story)"]
    NP -- no --> M{"PROVEN row carries the<br/>story-line figure and a CRAP score<br/>within the story's limits?"}
    M -- no --> X2["Refused: metrics-format"]
    M -- yes --> T{"Bridge answer for the change:<br/>C# via the ledger,<br/>shell via the token"}
    T -- "gaps / unauthentic / stale" --> X3["Refused: tool-token"]
    T -- authentic --> RC{"Receipt required and bound?<br/>(shell, or the token opt-out)"}
    RC -- no --> X4["Refused: coverage-receipt"]
    RC -- yes --> CS{"Change touches a control surface<br/>(hooks, skill scripts, CI files)?"}
    CS -- "yes, no end-to-end run cited" --> X5["Refused: operative-proof"]
    CS -- no --> OK2["Row holds"]
```

The checks are judged on the **merged result** (see [rule 3 of the workflow](WORKFLOW.md#rule-3-the-evidence-describes-the-merged-result)):
the story's own change as it landed on the trunk, read from the remote. Each check acts on the repository the story lives
in. In a repository the [Bridge](COMPONENTS.md#kyklos-bridge) does not serve, a story check reports *"not judgeable here"*, records the skip and passes no
judgement; a close of a story in a project the Bridge does not serve is refused (`PROJECT-NOT-SERVED`).

### Tests marked Explicit: evidence is a run that passed

The rule for a test as evidence is **a test that ran and passed**, not a test that runs in CI. Kyklos is local first: an
NUnit test marked `[Explicit]` runs whenever it is selected, and on the host it is often the only test that can prove a
requirement of the target environment (a real server, real hardware, a real external service). So:

- **`[Ignore]`, `[Fact(Skip=...)]` and `[Theory(Skip=...)]` never count.** They never run. The plugin refuses them in a
  test file unless the line carries an inline `// transient-ok: <reason>`, and the scan of spec items never reads such a
  test, even when it is also marked `[Explicit]`.
- **`[Explicit]` is accepted.** The plugin no longer refuses it. The spec items its name and its `Category`, `Trait` or
  `Property` tags name (and those of its class) count for the Test Discipline and Completeness rows **only when the content
  ledger holds a passing run of its test file with the content that file has at the story's merged result**. A test or a
  class carrying the `Explicit` attribute, and a named argument `TestCase(..., Explicit = true)`, are read as Explicit;
  `Explicit = false` is not. A test made Explicit only by one test case's argument still has cases every run selects:
  mark the whole test `[Explicit]`, or move the target-environment case into its own Explicit test in a file of its own.
- **Requirement: an Explicit test that proves an item lives in a file of its own.** The ledger keys a run by its **test
  files**, not by single test methods, and a normal run never selects an Explicit test. So a recorded pass of a file shows
  that its Explicit test ran only when nothing else in the file could have passed. The file must hold only tests that
  carry the `Explicit` attribute (on the test or on the class that directly contains it: an outer class's `Explicit`
  does not reach a nested class; skipped tests may stay), no partial type, no preprocessor
  condition (`#if`), and no Explicit test in a class that derives from another class. The run must pass the tests of that
  file alone (run it with a filter on the test). A file that breaks this rule leaves the item open, with the next step:
  move the test to a file of its own, run it on the host, and draft again.
- **No such run, a failing run (the ledger records only runs in which every test passed), or a run of other content of
  the file** leaves the item open. The draft names the run to make, for example *run it on the host (`run_tests`, or
  `get_coverage`, with the filter `FullyQualifiedName~<Namespace>.<Class>.<test>`)*, then `proof_draft` again. The filter
  names the test by its class and its method, so a test of the same name in another class is never the run made.
- Switching a failing test to `[Explicit]` therefore proves nothing: without a recorded passing run it cites nothing.

Tests that are not marked `Explicit` count exactly as before: their name or tags name the item, and the story wrote them.

### How tests run on the host

- **Each run has its own temporary folder** under the [Bridge](COMPONENTS.md#kyklos-bridge)'s state folder (`run-temp/<run id>`). The build, the test
  hosts and the coverage collector see it as their `TEMP`/`TMP` (Windows) or `TMPDIR`, so no other run and no cleaner of the
  user's temp folder can delete a file a run is using. It is removed when the run ends.
- **A run ends at its time limit.** The limit a run asks for (`timeoutMinutes`, else the Bridge's default) bounds the whole
  run: the build, the tests, and the steps after them (recording the facts, the token step, the receipt). A run that
  reaches it is stopped wherever it is, and the answer names the limit and the step; nothing it measured earns a token.
- **Host-only values are removed** from the environment of everything the run starts: the signing key, the Bridge's own
  token and settings. A project can name the secrets its own tests need (`KYKLOS_BRIDGE_ENV_SECRETS`); the signing key
  is never among them.
- **Repeat under load.** `run_tests` takes `repeat` (up to 20) and `load` (up to 6 busy workers). The build runs once, then
  the repeats run without rebuilding. The busy workers start before the first repeat and live until the last ends; the
  answer says how many repeats ran under live load, and the run fails when the load ended early. Only one load run per
  machine is allowed at a time (a machine-wide lock, shared with the shell helper that loads a machine by hand); a second
  request is refused, naming the holder. The repeats times the run's time limit (`timeoutMinutes`) must fit in 120
  minutes, and `repeat` above 1 without a time limit is refused. The busy workers are stopped by their recorded process ids
  on every way the run can end, including a stop or a crash of the Bridge.
- **What a good test looks like.** Kyklos's own suites follow, and the [Adversarial Review](PROOF_DIMENSION_ADVERSARIAL_REVIEW.md)
  checks in a project's tests, the same shape: each test fixture works in its own empty folder, waits for a named state
  with a generous bound (or a fake clock) instead of sleeping a fixed time, and judges only the processes it started
  itself, never the machine's process list or "any free port". A test that passes only on an idle machine is a defect, in
  the test or in the code.

### The Mutation Level

When the owner sets a `Mutation Level` in the story's [Proof Discipline](PROOF.md#the-owners-proof-discipline), the story
closes only once a mutation report at that level or higher is attached to it. The proof is kept simple on purpose:

1. **Run the project's mutation tool at the level**, or higher: for .NET, `get_mutation level=<level>` (the Bridge saves the
   report under `.kyklos/mutation/<run id>`); for JavaScript, TypeScript or Scala, the project's own Stryker tool.
2. **Optionally upload the report** with `story_upload` and keep its link.
3. **Attach it** with `mutation_attach id=<story> level=<level> content=<the report, base64>` (plus `link`, `exitCode`,
   `commit`, `runId` when known). The Bridge reads the report by its summary (the common mutation-testing-elements JSON:
   killed or timed-out mutants count as detected; survived and uncovered ones do not; mutants that did not compile, failed
   at run time or were ignored count nowhere) and posts one signed **mutation receipt** note on the story. A report that
   cannot be read, is empty or holds no testable mutant posts nothing.

**The rule** (the same for the close and the proof check):

- Nothing is required when the story has no level or `none`, when Test Discipline is unticked, when the story is not a
  development story, when mutation testing is suspended for the project (`KYKLOS_MUTATION_SUSPENDED=1`), or when the change
  is known to touch no production source a mutation tool can mutate (C#, JavaScript, TypeScript, Scala, test files
  excepted). The answer names the reason. The change judged is the cited deliverables' files together with the files of
  the story's own commits (those carrying its `Refs:` trailer), so a narrow citation never hides code the story changed;
  the proof check, which cites no deliverable, judges the commits alone. A change is exempt only when both sources were
  read in full and neither holds mutable source; when either could not be read, it may hide code, and the level stays in
  force unless what was read already shows code (then a report is required anyway).
- Otherwise one receipt that the Bridge's key verifies for this story, of a produced report at the level or higher, is
  enough.
- With a `Min Mutation Score` line, that receipt's score must also reach the floor.

**The refusals**, each with its next step: `MUTATION-NONE` (no receipt), `MUTATION-LEVEL` (receipts only below the level),
`MUTATION-UNVERIFIED` (a receipt note this Bridge cannot verify, such as one written by hand or signed with another key),
`MUTATION-SCORE` (below the `Min Mutation Score`), and `MUTATION-CANNOT-TELL` (the notes could not be read, the signing key
is missing, or the receipt has a newer format: this is not a verdict, retry or update the Bridge).

**What is never checked:** the score when no floor is set; which commit the report measured (merging the trunk or a later
commit never invalidates a receipt); which project the run mutated, or whether it covered every changed file; the tool's
exit code (a report produced with a non-zero exit, usually the tool's own threshold, counts, and the answer notes it); the
proof row's text and links (the gate reads the signed note alone); the uploaded bytes after posting.

## Metrics enforced

| Metric | Rule |
|--------|------|
| `Story lines (ledger)` or `Story lines (receipt)` | the share of the changed executable lines that ran, written as `covered or limited N of M story lines` (a *limited* line is one the coverage tool cannot record, listed with its reason) or as a percentage. The close requires the share of the changed lines that the story's `Min Changed-Line Coverage` line sets (100 % for a new story) and names that floor and why on the row; the row's own figure must reach `Min Coverage`. A story written before the `Min Changed-Line Coverage` line existed requires every changed line unless the owner lowered its `Min Coverage` ([Proof Discipline](PROOF.md#the-owners-proof-discipline)). |
| `CRAP (max)` | required when the change touches C#; the highest [CRAP score](WORKFLOW.md#glossary) of the changed methods, at or under the project's `CRAP_THRESHOLD` (set in [`.claude/standards.env`](WORKFLOW.md#greppable-opt-out-switches) or the [Launcher](COMPONENTS.md#kyklos-launcher) configuration) and under the story's `Max CRAP Score` when the owner set one. A method the project accepted in its `crap-triage.txt` ledger, with a reason, does not fail the run's gate. |
| `Receipt` | for shell scripts (and for C# under the token opt-out): a link to the attached `coverage-receipt-*` archive, exactly the one the token records. |
| `Mutation` | the mutation statement: the score and level of the run when one was required, or `Mutation: not required (no security-sensitive code changed)`. A run is required only when a line the branch changed in production code lies within ten lines of a [`[CySec]`](PROOF_DIMENSION_SECURITY_POSTURE.md#how-it-is-checked) security annotation; `mutation-due.sh check` answers which case applies. A story whose Proof Discipline asks a `Mutation Level` needs an attached report at that level whatever the code says ([The Mutation Level](#the-mutation-level)). A project that suspends mutation testing says so instead. |
| `Repeat under load (<file>)` | for each changed test file that depends on timing, threads, processes, the network, file locks or a browser: the pass count, for example `5/5`. A failing or near-limit repeat means 20 runs and a fix, never a retry. |
| one metric per specification item the row proves | as for every row: the item's key and the test that proves it. |

## Why it exists

"The tests pass" is the claim an agent fakes most easily, usually without meaning to: it ran a subset, it ran before its
last edit, it ran on a branch that was later rebased, or it read a green line from an older log. A signed fact keyed by
the exact content turns the claim into something the close can check.

**A realistic case.** An agent fixes a parsing bug, runs the unit tests (green), then, while tidying up, edits the parser
again and adds a branch for an empty input. It reports "all tests pass, coverage 96 %". The ledger knows better: the facts
it holds are for the parser's *earlier* content; the new content has none, so [`test_facts`](#the-answer-for-a-story-test_facts) answers
`GAP Parser.cs:41-44`. The agent runs the parser tests again, finds that the new branch is never reached by any test, writes
one, and the close passes. Without the ledger the empty-input branch would have shipped untested, and the 96 % would have
been a figure about different code.

**Why a key the agent never sees.** If the agent could compute the signature, nothing would stop a hand-written fact. Keeping
the key in the host's credential store and in the [Bridge](COMPONENTS.md#kyklos-bridge) process only means a fact exists only because the Bridge itself
watched a passing run, or verified, with its own read-only CI access, that a finished green pipeline of exactly that
commit produced the reports the fact comes from (unless `Agile:Proof:ContentLedgerCiFacts=false`). The limits of this protection are stated plainly in [The Proof Table](PROOF.md): code that runs as
the same user on the same machine could, deliberately, read the key; the control against a deliberately hostile test is
the [adversarial review](ADVERSARIAL_REVIEW.md).

### Where the evidence lives, and what a team shares

| What | Where | Shared? | What it is for |
|------|-------|---------|----------------|
| **Content ledger** | `content-ledger/facts.jsonl` in the [Bridge](COMPONENTS.md#kyklos-bridge)'s state folder (`KYKLOS_BRIDGE_STATE_DIR`) | No: each line is signed with the key of the machine whose Bridge wrote it | The C# evidence: which lines of which content passing runs executed. Read by [`test_facts`](#the-answer-for-a-story-test_facts), the arm and the close. |
| **[Coverage receipt](#shell-scripts-the-token-and-the-coverage-receipt)** | A comment on the story in the issue tracker, with the compressed report set attached; the comment records the archive's SHA-256 | Yes, by construction: everyone who can open the story sees it | The shell evidence (and C# under the token opt-out): figures, line-by-line coverage and full reports. The close downloads the archive again and checks its fingerprint. |
| **Test Discipline token** | A small file in the Bridge's state folder, kept per project and per story | No: it belongs to the machine whose Bridge signed it | The link between one run and one receipt, and the content of the changed files at that moment, signed. |
| **Trunk-base cache** | `base-coverage` in the Bridge's state folder | No, on purpose | Used by the receipt path only: coverage runs of the trunk commit a story started from, to compare each changed file with its coverage before the story and to tell which failing tests already failed there. Rebuilt when missing (at most 24 entries, each kept 14 days). Sharing it would let one machine's broken base run judge every developer's stories. |

**What this means for a team.** The receipt is shared; the ledger and the tokens are not. A run's receipt also carries
the ledger lines that run recorded, signed with the key. When every developer's Bridge reads the **same** signing key
from a shared secrets manager (`KYKLOS_PROOF_KEY_SOURCE=secrets-manager`), the agent on another computer calls
`coverage_receipt_import` with the story and the receipt comment's note id: the Bridge checks the archive against the
fingerprint the receipt records and every line against the key (or the previous key), refuses anything else whole, and
adds the facts to its own ledger, so the story needs no new run there. Without a shared key, the receipt's lines do not
verify on another computer: that developer runs the covering tests once, which costs time but loses nothing, because
facts are keyed by content and only the tests that cover the changed lines need to run.

A shared key keeps the guarantee that matters (the agent never sees the key) and adds an organisational one: everyone
who can read the shared entry can sign. Committing tokens or ledger files to a repository is not how evidence travels:
it would add commits and merge conflicts on every measurement, and the issue tracker already holds the receipt. How to
share the key: [Secrets](SECRETS.md#the-proof-signing-key-where-it-comes-from); what else a team shares, and what stays
on each computer: [Working as a team](TEAMS.md).

## Practical examples

**The two coverage lines of the story's [Proof Discipline](PROOF.md#the-owners-proof-discipline)**, as a new story is written:

```markdown
* [x] **Test Discipline**
  * Max CRAP Score: 35
  * Min Coverage: 95%
  * Min Changed-Line Coverage: 100%
```

`Min Changed-Line Coverage` judges the changed executable lines (the content ledger's verdict, which names it:
`floor 100 % (the story's Min Changed-Line Coverage line)`); `Min Coverage` judges the row's own figure. Only the owner's
edit changes either line.

**PROVEN (C#, [content ledger](#the-content-ledger-what-the-bridge-records-after-every-passing-run)).**

| Quality Dimension | Verdict | Evidence | Metrics |
|---|---|---|---|
| Test Discipline | ✅ PROVEN | Content ledger at the merged result: every changed C# line of `UploadRetry.cs` and `RetryOptions.cs` ran under a passing Bridge run; the timing-dependent `UploadRetryTests` ran 5 times under load (`run_tests` repeat 5, load 4). Mutation: not required (no security-sensitive code changed). | <kbd>Story lines (ledger):</kbd> covered or limited 42 of 42 story lines<br><kbd>CRAP (max, get_coverage):</kbd> 12.0<br><kbd>Repeat under load (UploadRetryTests):</kbd> 5/5<br><kbd>Mutation:</kbd> not required (no security-sensitive code changed) |

**PROVEN (shell scripts, receipt).**

| Quality Dimension | Verdict | Evidence | Metrics |
|---|---|---|---|
| Test Discipline | ✅ PROVEN | bashcov over `test-export-hook.sh`; the Bridge posted the receipt and recorded it in the token. | <kbd>Story lines (receipt):</kbd> covered or limited 31 of 31 story lines<br><kbd>Receipt:</kbd> `coverage-receipt-shell.zip` (attached)<br><kbd>Mutation:</kbd> not required (no security-sensitive code changed) |

**UNPROVEN, and what fixes it.**

| Quality Dimension | Verdict | Evidence | Metrics |
|---|---|---|---|
| Test Discipline | ❌ UNPROVEN | OPEN (proof_draft): the Test Discipline check does not hold (the host answered: `gaps: Parser.cs:41-44`). | – |

The fix: run [`test_facts`](#the-answer-for-a-story-test_facts) to see the gap lines and the tests that cover the rest, add the test that reaches lines
41 to 44 if none does, then run [`get_coverage`](#how-tests-run-on-the-host) without a story and with `projects` set to the test projects `test_facts` names under
"test projects to measure next" (a filter alone still builds and starts every test project). Runs add up: repeat until
`test_facts` shows no gap at that commit, then draft the proof again. Where a refusal reads a Test Discipline token, a
coverage receipt or a test tree's run instead of the ledger, only a run bound to the story makes one: `get_coverage` with
the `story`, over the whole suite (`projects` is refused together with a story). If those lines
genuinely cannot run in a test (for example code for another operating system), the owner may accept the gap; the agent
cannot.

**NOT_PERTINENT.**

| Quality Dimension | Verdict | Evidence | Metrics |
|---|---|---|---|
| Test Discipline | ⬜ NOT_PERTINENT | The change touches only `README.md` and `docs/export.md`: no source file, so there is no testable surface. | – |

## When it is not pertinent

Only when the change touches no source file. A NOT_PERTINENT row on a change that touched source code is refused at the
close (`tool-not-pertinent`), except on an ops story. Documentation and analysis stories do not carry the row at all.

## Overrides: who can accept a gap

Only people can relax this row, and every relaxation is shown in the row with who decided it and when (see
[Overrides](WORKFLOW.md#overrides) for the full list):

- **The owner's [Proof Discipline](PROOF.md#the-owners-proof-discipline)** for this one story: lower `Min Changed-Line Coverage` (the changed lines) or `Min Coverage` (the row's own figure), set a `Max CRAP Score`, or untick Test
  Discipline. A floor lowered below the last measured figure satisfies the row at once, as long as the code is still the
  code that was measured. See [The Proof Table](PROOF.md#the-owners-proof-discipline).
- **The owner's [`proof-override`](WORKFLOW.md#the-owners-proof-override-label) label** on the story waives the proof gates of the close; it must name the open item that
  removes the cause of the gap (setting [`Agile:Proof:NamedCauseRequired`](WORKFLOW.md#bridge-owner-settings), on by default).
- **Project settings** (opt-outs, never the default): `KYKLOS_TOOL_GATE_TEST_DISCIPLINE=0` accepts the verdict without
  the tool check, `Agile:Proof:TestDisciplineSource=token` uses the token and .NET receipt instead of the ledger, and
  `Agile:Proof:CoverageReceiptRequired=false` drops the receipt requirement.

## Related pages

[The Proof Table](PROOF.md), [Thread Safety](PROOF_DIMENSION_THREAD_SAFETY.md), [Completeness](PROOF_DIMENSION_COMPLETENESS.md),
[Non-Duplication](PROOF_DIMENSION_NON_DUPLICATION.md), [Adversarial Review](PROOF_DIMENSION_ADVERSARIAL_REVIEW.md),
[The Kyklos workflow](WORKFLOW.md), [Secrets](SECRETS.md), [The three components](COMPONENTS.md), and
[the README](https://github.com/DogmaSolutions/Kyklos/blob/main/README.md) for the full list.
