# Range profiling — next hill climb — 2026-12-18

## Purpose and scope

This diagnostic pass profiles the previous winning implementation (`35f449b`) using the newly frozen nine-case `hill-climb` benchmark group. It is separate from campaign scoring: profiling builds and RTS modes alter runtime and must not be compared with the normal `-O2` benchmark samples.

The host is Apple Silicon arm64 on macOS, Stack resolver `lts-24.36`, GHC 9.10.3. Every profiler ran in its own process, sequentially. Benchmark output used `--pattern hill-climb --stdev 20 --timeout 2s` to bound profiling overhead. The profile build used `stack bench range:bench:bench-range --profile --no-run-benchmarks`; the ticky pass was built separately with `--ghc-options=-ticky --reconfigure --force-dirty`.

## Findings

The cost-centre profile over all nine workloads reports:

| Function | CPU time | Allocation |
| --- | ---: | ---: |
| `boundIsBetween` | 13.5% | — |
| `boundsOverlapType` | 11.5% | 17.3% |
| `storeRanges.goOrdered` | 10.5% | 40.2% |
| `(==)` | 9.4% | — |
| `storeRanges.orderedSpan` | 8.8% | — |
| `isEmptySpan` | 7.2% | — |
| `compareLower` | 7.2% | — |
| `unionSpans` | 3.5% | 10.4% |
| `maxBounds` / `minBounds` | 4.4% / 3.5% | — |

Ticky counters corroborate repeated work in the same paths over the full benchmark process: `$sgoOrdered` entered 1,974,155 times and allocated 726,479,160 bytes; `boundIsBetween` ran 8,395,067 times; `boundsOverlapType` ran 4,153,807 times and allocated 365,535,016 bytes; the specialized `unionSpans` worker ran 1,133,558 times and allocated 258,853,720 bytes. These are whole-process counts, including benchmark repetitions and setup, not per-operation costs.

The RTS summary reports 11,614,253,576 bytes allocated, 6,887,379,440 bytes copied during GC, 170,699,112 bytes maximum residency, and 440 MiB total memory in use. The gap between cumulative allocation and peak residency points to substantial short-lived allocation pressure; it does not by itself show a retention problem. Heap samples include `Bound`, `Range`, `List`, `Tuple2`, and `Integer` closures, consistent with range normalization and list-based merging. Heap-retainer profiling was also captured for inspection.

### Optimization hypotheses from this profile

1. **First priority — ordered insertion/merge kernel.** `storeRanges.goOrdered` dominates allocation and has high CPU share. Inspect whether its bounds and overlap checks repeat comparisons and temporary tuple/list construction. A compare-once endpoint kernel, while preserving inclusive/exclusive tie rules, is directly motivated by `boundIsBetween`, `boundsOverlapType`, `compareLower`, and `compareHigher` appearing together.
2. **Second priority — arbitrary-order input path.** The reverse-disjoint benchmark is designed to expose sorting costs. Compare the existing insertion-sort path with a finite-input sort-and-coalesce path, retaining fallbacks for semi-infinite and infinite spans.
3. **Third priority — canonical results.** Directly constructing canonical results may avoid normalization work in operations whose output invariants are proven, but profiling shows this path is less universal than the `goOrdered` and bound predicates.

Profiles identify where to test; they do not establish a performance win. Candidate changes still need exact output and law checks, then unprofiled benchmark scoring against the frozen evaluator.

## Artifacts and commands

All profiler processes used the profile-built executable under `.stack-work/dist/aarch64-osx/ghc-9.10.3/build/bench-range/bench-range`, and all ran sequentially:

- Normal RTS allocation/GC summary: `+RTS -s -RTS`; files `rts-stats.csv`, `rts-stats.log`.
- Cost-centre CPU/allocation: `+RTS -p -poai/profiling/2026-12-18-next/cost-centre.prof -RTS`; files `cost-centre.prof.prof`, `cost-centre.csv`, `cost-centre.log`.
- Heap by closure type and eventlog: `+RTS -hT -l -olai/profiling/2026-12-18-next/heap-closure.eventlog -RTS`; files `heap-closure.*`.
- Heap by type and eventlog: `+RTS -hy -l -olai/profiling/2026-12-18-next/heap-type.eventlog -RTS`; files `heap-type.*`.
- Heap by retainer and eventlog: `+RTS -hr -l -olai/profiling/2026-12-18-next/heap-retainer.eventlog -RTS`; files `heap-retainer.*`.
- Ticky text: on a separately rebuilt `-ticky` binary, `+RTS -rai/profiling/2026-12-18-next/ticky.txt -RTS`; files `ticky.*`.
- Ticky eventlog: on the ticky build, `+RTS -lT -olai/profiling/2026-12-18-next/ticky.eventlog -RTS`; files `ticky-eventlog.*`.

Eventlogs were rendered to HTML with `eventlog2html`. `heap-type.hp` was retained as the sampled heap profile. Timings in profile CSVs are diagnostic only.
