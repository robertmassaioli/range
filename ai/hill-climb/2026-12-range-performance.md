# Range performance hill-climb — 2026-12-18

## Campaign definition

- **Target:** at least 20% lower geometric-mean runtime on the same nine 10,000-input cases as the previous campaign: `mergeRanges/already-merged`, `mergeRanges/fully-overlapping`, `mergeRanges/disjoint`, `union`, `intersection/disjoint`, `intersection/overlapping`, `difference`, `invert`, and `joinRanges/adjacent`.
- **Evaluator:** `stack bench range:bench:bench-range --benchmark-arguments='--pattern 10000 --csv <absolute-path> --stdev 5'`. Run each baseline/candidate three times sequentially. Score each case by the median of its three runs, then compute the geometric mean of per-case speedup ratios. The target is a geometric mean speedup of at least 1.20 (equivalently, geometric-mean candidate time at most 0.80× baseline).
- **Guardrails:** `stack test` must pass. Check all 13 selected 10,000-input cases; reject any candidate with a repeatable median slowdown greater than 10% in a target case or material regression among the other four cases. Repeat borderline/noisy results. Do not change the evaluator or inputs.
- **Budget and stop rule:** up to three candidates per round and three rounds maximum; stop when a verified integrated candidate reaches the target or after two rounds without an accepted improvement.
- **Landing target:** this campaign branch only. Do not merge or push.
- **Baseline commit:** `148fb7065df28ae5367c07ad024bd6c6f1332dee`; the source implementation is the optimized PR3 code at `f6d0415` plus profiling documentation.
- **Execution:** candidate benchmark runs are serial on this machine to avoid measurement interference.

## Candidate idea board

| Candidate | Hypothesis and scope | Success criterion | Risk |
| --- | --- | --- | --- |
| Direct RangeMerge construction | In `Data/Ranges.hs`, avoid algebra export and repeated `mkRanges`/`loadRanges` normalization when operations already produce a `RangeMerge`. Keep loading operands from `unRanges`; preserve normalization where mixed-tail/order invariants are not proven. | At least 20% geometric-mean speedup with tests passing and no regression beyond guardrails. | Internal operations may rely on output normalization for mixed semi-infinite spans or list order. |
| Fused ordered loader | In `Data/Range/RangeInternal.hs`, process finite ordered ranges directly into coalesced spans instead of allocating one `RangeMerge` per input and then reversing/coalescing. Retain fallback and infinite-range short-circuit. | Same target and guardrails. | Must preserve range ordering, bound inclusivity, empty/reversed spans, and mixed/unordered fallback semantics. |
| Finite span union fast path | In `Data/Range/Spans.hs` and `RangeInternal.hs`, specialize validated finite span unions to a single linear scan and avoid boundary filter folds when no semi-infinite bounds exist. | Same target and guardrails. | Fast path must not weaken general overlap and mixed-boundary behavior. |

## Baseline

Commit: `148fb7065df28ae5367c07ad024bd6c6f1332dee` (campaign setup changes documentation only). Host: macOS 27.2.1, arm64. Stack 3.9.3, resolver `lts-24.36`, GHC 9.10.3. The benchmark uses `-O2` as configured in `range.cabal`.

Correctness baseline: `stack test` passed, including 45 doctest examples and 86 QuickCheck properties. Each benchmark run passed all 13 selected cases. Runs were sequential and used the fixed command:

```sh
stack bench range:bench:bench-range --benchmark-arguments='--pattern 10000 --csv <absolute-path> --stdev 5'
```

Raw CSVs: `ai/hill-climb/results/baseline-1.csv`, `baseline-2.csv`, and `baseline-3.csv`. Values below are the median of the three means (CSV unit picoseconds, displayed as milliseconds).

| 10,000-input case | Run 1 (ms) | Run 2 (ms) | Run 3 (ms) | Median (ms) |
| --- | ---: | ---: | ---: | ---: |
| `mergeRanges/already-merged` | 2.404 | 2.439 | 2.455 | 2.439 |
| `mergeRanges/fully-overlapping` | 1.133 | 1.148 | 1.162 | 1.148 |
| `mergeRanges/disjoint` | 2.340 | 2.368 | 2.403 | 2.368 |
| `union` | 7.948 | 8.050 | 8.125 | 8.050 |
| `intersection/disjoint` | 2.681 | 2.747 | 2.758 | 2.747 |
| `intersection/overlapping` | 0.000445 | 0.000449 | 0.000452 | 0.000449 |
| `difference` | 5.591 | 5.618 | 5.654 | 5.618 |
| `invert` | 18.345 | 18.449 | 18.737 | 18.449 |
| `joinRanges/adjacent` | 16.646 | 17.045 | 16.944 | 16.944 |

