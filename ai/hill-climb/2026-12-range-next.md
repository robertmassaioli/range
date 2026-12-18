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

| Rank | Candidate | Hypothesis and scope | Success criterion | Risk |
| --- | --- | --- | --- | --- |
| 1 | Ordered loader kernel | Reduce state allocation and repeated bound work in `storeRanges.goOrdered` / `orderedSpan` using a compact worker that retains prior-input ordering state and pending normalized endpoints; normalize with one comparison and coalesce by comparing pending upper to incoming lower. Profile evidence: 40.2% attributed allocation in `goOrdered`, 8.8% CPU in `orderedSpan`, and high time/allocation in bound predicates. | At least 20% lower target geometric-mean runtime after correctness checks. | Equal endpoint inclusivity, reversed bounds, nested/equal-lower spans, lazy absorption of infinite ranges, and preserving disorder detection. |
| 2 | Direct canonical finite results | Construct canonical finite outputs directly for inversion and joining, skipping redundant normalization only on proven finite paths. The separate inversion and join cases make this hypothesis directly measurable. | Same score and guardrails. | Preserve ascending gapped join results, adjacency behavior, complement inclusivity, and `unRanges` cache semantics. |
| 3 | Sort and coalesce finite input | Replace repeated balanced merges for arbitrary-order finite inputs with one stable sort and coalescing pass; preserve fallback for semi-infinite and infinite inputs. | Same score and guardrails. | Sorting overhead, stable tie ordering, degenerate spans, and undefined-tail behavior. |

## Workload calibration, profiling, and baseline

The named workloads and final calibrated sizes were committed in `8110e9f`. Calibration ran only on the unchanged winner and is excluded from score. Under `--timeout 2s --stdev 15`, final measured times were:

| Workload | Input size | Calibration time |
| --- | ---: | ---: |
| Sorted disjoint merge | 80,000 | 19.9 ms |
| Reverse disjoint merge | 12,000 | 20.5 ms |
| Ordered overlapping merge | 150,000 | 19.0 ms |
| Fragmented partial-overlap union | 30,000 per side | 23.8 ms |
| Disjoint intersection | 45,000 per side | 22.2 ms |
| Many-output intersection | 22,000 per side | 20.7 ms |
| Partial-overlap difference | 18,000 per side | 18.4 ms |
| Inversion | 8,000 | 14.9 ms |
| Truly adjacent join | 100,000 | 24.3 ms |

A fresh sequential profile pass on these workloads is recorded in [profiling notes](../profiling/2026-12-18-next/README.md); it ranked the ordered-loader kernel first (`goOrdered`: 40.2% attributed allocation; `orderedSpan`: 8.8% CPU). The workload shapes and Sol plan led to testing direct finite inversion/join results next.

The source implementation remains unchanged from `35f449b`; `8110e9f` is the frozen evaluator commit. `stack test` passed (45 doctest examples and 93 QuickCheck properties). The three formal primary baseline runs are saved as `ai/hill-climb/results/next-baseline-{1,2,3}.csv`. Their case medians yield a **20.539209 ms** geometric-mean runtime; individual run geometric means were 20.463480, 20.255600, and 20.943021 ms.

The unchanged secondary suite completed all 13 original cases, with results in `ai/hill-climb/results/next-secondary-baseline.csv`. An initial broad `--pattern 10000` selection also included the new 100000-span join case because Tasty does substring matching; that 14-case result is retained as `next-secondary-with-join.csv` but excluded from the original-suite comparison. The precise Tasty pattern is `$2 != "hill-climb" && $0 ~ /10000/`.

One initial scoring attempt accidentally reused the profile-built executable and reported roughly 5–7× slower timings. It was rejected and preserved separately as `next-profiled-diagnostic.csv`. After `stack clean`, the unprofiled build measured the sorted-disjoint case at 21.5 ms; only the three normal-build CSVs above count as baseline. The new baseline source commit for candidate work is recorded in the registry before candidate worktrees are created.

## Candidate results

### Candidate 1 — ordered loader bound kernel

