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

Raw CSVs: `hill-climb/results/baseline-1.csv`, `baseline-2.csv`, and `baseline-3.csv`. Values below are the median of the three means (CSV unit picoseconds, displayed as milliseconds).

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

Pending.

## Final disposition

Pending.
