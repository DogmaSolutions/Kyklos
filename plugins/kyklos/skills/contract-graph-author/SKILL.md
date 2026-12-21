---
name: contract-graph-author
description: Create, update and verify the project's contract graph file (the YAML Contractual Requirement Impact-Analysis Graph the bridge's contract_ verbs read) from source documents the person names. Asks the person which documents to use, extracts the requirements, clauses, amendments and features and the links between them, writes the file by the reader's rules, then verifies it through the bridge (the doctor and the contract_ verbs read the file as it is now) until every fact the documents state is in the graph and nothing else is. Use when the person asks to build, refresh, extend or check the contract graph, when a contract document changed, or when the contract verbs refuse the file as malformed. Invoke as /kyklos:contract-graph-author [paths of the source documents].
argument-hint: "[paths of the source documents, separated by spaces or commas]"
---

# contract-graph-author: the contract graph from its source documents

Documents given: `$ARGUMENTS`
**Nothing given means: ask which documents.** Never guess them, and never take a file only because its name sounds
like a contract.

A product bound by a contract can describe it as a **contract graph file**: one YAML file of requirements, clauses,
amendments and product features, and the links between them. The bridge reads it (the project's Launcher setting
`KYKLOS_CONTRACT_GRAPH_FILE` names it) and answers questions about it through its `contract_` verbs; the
skill `contract-impact-check` uses those answers to check a change against the contract. This skill is the other half:
it writes the file through the bridge's writing verb `contract_edit` and proves that the file says what the documents
say.

The work is part mechanical (the syntax, the vocabulary, the checks the bridge runs) and part inference (what a
sentence of a contract obliges, and how two obligations relate). Do the mechanical part exactly, and keep every
inference traceable to a sentence the person can read.

**Follow the intention below as closely as you can; how you carry it out is yours,** by the rules and checks of your
project.

## 1. Ask for the source documents

If no paths were given, ask the person in the terminal (the question tool), in one question:

