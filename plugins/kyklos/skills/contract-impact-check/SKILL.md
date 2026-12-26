---
name: contract-impact-check
description: Check a proposed product change against the project's contract requirements, through the bridge's contract_ verbs, and write a cited verdict. Use in a story's Requirements and Design phases when the project declares a contract graph file (the bridge's phase answer reminds you), whenever a change may touch a contractual obligation (a service level, a security clause, a feature a contract names, a waiver or amendment), or when the person runs /kyklos:contract-impact-check. Walks the graph with the verbs and cites the node ids it relied on; never infers an obligation from an id or a title.
---

# contract-impact-check: what a change does to the contract

Some products are bound by a contract: requirements, clauses, amendments and the features they name. A change that
looks local can break an obligation two or three steps away (a feature weakens a requirement that another requirement
depends on), or touch one that an amendment has waived for a while. The project can describe its contract as a
**contract graph file** (a YAML file the Launcher's project setting `KYKLOS_CONTRACT_GRAPH_FILE` names), and the bridge
answers bounded questions about it through six read-only verbs. This skill is how to ask them and how to report what
they said.

A story whose Proof Discipline ticks **Contract** (every new story while the project declares the file, unless the project
sets `KYKLOS_CONTRACT_PROOF_SUSPENDED=1`) has a **Contract** row in its proof: how each requirement of the story relates
to the contract. Such a story also has a `## Contract` section, which this skill writes: one line for each requirement.
The story cannot leave Requirements, or close, while a requirement has no line or a line lacks what it needs, and it cannot
close while the row is open. An analysis story has the row and no section. Running this check early lets the story's
requirements and design cite the obligations they rest on instead of guessing them.

The file itself is written and kept up to date with the skill `contract-graph-author`, from the contract's documents.

## When there is no contract graph

Every verb answers `not declared` when the project names no file. Then say so in one line ("no contract graph is
declared for this project") and go on with the story as usual. A verb that **refuses** (the file is missing,
unreadable, too large or malformed) is different: report the refusal as the bridge gave it, do not reason over a
contract you could not read, and tell the person which file and problem the bridge named (the Doctor reports the same).

## The verbs

| Verb | Ask it | It answers |
|---|---|---|
| `contract_search_nodes` | which nodes match a keyword, an id, a kind (`requirement`, `clause`, `amendment`, `feature`, `regulation`, `standard`) or a status | the matching nodes, within its limit |
| `contract_get_node` | one node in full, with its edges in and out | its text, status, dates and computed state |
| `contract_trace_impact` | what a node reaches, following every edge (or only the `verbs` you name) | arrow chains `A --[verb]--> B`, `(CYCLE)` where a chain loops back, a `blast_radius_summary` with each node out of force and what clears it, `truncated` |
| `contract_find_cycles` | which obligations depend on each other in a loop | each strongly connected component with a representative loop |
| `contract_check_overrides` | which obligations are superseded, amended, waived or still draft today | the governing node of each, with the condition written on its edge and its window (`effective_from`, `effective_to`) |
| `contract_find_paths` | how two nodes are connected | the bounded paths, with the verb of each hop; `truncated: true` when `max_hops` stopped it, so "no path" is not proven |

This check only reads. The bridge's writing verb, `contract_edit`, belongs to the skill `contract-graph-author`: when
the check finds the graph wrong or out of date, report it to the person and leave the file alone.

Every verb has a default and a ceiling for hops, chains, paths and results. A request above the ceiling is served at
the ceiling and says so; any answer cut short carries `truncated: true`. A truncated answer is not the whole picture:
narrow the question (a closer start node, fewer hops) or say in the verdict what was left out.

## How to check a change

1. **Find the starting nodes.** Search for the feature or requirement the change touches (`contract_search_nodes`
   with the words of the story), then read each candidate (`contract_get_node`). Only a node whose text matches the
   change is a starting node; a similar id or title is not evidence.
2. **Trace the impact.** For each starting node, `contract_trace_impact`. Read every chain to its end; a `(CYCLE)`
   marker means the effect comes back to a node already on the chain, so the obligations on that loop move together.
3. **Resolve what is in force.** `contract_check_overrides` for every node the traces reached: a superseded
   requirement is replaced by its successor, a waived one is out of force only inside its waiver window and only on the
   condition its edge states, and the bridge compares the dates with today's date in UTC. Cite the governing node, not
   the replaced one, and carry the override's condition and end date into the verdict: an obligation cleared on a
   condition is a conditional risk until the change is shown to keep the condition. A `draft` node binds nothing yet.
4. **Look for loops and links you did not reach.** `contract_find_cycles` once per check; `contract_find_paths`
   between the starting node and any obligation the person or the story names, to confirm or rule out a connection.
5. **Write the story's Contract section** (below), one line for each requirement, and add a requirement or a risk item for
   each hard violation and each conditional risk you keep. For a check outside a story, or an analysis story, write the
   verdict instead.

Never infer an obligation, a direction or a status from an id, a prefix or a title: only the verbs' answers count.
When the answers leave a question open (a node with no text, a date that decides the outcome, a chain cut by a bound),
it goes under `open_questions_or_missing_facts`, not into a guess.

## The Contract section of a story

Write it with the spec (`story requirements`, the bridge verb `story_spec_set`), under a heading that reads exactly
`## Contract`, before the acceptance criteria. Say once which revision was read (the verbs answer it as `revision`), then
one line for each requirement, numbered `CT1`, `CT2` and so on:

    ## Contract
    Graph revision read: 3f9a2c

    - [x] **CT1** — R1 IS REQ-210 | standing: in force | verified by UC1
    - [x] **CT2** — R2 PART REQ-104 | standing: in force | residual: group/project#4321 | verified by AC1
    - [x] **CT3** — R3 TOUCH REQ-305 | conditional risk: waived by AMEND-1 only while metadata logging stays on
    - [x] **CT4** — R4 NONE | searches: "dark mode", "theme"

- `IS`: doing the requirement meets the obligation in full. Name the nodes and the use case or criterion that verifies it.
- `PART`: it meets some of it. Also give the `residual`: the issue that does the rest, or `none` with the reason.
- `TOUCH`: it does not do the obligation but changes something connected to it. Give one verdict with its text:
  `no violation:`, `conditional risk:` or `hard violation:`. A hard violation keeps the Contract row unproven until an
  owner accepts it: once the review is finished, post a note whose first line reads `Owner check CT<n>: <the violation,
  in one sentence>` with the box `- [ ] I saw this`, and ask the owner to tick it. Your own tick counts for nothing, and
  the note counts only if it was posted after the last push of the work: a later push asks for it again. Then run
  proof_draft again, so the draft records the acceptance.
- `NONE`: it has nothing to do with the contract. List the searches that found nothing.

Write the class in capitals and only node ids after it, separated by commas. A requirement may have several lines. Say the
rest in your own words: a section that repeats 12 or more words in a row of a node's text is refused.

Write `standing:` in the graph's own words for today, as `contract_check_overrides` answers it (`in force`, `waived by
<node>`, `superseded by <node>`, `amended by <node>`), naming the node that gives it; a line that cites a node not simply in force must carry one. A line that cites a waived node also
gives the waiver's condition a verdict (`no violation:`, `conditional risk:` or `hard violation:`), whatever its class. Cite
the successor of a superseded node, and no `draft`, `expired` or `not_yet_in_force` node, in an `IS` or `PART`. Classify
every direct neighbour of a node an `IS` or `PART` cites, in a line of its own or in the standing that names it.

The proof draft checks these lines against the graph and shows what differs, with the Contract row's metrics as the
bridge computes them (`Classified`, `Cited`, `Unresolved`, `Neighbours`, `Dispositioned`, `GraphRevision`). While the
story's Proof Discipline says `Checks the cited contract nodes: off` (the default) this is advice, and `proof_set` shows
the metrics that differ without refusing them. Set it to `on` and the
close refuses each difference, and a PROVEN Contract row must carry those metrics as the bridge computes them; only an
owner can set it back to `off`.

## The verdict

Outside a story, write five lists; an empty list is written as `none`.

- `hard_violations`: obligations in force that the change breaks, each with the chain that reaches it.
- `conditional_or_indirect_risks`: obligations reached through a chain whose effect depends on a condition (a
  threshold, a configuration, a date), with that condition.
- `cleared_or_overridden`: obligations the traces reached that do not apply, with why (superseded by, waived by and
  until, on which condition, not reached in force).
- `open_questions_or_missing_facts`: what the graph could not answer, and who can.
- `citations`: every node id the verdict relied on, each with the verb answer it came from.

Example of one line of a verdict:

    hard_violations:
    - REQ-104 (in force): FEAT-AUTH-MFA-OPTIONAL --[impacts]--> REQ-104 --[constrains]--> REQ-210
      --[depends_on_circularly]--> REQ-104 (CYCLE)
      cited from contract_trace_impact FEAT-AUTH-MFA-OPTIONAL

The contract's text may be confidential: quote node ids and short phrases the story needs, never whole clauses, and
never copy the contract into a public file.
