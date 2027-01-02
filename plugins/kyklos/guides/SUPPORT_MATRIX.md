# Supported languages and tools

[← Back to the README](https://github.com/DogmaSolutions/Kyklos/blob/main/README.md) · [Current scope](INSTALL_AND_CONFIG.md#current-scope)

Kyklos judges a story by checks a machine runs, and every one of those checks reads a particular kind of file with a
particular tool. This page is the one place that says which **programming languages**, test frameworks and measuring tools
each check supports, and which **human languages** Kyklos understands. Every other page states only the part that concerns
it and links here. Which host operating systems and which issue tracker are supported is in
[Current scope](INSTALL_AND_CONFIG.md#current-scope).

In short: the full set of checks works for **C# on .NET** and, for line coverage, for **bash scripts**. Other languages
get the checks that do not depend on the language (the [Proof Table](PROOF.md)'s structure, the
[adversarial review](ADVERSARIAL_REVIEW.md), the [risk register](PROOF_DIMENSION_RISK_ASSESSMENT.md), the
[hooks](HOOKS_AND_SKILLS.md) on commands, branches and commits), and their code is not measured. The agent works with you in
English.

## Human languages

| What | Languages | Details |
|------|-----------|---------|
| The agent's instructions: engineering policy, [skills](HOOKS_AND_SKILLS.md#how-the-agent-knows-what-to-do-skills) | English | Written in English. The agent also talks and writes in English unless you explicitly ask for another language; review reports and the fixed words the tools read stay in English even then. |
| Messages of the [hooks](HOOKS_AND_SKILLS.md#how-a-hook-decides), the [Bridge](COMPONENTS.md#kyklos-bridge) and the [Launcher](COMPONENTS.md#kyklos-launcher)'s control panel | English | No translation is shipped. |
| Rules that read the agent's own words | English, Italian, Spanish | Two rules read what the agent writes: the stop rule and the rule on questions asked through Claude Code's question tool. Both refuse a question that hands the agent's routine choice back to you ("which one next?", "should I continue?", "do you want me to X or Y?"); with open work the stop rule also refuses a closing statement that leaves the work to your go ("on your go I'll start", "ready when you are"); both check every claim that something waits on you, in English, Italian and Spanish, in the informal and the formal address, with or without accents. The setting `KYKLOS_CONVERSATION_LANGUAGES` (default `en;it;es`) narrows the list for a project; English is always recognised. The stop rule counts a turn as waiting for your answer when its text ends with a question mark (`?` or the full-width `？`), or when it carries the owner-blocker question (a line that starts `Blocked on you:`, or its Italian or Spanish form, and ends its question with a question mark); a question that ends with another mark (for example `؟`) is not seen as a question. Another language: [Adding a language](HOOKS_AND_SKILLS.md). |
| Stories, the [Proof Table](PROOF.md), the risk register, review reports and notes | Fixed English headings and words, any language under them | The tools write and read fixed English headings, labels, verdict words and item numbers, listed one by one in [Fixed words the tools read](#fixed-words-the-tools-read). What you write under them may be in any language. |
| Everything else the rules check | Any | Commands, file and branch names, tool calls and commit messages (beyond their fixed type words such as `feat` or `fix` and the `Refs:` footer) work whatever language you write in. |
| The [audience lint](PROOF_DIMENSION_DOCUMENTATION.md) on public documents | Mostly any | Its patterns for addresses, story numbers, dates and secret locations work in any language; a few of its phrase patterns (for example "do not edit") are English. |
| Manuals built by the Bridge (`doc_build`) | Any | One manual per language code (`en`, `it`, `pt-BR`, ...). The cover and contents titles the Bridge adds itself exist in English and Italian; another language gets the English ones. |

### Fixed words the tools read

The tools find their way through a story, a proof table, a review report or a note by the exact English words below.
Write them as they are, in any language around them, and keep their letter case and punctuation: a translated word is
not read. What follows depends on the word: a missing story section or review heading, an unknown dimension, metric
line or verdict, and a review item named outside the `Checked:` and `Not checked:` labels are refused, naming what the
tool expects; a story whose request sits under a translated heading is reported as having no request section, naming
the English heading; a translated note that settles or retires, or a translated class section, is ignored, so the
finding or the question stays open and the class stays empty; and an item line with a task box under a
heading that is not one of the story sections below is not read as a spec item. A test compares this list with the
bridge's own sources: every heading and label its story and review readers declare, the field of every read or write
of the story header (taken from the compiler's view of the code, and refused when it is not a constant the test can
evaluate), and every word the regular expressions of those readers match literally. A word of a regular expression
that no person has to write (a file path, a branch name, a marker or line the tools write themselves, the shape of a
secret) is named in the test with its reason. Some readers also look for English wording in free prose as an extra
safety net, for example a review that says an item was not tested outside the `Not checked:` label, or a request
that limits itself with "only" or "except"; in another language that net does not catch it, so write the fixed forms
listed here.

- **Story sections**, the level-two headings of the story description:
  `## User story`, `## Requirements`, `## Use cases to test — and how (2a)`, `## Failure modes handled — and how (2b)`,
  `## Fail-open vs fail-hard (2c)`, `## Poka-yoke — prevent agent misuse (2d)`, `## Enforcement — the agent MUST use it (2e)`,
  `## Anti-circumvention / anti-reinvention (2f)`, `## Acceptance criteria (Given / When / Then)`,
  `## Out of scope / non-goals`, `## Risk assessment`, `## Original request (verbatim)` and `## Tasks` (the block check
  also reads a task section titled `Task list`, `Tasklist`, `Todo`, `Remaining work`, `Open work` or `<word> tasks`); the
  optional `## Class` section with its fields `Invariant` and `Files` (each written as a bold field name and a colon),
  and a fix story's `## Fix the class` section with its field `Invariant violated` and the labels `Invariants`,
  `Sweep`, `Call sites` and `Choke point`; for an analysis
  story `## Question (verbatim)`, `## Stated premises`, `## Sources of truth`, `## Scope`, `## Deliverable`, `## Criteria`
  and `## Open questions for the requester`.
- **Story header fields**, the bullets at the top of the story description, each written as a bold field name and a
  colon (for example a `Status` line): `Status`, `Story-Type`, `Epic`, `Kind`, `Target repo`, `Branch`, `Summary`,
  `Parent`, `Archived`, `Coverage-Floor`, `Phase-History`, `Assignee` and `Blocked-On`, and in a story kept as a file
  `Block-Kind`. The story tool's field write takes these names in any letter case (and the short forms type, target and
  coverage floor), except the status, which has its own verbs, and the phase history, the blocker and the block kind,
  which the adopt and block verbs write.
- **Spec item codes**, in bold at the start of an item line: `R1`, `UC1`, `FM1`, `AC1`, `RA-01`, and the markers
  `FAIL-HARD` and `FAIL-OPEN`; a range written `R1 through R3` (or with "to" or a dash); after an item, the mark
  `(real environment: <where>)`, and for an item proven in another project's pipeline
  `(real environment: consumer <group/project> job <job name>)`; an item set aside with `**Moved to …**`,
  `moved to #<n>`, `moved to story <n>`, `<id>: dropped` or `<id> was dropped`; and a waived risk register with the line
  `Risk-Assessment-Waived:`. An item proven by a check suite run in a development container carries
  `(real environment: a fresh development container)` (or `a new development container`, `development container` or `container`).
- **Container check lines**, the lines a check suite prints when `story container-run` records its run: a line that
  starts with `PASS` or with the word ok is a passed check and one that starts with `not ok`, `FAIL` or `BAD` a failed one, each
  followed by its label; a line marked `# SKIP` or `# TODO`, or saying `skip`, `skipped` or `skipping`, counts as
  neither.
- **Contract section**, for a story that starts with the Contract line: the section `## Contract`; on each item line,
  one class after the requirement (IS, `PART`, `TOUCH` or `NONE`) and the cited nodes, separated by a comma or `and`,
  then parts separated by a bar: `standing:`, `residual:` (an issue, or `none` with the reason), `searches:`,
  `verified by`, or one verdict `no violation:`, `conditional risk:` or `hard violation:`; after `standing:`, the node's
  state, one of `in force`, `amended`, `waived`, `superseded`, `expired` or `draft`; `not` or `no longer` before a state
  negates it, and `not yet in force` reads as not in force.
  The whole line is shown in the [Contract dimension guide](PROOF_DIMENSION_CONTRACT.md#the-contract-section-of-the-story).
- **Proof Discipline**, the section `# Proof Discipline`, its dimension names `Completeness`, `Feature Availability`,
  `Input Validation`, `Robustness`, `Resilience`, `Security Posture`, `Defense in Depth`, `Observability`,
  `Thread Safety`, `Configurability`, `Test Discipline`, `Non-Duplication`, `Documentation`, `Poka-Yoke`,
  `Performance`, `Risk Assessment`, `Contract`, `i18n` and `Adversarial Review`, and its metric lines
  `Max CRAP Score`, `Min Coverage`, `Min Changed-Line Coverage`, `Mutation Level`, `Min Mutation Score` and
  `Blocking Severity`, and the item `Workflow` with its lines `Closing` (values `OnMergeCompletedInTrunk` and
  `OnProofComputedLocally`) and `Reopening` (values `OnRedCI` and `Never`). The proof table uses the same dimension names.
- **Proof table**: the section `## Proof`; its verdicts `PROVEN`, `UNPROVEN` and `NOT_PERTINENT`; in a Documentation row, the line `Kind <name>: not affected, <reason>` for a ticked documentation kind the change does not touch.
- **Review reports**: the headings `### Summary`, `### Mechanisms considered`, `### Findings`, `### Hygiene`,
  `### New adversarial tests`, `### Noted for later`, `### Checked, no finding` and the optional last section
  `### Class matrix after review round <r>`, which holds the class matrix; the labels `Reviewed head:`,
  `Checked:`, `Not checked:` and `Repeat in mechanism:`; the severities `blocker`, `major` and `minor`; the counts
  `hygiene items` in the summary; a mechanism line that names the check in code, then `— looked for:` and
  `; verdict:`, with `captured:` for a kept hand-written check, or the single line `- none — <why>`; a new test marked `expected to FAIL` or `expected to PASS`; and the
  token line `Adversarial-Review-Token:` the review tool adds. A design review starts with
  `## Independent design review (round <k>)`.
- **Class matrix and design notes**: the first lines `Class matrix after review round` and
  `Design note for the repeat in review round`, the headings `### Fixes` and `### Input classes`, a fix line
  `- F<n> · class: … · sweep: …`, and the label `Authoritative source:`.
- **Notes that settle or retire**: `Finding F2 of review round 3 accepted`, `Finding F2 of review round 3 moved to #45`
  and `Finding F2 of review round 3 fixed in <commit>` (with your own numbers), `Retired:` at the start of a retired
  question, `Override cause:` before the cause of an override, and `Reopen-Root-Cause:` in the note that says why a
  closed story was reopened.
- **Owner answers**: `Owner check R1: <what you saw>` for a check by a person, and the ticked boxes
  `- [x] I saw this`, `- [x] accept this finding` and `- [x] Set aside R1, AC2` (the answer to an ask to untick items);
  `Owner delegates R3: <what the agent may verify>` hands a person check to the agent, which records it with
  `Agent check R3 per note <delegation note>: <what it verified>`.

## Programming languages at a glance

✅ supported · ⚠️ partly, see the note · ❌ not supported. "Judged" means a gate refuses the close or the merge when the
check fails; "cited" means the agent supplies the evidence and the gate checks that it is present, not that it is true.

| Language | Build and tests on the host | Line coverage of the story's lines | CRAP score | Mutation testing | Spec items named in test names | i18n scan | De-duplication | Script formal check | Test quality hook |
|----------|----------------|----------------|------|----------|----------------|------|----------|----------------|-----------|
| **C#** (.NET) | ✅ | ✅ judged | ✅ judged | ✅ Stryker.NET, run by the Bridge | ✅ | ✅ | ✅ cited | not applicable | ✅ |
| **F#, Visual Basic** (.NET) | ⚠️ ¹ | ❌ | ❌ | ❌ | ❌ | ❌ refused ² | ❌ | not applicable | ❌ |
| **Bash** (`.sh`, `.bash`) | ⚠️ ³ | ✅ judged (bashcov) | ❌ | ❌ | ✅ | not applicable ⁴ | ✅ cited | ✅ | ❌ |
| **PowerShell** (`.ps1`, `.psm1`, `.psd1`) | ❌ | ❌ | ❌ | ❌ | ❌ | not applicable ⁴ | ✅ cited | ✅ | ❌ |
| **Batch** (`.bat`, `.cmd`) | ❌ | ❌ | ❌ | ❌ | ❌ | not applicable ⁴ | ❌ | ✅ | ❌ |
| **JavaScript, TypeScript** | ❌ | ❌ | ❌ | ⚠️ ⁵ | ❌ | ❌ refused ² | ✅ cited | ❌ | ❌ |
| **Scala** | ❌ | ❌ | ❌ | ⚠️ ⁵ | ❌ | ❌ | ❌ | ❌ | ❌ |
| **Python, Go, Java, Ruby** | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ refused ² | ✅ cited | ❌ | ❌ |
| **Any other language** | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ |

1. The Bridge runs `dotnet build` and `dotnet test` over the whole solution, so F# and Visual Basic projects build and
   their tests run, but the Bridge plans coverage only for C# test projects (`.csproj`) and judges only C# lines.
2. The i18n scanner reads C# only. A changed file in JavaScript, TypeScript, Python, Java, Kotlin, Go, Visual Basic,
   F#, Swift, Ruby, PHP, Razor, `.cshtml` or XAML stops the scan with "no scanner for": the agent first builds a scanner
   for that language, keeps it in the project's tooling and cites it.
3. Bash suites run inside the agent's container (with bashcov for coverage); the Bridge does not run them on the host.
4. Script files are outside the scope of the i18n row.
5. A changed JavaScript, TypeScript or Scala line near a security annotation makes a mutation run due, as for C#, but
   the Bridge runs only Stryker.NET: the agent runs the project's own StrykerJS or Stryker4s and cites the score.

## The checks, one by one

### Builds and test runs on the host

- **Supported:** .NET solutions (`.sln`, `.slnx`) and projects, built and tested with the .NET SDK installed on the host,
  through the Bridge verbs `build`, `run_tests` and `get_coverage`. Windows is the primary platform; Linux (x86-64) is
  supported too (see [Current scope](INSTALL_AND_CONFIG.md#current-scope)).
- **Test frameworks:** NUnit, xUnit and MSTest, on either test platform `dotnet test` offers: VSTest
  (`Microsoft.NET.Test.Sdk`) or Microsoft.Testing.Platform (including `MSTest.Sdk`). A test filter uses the VSTest
  filter syntax; on Microsoft.Testing.Platform only the NUnit and MSTest runners read it, so a filtered run of an xUnit
  project on that platform is refused with the reason.
- **Test results in CI:** the Bridge reads the test reports GitLab shows for a pipeline, which are JUnit XML files; a .NET
  test project writes them with the `JUnitXml.TestLogger` package (see the example pipeline in section 8.1 of the
  [installation guide](INSTALL_AND_CONFIG.md#81-a-runner-and-the-pipeline)). Any language whose CI job publishes
  JUnit XML shows in those reports.
- **The failed-test hook:** after a `dotnet test` or a Bridge test run, a failing test stops the agent until it is
  handled. Test runs of other tools are not read by this hook.
- **Not supported:** builds and tests of any other stack (Node.js, Python, Java, Go, ...) on the host.

### Line coverage (Test Discipline)

- **C#:** measured by the Bridge's own test runs on the host. Under VSTest a test project needs the `coverlet.collector`
  package; on Microsoft.Testing.Platform it needs `coverlet.MTP` or `Microsoft.Testing.Extensions.CodeCoverage`. A test
  project with none of them is named and the run is refused, never silently skipped. Coverage reports are read in the
  Cobertura format. The [Test Discipline](PROOF_DIMENSION_TEST_DISCIPLINE.md) row is judged on every changed C#
  statement.
- **Bash:** measured with bashcov (its Cobertura report) inside the agent's container or in CI; the Bridge adds its
  facts to the same content ledger as C#. Every changed line that holds a command is judged. A shell test suite cites what it checks through
  the labels of its check calls: the shared helpers (`ok`, `bad`, `pass`, `fail`, `assert_*`) and any function the suite
  defines itself that records a failure (it raises a failure counter, exits or returns non-zero, or calls another check).
  The label is the call's first argument, in double quotes or as a bare word.
- **Not measured:** every other language, PowerShell included (Pester is not integrated). A change in such a file adds
  no story lines, so the row rests on the evidence the agent cites.

### CRAP score

- **Supported:** C#. The score is computed from the complexity and coverage of each method in a coverlet Cobertura report,
  and the gate applies when the project's source holds .NET code.
- **Not supported:** bash (bashcov reports no method complexity) and every other language; the row then carries no CRAP
  figure.

### Mutation testing

- **Supported:** C# with **Stryker.NET**, run by the Bridge (`get_mutation`, one project per run, the lowest level
  `Basic` by default) or by the project's CI.
- **Partly:** JavaScript and TypeScript (StrykerJS) and Scala (Stryker4s): a run becomes due by the same rule, but Kyklos
  does not run these tools.
- **When a run is due:** only when a changed production line lies within ten lines of a `[CySec]` security annotation
  written as a comment (`//`, `/*`, `*` or `#`). Other languages never make a run due.

### Spec items named by tests (Completeness and Test Discipline)

- **C#:** the names and the `Category`, `Trait` or `Property` tags of methods that carry an NUnit, xUnit or MSTest test
  attribute (`Test`, `TestCase`, `TestCaseSource`, `Fact`, `Theory`, `TestMethod`, `DataTestMethod`, ...), read from the
  C# syntax tree; skipped tests (`Ignore`, `Skip`) never count. A test marked `Explicit` counts only from a file of Explicit
  tests alone, with a passing run of that file on record in the content ledger at the story's head ([Test Discipline](PROOF_DIMENSION_TEST_DISCIPLINE.md#tests-marked-explicit-evidence-is-a-run-that-passed)).
- **Bash:** the labels of the check calls of a shell suite.
- **Not supported:** tests in any other language name no item for the tools.

### Test quality hook

- **Supported:** C# test files (in a `*.Tests` folder, or named `*Tests.cs` / `*Test.cs`). It refuses `Assert.Ignore`,
  `Assert.Pass` and `Assert.Inconclusive`, skip attributes (`[Ignore]`, `Skip =`; `[Explicit]` is accepted) and positional page
  locators (`.Nth(...)`, `:nth-child`), with a recorded escape for the cases where one is legitimate.
- **Not supported:** test files in any other language.

### i18n scan

- **Supported:** C# literals, promoted into RESX resource files (with the generated `Resources` class) or
  `IStringLocalizer`, whichever the project already uses.
- **Refused until a scanner exists:** the languages in note 2 above. Scripts are out of scope.

### De-duplication

- **Supported:** any change that adds source in C#, PowerShell (`.ps1`, `.psm1`), bash (`.sh`), Python, JavaScript,
  TypeScript, Go, Java or Ruby
  needs a fresh de-duplication pass recorded by the agent. Kyklos ships no clone detector of its own: the agent uses one
  that fits the stack (for example jscpd, PMD-CPD, a Roslyn analyzer) or a search it keeps in the project's tooling, and
  then judges each candidate by meaning.
- **Not supported:** other languages do not make the pass required.

### Script formal check

- **Supported:** bash (`.sh`, `.bash`), PowerShell (`.ps1`, `.psm1`, `.psd1`) and batch (`.bat`, `.cmd`) files a pushed branch changes: encoding,
  line endings, quoting and parse errors, checked before the push. It runs with PowerShell (`pwsh`) in the container and
  uses ShellCheck for bash when it is installed; without `pwsh` the check warns and does not run.
- **Not supported:** Python and other scripting languages.

### Configuration hook

- **Supported:** C#: a database connection string with a credential written in the code is refused, because .NET reads
  it from `appsettings.json` through `IConfiguration.GetConnectionString`.
- **Not supported:** other languages.

### Documentation, manual build and audience lint

- **Documentation row:** any document format; the row needs a link to the changed document at a commit.
- **`doc_build`:** a manual written as a folder of Markdown pages, with Mermaid diagrams and PNG, JPEG, GIF, WebP or SVG
  images, built into one HTML file and one PDF per language. It prints with Microsoft Edge on Windows, and Edge, Google
  Chrome or Chromium on Linux.
- **Audience lint:** any text file; see the human-language table above.

### Checks that do not depend on the programming language

The [Proof Table](PROOF.md)'s structure and metrics, the [adversarial review](ADVERSARIAL_REVIEW.md) (a separate agent
session reads the diff, whatever its language), the [risk register](PROOF_DIMENSION_RISK_ASSESSMENT.md), the `[CySec]`
annotation convention (any comment syntax), and the hooks on commands, branches, commits, pushes, merges and secrets.
The judgment rows (for example Robustness or Thread Safety) are argued by the agent for any language; where they cite
tests, only C# and bash tests name items for the tools.

## Related pages

[Current scope](INSTALL_AND_CONFIG.md#current-scope), [The Proof Table](PROOF.md),
[Test Discipline](PROOF_DIMENSION_TEST_DISCIPLINE.md), [Hooks and skills](HOOKS_AND_SKILLS.md), [How the agent uses CI](CI.md),
and [the README](https://github.com/DogmaSolutions/Kyklos/blob/main/README.md) for the full list.
