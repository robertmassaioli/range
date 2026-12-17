# Range library profiling plan and results

## Purpose

Collect diagnostic profiles of the current PR #3 implementation before the next optimization hill climb. The goal is to identify CPU and allocation hot spots, live-heap composition, retention, garbage-collection cost, and lower-level runtime behavior. This is a profiling campaign, not an optimization: do not change the algorithm or benchmark inputs during collection.

Profiling builds change runtime cost and may affect optimization. Their timings are diagnostic and must not be compared with the normal `-O2` benchmark scores. Use the profiles to rank hot code paths and understand allocation/retention; use the unprofiled `tasty-bench` runs to score future candidates.

## Baseline and evaluator

- Repository branch at collection start: `hill-climb/range-profile-20261217`.
- Source commit at collection start: `f6d0415940187880b8b75e1181a80a1d13e2f24a`.
- Benchmark driver: `Bench/Range.hs`, built with `-O2`.
- Stack resolver: `lts-24.36`; Stack-selected GHC: 9.10.3.
- Host: Apple Silicon, macOS Darwin 27.2.
- Common workload: all benchmark cases with a `10000` suffix, using `--pattern 10000`; this includes the nine hill-climb targets and four comparison cases.
- Commands will run serially. Each profile gets its own output stem and log. No profiling commands should overlap, so profilers do not compete for CPU or perturb each other's measurements.
- Preserve normal build and profile build outputs in separate Stack configurations where Stack supports this. Do not treat an instrumented run's elapsed time as a performance score.

## Profilers to run

1. **Unprofiled RTS statistics:** `+RTS -s`. Capture total allocation, GC time, maximum residency, and heap/GC summary alongside a normal benchmark CSV.
2. **Cost-centre time and allocation:** profiling build with `+RTS -p`. Use the `.prof` report to find expensive functions and allocation-heavy stacks.
3. **Heap by closure kind:** `+RTS -hT -l`. This mode does not require the profiling runtime; the eventlog can carry samples and GC/trace events.
4. **Heap by Haskell type:** profiling build with `+RTS -hy -l`.
5. **Heap by cost-centre stack:** profiling build with `+RTS -hc -l`.
6. **Heap by module and closure description:** separate profiling runs with `+RTS -hm -l` and `+RTS -hd -l`.
7. **Retainer profile:** profiling build with `+RTS -hr -l`, to identify what keeps heap objects reachable. This can be considerably slower than ordinary heap profiling.
8. **Biographical heap profile:** profiling build with `+RTS -hb -l`, to distinguish short-lived, retained, and used data.
9. **Ticky counters:** a `-ticky` build and `+RTS -r`, for closure entry, allocation, and thunk-update counts. This is a low-level diagnostic with substantial instrumentation overhead.
10. **Eventlog inspection:** render available eventlogs with `eventlog2html`; inspect scheduler/GC timelines with ThreadScope if installed. The library benchmark is mostly single-threaded, so ThreadScope is primarily a check for runtime/GC behavior, not an expected source of parallel speedups.

`ghc-debug` is not in the initial run list: it requires a debug-enabled harness around a live or deliberately retained heap, so it is not a drop-in profiler for this short-lived microbenchmark. If the profiles suggest a retention or heap-shape question, add a separate, explicit snapshot experiment.

## Result files

Raw run logs, CSV summaries, `.prof`, `.hp`, `.eventlog`, and rendered reports will be stored beside this file when their size and format are suitable for version control. Large binary eventlogs or rendered assets may instead remain in a documented local artifact directory; the notes will record their exact paths and sizes.

| Run | Mode | Command / result | Status |
| --- | --- | --- | --- |
| 1 | RTS statistics | Pending | Pending |
| 2 | Cost-centre time and allocation | Pending | Pending |
| 3 | Heap by closure kind | Pending | Pending |
| 4 | Heap by type | Pending | Pending |
| 5 | Heap by cost-centre stack | Pending | Pending |
| 6 | Heap by module | Pending | Pending |
| 7 | Heap by closure description | Pending | Pending |
| 8 | Retainers | Pending | Pending |
| 9 | Biographical heap | Pending | Pending |
| 10 | Ticky counters | Pending | Pending |
| 11 | Eventlog rendering / ThreadScope | Pending | Pending |

## Interpretation checklist

- Prioritize functions that dominate CPU time or allocated bytes across multiple relevant workloads.
- Separate allocation volume from retained residency: high allocation can be cheap if short-lived, while retained data can drive GC and memory growth.
- Check whether time is spent in `storeRanges`, `unionSpans`, `unionRangeMerges`, list construction, or benchmark setup before proposing code changes.
- Treat retainer and biographical profiles as potentially much slower and more intrusive than normal execution.
- Convert profile observations into testable hill-climb hypotheses; keep the benchmark evaluator and correctness guardrails from the existing campaign unchanged.