The target score is the geometric mean of these nine per-case medians: **1.695148 ms**. A 20% lower runtime corresponds to at most **1.356118 ms**. The other four selected cases are point-query comparisons and `fromRanges/take-N`; their medians were 0.000109 ms, 0.000111 ms, 0.072065 ms, and 0.000635 ms respectively. The very small intersection time contributes one of nine equally weighted cases; the evaluator scores speed ratios rather than aggregate elapsed time.

## Candidate results

### Round 1, candidate A: direct RangeMerge construction

- Branch: `hill-climb/range-r1-no-renormalize`; candidate commit: `6e10ca3`.
- Change: normalize arbitrary lists once with `loadRanges`; build public `Ranges` values and their cached membership query directly from the resulting `RangeMerge`. Binary and Semigroup union load each operand from `unRanges`, combine with `unionRangeMerges`, then construct directly. Intersection, difference, inversion, and `joinRanges` retain the existing paths because their mixed-tail and ordering invariants need separate review.
- Correctness: `stack test` passed, including 45 doctest examples and 90 QuickCheck properties. Added targeted tests compare canonical lists and membership/above/below queries for mixed inclusive bounds, semi-infinite and infinite inputs, reversed and empty spans, union, and construction; intersection/difference remain checked against the prior normalization path.
- Evaluator: three sequential runs; all 13 selected cases passed. Raw CSVs: `ai/hill-climb/results/direct-rm-1.csv`, `direct-rm-2.csv`, `direct-rm-3.csv`.

| Target case | Baseline median (ms) | Candidate median (ms) | Speedup |
| --- | ---: | ---: | ---: |
| `mergeRanges/already-merged` | 2.439 | 1.382 | 1.765× |
| `mergeRanges/fully-overlapping` | 1.148 | 1.237 | 0.928× |
| `mergeRanges/disjoint` | 2.368 | 1.346 | 1.759× |
| `union` | 8.050 | 5.379 | 1.497× |
| `intersection/disjoint` | 2.747 | 2.918 | 0.942× |
| `intersection/overlapping` | 0.000449 | 0.000398 | 1.127× |
| `difference` | 5.618 | 5.916 | 0.950× |
| `invert` | 18.449 | 18.537 | 0.995× |
| `joinRanges/adjacent` | 16.944 | 16.935 | 1.000× |

The candidate geometric-mean runtime was **1.440558 ms** versus the baseline **1.695148 ms**, a **17.67% geometric-mean speedup** (15.02% lower runtime). It did not meet the campaign's 20%-lower-runtime target of 1.356118 ms. No target case regressed by more than 10%; the largest repeatable slowdown was 7.8% for `mergeRanges/fully-overlapping`. The four non-target cases changed by +5.3%, +4.5%, +6.0%, and +1.7% respectively. This is a meaningful partial improvement, so retain it as the current best while evaluating the other round-one hypotheses from the same baseline.

### Round 1, candidate B: fused ordered loader

- Branch: `hill-climb/range-r1-fused-loader`; candidate commit: `4d54099`.
- Change: for ordered finite singleton/span input, normalize and coalesce into a pending span during one scan. Unordered or semi-infinite inputs use the existing balanced fallback; early infinite-range absorption remains intact.
- Correctness: `stack test` passed, including 45 doctest examples and 89 QuickCheck properties. Added edge-case and generated differential checks against the prior balanced loader, plus an undefined-tail absorption case.
- Evaluator: three sequential runs, all 13 cases passed. Raw CSVs: `ai/hill-climb/results/fused-loader-1.csv`, `fused-loader-2.csv`, `fused-loader-3.csv`.

