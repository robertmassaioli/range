# Range performance hill-climb — next campaign — 2026-12-18

## Campaign definition

- **Target:** at least 20% lower geometric-mean runtime than the previous winner, commit `35f449bb7f3916989d2bb7d20800c433902b92b3`.
- **Primary evaluator:** add and freeze a dedicated `hill-climb` benchmark group in `Bench/Range.hs`. It will cover nine representative workloads: sorted disjoint construction, shuffled disjoint construction, overlapping construction, fragmented union, disjoint intersection, many-span overlapping intersection, many-span difference, many-span inversion, and truly adjacent-range joining. Calibrate deterministic input sizes on the unchanged winner to put each case near 15–30 ms, then commit the evaluator before baseline measurement or candidate work. The formal command will be `stack bench range:bench:bench-range --benchmark-arguments='--pattern hill-climb --csv <path> --stdev 5'`.
- **Fresh profiling pass:** before candidate selection, profile this frozen evaluator on the unchanged winner. Run cost-centre CPU/allocation, RTS allocation/GC, heap census/eventlog, and ticky counters sequentially in isolated processes; do not compare instrumented timings with benchmark scores. Record dominant library functions and use those results to rank or revise the candidate hypotheses.
- **Scoring:** take three samples per case, use each case's median, and compute the geometric mean of per-case runtimes and speedup ratios. Target speedup is at least 1.25×, equivalent to at least 20% lower geometric-mean runtime. Interleave baseline and candidate benchmark processes in a fixed order to control host drift; no runs overlap.
- **Secondary guardrail:** run the existing 13-case `--pattern 10000` benchmark suite with the same CSV/stdev settings. Keep this suite and its inputs unchanged.
- **Correctness/quality guardrails:** `stack test` passes; exact canonical `unRanges` output and membership/above/below behavior remain correct; no repeatable slowdown above 10% on a primary target and no material regression in the secondary suite. Check boundary inclusivity, equal/reversed/empty spans, mixed and semi-infinite ranges, infinite absorption/laziness, `Enum` edges for joining, and externally updated `unRanges` values.
- **Budget and stop rule:** up to three candidates per round, up to three rounds, and stop after two rounds without an accepted improvement. Stop sooner if the verified integrated result meets target.
- **Landing target:** this campaign branch only. Do not merge or push.
- **Source baseline:** previous winner `35f449bb7f3916989d2bb7d20800c433902b92b3`, which includes direct `RangeMerge` construction and the fused ordered finite loader. The existing checkout at `/Users/robertmassaioli/Code/range` has pre-existing untracked profiling artifacts and is preserved separately.
- **Execution:** all candidates and baseline measurements run sequentially on the same host.

## Candidate idea board

| Candidate | Hypothesis and scope | Success criterion | Risk |
| --- | --- | --- | --- |
| Compare-based bound kernel | Reduce repeated `Ord` comparisons in bound normalization and sorted span coalescing across `Data/Range/Util.hs`, `RangeInternal.hs`, and `Spans.hs`; keep generic overlap checks where invariants are weaker. | ≥20% lower target geometric-mean runtime with correctness and regression guardrails satisfied. | Inclusive/exclusive tie cases and empty degenerate spans must match current semantics. |
| Direct canonical operation results | Avoid export/reload normalization for proven canonical finite outputs from inversion/intersection/join in `Data/Ranges.hs`; retain the existing path for ambiguous mixed-tail cases. | Same target and guardrails. | `joinRM` has order-sensitive reversal behavior; finite shortcut must preserve output and `unRanges` cache semantics. |
| Sort and coalesce finite input | Replace repeated balanced merges for arbitrary-order finite inputs with one stable sort and coalescing pass in `RangeInternal.hs`; preserve fallback for bounds/infinite/partial inputs. | Same target and guardrails. | Sorting overhead, stable tie ordering, degenerate spans, and undefined-tail behavior. |

## Workload calibration, profiling, and baseline

The named workloads and initial data shapes were committed in `3bb6269`. Calibration is running only on the unchanged winner; calibration outputs do not count as candidate scores. Final sizes and results are pending. After freezing them, the evaluator commit becomes the source baseline for all candidate branches. Then profile the frozen suite, run `stack test`, take three interleaved primary evaluator samples for baseline and each candidate, and run the unchanged secondary suite. Record exact sizes, environment, commands, artifact paths, case medians, score, and spread.

## Candidate results

Pending.

## Final disposition

Pending.
