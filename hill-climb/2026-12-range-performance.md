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

Pending. Run `stack test`, then three sequential evaluator runs from the campaign worktree. Record compiler, host, exact commands, raw CSV paths, per-case medians, and target score here before candidate evaluation.

## Candidate results

Pending.

## Final disposition

Pending.
