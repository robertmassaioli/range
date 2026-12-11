# Range benchmark hill-climb — 2026-12-12

## Campaign definition

- **Target:** improve the geometric-mean runtime by at least 20% across these nine 10,000-input benchmarks: `mergeRanges/already-merged`, `mergeRanges/fully-overlapping`, `mergeRanges/disjoint`, `union`, `intersection/disjoint`, `intersection/overlapping`, `difference`, `invert`, and `joinRanges/adjacent`.
- **Evaluator:** run `stack bench range:bench:bench-range --benchmark-arguments='--pattern 10000 --csv <result.csv> --stdev 5'`. Use the median time from three sequential runs per baseline/candidate and calculate the geometric mean over the nine named cases. The evaluator and inputs stay unchanged throughout.
- **Guardrails:** `stack test` must pass. Reject a candidate with a median regression greater than 10% in any of the nine target cases or a material regression in the other selected 10,000-size benchmarks. Keep compatibility and the existing infinite-range short-circuit behavior.
- **Budget:** up to three candidates in round one; up to three rounds total; stop when the 20% target is met or after two rounds with no accepted improvement.
- **Landing target:** this campaign branch, based on the PR head plus the short-circuit fix. No merge or push is authorized.
- **Environment:** macOS 15.6 on Apple Silicon (`arm64`, model `Mac16,7`), Stack resolver `lts-24.36`, GHC 9.10.3. Benchmark package has `-O2` enabled in `range.cabal`. Candidate runs will be sequential on this machine.

## Baseline

- Commit: `c22d6b42c0b27133700181dd0615ac44216b7ea5` (PR #2 head plus the infinite-range short-circuit fix and regression tests).
- Existing correctness check: `stack test` passed, 86 properties, 0 failures.
- Evaluator command (each run): `stack bench range:bench:bench-range --benchmark-arguments='--pattern 10000 --csv hill-climb/results/baseline-N.csv --stdev 5'`.
- Three runs passed all 13 selected benchmarks. The target metric is the geometric mean of median run times across the nine named operations; lower is better.
- Baseline target score: **6.527 ms geometric mean**. Its small magnitude reflects the very fast `intersection/overlapping` case; candidate scoring uses the geometric mean of per-benchmark speedup ratios, so unchanged fast cases contribute a factor of 1 rather than swamping the larger operations.

| 10,000-input benchmark | Run 1 (ms) | Run 2 (ms) | Run 3 (ms) | Median (ms) |
| --- | ---: | ---: | ---: | ---: |
| `mergeRanges/already-merged` | 16.910 | 16.732 | 17.028 | 16.910 |
| `mergeRanges/fully-overlapping` | 1.734 | 1.727 | 1.729 | 1.729 |
| `mergeRanges/disjoint` | 16.942 | 16.877 | 16.718 | 16.877 |
| `union` | 51.140 | 50.051 | 50.790 | 50.790 |
| `intersection/disjoint` | 34.695 | 34.235 | 34.654 | 34.654 |
| `intersection/overlapping` | 0.000573 | 0.000574 | 0.000572 | 0.000573 |
| `difference` | 34.282 | 34.702 | 34.456 | 34.456 |
| `invert` | 36.295 | 36.766 | 36.792 | 36.766 |
| `joinRanges/adjacent` | 33.903 | 34.193 | 34.107 | 34.107 |

Raw CSVs are checked in under `hill-climb/results/`.

## Candidate idea board

| Candidate | Change hypothesis | Success criterion | Cost/risk |
| --- | --- | --- | --- |
| Sorted-input fast path | Detect already sorted range inputs and canonicalize them in one linear sweep, retaining the balanced path for unsorted input. This targets the benchmark generators, which are ordered. | At least 20% lower target geometric-mean runtime with guardrails satisfied. | Adds a second implementation path and must detect ordering correctly, including bounds and overlaps. |
| Global sort and sweep | Gather finite spans, sort once, and coalesce in one pass instead of repeatedly merging intermediate lists. | Same score and guardrails. | Must preserve semi-infinite bound and infinite-range semantics; may add sorting overhead on small or already-ordered inputs. |
| Wider balanced fan-in | Merge groups larger than two before recursing to reduce intermediate passes and list allocations. | Same score and guardrails. | Higher fan-in can increase work for overlapping/unbalanced data and complicate laziness. |

## Candidate results

Candidate evaluation pending.

## Final disposition

Pending.
