# Contracts: checking a change against what you promised

[← Back to the README](https://github.com/DogmaSolutions/Kyklos/blob/main/README.md)

> **This feature is in Beta.**
>
> - **Ready to use today:** the contract graph file, the Doctor's check of it, the seven `contract_` verbs of the [`Kyklos Bridge`](COMPONENTS.md#kyklos-bridge), and two [skills](HOOKS_AND_SKILLS.md): one writes the graph from your documents, the other checks a change against it.
> - **Not built yet:** everything that would make the contract part of a story's [proof](PROOF.md). Today no gate reads the contract: nothing is refused because a change breaks it, or because nobody looked.
> - **May still change:** the part that is not built. It is described, as a plan, in [How it will work](#how-it-will-work-when-it-is-finished-planned). Do not rely on it yet.

Some products are bound by a contract: service levels, security clauses, amendments that suspend an obligation for a while, laws the contract refers to. A change that looks local can break an obligation two or three steps away, and nobody notices until the customer does.

Kyklos lets you describe the contract once, as a **graph**, and lets the agent ask precise questions about it: which obligations does this change reach, and which of them are in force today? The agent then cites the obligations a [story](AGILE.md) rests on, instead of guessing them.

This page covers:

- [What the contract graph is](#what-the-contract-graph-is)
- [Setting it up](#setting-it-up)
- [The questions the agent can ask](#the-questions-the-agent-can-ask), one worked example for each verb
- [The workflows, step by step](#the-workflows-step-by-step)
- [How it affects your stories today](#how-it-affects-your-stories-today)
- [How it will work when it is finished (planned)](#how-it-will-work-when-it-is-finished-planned)
- [Limits](#limits)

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
5. **Write the verdict** into the story, citing every node it relied on:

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
- **A written verdict.** The agent's impact check leaves its five lists in the story, where you and the [adversarial reviewer](ADVERSARIAL_REVIEW.md) can read and question them.
- **Better requirements.** A violation found this early becomes a requirement, a risk or a question to you, instead of a defect.

And, just as important, what does **not** happen today:

- No phase move, proof, merge or close is refused because the check was skipped or because its verdict is bad.
- The [Proof Table](PROOF.md) has no row about the contract.
- Nothing compares the ids a story cites with the graph.

If a contract obligation must hold, write it as a requirement of the story. Requirements are proven, whatever this feature does.

## How it will work when it is finished (planned)

> **Planned, not built.** This part describes a design whose main decisions are taken but whose code is not written. Names, texts and details may change. When a piece is delivered, its description moves out of this section.

The aim is that a story in a contract-bound project cannot close until its author has stated how each requirement relates to the contract. The work comes in three pieces, each built on the one before.

### First piece: a Contract row in the proof

- New stories will get one more dimension, **Contract**, in their Proof Discipline and their [Proof Table](PROOF.md). It will be there, and ticked, only when the project declares a contract file. Projects without a contract will see no change.
- It will apply to every kind of story: development, operations, documentation and analysis.
- Stories written before this piece will not get the row.
- The agent will have to explain how the story relates to the contract. "Not pertinent" will need a reason. A story whose Contract row is ticked and not proven will not close, as for any other dimension.
- A project setting (`KYKLOS_CONTRACT_PROOF_SUSPENDED=1` in the current design) will leave the line unticked on new stories. As with every dimension, only an owner will be able to untick it on a single story.
- A Bridge that serves several projects will apply the row only to its own project.

### Second piece: every requirement classified

A story with the Contract row will also get a `## Contract` section, in which **each requirement of the story** is given one of four classes. A requirement left out will be named and refused, when the story leaves the Requirements phase and again when it closes. The examples use the contract shown [above](#the-example-used-on-this-page); each line is what the agent would write.

**IS: the requirement is the obligation.** Doing it meets the obligation in full. The line names the node and the use case or acceptance criterion that proves it.

*Story: "End an administrative session after 15 idle minutes, and ask for MFA again to renew it."*

```text
CT1 - R1 IS REQ-210 | standing: in force | verified by UC1
```

**PART: the requirement does some of it.** The line says where the rest is done, or `none` with a reason.

*Story: "Require phishing-resistant MFA in the web console." The obligation covers every administrative session, so the programming interface is still missing.*

```text
CT1 - R1 PART REQ-104 | standing: in force | residual: <link to the story that covers the programming interface> | verified by AC1
```

**TOUCH: the requirement does not do it, but changes something connected to it.** The line gives a verdict: no violation and why, a risk with its condition, or a hard violation.

*Story: "Shorten the sign-in log to who, when and result." The full log is waived, on a condition.*

```text
CT1 - R1 TOUCH REQ-305 | conditional risk: waived by AMEND-1 only while metadata-only logging stays enabled; this story keeps it enabled
```

**NONE: the requirement has nothing to do with the contract.** The line lists the searches that found nothing.

*Story: "Add a dark mode to the settings page."*

```text
CT1 - R1 NONE | searches: "dark mode", "theme" (nothing found)
```

Two more things come with this piece. The skill `/kyklos:contract-impact-check` will write this section. And a line that copies a long passage of the contract into a story will be refused, since stories are more widely visible than contracts.

### Third piece: the Bridge checks the citations

The Bridge will compare the section with the graph:

- every node cited exists, and is of a kind that can oblige (`IS` and `PART` cannot cite a feature);
- the standing written in the story is the standing today, and a replaced obligation is not cited in place of its successor;
- a waived obligation comes with a verdict on the waiver's condition;
- every direct neighbour of a cited node is classified too, so that a linked obligation is not silently dropped;
- the searches behind a `NONE` are run again, and anything they now find is listed.

**These findings will be advice by default.** They will appear in the draft of the proof and refuse nothing. An owner who wants them to refuse the close will tick a sub-item, "Checks the cited contract nodes", under the Contract dimension of that story.

The [adversarial review](ADVERSARIAL_REVIEW.md) will be asked, by name, what no tool can decide: whether each `IS` really is the whole obligation, whether each `TOUCH` and `NONE` is right, and whether each waiver's condition holds. No story will wait for a person to confirm an `IS`.

### What it will not do

- **It will not read the contract for you.** The graph is as good as its nodes and edges.
- **It will not prove that the code meets an obligation.** It will prove that the relation was stated, cited and reviewed. That the requirement works is proven by the rest of the [Proof Table](PROOF.md).
- **It will not follow the rest of a `PART`.** If the other story closes without delivering it, the first story does not reopen.

## Limits

- **One contract file per Bridge**, for the Bridge's own project.
- **At most 20,000 nodes and 100,000 edges**, and about 44 MiB. A file over a limit is refused, naming the limit.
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

## Related pages

[Hooks and skills](HOOKS_AND_SKILLS.md), [The three components](COMPONENTS.md), [The Kyklos workflow](WORKFLOW.md), [The Proof Table](PROOF.md), [Installing and configuring Kyklos](INSTALL_AND_CONFIG.md), and [the README](https://github.com/DogmaSolutions/Kyklos/blob/main/README.md) for the full list.
