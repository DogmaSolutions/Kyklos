# Proof dimension: Performance

[← Back to the README](https://github.com/DogmaSolutions/Kyklos/blob/main/README.md) · [← The Proof Table](PROOF.md)

**Performance** is the row of the [Proof Table](PROOF.md) that asks: *did the agent look at the speed and memory use of
the code it wrote, and spend an effort in proportion to it, without trading away anything that matters more?* It is a
**judgement** row, like [Poka-Yoke](PROOF_DIMENSION_POKA_YOKE.md): there is no metric, no threshold and no benchmark to
reach. What the row demands is the work itself, and an honest account of it.

It is mandatory for development and ops stories. Analysis and documentation stories do not carry it.

## What it checks

1. **Correctness first.** An optimisation never costs stability, robustness, determinism or reliability. A faster answer
   that is sometimes wrong, a cache that serves stale data, a parallel loop that races: each is a defect, not an
   optimisation. When in doubt, the simple and obviously correct code stays, and the row says why.
2. **A proportionate effort, where it matters.** The agent reviews the code the change writes, first its **hot paths**
   (code run per item, per request, per line or per file, inside loops, or on every call of a frequently used command)
   and its **public surface** (the APIs and commands other code or people call), and stops when more work would cost more
   than it saves. Typical findings: work repeated where once would do (a value parsed, a pattern compiled or a file read
   inside a loop), a nested scan where a set or a dictionary makes it linear, a whole file held in memory where streaming
   would do, a process or a network call per item where one batch would do, a fixed sleep where waiting for a state would
   do.
3. **Caching only when risk-free, and then tested.** A cache is added only when the cached value depends on its key alone
   (or is invalidated on every change that could alter it), a stale or missing entry can only make an answer slower,
   never wrong, the cache is bounded, and it is safe under concurrency. Every cache comes with **dedicated tests** that
   show it keeps **determinism** (cached and uncached answers agree, also after the data changes), adds **no fragility**
   (an invalidation, an eviction or a failed fill leaves the next call correct), and is **safe under concurrency**
   (parallel callers get correct answers and no error).
4. **Measurement is optional, and never in CI.** No benchmark framework is required. A test that times code or counts
   allocations is welcome where it helps, but it runs **only when invoked explicitly** (for example an NUnit
   `[Explicit]` test, a test category the default filter excludes, or an opt-in switch), never in a CI job or in the
   default local run: shared runners are slower and noisier than a workstation, and a timing assertion there fails at
   random.

**Supported languages.** The row is argued by the agent and works for any programming language. An optimisation the story
makes is kept correct by its tests, which Kyklos runs and measures only for C# (NUnit, xUnit, MSTest, through the Bridge)
and bash (in the agent's container). See [Supported languages and tools](SUPPORT_MATRIX.md).

## How it is checked

```mermaid
---
config:
  htmlLabels: false
  themeCSS: ".edgeLabel rect { opacity: 1 }"
---
flowchart TD
    D["Implementation<br/>(kyklos:performance skill:<br/>where to look, caching rules)"] --> R["Row written with story proof --set:<br/>what was reviewed, what changed"]
    R --> V{"Row checks at proof_set and close:<br/>real evidence text"}
    V -- no --> X["Refused, with the reason"]
    V -- yes --> A["Adversarial review:<br/>a risky cache? a needless<br/>slow path on a hot path?"]
    A -- "finding" --> D
    A -- clean --> OK["Row holds"]
```

In words:

- **The skill guides the work.** The `kyklos:performance` skill (see [Skills](HOOKS_AND_SKILLS.md#how-the-agent-knows-what-to-do-skills))
  holds the rules above, the questions to ask of each hot path, the conditions and tests for a cache, and what to write in
  the row.
- **The draft asks for it.** [`proof_draft`](PROOF.md) leaves the row open for the agent with a short prompt naming the
  skill; no tool can fill it.
- **The row is checked like every row.** At `proof_set` and at the close, a PROVEN or NOT_PERTINENT row needs real
  evidence text. The row carries no token and no signature, and no metric is required.
- **The review challenges it.** The [Adversarial Review](PROOF_DIMENSION_ADVERSARIAL_REVIEW.md) looks for a cache or an
  optimisation that endangers correctness, and for an obviously wasteful hot path the row passed over.

## Stories open before the dimension existed

The dimension was added after the [Proof Discipline](PROOF.md#the-owners-proof-discipline) section existed. A story
created or adopted since then carries `* [x] **Performance**` in its section and owes the row. A story whose section has
no Performance line was written before it: it does not owe the row, its proof gets no open Performance row, and its
section is left as it was. The owner can still require the row on such a story by adding the line
`* [x] **Performance**` to its section, and can untick the line on any story, as for every dimension. Only the owner's
change of the section counts: when anyone else removes the line, the section that requires it is restored.

## Metrics enforced

None. The row is a judgement; its evidence text is the record. A row may still cite items as metrics, as every row may.

## Why it exists

Slow code is rarely written on purpose; it is written because nobody looked. A hot path that parses the same file a
thousand times, or a command that starts a process per line, costs every user every day, and is usually cheap to fix
while the code is fresh in mind. Asking for a proportionate look at every change catches those cases early, while the
correctness-first rule and the strict caching conditions keep the cure from being worse than the disease.

**A realistic case.** A story adds a command that checks every file of a repository against a list of rules. The first
draft reads the rule file and compiles its patterns once per checked file. The Performance row prompts a look at the hot
path: the rules are read and compiled once, before the loop, and passed in. A cache of results per file was considered
and rejected: a file can change between two runs, and a stale result would be wrong, not just slow.

## Practical examples

**PROVEN.**

| Quality Dimension | Verdict | Evidence | Metrics |
|---|---|---|---|
| Performance | ✅ PROVEN | Hot path: the per-file loop of the rule check. The rule file was read and its patterns compiled once per file; both now happen once per run, before the loop (behaviour kept by `Check_reports_the_same_findings_for_every_file`). A per-file result cache was rejected: a file can change between runs and a stale result would be wrong. Public entry point `CheckAll` reviewed: one pass over the input, nothing else to gain. | – |

**UNPROVEN, and what fixes it.**

| Quality Dimension | Verdict | Evidence | Metrics |
|---|---|---|---|
| Performance | ❌ UNPROVEN | Added a dictionary cache of parsed settings to speed up start-up. | – |

The cache has no invalidation and no test; the [adversarial review](ADVERSARIAL_REVIEW.md) flags it as a major finding,
because a changed settings file would be ignored. The fix: invalidate the entry when the file changes, add the
determinism, fragility and concurrency tests, and set the row again; or remove the cache if the gain does not justify it.

**NOT_PERTINENT.**

| Quality Dimension | Verdict | Evidence | Metrics |
|---|---|---|---|
| Performance | ⬜ NOT_PERTINENT | The change corrects the wording of two error messages; it adds or changes no code path whose speed or memory use matters. | – |

## When it is not pertinent

When the change adds or changes no code path whose speed or memory use matters: wording, documentation, a configuration
value. A blanket NOT_PERTINENT on a change that adds a loop, a command or an API is a smell the reviewer will challenge.

## Related pages

[The Proof Table](PROOF.md), [Poka-Yoke](PROOF_DIMENSION_POKA_YOKE.md), [Thread Safety](PROOF_DIMENSION_THREAD_SAFETY.md),
[Robustness](PROOF_DIMENSION_ROBUSTNESS.md), [Adversarial Review](PROOF_DIMENSION_ADVERSARIAL_REVIEW.md),
[Hooks and skills](HOOKS_AND_SKILLS.md), and [the README](https://github.com/DogmaSolutions/Kyklos/blob/main/README.md) for the full list.
