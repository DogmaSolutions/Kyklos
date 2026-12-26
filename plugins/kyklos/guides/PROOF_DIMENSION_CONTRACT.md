# Proof dimension: Contract

[← Back to the README](https://github.com/DogmaSolutions/Kyklos/blob/main/README.md) · [← The Proof Table](PROOF.md)

**Contract** is the row of the [Proof Table](PROOF.md) that asks: *how does each requirement of this story relate to what
the project's contract demands?* It is a **judgement** row, like [Performance](PROOF_DIMENSION_PERFORMANCE.md): the agent
writes the answer, and no figure is required.

It is the only row that no kind of story owes by itself. A story has it only when its own
[Proof Discipline](PROOF.md#the-owners-proof-discipline) ticks **Contract**, and a new story gets that tick only in a
project that declares a contract. A project without one never sees the row.

## Which stories have the row

| The project | A new or adopted story |
|---|---|
| declares no contract graph file | has no Contract line and no row |
| declares one (`KYKLOS_CONTRACT_GRAPH_FILE` is not empty) | has `* [x] **Contract**` in its Proof Discipline and the row in its table, whatever its kind: development, ops, documentation or analysis |
| declares one and sets `KYKLOS_CONTRACT_PROOF_SUSPENDED` to `1` | has no Contract line and no row |

- **The setting decides, not the file.** A declared file that is missing or cannot be read still gives new stories the
  row, so a broken file never turns it off silently. The [Doctor](TROUBLESHOOTING.md) reports the file's problem.
- **Only the Bridge's own project.** A [Bridge](COMPONENTS.md#kyklos-bridge) that serves the stories of several projects
  applies the row to its own project only.
- **Stories written before the declaration** do not get the row, and their section is left as it was.
- **When the declaration is removed**, or the switch is set, the stories that already have the row keep it. The owner can
  untick the line on such a story, as for every dimension.

## When the row cannot be settled

The Contract row has no override label of its own. Two ways out work, and both belong to the owner:

- **Untick Contract** in the story's [Proof Discipline](PROOF.md#the-owners-proof-discipline). The story then owes no
  Contract row; everything else is still checked.
- **Apply the [`proof-override`](WORKFLOW.md#the-owners-proof-override-label) label**, with its named cause. It waives
  the whole table, not only this row.

## The Contract section of the story

A story that starts with the Contract line also starts with a section `## Contract` in its description, before the
acceptance criteria. An analysis story does not get it, because it has no requirements to classify. The section says once
which revision of the contract graph was read, then has one numbered line, `CT1`, `CT2` and so on, for each requirement:

```text
## Contract
Graph revision read: 3f9a2c

- [x] **CT1** — R1 IS REQ-010 | standing: in force | verified by AC1
- [x] **CT2** — R2 TOUCH REQ-001 | no violation: the signature covers the list as well
```

| Class | What it says | What the line must have |
|---|---|---|
| `IS` | the requirement is the obligation: doing it meets the obligation in full | the node ids, and `verified by` a use case or acceptance criterion of the story |
| `PART` | the requirement does some of the obligation | the same, and `residual:` with the issue that does the rest, or `none` with the reason |
| `TOUCH` | the requirement does not do the obligation, but changes something connected to it | the node ids, and one verdict with its text: `no violation:` why, `conditional risk:` the condition, or `hard violation:` what is broken |
| `NONE` | the requirement has nothing to do with the contract | `searches:` with what was searched for |

- One requirement may have several lines, for example when it meets one obligation and touches another.
- `standing:` may be added to any line: in force, waived, amended or superseded, and by which node.
- The heading must read exactly `## Contract`. A section with another title, such as `## Contracts we depend on`, is not
  this one.

## What it checks

For **each requirement of the story**, the section says one of these, naming the contract's nodes by their id:

1. the requirement fulfils an obligation of the contract, in whole or in part;
2. it fulfils none, but it may affect one, and whether that obligation is still met;
3. it has nothing to do with the contract, and which searches were run to find that out.

The row cites ids and never copies the contract's text: a contract may be confidential, and a story is visible to
everyone who can open the project. The Bridge refuses to write a Contract section that repeats 12 or more words in a row
of a node's text, and names the line and the node, never the words. When the contract file cannot be read, the section is
written and the answer says that this check did not run.

**Supported languages.** The row is argued by the agent and works for any programming language. See
[Supported languages and tools](SUPPORT_MATRIX.md).

## How it is checked

- **The skill does the work.** The `kyklos:contract-impact-check` skill (see
  [Skills](HOOKS_AND_SKILLS.md#how-the-agent-knows-what-to-do-skills)) asks the Bridge's `contract_` verbs which
  obligations the change touches, and writes a verdict that cites them.
- **The draft asks for it.** [`proof_draft`](PROOF.md) leaves the row open for the agent with a short prompt; no tool can
  fill it.
- **The section must be complete.** A requirement no line classifies, or a line without what its class must have, is named
  and refused when the story leaves the Requirements phase and again when it closes. A line the owner unticked asks for
  nothing and classifies nothing.
- **A hard violation waits for the owner.** A line whose verdict is `hard violation:` keeps the row unproven until an
  owner accepts the violation: once the review is finished, post a note whose first line reads
  `Owner check CT2: <the violation, in one sentence>` with the box `- [ ] I saw this`, and an owner account ticks it.
  No test, review or tick by another account stands in for it. As for every owner check, a note posted before the last
  push of the work counts for nothing, and a tick whose record the tracker cannot show counts as no tick. Until then the
  proof write refuses to cite the line, the row cannot be not pertinent, and the close names the line and the note.
  Once the owner has ticked it, run `proof_draft` again: the draft records the acceptance, and the close refuses a PROVEN
  row over any line whose violation the last draft did not find accepted, such as a line changed after it.
- **The section cannot be dropped unseen.** The Bridge records in its [signed copy](PROOF.md#the-bridges-signed-copy-of-the-section)
  that it wrote the section into a story. A story with that record must have the section. A story without it (written
  before this rule, or adopted with a description of its own) is asked only that a section which is there is complete.
- **The row answers for its own lines, and no other row does.** A PROVEN Contract row must cite every `CT` item as a
  metric. This is the one family of items outside the rule that every declared item is cited in *some* PROVEN row: a
  story whose Proof Discipline does not tick Contract is never asked for a `CT` item, and a story that uses `CT1` for a
  numbering of its own is not either. A NOT_PERTINENT row is accepted only when every line says `NONE`: a line that says
  `IS`, `PART` or `TOUCH` needs a PROVEN row that cites it, so no line is left to nobody.
- **The row is checked like every row.** A PROVEN or NOT_PERTINENT row needs real evidence text, and a story whose
  Contract row is still UNPROVEN cannot close.
- **The Bridge checks the citations against the graph.** Every [proof draft](PROOF.md) compares the section with the
  contract graph, judged on today's date in UTC, and lists what differs, each naming the line, the node and the difference,
  never the node's text:
  - a cited id the graph has no node of;
  - an `IS` or `PART` that cites a node which is no obligation (a feature), a superseded node instead of its successor, or a
    node that binds nothing today (`draft`, `expired`, `not_yet_in_force`);
  - a `standing:` the graph no longer gives, in its own words and with the node that gives it (`waived by AMEND-1`), and a
    line that cites a node not simply in force without a `standing:` (a negated word such as "not waived" names no state:
    it is true of a node in force and never stands for the state it negates);
  - a waived node whose line gives the waiver's condition no verdict;
  - a direct neighbour of a node an `IS` or `PART` cites that no line classifies (a node named in a line's standing counts
    as classified by it; the neighbours of a node only `TOUCH` cites are not asked for; past 20, the rest are counted);
  - a node a `NONE` line's searches now find, in force, amended or waived (a waiver can lapse), and classified by no
    line, named with its standing.

  The draft also gives the row's metrics as the Bridge computes them (see below).
- **Advice, unless the owner asks for more.** A new story's Proof Discipline carries, under Contract, the line
  `Checks the cited contract nodes: off`. While it is off, the check refuses nothing, and a proof write whose Contract
  metrics differ from the Bridge's is taken with the differences shown as advice. Set to `on`, the close refuses each
  difference, a contract file that cannot be read or is not declared at all, and a PROVEN row whose metrics are missing or differ from the Bridge's;
  the proof write refuses such a row too. Like every line of the section, turning it on stays whoever does it, and only an
  owner turns it off again. A section written before the line existed reads as off and is left as it was signed. A hard
  violation the owner has not accepted holds the row whether the line is on or off.
- **What no program checks.** Whether a class is right: whether an `IS` is the same obligation in whole, whether a `TOUCH`
  or `NONE` call is right, and whether a waiver's condition holds. The [review brief](PROOF_DIMENSION_ADVERSARIAL_REVIEW.md)
  asks the reviewer each of these by line, and says which hard violations an owner accepted, so the reviewer judges the
  verdict and not the owner's decision.

## Metrics enforced

One metric per `CT` item of the story's Contract section, its label naming the item and how it was judged, for example
`<kbd>CT1 (review):</kbd>` with the link of the review. A verified [adversarial review](ADVERSARIAL_REVIEW.md) may cover the
items, in every kind of story.

With `Checks the cited contract nodes: on`, a PROVEN row also carries six figures, exactly as the proof draft gives them:

| Metric | What it counts |
|---|---|
| `Classified` | the requirements the section classifies |
| `Cited` | the distinct node ids the section cites |
| `Unresolved` | the cited ids the graph has no node of |
| `Neighbours` | the distinct direct neighbours of the nodes `IS` and `PART` lines cite |
| `Dispositioned` | those neighbours some line classifies; a line with a hard violation no owner accepted counts only once accepted |
| `GraphRevision` | the revision of the graph read |

With the line off, no figure is required, and a figure that differs is shown in the draft and refuses nothing.

## Practical examples

**PROVEN.**

| Quality Dimension | Verdict | Evidence | Metrics |
|---|---|---|---|
| Contract | ✅ PROVEN | R1 (every release carries its list of components) fulfils REQ-010 in whole. R2 (the list is published on the download page) fulfils no obligation; it may affect REQ-001, which asks for a signed release, and does not weaken it: the signature covers the list as well. | <kbd>CT1 (review):</kbd> (link to the review)<br><kbd>CT2 (review):</kbd> (link to the review) |

**UNPROVEN, and what fixes it.**

| Quality Dimension | Verdict | Evidence | Metrics |
|---|---|---|---|
| Contract | ❌ UNPROVEN | R1 fulfils REQ-010. | <kbd>CT1 (review):</kbd> (link to the review) |

The story has two requirements and its section has two lines, but the row cites one. The fix: have `CT2` judged too, cite
it, then set the row again. If the section itself had no line for R2, the close would name R2 as not classified.

**NOT_PERTINENT.**

| Quality Dimension | Verdict | Evidence | Metrics |
|---|---|---|---|
| Contract | ⬜ NOT_PERTINENT | The story corrects two spelling mistakes in the developer guide. Searches for "guide", "documentation" and "manual" found no obligation about it. | – |

## When it is not pertinent

When no requirement of the story touches the contract. The reason is required, and it names the searches that found
nothing.

## Related pages

[Contracts](CONTRACTS.md), [The Proof Table](PROOF.md), [Performance](PROOF_DIMENSION_PERFORMANCE.md),
[Adversarial Review](PROOF_DIMENSION_ADVERSARIAL_REVIEW.md), [Hooks and skills](HOOKS_AND_SKILLS.md), and
[the README](https://github.com/DogmaSolutions/Kyklos/blob/main/README.md) for the full list.
