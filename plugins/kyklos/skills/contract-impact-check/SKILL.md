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
to the contract. The story cannot close while that row is open, and this skill's verdict is its evidence. No check looks
at whether the skill itself ran; running it early lets the story's requirements and design cite the obligations they rest
on instead of guessing them.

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
5. **Write the verdict** (below) into the story's analysis, under Requirements or Design, and add a requirement or a
   risk item for each hard violation and each conditional risk you keep.

Never infer an obligation, a direction or a status from an id, a prefix or a title: only the verbs' answers count.
When the answers leave a question open (a node with no text, a date that decides the outcome, a chain cut by a bound),
it goes under `open_questions_or_missing_facts`, not into a guess.

## The verdict

Write it as five lists; an empty list is written as `none`.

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