- which documents to use: a list of paths you can read (the contract, its schedules, amendments, waivers, side
  letters, and the product's feature list or specification if the graph should name features);
- whether to **create** the graph, **update** the existing one, or only **verify** it against the documents.

Then check each path: it exists, you can read it, and it is a document of the contract (read its first page). Report a
path you cannot read and ask for another, never skip it silently. A format you cannot read as text (a scanned PDF
without text) is a missing fact, not an empty document: say so.

## 2. Find the graph file

- **Declared:** call `contract_search_nodes` with any short query. Its answer's `status` tells you the state of the
  declared file: `loaded` (the graph serves), `missing`, `unreadable` or `malformed` (a refusal naming the path and,
  when malformed, every problem), or `not_declared`.
- **Not declared:** write the file where the person tells you (ask; a contract may be confidential, so never in a
  public repository or a folder that is published), and at the end tell them to declare its full host path (or, for a file inside the project's clone, its path from the
  clone's root, such as `Contract.yml`) in the
  Launcher (project configuration, `KYKLOS_CONTRACT_GRAPH_FILE`), press **Check**, and relaunch. Until then you can
  check the syntax only by reading it against the rules below.
- **Declared but not reachable from your session** (a host path outside your mounts): write the file where you can
  and ask the person to copy it to the declared path; verify after they did.

When updating, read the current file first and keep its ids: an id other stories already cite must not change. A node
that no longer applies is not deleted: give it the status the documents give it (`superseded`, `expired`, ...) and the
edge that says why.

## 3. Extract the facts from the documents

Read every document in full. For each obligation or feature, note the sentence it comes from (document, section,
page): that is the node's `clause_ref`, and the note you will verify against.

**Nodes** (`kind`):

| kind | what it is | typical source |
|---|---|---|
| `requirement` | one obligation the product or its provider must meet (MUST, SHALL, is required to) | the contract's schedules, service levels, security annex |
| `clause` | a contractual clause that is not itself a technical obligation but governs others (liability, termination, audit right) | the main agreement |
| `amendment` | a document or section that changes, waives or replaces another node for a period or on a condition | amendments, waivers, side letters |
| `feature` | a product feature the contract or the product specification names, which obligations touch | the feature list, the specification |
| `regulation` | one article of a law or regulation the contract or the product must comply with | the law the contract cites (GDPR, NIS2, a national act) |
| `standard` | one control or clause of a technical standard the contract requires | the standard the contract cites (ISO/IEC 27001 annex A, IEC 62443) |

Laws and standards are nodes of their own, one per article or control the documents rely on, never copied into a
requirement's text. A requirement that exists because of one links to it with `derives_from` (from the requirement to
the article or control), so a change of the law reaches every requirement it shapes. Use ids such as `REG-GDPR-32` and
`STD-ISO27001-A.8.24`, and add only the articles and controls the documents actually invoke.

One node per obligation: split a sentence that obliges two independent things, merge two sentences that state one.
`title` is short and neutral; `text` is the obligation in a sentence close to the source (quote only what is needed:
the contract may be confidential); `tags` are search words.

**Status and windows.** `status` is one of `active`, `superseded`, `amended`, `waived`, `expired`, `draft` (a missing
status is read as `active`, with a warning). `effective_from` and `effective_to` are dates `yyyy-MM-dd`, the
first and the last day a node holds (quoting them is advised, not required). A node not yet agreed is `draft`: it binds nothing and overrides nothing.

**Edges** (`from`, `verb`, `to`, optionally `condition`, `notes`, `clause_ref`). The verb says how `from` acts on `to`:

| family | verb | read as |
|---|---|---|
| propagation | `requires` | `from` cannot be met without `to` |
| propagation | `constrains` | `from` limits how `to` may be met |
| propagation | `derives_from` | `from` is a consequence of `to` |
| propagation | `impacts` | a change to `from` affects `to` (typically a feature on a requirement) |
| propagation | `satisfies` | `from` is how `to` is met (typically a feature or a requirement on a requirement) |
| lifecycle | `supersedes` | `from` replaces `to` entirely |
| lifecycle | `amends` | `from` changes `to`, which still binds as changed |
| lifecycle | `waives` | `from` suspends `to`, inside `from`'s window and on the edge's condition |
| tension | `conflicts_with` | meeting one makes the other harder or impossible (say when, in `condition`) |
| tension | `mutually_exclusive` | the two cannot both hold |
| coupling | `depends_on_circularly` | the two move together in a loop |

A lifecycle edge points **from the node that overrides to the node it overrides** (`AMEND-1 waives REQ-305`, never the
reverse). The overridden node may also name its overrider (`superseded_by`, `waived_by`, `amended_by`); if it does, the
overrider must exist, and the bridge treats the pointer like the edge. An override counts only while the overriding
node is itself in force: put the waiver's window on the amendment node, and its condition on the edge.

Write a `condition` whenever the documents make the effect depend on something (a threshold, a configuration, a date):
the impact check carries it into its verdict. Cycles are allowed; do not break a real loop to make the graph look tidy.

**What you may infer, and what not.** An edge is a claim about the contract: add it only when a sentence states the
link, or when two sentences together make it unavoidable, and cite both in `notes`. A link you merely suspect is not
an edge: list it for the person (step 6). Never infer a node's status, window or direction from an id, a prefix or a
title.

## 4. Write the file

Write through the bridge's `contract_edit`, never with a file tool: the bridge writes only a result that loads, keeps
the person's comments and layout, and refuses a change based on an old revision, so nothing half-written or overwritten
reaches the file. It also reaches a file on a host path the container cannot see.

- **Create:** with no file yet, call `contract_edit` without `revision`: `set_header` for the contract, `declare_verb`
  for each verb you use, `add_node` for each node, `add_edge` for each edge. Send a large graph in several calls, each
  with the `revision` the previous one answered.
- **Update:** take the `revision` from any contract verb's answer, then `set_node_fields` (a new status, a window, a
  `superseded_by`), `add_node`, `add_edge` or `set_edge`. Never `delete_node` a node the documents still name: give it
  the status they give it.
- **Check first:** `preview: true` answers every problem, by operation, without writing.
- **A refusal** names each problem and writes nothing: fix the operations and call again. A stale revision means the
  file changed since you read it (the person may edit it by hand): read it again before you retry.

The file it writes looks like this, and the rules after it are the reader's.

Every `YYYY-MM-DD` below stands for a real date: the reader refuses the placeholder itself as a bad date.

```yaml
contract:
  id: MSA-EXAMPLE            # the contract's own identifier
  version: "1.2"
  effective_date: "YYYY-MM-DD"
  jurisdiction: "EU"

verbs:                       # the verbs this file uses, each in its family
  propagation: [requires, constrains, derives_from, impacts, satisfies]
  lifecycle:   [supersedes, amends, waives]
  tension:     [conflicts_with, mutually_exclusive]
  coupling:    [depends_on_circularly]

nodes:
  REQ-305:
    kind: requirement
    title: Full payload audit logging
    status: waived
    waived_by: AMEND-2026-01
    clause_ref: "Schedule C, 2.1"
    text: Log full request and response payloads of every admin authentication event for 365 days.
    tags: [audit, logging]
  AMEND-2026-01:
    kind: amendment
    title: Temporary minimisation waiver for authentication payloads
    status: active
    effective_from: "YYYY-MM-DD"   # the first day the waiver holds
    effective_to: "YYYY-MM-DD"     # the last day it holds
    clause_ref: "Amendment 1, 1.1"

edges:
  - from: AMEND-2026-01
    verb: waives
    to: REQ-305
    condition: "metadata-only audit logs stay enabled"
```

