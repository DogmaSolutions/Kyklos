# Stories, Epics, and how the agent works with them

[← Back to the README](https://github.com/DogmaSolutions/Kyklos/blob/main/README.md)

Like the traditional *Agile SDLC* workflow, the *Agile SSDLC* is based on **"stories"** and **"epics"**.
Many *stories* are contained inside an *epic*.
A Kyklos unit of work is a *story*, an issue in the tracker (see [Storages](STORAGES.md)) with:

- a short, memorable name
- a kind (`development`, `ops`, `analysis` or `documentation`)
- a severity (`critical`, `high`, `medium` or `low`)
- a specification composed of:
    - Requirements
    - Use cases
    - Failure modes
    - Acceptance criteria
- a [risk register](PROOF_DIMENSION_RISK_ASSESSMENT.md)

**An analysis story has its own specification.** An analysis answers a question rather than changing code, so a new or
newly adopted story of kind `analysis` gets a different skeleton: the question, quoted word for word; the premises the
requester states as fact; the sources of truth, each with its role; the scope, in and out; the deliverable and its form;
the criteria that tell the question is answered; and the open questions for the requester. It has no requirements to
tick, so the question cannot be recast as a list of tasks. An analysis story that already has the development skeleton
keeps it; a heading counts as part of that skeleton only when it carries the section's full name (a shortened
*Use cases* heading does not count as *Use cases to test*). The story type `analysis` exists for such stories too.

**The spec keeps what the requester named.** When a story was adopted from an issue, its description keeps the
requester's own words in an *Original request (verbatim)* section. `story structure`, and every move of the story out of
the Requirements phase, check that the spec still names each file or folder path the request names. A development spec
keeps a path in its user story, requirements or out-of-scope sections; an analysis spec keeps it in its sources of truth or
scope, as the text renders (words inside an HTML comment or a code block do not count), and must name it whole (the word *library* does not keep the folder `lib/`, and neither does the longer path `src/lib/`;
a file inside the folder, such as `lib/foo.cs`, does keep it, and so does a path wrapped in markdown such as
`**lib/**`). Upper and lower case ASCII letters count as the same, and a backslash counts as a slash. A quoted name or version such as
`Story.Id` or `v1.2` is not a path; a file name such as `README.md` is. A dropped path is refused by name, and is called a scope limit when a word such as *only*, *except* or *not*
comes before it. A story with no original request, or a request that names no path, passes, and the answer says there was
nothing to compare.

The agent works through it in **phases** that it cannot skip (see the [complete workflow](WORKFLOW.md)):

```
Requirements → Design → Implementation → Testing → Deployment → Review → Close
```

## General criteria

