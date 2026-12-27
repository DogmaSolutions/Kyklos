# Contracts: checking a change against what you promised

[← Back to the README](https://github.com/DogmaSolutions/Kyklos/blob/main/README.md)

> **This feature is in Beta.**
>
> - **Ready to use today:** the contract graph file, the Doctor's check of it, the seven `contract_` verbs of the [`Kyklos Bridge`](COMPONENTS.md#kyklos-bridge), and two [skills](HOOKS_AND_SKILLS.md): one writes the graph from your documents, the other checks a change against it. New stories also carry a `## Contract` section, in which each requirement is classified, and a [Contract row](PROOF_DIMENSION_CONTRACT.md) in their [proof](PROOF.md). The Bridge [checks the section against the graph](#the-bridge-checks-the-citations): as advice, or as a refusal at the close when the owner asks for it.
> - **What no program checks:** whether a class is right. The review is asked it, by line; see [What it does not do](#what-it-does-not-do).
> - **May still change:** the names and texts of the check's findings.

Some products are bound by a contract: service levels, security clauses, amendments that suspend an obligation for a while, laws the contract refers to. A change that looks local can break an obligation two or three steps away, and nobody notices until the customer does.

Kyklos lets you describe the contract once, as a **graph**, and lets the agent ask precise questions about it: which obligations does this change reach, and which of them are in force today? The agent then cites the obligations a [story](AGILE.md) rests on, instead of guessing them.

This page covers:

- [What the contract graph is](#what-the-contract-graph-is)
- [Setting it up](#setting-it-up)
- [The questions the agent can ask](#the-questions-the-agent-can-ask), one worked example for each verb
- [The workflows, step by step](#the-workflows-step-by-step)
- [How it affects your stories today](#how-it-affects-your-stories-today)
- [The Bridge checks the citations](#the-bridge-checks-the-citations)
- [Limits](#limits)
- [Why a custom format instead of a standard one?](#why-a-custom-format-instead-of-a-standard-one)
- [Why not use Graphify as a source?](#why-not-use-graphify-as-a-source)

## What the contract graph is

The contract graph is **one YAML file**. It holds **nodes** (the things a contract talks about) and **edges** (how one of them acts on another).

A node has one of six kinds:

| Kind | What it is | Example |
|---|---|---|
| `requirement` | one obligation the product or its provider must meet | "administrative sessions use multi-factor authentication" |
| `clause` | a clause that governs obligations without being a technical one itself | the customer's right to audit |
| `amendment` | a document that changes, suspends or replaces another node | a waiver that holds for one year |
| `feature` | a product feature that obligations touch | "make MFA optional" |
| `regulation` | one article of a law | an article of the GDPR |
| `standard` | one control of a technical standard | a control of ISO/IEC 27001 |

An edge reads as a sentence, `from` *verb* `to`:

| Family | Verb | Read it as |
|---|---|---|
| propagation | `requires` | `from` cannot be met without `to` |
| propagation | `constrains` | `from` limits how `to` may be met |
| propagation | `derives_from` | `from` is a consequence of `to` (a requirement that exists because of a law) |
| propagation | `impacts` | a change to `from` affects `to` |
| propagation | `satisfies` | `from` is how `to` is met |
| lifecycle | `supersedes` | `from` replaces `to` entirely |
| lifecycle | `amends` | `from` changes `to`, which still binds as changed |
| lifecycle | `waives` | `from` suspends `to`, within `from`'s dates and on the edge's condition |
| tension | `conflicts_with` | meeting one makes the other harder or impossible |
| tension | `mutually_exclusive` | the two cannot both hold |
| coupling | `depends_on_circularly` | the two move together, in a loop |

A lifecycle edge always points from the node that overrides to the node it overrides.

### The example used on this page

Every answer shown on this page comes from this file. It describes a small, invented contract: three requirements, a clause, an amendment and a feature someone wants to build. Each `YYYY-MM-DD` stands for a real date, which you have to fill in: the Bridge refuses the placeholder itself. In the example, the waiver of `AMEND-1` started some months ago and still has some months to run.

```yaml
contract:
  id: MSA-EXAMPLE
  version: "1.2"
  effective_date: "YYYY-MM-DD"
  jurisdiction: "EU"

verbs:                         # the link words this file uses, by family
  propagation: [requires, constrains, impacts]
  lifecycle:   [waives]
  coupling:    [depends_on_circularly]

nodes:
  FEAT-AUTH-MFA-OPTIONAL:
    kind: feature
    title: Make MFA optional for workspace admins
    status: active
    text: Workspace administrators may turn mandatory MFA off in the workspace settings.
    tags: [auth, mfa]

  REQ-104:
    kind: requirement
    title: Mandatory MFA for privileged access
    status: active
    clause_ref: "Schedule B, 4.2"
    text: Every administrative session is authenticated with phishing-resistant MFA.
    tags: [auth, mfa]

  REQ-210:
    kind: requirement
    title: Session token lifetime cap
    status: active
    clause_ref: "Schedule B, 4.5"
    text: An administrative session ends after 15 idle minutes and is renewed only after a new MFA check.
    tags: [auth, session]

  REQ-305:
    kind: requirement
    title: Full payload audit logging
    status: active
    clause_ref: "Schedule C, 2.1"
    text: The full request and response of every administrative sign-in is logged and kept for 365 days.
    tags: [audit, logging]

  CLAUSE-8.1:
    kind: clause
    title: Right to audit
    status: active
    clause_ref: "Main agreement, 8.1"
    text: The customer may inspect the sign-in records once a year.
    tags: [audit]

  AMEND-1:
    kind: amendment
    title: Temporary data minimisation waiver
    status: active
    clause_ref: "Amendment 1, 1.1"
    effective_from: "YYYY-MM-DD"   # the first day the waiver holds
    effective_to: "YYYY-MM-DD"     # the last day it holds
    text: Suspends the full payload log of sign-ins while metadata-only records are kept.
    tags: [audit, waiver]

edges:
  - from: FEAT-AUTH-MFA-OPTIONAL
    verb: impacts
    to: REQ-104
  - from: REQ-104
    verb: constrains
    to: REQ-210
  - from: REQ-210
    verb: depends_on_circularly
    to: REQ-104
  - from: CLAUSE-8.1
    verb: requires
    to: REQ-305
  - from: AMEND-1
    verb: waives
    to: REQ-305
    condition: "metadata-only logging stays enabled"
    clause_ref: "Amendment 1, 1.1"
```

The same contract as a picture:

```mermaid
---
config:
  htmlLabels: false
  themeCSS: ".edgeLabel rect { opacity: 1 }"
---
flowchart LR
    F["FEAT-AUTH-MFA-OPTIONAL<br/>feature"] -->|impacts| R104["REQ-104<br/>mandatory MFA"]
    R104 -->|constrains| R210["REQ-210<br/>session lifetime"]
    R210 -->|depends on<br/>circularly| R104
    C81["CLAUSE-8.1<br/>right to audit"] -->|requires| R305["REQ-305<br/>full audit log"]
    A1["AMEND-1<br/>temporary waiver"] -->|waives| R305
```

A node's `status` is one of `active`, `superseded`, `amended`, `waived`, `expired` and `draft`. The Bridge does not simply repeat it: it works out each node's **standing today** from the edges and the dates. `REQ-305` is written as `active`, yet it is waived until the amendment ends, and it binds again the day after, without anyone editing the file.

## Setting it up

1. **Write the file.** Run `/kyklos:contract-graph-author` and give it your documents (see [Writing the graph](#writing-the-graph-from-your-documents)), or write the YAML by hand.
2. **Declare it.** In the [`Kyklos Launcher`](COMPONENTS.md#kyklos-launcher), open the project's configuration and set `KYKLOS_CONTRACT_GRAPH_FILE` to either:
   - the full path of the file on the machine the Bridge runs on, for example `C:\Contracts\product-contract.yaml` or `/srv/contracts/product-contract.yaml`;
   - or, for a file kept in the project's clone, its path inside the clone, for example `Contract.yml`. In a [topology](TOPOLOGIES.md) with a companion repository that is the companion's clone. A path that leaves the clone (with `..`, or through a link) is refused.
3. **Check it.** Press **Check**. The line `configuration.contract-graph-file` says `YES` with the number of nodes, edges and loops, `WARN` when the file loads but something looks forgotten (a node with no edge, for instance), or `NO` with every problem by line and column.
4. **Relaunch the session**, so that the Bridge starts with the setting.

From then on you can change the file at any time. The Bridge notices the change and answers the next question from the new content; no restart is needed.

Without the setting nothing changes for your project: every verb answers that no contract is declared, and stories go on as usual. When a file is declared but is missing, unreadable or malformed, every verb **refuses** and names the problem, so that the agent never reasons over half a contract.

### Keeping a confidential contract confidential

A contract is often confidential, and a story is visible to everyone who can open the project. So:

- **Keep the file out of any repository that is, or may become, public.** A full path outside every repository is the safest choice. In a project whose source is public, a file in the private companion repository also works.
- **The verbs name no file.** They read, and `contract_edit` writes, only the file your setting declares. No call can point them at another one.
- **Stories cite node ids and short phrases**, never whole clauses. Both skills instruct the agent to do so. Today that is an instruction, not a check.

## The questions the agent can ask

The Bridge serves seven verbs: six read, one writes. You do not call them yourself. You ask the agent in your own words, or run one of the two skills, and the agent calls them. The examples show what happens underneath, so that you can judge the agent's conclusions. The answers are shortened to the parts that matter.

### `contract_search_nodes`: which nodes mention this?

*"We want to make MFA optional. What does the contract say about MFA?"*

`contract_search_nodes {"query": "mfa"}`

```json
{ "total_matches": 3,
  "results": [
    { "id": "FEAT-AUTH-MFA-OPTIONAL", "kind": "feature", "state": "in_force", "binds": true, "score": 50 },
    { "id": "REQ-104", "kind": "requirement", "state": "in_force", "binds": true, "score": 10 },
    { "id": "REQ-210", "kind": "requirement", "state": "in_force", "binds": true, "score": 3 } ],
  "truncated": false }
```

The best match comes first. `kind` and `status` narrow the search. The search is literal: it finds the words you give it, not their synonyms. A search for `dark mode` answers `"total_matches": 0`, which means that no node contains those words. It does not prove that the contract is silent on the subject.

### `contract_get_node`: what exactly does this obligation say?

*"Show me the audit logging requirement."*

`contract_get_node {"ids": ["REQ-305"]}`

```json
{ "nodes": [ {
    "id": "REQ-305", "kind": "requirement", "title": "Full payload audit logging",
    "text": "The full request and response of every administrative sign-in is logged and kept for 365 days.",
    "clause_ref": "Schedule C, 2.1",
    "override": { "state": "waived", "binds": false, "by": ["AMEND-1"] },
    "outgoing": [],
    "incoming": [
      { "verb": "requires", "from": "CLAUSE-8.1" },
      { "verb": "waives", "from": "AMEND-1", "condition": "metadata-only logging stays enabled" } ] } ] }
```

The answer holds the full text, where it stands in the contract, its standing today and every edge in and out.

### `contract_trace_impact`: what does this change reach?

*"If we build this feature, which obligations does it touch?"*

`contract_trace_impact {"start_id": "FEAT-AUTH-MFA-OPTIONAL"}`

```json
{ "chains": [ {
    "chain": "FEAT-AUTH-MFA-OPTIONAL --[impacts]--> REQ-104 --[constrains]--> REQ-210 --[depends_on_circularly]--> REQ-104 (CYCLE)",
    "ends_in_cycle": true } ],
  "blast_radius_summary": {
    "nodes_reached": 2, "binding": ["REQ-104", "REQ-210"], "not_binding_today": [], "cycles_met": 1 },
  "truncated": false }
```

The feature touches `REQ-104` directly and `REQ-210` through it. `(CYCLE)` means that the chain came back to a node it had already passed. A node that does not bind today is marked on the chain: tracing from `CLAUSE-8.1` gives `CLAUSE-8.1 --[requires]--> REQ-305 [waived]`, and `not_binding_today` lists what suspends it, on which condition and until when.

`direction` can be `out` (what the node affects, the default), `in` (what affects it) or `both`.

### `contract_find_cycles`: which obligations move together?

*"Can we change the session lifetime on its own?"*

`contract_find_cycles {}`

```json
{ "total_components": 1,
  "components": [ {
    "nodes": ["REQ-104", "REQ-210"],
    "cycle_chains": ["REQ-104 --[constrains]--> REQ-210 --[depends_on_circularly]--> REQ-104 (CYCLE)"] } ] }
```

No: `REQ-104` and `REQ-210` depend on each other, so a change to one has to be judged against both.

### `contract_check_overrides`: what is in force today?

*"Do we still have to keep the full audit log?"*

`contract_check_overrides {"ids": ["REQ-104", "REQ-305"]}`

```json
{ "nodes": [
    { "id": "REQ-104", "state": "in_force", "binds": true, "overrides": [] },
    { "id": "REQ-305", "state": "waived", "binds": false,
      "overrides": [ {
        "verb": "waives", "by": "AMEND-1",
        "condition": "metadata-only logging stays enabled",
        "effective_from": "YYYY-MM-DD", "effective_to": "YYYY-MM-DD" } ] } ] }
```

Not today, but only while metadata-only logging stays enabled, and only until the amendment's last day. Asked the day after, the same call answers `in_force` for `REQ-305`, with the note "AMEND-1 waives it but is itself expired, so the override does not hold". Dates are compared with today's date in UTC.

### `contract_find_paths`: are these two connected?

*"Does the MFA feature have anything to do with the session lifetime?"*

`contract_find_paths {"from_id": "FEAT-AUTH-MFA-OPTIONAL", "to_id": "REQ-210"}`

```json
{ "paths": [ { "chain": "FEAT-AUTH-MFA-OPTIONAL --[impacts]--> REQ-104 --[constrains]--> REQ-210" } ],
  "truncated": false }
```

Yes, through `REQ-104`. The same question about `REQ-305` answers `"paths": []` with `"truncated": false`: there is no such path. With `"truncated": true` an empty list proves nothing, because the search stopped before it had followed every edge.

### `contract_edit`: change the graph

*"Amendment 2 adds that signing out ends every session. Add it."*

```json
{ "revision": "<the revision the last answer gave>",
  "preview": true,
  "operations": [
    { "op": "add_node", "id": "REQ-211",
      "fields": { "kind": "requirement", "title": "Sign-out ends every session", "status": "active", "clause_ref": "Schedule B, 4.6" } },
    { "op": "add_edge", "from": "REQ-210", "verb": "requires", "to": "REQ-211" } ] }
```

The Bridge answers what would change, without writing:

```json
{ "status": "preview",
  "message": "preview: the change applies and the result loads; nothing was written. Send the same call without preview to write it",
  "changes": { "nodes_added": ["REQ-211"], "edges_added": ["REQ-210 --[requires]--> REQ-211"] } }
```

Sent again without `preview`, the call writes the file and keeps the previous version beside it as `<file>.bak`. Four rules make the verb safe to hand to an agent:

- **All or nothing.** The file is written only when the result loads without an error. Otherwise every problem is named and nothing changes.
- **No lost edits.** `revision` says which version of the file the change is based on; every contract verb answers the current one. If you edited the file in the meantime, the call is refused with `"status": "stale"` and the agent has to read again.
- **Your text stays yours.** Comments, order and layout outside the changed nodes and edges are kept as you wrote them.
- **Only the declared file.** The call cannot name another one.

The operations are `add_node`, `replace_node`, `set_node_fields`, `delete_node`, `add_edge`, `set_edge`, `delete_edge`, `declare_verb` and `set_header`.

## The workflows, step by step

### Writing the graph from your documents

Run **`/kyklos:contract-graph-author`**, with the paths of the documents after it if you like.

1. The agent asks which documents to use (the contract, its schedules, amendments and waivers, and the feature list if the graph should name features), and whether to create, update or only verify the graph.
2. It reads every document in full and extracts the obligations and the links between them, noting the section each one comes from. A link it only suspects is not written: it becomes a question for you.
3. It writes the file through `contract_edit`. When it updates a graph it keeps the existing ids, because stories may cite them, and it does not delete an obligation that no longer applies: it gives it the status the documents give it.
4. It verifies the result through the Bridge: the file loads, the counts match what it extracted, and every node, override and loop reads back as the documents state it.
5. It reports what it read, what changed, and the open questions, each with the sentence it comes from.

**Your part:** answer the open questions, and read the graph once against the contract. The Bridge can prove that the file is well formed. Only a person can confirm that it says what the contract says.

### Checking a proposed change

The best moment is while a story's requirements and design are being written, before any code. The agent runs **`/kyklos:contract-impact-check`** then, or whenever you ask. For the story "let workspace administrators turn MFA off":

1. **Find the starting nodes.** `contract_search_nodes` finds `FEAT-AUTH-MFA-OPTIONAL`, and `contract_get_node` confirms that its text really describes this change.
2. **Trace the impact.** `contract_trace_impact` reaches `REQ-104` and `REQ-210`.
3. **Resolve what is in force.** `contract_check_overrides` says that both bind today.
4. **Look for loops and missed links.** `contract_find_cycles` shows that the two move together.
5. **Write the verdict** into the story, citing every node it relied on. In a story it is the `## Contract` section, with [one line for each requirement](#every-requirement-classified):

```text
- [x] **CT1** — R1 TOUCH REQ-104, REQ-210 | hard violation: MFA would become optional where both obligations ask for it today
```

A check made outside a story, or for an analysis story, ends with five lists instead:

```text
hard_violations:
- REQ-104 (in force): FEAT-AUTH-MFA-OPTIONAL --[impacts]--> REQ-104
- REQ-210 (in force): REQ-104 --[constrains]--> REQ-210, in a loop with REQ-104
conditional_or_indirect_risks: none
cleared_or_overridden: none
open_questions_or_missing_facts: may MFA be optional when single sign-on enforces it? (ask the contract owner)
citations: FEAT-AUTH-MFA-OPTIONAL, REQ-104, REQ-210
  (contract_trace_impact, contract_check_overrides, contract_find_cycles)
```

The five lists always appear, with `none` where there is nothing to say:

| List | What it holds |
|---|---|
| `hard_violations` | obligations in force that the change breaks |
| `conditional_or_indirect_risks` | obligations whose outcome depends on a condition, such as a waiver that holds only while something stays enabled |
| `cleared_or_overridden` | obligations that were reached but do not apply, and why |
| `open_questions_or_missing_facts` | what the graph could not answer, and who can |
| `citations` | every node the verdict relied on, and the verb that gave it |

The agent then adds a requirement or a risk to the story for each violation and each risk you keep. Here the story gets a requirement that MFA stays mandatory for administrative sessions, or it goes back to the person who asked for it, with the two obligations it would break.

### When the contract changes

Run `/kyklos:contract-graph-author` again with the new amendment and choose **update**. The next question to the Bridge is answered from the updated graph. Open stories are not checked again by themselves: ask the agent to repeat the impact check on the ones that cite an obligation that changed.

## How it affects your stories today

With a contract file declared:

- **A reminder.** When a story moves into the Requirements or Design [phase](WORKFLOW.md), the Bridge's answer reminds the agent to check the change against the contract and to cite the nodes it relied on.
- **A written verdict.** The agent's impact check writes the `## Contract` section of the story, [one line for each requirement](#every-requirement-classified), where you and the [adversarial reviewer](ADVERSARIAL_REVIEW.md) can read and question it. A story that stays in Requirements or cannot close for a missing line says which requirement it is.
- **A row in the proof.** Every new story has a **Contract** row in its [Proof Table](PROOF.md), whatever its kind, and cannot close until the row says how each of its requirements relates to the contract. "Not pertinent" needs a reason. Stories written before you declared the file do not get the row. `KYKLOS_CONTRACT_PROOF_SUSPENDED=1` leaves it out of new stories, only an owner can untick it on a single story, and a Bridge that serves several projects applies it to its own project only. See [the Contract dimension](PROOF_DIMENSION_CONTRACT.md).
- **Better requirements.** A violation found this early becomes a requirement, a risk or a question to you, instead of a defect.

And, just as important, what does **not** happen today:

- No merge is refused because the check was skipped, and nothing is refused because its verdict is bad.
- Nothing compares the ids a story cites with the graph.

If a contract obligation must hold, write it as a requirement of the story. Requirements are proven, whatever this feature does.

### Every requirement classified

A new story with the Contract row also gets a `## Contract` section, in which **each requirement of the story** is given one of four classes. A requirement left out is named and refused, when the story leaves the Requirements phase and again when it closes. An analysis story has the row and no section, because it has no requirements. The examples use the contract shown [above](#the-example-used-on-this-page); each line is what the agent writes. What each line must have is on the page of [the Contract dimension](PROOF_DIMENSION_CONTRACT.md#the-contract-section-of-the-story).

**IS: the requirement is the obligation.** Doing it meets the obligation in full. The line names the node and the use case or acceptance criterion that proves it.

*Story: "End an administrative session after 15 idle minutes, and ask for MFA again to renew it."*

```text
- [x] **CT1** — R1 IS REQ-210 | standing: in force | verified by UC1
```

**PART: the requirement does some of it.** The line says where the rest is done, or `none` with a reason.

*Story: "Require phishing-resistant MFA in the web console." The obligation covers every administrative session, so the programming interface is still missing.*

```text
- [x] **CT1** — R1 PART REQ-104 | standing: in force | residual: <link to the story that covers the programming interface> | verified by AC1
```

**TOUCH: the requirement does not do it, but changes something connected to it.** The line gives a verdict: no violation and why, a risk with its condition, or a hard violation. A hard violation keeps the Contract row unproven until an owner accepts it, by ticking an owner-check note `Owner check CT1: <the violation>` posted once the review is finished.

*Story: "Shorten the sign-in log to who, when and result." The full log is waived, on a condition.*

```text
- [x] **CT1** — R1 TOUCH REQ-305 | conditional risk: waived by AMEND-1 only while metadata-only logging stays enabled; this story keeps it enabled
```

**NONE: the requirement has nothing to do with the contract.** The line lists the searches that found nothing.

*Story: "Add a dark mode to the settings page."*

```text
- [x] **CT1** — R1 NONE | searches: "dark mode", "theme" (nothing found)
```

The skill `/kyklos:contract-impact-check` writes this section. The Bridge refuses to store a section that repeats 12 or more words in a row of a node's text, since stories are more widely visible than contracts; it names the line and the node, never the words.

## The Bridge checks the citations

Every proof draft compares a story's `## Contract` section with the graph, as it stands today (in UTC):

- every node cited exists, and is of a kind that can oblige (`IS` and `PART` cannot cite a feature);
- the standing written in the story is the standing today (a node that is not simply in force needs one), and a replaced obligation, or one that binds nothing yet or any more, is not cited by an `IS` or `PART`;
- a waived obligation comes with a verdict on the waiver's condition;
- every direct neighbour of a node an `IS` or `PART` cites is classified too, so that a linked obligation is not silently dropped;
- the searches behind a `NONE` are run again, and anything in force, amended or waived that they now find is listed with its standing.

Each finding names the line, the node and what differs, never the node's text. The draft also gives the Contract row's figures as the Bridge counts them.

**These findings are advice by default.** They appear in the draft of the proof, and a proof write whose Contract figures differ from the Bridge's is told so, but nothing is refused. An owner who wants them to refuse the close sets the line `Checks the cited contract nodes` under the Contract dimension of that story's Proof Discipline to `on`; the agent may turn it on too, and only an owner turns it off again. The details are on the page of [the Contract dimension](PROOF_DIMENSION_CONTRACT.md#how-it-is-checked).

The [adversarial review](ADVERSARIAL_REVIEW.md) is asked, by line, what no tool can decide: whether each `IS` really is the whole obligation, whether each `TOUCH` and `NONE` is right, and whether each waiver's condition holds. No story waits for a person to confirm an `IS`.

### What it does not do

- **It does not read the contract for you.** The graph is as good as its nodes and edges.
- **It does not prove that the code meets an obligation.** It proves that the relation was stated, cited and reviewed. That the requirement works is proven by the rest of the [Proof Table](PROOF.md).
- **It does not follow the rest of a `PART`.** If the other story closes without delivering it, the first story does not reopen.

## Limits

- **One contract file per Bridge**, for the Bridge's own project.
- **At most 20,000 nodes and 100,000 edges**, and about 44 MiB. A file over a limit is refused, naming the limit.
- **An edit that cannot fit is refused at once.** A `contract_edit` call carrying a text as long as the whole file limit is refused before anything is applied, naming the limit and each operation that carries such a text. A text longer than 4,096 characters is written in double quotes; it reads back exactly as sent.
- **Answers are bounded.** Each verb returns a limited amount by default, and more on request up to a ceiling:

| Limit | By default | At most |
|---|---|---|
| nodes found by a search | 20 | 100 |
| nodes read in one call | 50 | 50 |
| steps followed by a trace or a path search | 4 | 10 |
| chains in a trace | 50 | 200 |
| paths between two nodes | 10 | 50 |
| nodes in an overrides answer | 50 | 200 |
| loops | 20 | 100 |

An answer cut short says `"truncated": true`. The agent then has to narrow its question, or say in its verdict what was left out.

## Why a custom format instead of a standard one?

Kyklos does not invent a new syntax. The file is plain [YAML](https://yaml.org/spec/1.2.2/), which any editor and any YAML library can read. What is our own is the small **vocabulary** inside it: six kinds of node, eleven verbs, and the rules that work out what is in force today.

Before settling on it, it is fair to ask whether an established format already does this. Several come close, and some express far more than ours. The difference lies in what they were made for. The contract graph needs all of these at once:

1. **Obligations and features side by side**, linked by a small set of verbs that a program can check.
2. **Links that carry their own data**, such as the condition on which a waiver holds and the clause it comes from.
3. **An answer to "does this bind today?"**, worked out from waivers, amendments and dates.
4. **A file that people can read and correct**, including people who are not modelling specialists, with comments and small, reviewable changes.
5. **Little to learn and to install**, for a project that only wants to check a change against its contract.

| Format | What it is made for | What it does well for a contract | Why it is not quite right here |
|---|---|---|---|
| [OSCAL](https://pages.nist.gov/OSCAL/) (NIST) | Security controls: catalogues, baselines, how a system implements them and how that is assessed | Available in XML, JSON and YAML. Its [mapping model](https://pages.nist.gov/OSCAL/learn/concepts/layer/control/mapping/) links the controls of two catalogues or baselines | Its mapping says how two controls compare (equal, equivalent, subset, superset, overlapping or unrelated). We need to say how one obligation acts on another: requires it, limits it, suspends it. Many contract obligations are not security controls |
| [ReqIF](https://www.omg.org/spec/ReqIF/) (OMG) | Exchanging requirements between requirements management tools | Requirements, and typed relations between them, both with attributes you define | The kinds, the verbs, the dates and their meaning would still be our own definitions, inside an XML file meant for tools rather than for reading and editing by hand |
| [SysML v2](https://www.omg.org/spec/SysML/) (OMG) | Modelling whole systems: structure, behaviour, requirements | Requirements linked to the design that satisfies them, in a graphical and a textual notation | A complete modelling language. It is a natural choice for a team that already models its system, and a large step for one that does not |
| [LegalRuleML](https://docs.oasis-open.org/legalruleml/legalruleml-core-spec/v1.0/legalruleml-core-spec-v1.0.html) (OASIS) | Expressing legal rules so that programs can reason over them | **The closest in meaning.** Obligations, permissions and prohibitions, one rule overriding another, validity that changes over time | Much richer than we need. Each provision is written as a formal rule in XML, which asks for legal modelling skills, and answering a question takes a reasoning engine |
| [Akoma Ntoso](https://docs.oasis-open.org/legaldocml/akn-core/v1.0/akn-core-v1.0-part1-vocabulary.html) (OASIS) | Marking up the text of laws, judgments and other legal documents | The structure of a document, the changes one document makes to another, and the periods in which a text is in force | It describes documents and their history. It is not meant to say that an obligation limits another one, or that a product feature touches it |
| [ODRL](https://www.w3.org/TR/odrl-model/) (W3C) | Policies about the use of digital content and services | Permissions, prohibitions and duties, with constraints and a strategy for conflicts | Centred on who may do what with an asset. How obligations depend on each other, and which feature reaches them, is outside its subject |
| [RDF](https://www.w3.org/TR/rdf11-concepts/), with [JSON-LD](https://www.w3.org/TR/json-ld11/), [OWL](https://www.w3.org/TR/owl2-overview/) and [SHACL](https://www.w3.org/TR/shacl/) (W3C) | Describing and linking data of any kind | Can express everything our file holds, check it, and link it to other sources | It is a foundation, so the vocabulary would still be ours to define. A plain RDF link has no attributes of its own, so the condition of a waiver needs an extra construct. The result is harder to read by hand |
| [GraphML](https://en.wikipedia.org/wiki/GraphML) and [JSON Graph Format](https://jsongraphformat.info/) | Moving graphs between programs | Nodes and links with extra data, and existing tools to draw them | They define the shape of a graph and not what it means. Kinds, verbs, dates and overrides would all be our own extension |

Two patterns stand out. The **general** formats (RDF, GraphML, ReqIF) could hold our data, but its meaning would be just as custom as it is today, with one more layer around it. The **specialised** formats bring a meaning of their own, made for a neighbouring question: how to assess controls, model a system, publish a law, or license content.

### What this choice costs

- **Other tools do not know our vocabulary.** They can read the YAML, but not what `waives` means. There is no import from, or export to, the formats above.
- **We maintain it.** A standard has a committee, a published specification and many implementations. Ours has this page and the Bridge.
- **The file carries no format version yet.** The `version` in its header is the version of your contract.

If your organisation already keeps its obligations in one of these formats, keep it as your source. You can give an export of it to [`/kyklos:contract-graph-author`](#writing-the-graph-from-your-documents) as one of the documents to read, and treat the YAML file as the part of it that the agent needs.

## Why not use Graphify as a source?

[Graphify](https://github.com/Graphify-Labs/graphify) is a popular open-source tool that turns code, documents and other files into a knowledge graph an agent can query. It also produces a graph, so it is a natural question why Kyklos does not simply read Graphify's file.

The short answer is that the two graphs answer different questions:

- **Graphify helps an agent find its way** through a large body of code and documents: what is here, and what is connected to what?
- **The contract graph records what was agreed**: which obligations does this change reach, and which of them bind today?

The first is best generated automatically and refreshed often. The second is small, is confirmed by a person, and must stay exactly as it was confirmed. The two can be used side by side in the same project.

### How they compare

This comparison was made with Graphify 0.9.132, from its website, its documentation, its source code and a small test: a contract graph of 10 nodes and 11 links, converted and passed through Graphify's own build and query code. Graphify develops quickly, so check its [documentation](https://docs.graphify.com/) for its current state.

| Aspect | Graphify | Kyklos contract graph |
|---|---|---|
| **Purpose** | A queryable map of code, documents, database schemas, configurations and more | The obligations of one contract, and how they act on each other |
| **How the graph is made** | Generated: by analysis for code, and by an AI model for [documents and media](https://docs.graphify.com/open-source/features/documents-and-media) such as PDF, Word, Excel and images | Written by an agent or a person from documents you name, then read by a person against the contract |
| **Link to the code** | A strength: it maps the code itself | None. Features come from a list you give, not from the code |
| **Kinds of node** | Code, document, paper, image, rationale and concept | Requirement, clause, amendment, feature, regulation and standard |
| **Kinds of link** | Open: any text is accepted, which suits exploring | Eleven verbs. An unknown one is refused, so a typing mistake is found |
| **Several links between the same two nodes** | The standard build keeps one link for each pair of nodes, which suits a map. Our test graph has one pair with two links, so 10 of its 11 links remained, and the link that remained carried the condition of the other one. The raw mode (`--no-cluster`) kept every link in the test | All are kept, because a feature can both affect an obligation and conflict with it |
| **Is it in force today?** | Not a question it sets out to answer. A link named `waives` is shown like any other | Worked out from waivers, amendments, replacements and dates |
| **Impact of a change** | Follows mainly code relations by default; other relations can be named | Follows the contract verbs, and marks what does not bind today and on which condition |
| **Loops** | Looks for import loops between code files | Looks for obligations that depend on each other |
| **Reference to the source** | The file, and a free field for the location | The clause, on nodes and on links |
| **Names of the nodes** | Built from the file and the label, so they can change when a document is moved or reworded | Chosen once and kept, because stories cite them |
| **Corrections by a person** | The file is a result, refreshed when its document is read again. In the test, a correction made by hand in the file lasted until that same document was read again, and stayed when a different document was read | The file is the source. Changes keep your comments and layout |
| **Same input, same result** | Yes for code. Documents are read by an AI model, so the result can vary | The file is read as it is written |
| **Tools and community** | A large community, visual views, several export formats, many supported agents | The Bridge and two skills |
| **Format** | JSON with a version number. Its documentation advises using [only the fields you need](https://docs.graphify.com/concepts/outputs), since they vary by release | YAML, described on this page, with no format version yet |
| **Where the documents go** | The local tool sends documents to the AI model you choose, which can be a local one. There is also a hosted service, with its own [data terms](https://docs.graphify.com/platform/support/security) | The Bridge reads a local file. The agent that writes the graph reads the documents you name |

Two things were not tested: Graphify's reading of documents by an AI model, and its hosted service. Those rows rest on its documentation.

### Why we wrote this part ourselves

We prefer to reuse what exists, and we looked at doing so here. Graphify's file could carry our data as extra fields: the kinds, the dates, the overrides and the clause references. But Graphify would not act on those fields, and we would still have to define, check and interpret them. The result would be a custom format inside another tool's file, and that file is meant to be generated again, while a contract graph has to stay as a person confirmed it.

So the reason is a narrow one. For mapping code and documents, Graphify does far more than Kyklos does, or tries to do. For the single question of which promises bind a change today, a small file made for that question is simpler to read, to check and to keep exactly as it was agreed.

## Related pages

[Hooks and skills](HOOKS_AND_SKILLS.md), [The three components](COMPONENTS.md), [The Kyklos workflow](WORKFLOW.md), [The Proof Table](PROOF.md), [Installing and configuring Kyklos](INSTALL_AND_CONFIG.md), and [the README](https://github.com/DogmaSolutions/Kyklos/blob/main/README.md) for the full list.