The rules the bridge applies (a file that breaks one is refused, every problem named by line and column):

- one YAML document whose top level is a mapping; only `nodes` is required, `contract`, `verbs` and `edges` are
  optional, and another section is ignored with a warning. Write all four anyway: the header says which contract the
  graph is, and a `verbs` section limits the file to the verbs you meant (without it every verb is allowed);
- the reader accepts `nodes: {}`: an empty or half-written graph loads, so only the count check of step 5 catches it;
- plain values only: no anchors (`&`), aliases (`*`) or type tags (`!!`); write every value out;
- a node id starts with a letter or digit and holds only letters, digits, dots, dashes and underscores; ids are unique
  (a key declared twice in one mapping is an error). Use the contract's own numbering where it has one (`REQ-104`,
  `CLAUSE-8.1`, `AMEND-2026-01`, `FEAT-EXPORT-CSV`);
- node fields: `kind`, `title`, `status`, `text`, `tags`, `clause_ref`, `superseded_by`, `waived_by`, `amended_by`,
  `effective_from`, `effective_to`; edge fields: `from`, `verb`, `to`, `notes`, `condition`, `clause_ref`. Any other
  field is ignored with a warning: it is usually a typo;
- when the file has a `verbs` section, every edge's verb is listed there, in its own family; its `from` and `to` name declared nodes;
- dates are `yyyy-MM-dd`; a window whose `effective_to` is before its `effective_from` is an error;
- warnings (the graph still serves): a node with no edge, a node with no title or status, a pointer to a missing node;
- every node has a `kind` from the six above; a missing or other kind is an error;
- limits: 20,000 nodes, 100,000 edges, 32 levels of nesting, and a file size computed from the counts (about 44 MiB,
  room for nodes that average about 1 KiB). The doctor and the refusal name the limit a file exceeds. A graph of very
  long clauses meets the size limit first: shorten each `text` to the obligation and keep the full wording in the
  document its `clause_ref` names; never drop nodes to fit, and tell the person if it still does not fit.

## 5. Verify through the bridge

The bridge reads the file again on the first call after it changed, so each check below answers from the file as it
is now: no restart, no wait.

1. **The file loads.** Call the bridge's `doctor` and read the line `configuration.contract-graph-file`: `YES` with
   the node, edge and loop counts; `WARN` with each warning; `NO` with every problem by line and column. A
   `contract_` verb on a malformed file refuses with the same list. Fix every problem at the line named and call
   again, until `YES`. A warning is fixed too, unless it is deliberate (say why in the report).
2. **The counts match.** The doctor's node and edge counts equal the nodes and edges you extracted; a difference is a
   node or an edge lost or duplicated.
3. **Every fact is there, as meant.** For each node you extracted, `contract_get_node` (up to 50 ids at once): its
   kind, status, text, window and edges in and out are the ones the documents give. For each override,
   `contract_check_overrides`: the overridden node's state today (`waived`, `superseded`, `amended`, or `in_force`
   once a window ended) is the one the documents give for today's date, with the right overrider and condition. A
   state you did not expect usually means a reversed lifecycle edge or a window on the wrong node.
4. **The structure is the contract's.** `contract_find_cycles`: every loop it names is one the documents describe;
   an unexpected loop is usually an edge in the wrong direction. `contract_trace_impact` from each feature: the
   requirements it reaches are the ones the documents tie it to.
5. **Nothing is invented.** Go through the edges once more, each with the sentence that justifies it. An edge with no
   sentence comes out, or goes to the person as a question.

`truncated: true` in an answer means a bound cut it: ask again with a narrower question before you conclude anything
from it.

## 6. Report to the person

- the documents read, and any that could not be read;
- the file written and where, created or updated; for an update, the nodes and edges added, changed and set aside;
- the doctor's line for the file (as it came) and the node, edge and loop counts;
- the facts checked through the verbs, and any that did not match and how you fixed them;
- **open questions:** links you suspected but could not justify, obligations whose wording is ambiguous, dates the
  documents leave open; each with the sentence it comes from, for the person or the contract owner to settle;
- if the file is not declared yet: the steps to declare it (Launcher setting, Check, relaunch).

The contract may be confidential: quote ids and short phrases in the report, never whole clauses, and never commit
the file to a repository that is or may become public.
