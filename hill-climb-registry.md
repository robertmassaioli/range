# Hill-climb registry

| Campaign | Candidate | Baseline commit | Branch | Final commit | Outcome | Report | Worktree state |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 2026-12-12 range benchmarks | campaign | `c22d6b42c0b27133700181dd0615ac44216b7ea5` | `hill-climb/range-20261212` | `f00ac35cac7b336f7a8b7cbdc34af10a41b057b6` | target met; closed | [report](hill-climb/2026-12-range-bench.md) | intentionally retained at pre-existing `/Users/robertmassaioli/Code/range` |
| 2026-12-12 range benchmarks | sorted-input fast path | `c22d6b42c0b27133700181dd0615ac44216b7ea5` | `hill-climb/range-r1-sorted` | `0050ad7f15743c6c54d1e844c02fe2462d8d346f` | accepted, promoted | [report](hill-climb/2026-12-range-bench.md) | removed; branch retained |
| 2026-12-12 range benchmarks | global sort and sweep | `c22d6b42c0b27133700181dd0615ac44216b7ea5` | `hill-climb/range-r1-sweep` | `c22d6b42c0b27133700181dd0615ac44216b7ea5` | superseded, not run | [report](hill-climb/2026-12-range-bench.md) | removed; branch retained |
| 2026-12-12 range benchmarks | wider balanced fan-in | `c22d6b42c0b27133700181dd0615ac44216b7ea5` | `hill-climb/range-r1-fanin` | `c22d6b42c0b27133700181dd0615ac44216b7ea5` | superseded, not run | [report](hill-climb/2026-12-range-bench.md) | removed; branch retained |
| 2026-12-17 range profiling | profiling campaign | `f6d0415940187880b8b75e1181a80a1d13e2f24a` | `hill-climb/range-profile-20261217` | `8c169ee` | complete | [profiling notes](profiling/2026-12-17/README.md) | complete |
