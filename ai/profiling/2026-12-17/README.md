# Range library profiling plan and results

## Purpose

Collect diagnostic profiles of the current PR #3 implementation before the next optimization hill climb. The goal is to identify CPU and allocation hot spots, live-heap composition, retention, garbage-collection cost, and lower-level runtime behavior. This is a profiling campaign, not an optimization: no algorithm, benchmark input, source code, or stack configuration was changed for these runs.

Profiling builds change runtime cost and may affect optimization. Their timings are diagnostic and must not be compared with the normal `-O2` benchmark scores. Use the profiles to rank hot code paths and understand allocation/retention; use unprofiled `tasty-bench` runs to score future candidates.

## Baseline and evaluator

- Repository branch: `hill-climb/range-profile-20261217`.
- Source commit: `f6d0415940187880b8b75e1181a80a1d13e2f24a`.
- Benchmark driver: `Bench/Range.hs`, built with `-O2`.
- Stack resolver: `lts-24.36`; Stack-selected GHC: 9.10.3.
- Host: Apple Silicon (arm64), macOS Darwin 27.2.
- Common workload: all benchmark cases with a `10000` suffix, using `--pattern 10000` (13 cases: nine hill-climb targets and four comparison cases).
- All completed modes ran sequentially; no profiler runs overlapped.
- No source code or stack configuration changes were made.

## Results and artifacts

Artifact links are relative to this directory. CSVs contain per-case benchmark measurements; logs and profile artifacts preserve mode-specific output. The [23 MB profiling artifact archive](profiling-artifacts.tar.gz) contains all generated artifacts and logs, including the individual files named below.

| Mode | Result | Artifacts | Status |
| --- | --- | --- | --- |
| Normal RTS statistics (`-s`) | 25.23 s; 87,015,063,608 bytes allocated across benchmark repetitions; 9,871,616 B maximum residency; 18,517,156,632 B copied | `rts-stats.csv` | Complete |
| Cost-centre time/allocation (`-p`) | 25.60 s | `cost-centre.prof`, `cost-centre.csv` | Complete after retry |
| Heap by closure type (`-hT`) | ~23.19 s, all 13 cases | `heap-closure.eventlog`, `heap-closure.csv` | Complete |
| Heap by type (`-hy`) | ~24.65 s, all 13 cases | `heap-type.eventlog`, `heap-type.csv` | Complete |
| Heap by cost-centre (`-hc`) | ~23.38 s, all 13 cases | `heap-cost-centre.eventlog`, `heap-cost-centre.csv` | Complete |
| Heap by module (`-hm`) | ~23.52 s, all 13 cases | `heap-module.eventlog`, `heap-module.csv` | Complete |
| Heap by closure description (`-hd`) | ~25.25 s, all 13 cases | `heap-description.eventlog`, `heap-description.csv` | Complete |
| Retainer heap (`-hr`) | ~38.40 s, all 13 cases | `heap-retainer.eventlog`, `heap-retainer.csv` | Complete |
| Biographical heap (`-hb`) | ~26.79 s, all 13 cases | `heap-biography.eventlog`, `heap-biography.csv` | Complete |
| Heap by info table (`-hi`, with `--ghc-options=-finfo-table-map`) | ~28.23 s, all 13 cases | `heap-info-table.eventlog`, `heap-info-table.csv`, `heap-info-table.hp`, `heap-info-table.ps` | Complete |
| Ticky text (`-r…`) | ~31.34 s, all 13 cases | `ticky.txt`, `ticky-text.csv` | Complete |
| Ticky eventlog (`-lT`) | ~32.94 s, all 13 cases | `ticky.eventlog`, `ticky-eventlog.csv` | Complete |
| Eventlog rendering (`eventlog2html` 0.12) | All nine eventlogs rendered | `heap-closure.eventlog.html`, `heap-type.eventlog.html`, `heap-cost-centre.eventlog.html`, `heap-module.eventlog.html`, `heap-description.eventlog.html`, `heap-retainer.eventlog.html`, `heap-biography.eventlog.html`, `heap-info-table.eventlog.html`, `ticky.eventlog.html` | Complete |
| ThreadScope | Not used; workload is single-threaded | — | Not performed |
| `ghc-debug` snapshot | Not performed | — | Out of scope for this short-lived benchmark; it needs a separate instrumented live/snapshot harness |

Elapsed times for instrumented modes are included to document execution only; they are not performance scores. The RTS allocation and residency figures cover the full benchmark process and repeated cases, not a single benchmark invocation.

