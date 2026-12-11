# Range benchmark hill-climb — 2026-12-12

## Campaign definition

- **Target:** improve the geometric-mean runtime by at least 20% across these nine 10,000-input benchmarks: `mergeRanges/already-merged`, `mergeRanges/fully-overlapping`, `mergeRanges/disjoint`, `union`, `intersection/disjoint`, `intersection/overlapping`, `difference`, `invert`, and `joinRanges/adjacent`.
- **Evaluator:** run `stack bench range:bench:bench-range --benchmark-arguments='--pattern 10000 --csv <result.csv> --stdev 5'`. Use the median time from three sequential runs per baseline/candidate and calculate the geometric mean over the nine named cases. The evaluator and inputs stay unchanged throughout.
- **Guardrails:** `stack test` must pass. Reject a candidate with a median regression greater than 10% in any of the nine target cases or a material regression in the other selected 10,000-size benchmarks. Keep compatibility and the existing infinite-range short-circuit behavior.
- **Budget:** up to three candidates in round one; up to three rounds total; stop when the 20% target is met or after two rounds with no accepted improvement.
- **Landing target:** this campaign branch, based on the PR head plus the short-circuit fix. No merge or push is authorized.
- **Environment:** pending baseline run. Stack resolver `lts-24.36`; Stack selects GHC 9.10.3. Benchmark package has `-O2` enabled in `range.cabal`.

## Baseline

- Commit: `c22d6b42c0b27133700181dd0615ac44216b7ea5` (PR #2 head plus the infinite-range short-circuit fix and regression tests).
- Existing correctness check: `stack test` passed, 86 properties, 0 failures.
- Benchmark runs and scores: pending.

## Candidate idea board

| Candidate | Change hypothesis | Success criterion | Cost/risk |
| --- | --- | --- | --- |
| Sorted-input fast path | Detect already sorted range inputs and canonicalize them in one linear sweep, retaining the balanced path for unsorted input. This targets the benchmark generators, which are ordered. | At least 20% lower target geometric-mean runtime with guardrails satisfied. | Adds a second implementation path and must detect ordering correctly, including bounds and overlaps. |
| Global sort and sweep | Gather finite spans, sort once, and coalesce in one pass instead of repeatedly merging intermediate lists. | Same score and guardrails. | Must preserve semi-infinite bound and infinite-range semantics; may add sorting overhead on small or already-ordered inputs. |
| Wider balanced fan-in | Merge groups larger than two before recursing to reduce intermediate passes and list allocations. | Same score and guardrails. | Higher fan-in can increase work for overlapping/unbalanced data and complicate laziness. |

## Candidate results

Pending baseline measurement and candidate evaluation.

## Final disposition

Pending.