Target medians (ms): `mergeRanges/already-merged` 2.061 (1.184×), `mergeRanges/fully-overlapping` 1.067 (1.076×), `mergeRanges/disjoint` 2.081 (1.138×), `union` 7.184 (1.120×), `intersection/disjoint` 2.832 (0.970×), `intersection/overlapping` 0.000444 (1.010×), `difference` 4.914 (1.143×), `invert` 19.621 (0.940×), `joinRanges/adjacent` 18.559 (0.913×). Its geometric-mean runtime was **1.613302 ms**, a **5.07% speedup** (4.83% lower runtime) against baseline. The non-target medians changed by +9.1%, +8.6%, +2.8%, and +5.9%. The loader candidate is **rejected as a standalone change**: it is substantially weaker than candidate A and nearly reaches the 10% slowdown guardrail on `joinRanges/adjacent`. The loader may still be evaluated as a distinct combined candidate on top of A because both optimize successive stages of the same construction path; the combined result must be benchmarked independently.

### Round 1, candidate C: finite span union fast path

- Branch: `hill-climb/range-r1-span-union`; candidate commit: `8bb2e2a`.
- Change: when both internal operands are finite and boundless, insertion-sort and coalesce their spans directly, skipping semi-infinite-bound filter folds. Other cases use the existing generic implementation.
- Correctness: `stack test` passed, including 45 doctest examples and 87 QuickCheck properties. A generated differential property compares finite union results to the original generic implementation across overlaps, shared endpoints with mixed inclusivity, and gaps.
- Evaluator: three sequential runs; all 13 cases passed. Raw CSVs: `ai/hill-climb/results/span-union-1.csv`, `span-union-2.csv`, `span-union-3.csv`.

The target geometric-mean runtime was **1.754773 ms**, **3.40% slower** than baseline. `union` regressed 15.2%, `intersection/disjoint` 12.1%, `difference` 11.2%, `invert` 12.3%, and `mergeRanges/fully-overlapping` 10.1%. The candidate is **rejected**: it missed the target and violates the no-repeatable-target-regression-over-10% guardrail. Its improvements to the two other `mergeRanges` cases do not offset the broad regressions.

### Round 1 disposition

Candidate A is the winner and current best. Candidates B and C are retained as rejected branches.

## Integrated candidate A verification

Candidate A was cherry-picked onto the campaign branch as `58f5d25`. `stack test` passed (45 doctest examples and 90 QuickCheck properties), and three sequential evaluator runs passed all 13 cases. Raw CSVs: `ai/hill-climb/results/integrated-a-1.csv`, `integrated-a-2.csv`, and `integrated-a-3.csv`.

Against the original baseline runs, the integrated target geometric-mean runtime was **1.508203 ms** versus **1.695148 ms** (12.40% speedup, 11.03% lower runtime). The comparison also appeared to show 11.5% and 10.6% regressions in fully-overlapping merge and difference. Before rejecting it, I reran the unchanged baseline three times on the same host as a drift check. Those control runs scored **1.850015 ms**, 9.14% slower than the original baseline; their per-case medians were consistently about 8–10% higher. Against this late control, integrated candidate A is **18.48% lower runtime**, just short of the 20% target, and no target case regresses by more than 3.5%. The late controls are saved as `ai/hill-climb/results/drift-baseline-1.csv`, `drift-baseline-2.csv`, and `drift-baseline-3.csv`; they document measurement drift and do not replace the original baseline record.

| Target case | Late-control median (ms) | Integrated A median (ms) | Speedup |
| --- | ---: | ---: | ---: |
| `mergeRanges/already-merged` | 2.681 | 1.443 | 1.858× |
| `mergeRanges/fully-overlapping` | 1.237 | 1.281 | 0.966× |
| `mergeRanges/disjoint` | 2.596 | 1.445 | 1.797× |
| `union` | 8.848 | 5.836 | 1.516× |
| `intersection/disjoint` | 2.969 | 3.023 | 0.982× |
| `intersection/overlapping` | 0.000478 | 0.000399 | 1.197× |
| `difference` | 6.136 | 6.213 | 0.988× |
| `invert` | 20.317 | 19.650 | 1.034× |
| `joinRanges/adjacent` | 18.836 | 17.580 | 1.071× |

The late-control baseline's 20%-lower-runtime threshold is 1.480012 ms; integrated A is 1.508203 ms. Round 2 starts from `58f5d25`, using integrated A's three-run medians as its incremental baseline and retaining the original nine-case objective. The next hypothesis combines A with the fused loader, which may reduce remaining work inside the single normalization pass; it must pass the same tests and be measured independently. A cumulative result must reach at least 20% lower runtime against a drift-comparable baseline before closeout.

