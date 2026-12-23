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

## What it checks

For **each requirement of the story**, the row says one of these, naming the contract's nodes by their id:

1. the requirement fulfils an obligation of the contract, in whole or in part;
2. it fulfils none, but it may affect one, and whether that obligation is still met;
3. it has nothing to do with the contract, and which searches were run to find that out.

The row cites ids and never copies the contract's text: a contract may be confidential, and a story is visible to
everyone who can open the project.

**Supported languages.** The row is argued by the agent and works for any programming language. See
[Supported languages and tools](SUPPORT_MATRIX.md).

## How it is checked

- **The skill does the work.** The `kyklos:contract-impact-check` skill (see
  [Skills](HOOKS_AND_SKILLS.md#how-the-agent-knows-what-to-do-skills)) asks the Bridge's `contract_` verbs which
  obligations the change touches, and writes a verdict that cites them.
- **The draft asks for it.** [`proof_draft`](PROOF.md) leaves the row open for the agent with a short prompt; no tool can
  fill it.
- **The row is checked like every row.** A PROVEN or NOT_PERTINENT row needs real evidence text, and a story whose
  Contract row is still UNPROVEN cannot close.
- **What no program checks.** The Bridge does not compare the row with the contract graph: it does not verify that a cited
  id exists, or that the judgement is right. The [adversarial review](PROOF_DIMENSION_ADVERSARIAL_REVIEW.md) and the
  people who read the story do.

## Metrics enforced

None. The row is a judgement; its evidence text is the record.

## Practical examples

**PROVEN.**

| Quality Dimension | Verdict | Evidence | Metrics |
|---|---|---|---|
| Contract | ✅ PROVEN | R1 (every release carries its list of components) fulfils REQ-010 in whole. R2 (the list is published on the download page) fulfils no obligation; it may affect REQ-001, which asks for a signed release, and does not weaken it: the signature covers the list as well. | – |

**UNPROVEN, and what fixes it.**

| Quality Dimension | Verdict | Evidence | Metrics |
|---|---|---|---|
| Contract | ❌ UNPROVEN | R1 fulfils REQ-010. | – |

The story has two requirements and the row speaks of one. The fix: say how R2 relates to the contract too, then set the
row again.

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
