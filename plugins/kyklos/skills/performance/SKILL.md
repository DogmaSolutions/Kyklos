---
name: performance
description: Spend a proportionate effort on the speed and memory use of the code you write, above all hot paths and public-surface logic, without ever trading away stability, robustness, determinism or reliability. Caching only when risk-free, and then with dedicated tests for determinism, fragility and concurrency; no benchmark framework required; measurement tests optional and run only when invoked explicitly, never in CI. Invoke while implementing any code change, and before writing the Performance row of a story's proof.
---

# Performance (a proportionate effort on speed and memory)

The **Performance** row of the proof asks one thing: *show that you looked at the speed and memory use of the code you
wrote, and spent an effort in proportion to it.* It is a judgement row like Poka-Yoke: no metric, no threshold, no
benchmark is required. What is required is the work, and an honest account of it.

## The first rule: correctness comes first

An optimisation must **never** cost stability, robustness, determinism or reliability. A faster answer that is sometimes
wrong, a cache that serves stale data, a parallel loop that races, a pooled buffer that leaks state between calls: each is a
defect, not an optimisation. When in doubt, keep the simple, obviously correct code and say why in the row.

## Where to look (proportionate effort)

Look first where speed matters most, and stop when further work would cost more than it saves:

1. **Hot paths**: code that runs per item, per request, per line, per file, inside a loop, or on every call of a frequently
   used command or hook.
2. **The public surface**: APIs, commands and verbs other code or people call; their cost multiplies with every caller.
3. **Everything else**: a quick read is enough; a one-off start-up step or an error path rarely needs more.

Questions to ask of each:

- **Repeated work**: is the same value computed, parsed, read from disk, compiled (a regular expression) or fetched over
  the network more than once when once would do? Hoist it out of the loop, or compute it once and pass it in.
- **Complexity**: is there a nested scan (a list searched inside a loop) where a set or a dictionary would make it linear?
- **Memory**: is a whole file, list or response held in memory where streaming would do? Are large temporary copies,
  string concatenations in a loop or boxed values created needlessly?
- **I/O and processes**: are files, processes or network calls opened per item where one batch would do? In shell scripts,
  is a subprocess (`grep`, `sed`, `awk`, `$(...)`) started per line where one pass over the whole input would do?
- **Waiting**: does the code sleep for a fixed time where it could wait for the state it needs?

## Caching: only when risk-free, and then tested

A cache is the most tempting optimisation and the most dangerous. Add one only when **all** of these hold:

- the cached value is a pure function of its key (the same key always gives the same value), or the cache is invalidated
  on every change that could alter the value;
- a stale or missing entry can never produce a wrong answer, only a slower one;
- the cache is bounded (by size or lifetime), so it cannot grow without limit;
- it is safe under concurrency: shared caches use thread-safe structures, and two callers filling the same key at once
  get the same result.

When you add a cache, write **dedicated tests** that show:

- **determinism**: a cached and an uncached call return the same answer, also after the underlying data changes;
- **no fragility**: an invalidation, an eviction or a failed fill leaves the next call correct;
- **concurrency**: parallel callers on the same and on different keys get correct answers and no exception.

If any of these cannot be shown, do not cache.

## Measurement tests: optional, and never in CI

No benchmark framework is required. A measurement test (one that times code or counts allocations) is encouraged where it
helps, but it must **run only when invoked explicitly**: put it behind an explicit category or attribute the default run
excludes (for example NUnit's `[Explicit]`, or a category the CI filter leaves out) or an opt-in environment switch. It must
never run in a CI job or in the default local run: shared runners are slower and noisier than a workstation, so a timing
assertion there fails at random and teaches everyone to ignore red builds. A measurement test asserts generous bounds or
only reports numbers; correctness stays with the ordinary tests.

## Writing the Performance row

Write what you looked at, what you changed and what you deliberately left alone:

- **PROVEN**: name the hot paths and public entry points you reviewed, each optimisation you made (with the test that keeps
  its behaviour), every cache with its determinism, fragility and concurrency tests, and any measurement you took (how to
  run it). "Reviewed, nothing worth changing" is a valid result when you say what you reviewed and why it is good enough.
- **NOT_PERTINENT**: only when the change has no code path whose speed or memory use matters (documentation, a
  configuration value, a message text), with that reason.

## When to invoke

- While implementing any code change, before you call it done.
- Before writing the Performance row of a story's proof (`story proof --set` or the bridge's `proof_set`).