## Commands and execution notes

Each command used the common `--pattern 10000` workload and ran serially. The profiling RTS options used were `+RTS -p`, `-hT -l`, `-hy -l`, `-hc -l`, `-hm -l`, `-hd -l`, `-hr -l`, and `-hb -l`; ticky text and eventlog were separate runs using `-r…` and `-lT`, respectively. The normal RTS run used `+RTS -s`. Per-mode output stems are reflected in the artifact names above.

The first cost-centre attempt failed because the `-po` output path was supplied separately; the successful retry attached the path to `-po`. An initial combined ticky text/eventlog attempt failed because GHC 9.10 rejects combining `-r` text and `-lT` eventlog output. Both modes then completed in separate runs.

`hp2ps` rendered `heap-info-table.ps` from `heap-info-table.hp`. An initial `eventlog2html` installation attempt in the repository failed because no Cabal index/project dependencies were available. An isolated install with system GHC 9.14 also failed because `ghc-events` 0.20 requires `base < 4.22`; this was followed by a successful isolated Stack install using resolver `lts-24.36` and GHC 9.10.3 (`stack --resolver lts-24.36 install eventlog2html --local-bin-path /tmp/range-profile-tools`). All eventlogs were rendered to adjacent HTML files. ThreadScope was not used because this benchmark workload is single-threaded; no scheduler visualization was needed.

## Findings from cost-centre profile

The cost-centre report covers the whole benchmark harness, including Tasty measurement and benchmark setup, so these shares are diagnostic attribution rather than isolated library-call costs. Top-level time/allocation observations:

- `boundIsBetween`: 9.7% of time.
- Tasty `measure`: 8.6% of time and 4.0% of allocation.
- `unionSpans`: 7.3% of time and 16.0% of allocation.
- `boundsOverlapType`: 7.2% of time and 8.3% of allocation.
- Equality (`==`): 6.9% of time; `compare`: 6.1%.
- `storeRange`: 3.6% of time and 16.3% of allocation.
- `storeRanges.goOrdered`: 4.2% of time and 3.9% of allocation.
- `takeEvenly`: 3.2% of time and 11.9% of allocation.

### Ticky counters

The ticky table uses the schema `Entries / Alloc / Alloc'd`. Notable rows across the full benchmark process:

| Function | Entries | Allocated bytes |
| --- | ---: | ---: |
| `Data.Range.Spans.unionSpans_$sunionSpans` | 35,863,496 | 5,637,837,248 |
| `Data.Range.RangeInternal.storeRange` | 25,449,179 | 5,700,599,728 |
| `storeRanges` | 4,198,589 | 268,708,704 |
| `storeRanges.goOrdered` optimized as `$sgoOrdered` | 21,681,153 | 520,382,504 |
| `filterLowerBound` | 22,243,150 | 1,245,616,400 |
| `boundIsBetween` | 106,261,931 | 0 |
| `boundsOverlapType` | 45,192,667 | 0 |

These counts include benchmark setup, harness work, and repeated iterations across the full process; they do not represent a single function call or benchmark case. Interpret them alongside the cost-centre profile and normal benchmark results.

These observations suggest hypotheses for the next hill climb, not proven wins:

1. **Allocation path:** inspect `storeRange` and `unionSpans`, which together account for a notable share of reported allocation, and test narrowly scoped changes against the established unprofiled evaluator.
2. **Predicate/comparison path:** investigate `boundIsBetween`, `boundsOverlapType`, and ordering/equality work; check whether these operations are repeated or inlined effectively on target cases before changing them.
3. **Harness and sampling overhead:** account for Tasty `measure` and `takeEvenly` before attributing all measured work to library algorithms; compare candidate deltas with the same normal benchmark harness.

The profile alone does not establish that any candidate is faster. Any follow-on change needs correctness checks and normal unprofiled benchmark scoring under the existing campaign evaluator.

## Interpretation checklist

- Prioritize functions that dominate CPU time or allocated bytes across relevant workloads.
- Separate allocation volume from retained residency: high allocation can be cheap if short-lived, while retained data can drive GC and memory growth.
- Check whether time is spent in `storeRanges`, `unionSpans`, `unionRangeMerges`, list construction, or benchmark setup before proposing code changes.
- Treat retainer and biographical profiles as slower and more intrusive than normal execution.
- Convert observations into testable hill-climb hypotheses; keep the benchmark evaluator and correctness guardrails from the existing campaign unchanged.