- Branch/commit: `hill-climb/range-next-r1-bound-kernel`, `6db4792` (`Optimize ordered range bound handling`). It changes the ordered finite loader to carry prior input lower bound and pending endpoints independently, normalize endpoint values with one `compare`, and use `compareUpperToLower` to detect coalescing. Focused tests cover exact equal-endpoint inclusivity and undefined singleton absorption before infinity; existing differential cases cover reversed, nested/equal-lower, and out-of-order-after-absorption input.
- Correctness: `stack test` passed (45 doctest examples, 95 QuickCheck properties).
- Primary evaluator: three sequential candidate runs are saved as `next-r1-candidate-{1,2,3}.csv`. Case medians give a **17.573326 ms** geometric mean, a **14.44% runtime reduction** versus the original 20.539209 ms baseline. Three interleaved unchanged-source controls (`next-drift-baseline-{1,2,3}.csv`) had a 20.110483 ms geometric mean; against that drift control the reduction is **12.62%**. All three candidate-run scores are stable, and no target shows a repeatable regression above 10%; this became the intermediate integrated best.
- Main per-case gains versus the original baseline: ordered overlapping merge 44.2% lower, adjacent join 32.0% lower, partial-overlap difference 18.2% lower, many-output intersection 9.9% lower. The reverse-disjoint case was essentially flat. Relative to the interleaved controls, the largest slowdown was sorted-disjoint merge at 6.7%; other target cases were flat or faster.
- Secondary suite: the original 13 cases passed twice. Median geometric mean across the 13 cases was 0.156302 ms for baseline controls and 0.112500 ms for candidate runs (28.0% lower). `elem-10000` looked 22.6% slower in full-suite runs, despite being unrelated to the changed code; isolated reruns were 204 μs candidate versus 197 μs baseline with broad variance. The initial apparent slowdown is treated as microbenchmark noise, not a repeatable regression. CSVs: `next-secondary-baseline.csv`, `next-secondary-control-{1,2}.csv`, `next-secondary-candidate-{1,2}.csv`, and `next-secondary-elem-{baseline,candidate}.csv`.

The ordered-loader candidate produced a stable broad gain and passed correctness and secondary-suite guardrails, but did not reach the target by itself. The direct finite inversion and join candidate is evaluated on top of that winner below.

### Candidate 2 — direct finite inversion and join

- Branch/commit: `hill-climb/range-next-r2-direct-results`, `c9d5e1b` (`Build finite invert and join results directly`). Finite boundless inversion calls `invertRM` and constructs `Ranges` directly. Finite boundless joining calls `joinSpans` and constructs directly; `joinRM` returns reversed finite spans on some paths, so using it directly would have broken canonical order. Mixed and semi-infinite paths keep their existing normalization. Both operations read their operands from `unRanges` to honor public record updates.
- Correctness: the candidate branch passed `stack test` (45 doctest examples, 97 QuickCheck properties); the integrated campaign branch passed the same suite after fast-forwarding this exact commit. Tests verify exact complement endpoints, separated half-infinite ranges, empty/infinite behavior, adjacent and gapped joins, and updated `unRanges` values.
- Primary evaluator: three candidate samples are saved as `next-r2-candidate-{1,2,3}.csv`; the interleaved current-best controls are `next-r2-control-{1,2,3}.csv`. Candidate case medians yield **12.039958 ms** geometric-mean runtime. Compared with the original winner's 20.539209 ms baseline, this is a **41.38% runtime reduction** (1.706× speedup). Compared with the interleaved ordered-loader-only controls at 16.699545 ms, it is **27.90% lower runtime** (1.387× speedup). Candidate-run geometric means were 12.720282, 12.162797, and 11.735444 ms.
- Per-case reductions versus the original baseline: sorted merge 12.1%, reverse merge 3.4%, overlapping merge 62.6%, fragmented union 2.9%, disjoint intersection 4.9%, many-output intersection 14.8%, partial difference 15.9%, inversion 94.2%, and adjacent join 33.3%.
- Secondary suite: all 13 original cases passed in `next-secondary-r2-candidate-1.csv`. Its geometric-mean runtime was 0.070159 ms versus 0.156302 ms for baseline controls, 55.1% lower. The isolated `elem-10000` microbenchmark varied substantially in serial runs despite no changes to its code; the broader secondary result and targeted operation timings were strong.

The integrated result meets the 20% target with margin and passes the correctness and secondary-suite guardrails. Candidate 3 (sort and coalesce) was not run because the stop target was met.

## Final disposition

**Target met.** The final campaign source is commit `c9d5e1b72274f1a1a940bca7cafbfc550ab8ceda` on `hill-climb/range-next-20261218`. Relative to the previous winner `35f449b`, the frozen nine-workload evaluator improved by 41.38% in geometric-mean runtime. The final code includes the ordered-loader bound kernel and direct finite inversion/join results. All benchmark/profile runs were sequential; no changes were pushed or merged to `main`. The pre-existing `/Users/robertmassaioli/Code/range` checkout remains untouched.