- **Choosing work.** The agent does not pick what it likes. Started work comes before new work; inside each, fixes come first, then the work nearest to closing, then the higher severity; blocked work is listed with what it waits on. The [`Kyklos Bridge`](COMPONENTS.md)
  computes this order (see [How the process is enforced](HOOKS_AND_SKILLS.md#forced-productivity)).
- **Branching.** Every task starts on its own branch ([GitFlow](https://nvie.com/posts/a-successful-git-branching-model/)); trunks are never edited directly. Commits follow [Conventional Commits](https://www.conventionalcommits.org/) and carry a reference to their story (see [Git](GIT.md)).
- **Building and testing.** Builds, tests and coverage run on the real host through the `Kyklos Bridge`, not in the agent's imagination. A failure the agent introduced is the agent's to fix; a failure
  that existed before is traced to its cause and reported, never suppressed.
- **Reviewing.** Before a change merges, a fresh reviewer, ideally another model, attacks it: blast radius, real external behaviour, behaviour under load, and at least one new test meant to break it.
  The review is posted to the story with a content-bound token, so it cannot be faked or reused (see [Adversarial reviews](ADVERSARIAL_REVIEW.md)).
- **Merging.** A change merges only on a green pipeline over the merged result (see [CI](CI.md)). When two stories touch the same files, they merge one after the other, and both test suites run on the combined result.
  That is merge safety, and it is separate from the story's test evidence, which every source (host runs and CI pipelines) adds to and a moving trunk never invalidates.
- **Closing.** The story closes only when its [Proof Table](PROOF.md) is complete and every gate agrees, and only once its change is **merged into the trunk on the remote**: a local or merely pushed
  branch never closes a story (see [The Kyklos Workflow](WORKFLOW.md)).
- **Grouping.** Stories are aggregated into **Epics**: an epic is a theme with a goal and, optionally, start and due dates; progress is read per epic, and an epic closes only when all its stories are
  closed. On [GitLab](https://about.gitlab.com/) every story must belong to an epic; with the [file storage](STORAGES.md#file-system-storage-for-standalone-and-offline-use), leaving a story ungrouped must be an explicit choice, never an accident.

For more details, see the [complete workflow](WORKFLOW.md).

## How the phases are enforced

A story's phase is a label ([`ssdlc:phase::`](STORAGES.md#gitlab-storage-the-ssot-for-team-projects), see [Storages](STORAGES.md)) that only the story tool, through the [`Kyklos Bridge`](COMPONENTS.md#kyklos-bridge), may change. The phase moves forward by itself when the evidence of
the work appears, and the gates read it.

```mermaid
---
config:
  htmlLabels: false
  themeCSS: ".edgeLabel rect { opacity: 1 }"
---
flowchart TD
    N["story new: kind, severity<br/>and epic required"] --> RQ["Requirements"]
    RQ -->|"spec complete: requirements,<br/>use cases, failure modes,<br/>fail-open decisions,<br/>poka-yoke, acceptance<br/>criteria, risk register"| DS["Design"]
    RQ -->|"spec incomplete"| X1["Refused: names the missing section"]
    DS -->|"a commit on the story branch"| IM["Implementation"]
    IM -->|"a push, or a story-bound<br/>test or coverage run"| TS["Testing"]
    TS --> DP["Deployment: merge request<br/>armed, merged on green"]
    DP --> AR{"Adversarial review clean?"}
    AR -->|"findings"| IM
    AR -->|"clean"| CG{"Close gates pass: proof<br/>complete, merged on the remote"}
    CG -->|"yes"| RV["Review, then Closed"]
    CG -->|"no"| X3["Refused: the findings are listed"]
    DS -->|"close attempted"| X2["Refused: never past Design"]
```

- **Where it is decided.** The story tool (`story`, from the [`kyklos:ssdlc-story`](HOOKS_AND_SKILLS.md#how-the-agent-knows-what-to-do-skills) skill) calls the Bridge's story verbs, which write the labels with the story token the Bridge holds on the host. A
  hand edit of a status or phase label in the tracker, or a raw API call that sets one, is refused or undone; the agent's container has no token that could do it. A new issue is created only
  with `story new` (work) or `agent-msg new` (a message to another agent): a raw API call that creates an issue is refused, with no [override](WORKFLOW.md#overrides).
- **When.** At `story new` (kind, severity and epic are required), before code (a build or test through the Bridge, an edit, or a commit is refused while no ready story is in progress), after a
  commit or a push (the phase advances), and at the close.
- **Moving back.** A phase moves backwards only with a recorded reason, and a reopened story needs a note explaining why its earlier proof passed.
- **What a refusal causes.** The agent completes the story first (fills the missing section, starts the story) and repeats the step. A jumped phase history is repaired at the close from the
  evidence of the work when every other gate passed.
- **Impact on the user.** None, unless the agent needs a decision only the user can make, which it asks on the story itself. The [one-shot markers](WORKFLOW.md#one-shot-override-markers) that lift a story-start refusal are listed in
  [Overrides](WORKFLOW.md#one-shot-override-markers).

## Files attached to an issue

An issue's description and its comments often carry files: an input spreadsheet, a screenshot, a report. The agent reaches
them through the bridge, because its container holds no GitLab token:

- `story file list <id>` lists the files the issue's description and comments link.
- `story file get <id> <file> [--out <path>]` downloads one (any file type) into the workspace, in chunks, and keeps it
  only when its SHA-256 matches the stored file.
- `story file attach <id> <path> [--note <n> | --new-note [--text <t>]]` uploads a workspace file and adds GitLab's own
  link to the description (under a `## Files` section) or to a comment.
- `story file replace <id> <file> <path>` and `story file delete <id> <file>` change or remove a file; the stored copy is
  deleted too when nothing else on the issue links it, and the answer says plainly when GitLab keeps it (deleting stored
  files takes the Maintainer role). Only the issue is searched for other links to the stored copy: a copy of its link in
  another issue of the project no longer opens once it is deleted.
- Paths are taken from the workspace root, wherever the command runs; a path outside the workspace is refused.

`<file>` is the file's name, its upload path or its link. Paths outside the workspace, and file names that are paths, are
refused before anything is sent, a story assigned to
another person stays theirs (Own Lane), every change is recorded in the bridge's log, and the largest file and the memory
the bridge holds for files in transit are limited (25 MiB and 100 MiB). A bridge you start by hand can change both limits
(`Agile:ItemFiles:MaxFileBytes` and `Agile:ItemFiles:MaxHeldBytes`); the Launcher's configuration has no field for them.

## Related pages

[The Kyklos workflow](WORKFLOW.md), [Storages](STORAGES.md), [The Proof Table](PROOF.md), and [the README](https://github.com/DogmaSolutions/Kyklos/blob/main/README.md) for the full list.
