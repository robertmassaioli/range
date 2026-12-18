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
- Evaluator command (each run): `stack bench range:bench:bench-range --benchmark-arguments='--pattern 10000 --csv ai/hill-climb/results/baseline-N.csv --stdev 5'`.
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

Raw CSVs are checked in under `ai/hill-climb/results/`.

## Candidate idea board

| Candidate | Change hypothesis | Success criterion | Cost/risk |
| --- | --- | --- | --- |
| Sorted-input fast path | Detect already sorted range inputs and canonicalize them in one linear sweep, retaining the balanced path for unsorted input. This targets the benchmark generators, which are ordered. | At least 20% lower target geometric-mean runtime with guardrails satisfied. | Adds a second implementation path and must detect ordering correctly, including bounds and overlaps. |
| Global sort and sweep | Gather finite spans, sort once, and coalesce in one pass instead of repeatedly merging intermediate lists. | Same score and guardrails. | Must preserve semi-infinite bound and infinite-range semantics; may add sorting overhead on small or already-ordered inputs. |
| Wider balanced fan-in | Merge groups larger than two before recursing to reduce intermediate passes and list allocations. | Same score and guardrails. | Higher fan-in can increase work for overlapping/unbalanced data and complicate laziness. |

## Candidate results

### Round 1: sorted-input fast path

- Branch: `hill-climb/range-r1-sorted`; candidate commit: `0050ad7f15743c6c54d1e844c02fe2462d8d346f`.
- Change: for an empty starting merge, detect finite range inputs already ordered by lower bound and canonicalize them with one `unionSpans` pass. Unsupported or out-of-order inputs retain the balanced pairwise fallback. The infinite-range short-circuit remains in place.
- Verification: `stack test` passed (86 properties); all three benchmark runs passed all 13 selected benchmarks.
- Candidate score: **+239.2% geometric-mean speedup** against baseline (3.39× speedup). No target case regressed.
- Disposition: accepted and promoted to campaign branch as commit `f00ac35cac7b336f7a8b7cbdc34af10a41b057b6`.

### Integrated campaign verification

The promoted campaign branch passed `stack test` (86 properties) and three more runs of the same evaluator. Its median target score improved from **6.527 ms** to **1.941 ms** geometric-mean runtime, equivalent to **+236.4% geometric-mean speedup** (3.36×, or 70.3% lower geometric-mean runtime).

| 10,000-input benchmark | Baseline median (ms) | Final median (ms) | Faster |
| --- | ---: | ---: | ---: |
| `mergeRanges/already-merged` | 16.910 | 2.815 | 83.3% |
| `mergeRanges/fully-overlapping` | 1.729 | 1.293 | 25.3% |
| `mergeRanges/disjoint` | 16.877 | 2.703 | 84.0% |
| `union` | 50.790 | 9.281 | 81.7% |
| `intersection/disjoint` | 34.654 | 3.120 | 91.0% |
| `intersection/overlapping` | 0.000573 | 0.000484 | 15.5% |
| `difference` | 34.456 | 6.536 | 81.0% |
| `invert` | 36.766 | 21.720 | 40.9% |
| `joinRanges/adjacent` | 34.107 | 19.931 | 41.6% |

The four other selected 10,000-size benchmarks stayed within 0.3% of baseline; point membership queries improved. The checked-in baseline was measured on the same host/compiler as these candidates, avoiding the machine mismatch visible in the PR's pre-existing `bench-results.csv`.

### Stopped hypotheses

The 20% target was reached in round one, so the remaining candidates were not run:

- `hill-climb/range-r1-sweep` — global sort and sweep: superseded when the target was met.
- `hill-climb/range-r1-fanin` — wider balanced fan-in: superseded when the target was met.

These branches remain at baseline commit `c22d6b4`; their worktrees are removed during closeout.

Raw CSVs for baseline, standalone candidate, and integrated final runs are checked in under `ai/hill-climb/results/`.

## Final disposition

Target met in round one. The winning source commit is `f00ac35cac7b336f7a8b7cbdc34af10a41b057b6` on `hill-climb/range-20261212`. No changes were merged to `main` or pushed. The pre-existing repository checkout remains the campaign worktree by design.