### Round 2, candidate A: direct construction plus fused loader

- Branch: `hill-climb/range-r2-direct-loader`; candidate commit: `9d15edc`; baseline source commit: `58f5d25`.
- Change: combine direct `Ranges` construction/union from round 1 candidate A with the finite ordered fused loader from round 1 candidate B. Semi-infinite and unsorted input retain the balanced fallback; infinite-range absorption and laziness remain covered.
- Correctness: `stack test` passed, including 45 doctest examples and 93 QuickCheck properties.
- Evaluator: three sequential runs passed all 13 cases. Raw CSVs: `ai/hill-climb/results/direct-loader-1.csv`, `direct-loader-2.csv`, and `direct-loader-3.csv`. Round-two current-best control CSVs: `round2-baseline-1.csv`, `round2-baseline-2.csv`, and `round2-baseline-3.csv`.

| Target case | Round 2 A baseline median (ms) | Candidate median (ms) | Speedup |
| --- | ---: | ---: | ---: |
| `mergeRanges/already-merged` | 1.446 | 1.202 | 1.203× |
| `mergeRanges/fully-overlapping` | 1.273 | 1.081 | 1.178× |
| `mergeRanges/disjoint` | 1.443 | 1.231 | 1.172× |
| `union` | 5.820 | 4.511 | 1.290× |
| `intersection/disjoint` | 3.027 | 2.880 | 1.051× |
| `intersection/overlapping` | 0.000409 | 0.000381 | 1.073× |
| `difference` | 6.181 | 5.002 | 1.236× |
| `invert` | 19.628 | 18.871 | 1.040× |
| `joinRanges/adjacent` | 17.624 | 17.957 | 0.981× |

The candidate score is **1.334469 ms**, 11.65% lower than the round-two current-best score of **1.510490 ms**. Against the original baseline of **1.695148 ms**, it is **21.28% lower runtime**; against the late drift control of **1.850015 ms**, it is 27.87% lower. This clears the 20% target on the nine-case geometric mean. No target slowdown exceeds the 10% guardrail; `joinRanges/adjacent` is 1.9% slower versus round-two A. The four non-target changes versus round-two A were +3.9%, +5.0%, -2.9%, and +1.0%.

## Final integrated verification

Round-two candidate A was cherry-picked onto the campaign branch as source commit `f6af6bc`. The integrated tree passed `stack test` (45 doctest examples and 93 QuickCheck properties). Three final sequential evaluator runs passed all 13 cases; raw CSVs: `ai/hill-climb/results/final-1.csv`, `final-2.csv`, and `final-3.csv`.

| Target case | Original baseline median (ms) | Final median (ms) | Speedup |
| --- | ---: | ---: | ---: |
| `mergeRanges/already-merged` | 2.439 | 1.223 | 1.995× |
| `mergeRanges/fully-overlapping` | 1.148 | 1.078 | 1.065× |
| `mergeRanges/disjoint` | 2.368 | 1.203 | 1.968× |
| `union` | 8.050 | 4.483 | 1.796× |
| `intersection/disjoint` | 2.747 | 2.858 | 0.961× |
| `intersection/overlapping` | 0.000449 | 0.000371 | 1.210× |
| `difference` | 5.618 | 4.921 | 1.142× |
| `invert` | 18.449 | 18.794 | 0.982× |
| `joinRanges/adjacent` | 16.944 | 17.840 | 0.950× |

The final geometric-mean runtime is **1.323182 ms**, **21.94% lower** than the original 1.695148 ms baseline (28.11% higher speed ratio). Against the late unchanged-baseline control of 1.850015 ms, final runtime is **28.48% lower**. Comparing to that drift control, no target case regressed; the weakest case, `intersection/disjoint`, improved 3.7%. The 20% target is met. The four non-target medians versus the round-two A control changed by +3.5%, +3.5%, -6.2%, and -0.1%; none is material.

## Final disposition

Target met in round two. The accepted changes are direct `RangeMerge` construction plus the fused ordered finite loader. Round-one candidates B and C remain rejected and preserved as branches. Candidate worktrees were clean and have been removed; their branches remain. The campaign branch is `hill-climb/range-performance-20261218`, with final source commit `f6af6bc`. It has not been merged or pushed. The campaign worktree will be removed after this closeout commit; the pre-existing `/Users/robertmassaioli/Code/range` checkout and its profiling outputs remain untouched.
