#!/usr/bin/env bash
set -euo pipefail

repo_root=$(git rev-parse --show-toplevel)
cd "$repo_root"

if ! command -v stack >/dev/null 2>&1; then
  echo "error: Stack is required to build the benchmark executable" >&2
  exit 1
fi

if [[ $# -gt 1 ]]; then
  echo "usage: $0 [output-directory]" >&2
  exit 2
fi

if [[ $# -eq 1 ]]; then
  output_dir=$1
  if [[ "$output_dir" != /* ]]; then
    output_dir="$repo_root/$output_dir"
  fi
else
  run_id="$(date -u +%Y%m%d-%H%M%S)-$$"
  output_dir="$repo_root/.stack-work/profiling/$run_id"
fi

if [[ -e "$output_dir" ]]; then
  echo "error: output directory already exists: $output_dir" >&2
  exit 1
fi
mkdir -p "$output_dir"

run_logged() {
  local name=$1
  shift
  local log_file="$output_dir/$name.log"

  echo "Building $name..."
  if "$@" >"$log_file" 2>&1; then
    echo "  log: $log_file"
  else
    cat "$log_file" >&2
    return 1
  fi
}

run_logged profile-build \
  stack bench range:bench:bench-range --profile --no-run-benchmarks

dist_dir=$(stack path --dist-dir)
if [[ "$dist_dir" != /* ]]; then
  dist_dir="$repo_root/$dist_dir"
fi
bench_bin="$dist_dir/build/bench-range/bench-range"
if [[ ! -x "$bench_bin" ]]; then
  echo "error: benchmark executable not found: $bench_bin" >&2
  exit 1
fi

printf 'Source commit: %s\n' "$(git rev-parse HEAD)" >"$output_dir/run-info.txt"
printf 'Stack: %s\n' "$(stack --version)" >>"$output_dir/run-info.txt"

run_profile() {
  local name=$1
  shift
  local log_file="$output_dir/$name.log"

  echo "Running $name..."
  if (cd "$output_dir" && "$bench_bin" \
      --pattern hill-climb --stdev 20 --timeout 2s \
      --csv "$output_dir/$name.csv" "$@") >"$log_file" 2>&1; then
    echo "  csv: $output_dir/$name.csv"
  else
    cat "$log_file" >&2
    return 1
  fi
}

# Keep each profiler in its own sequential process. Profile timings are
# diagnostic and are not comparable with normal -O2 benchmark results.
run_profile rts-stats +RTS -s -RTS
run_profile cost-centre +RTS -p "-po$output_dir/cost-centre" -RTS
run_profile heap-closure +RTS -hT -l "-ol$output_dir/heap-closure.eventlog" -RTS
mv "$output_dir/bench-range.hp" "$output_dir/heap-closure.hp"
run_profile heap-type +RTS -hy -l "-ol$output_dir/heap-type.eventlog" -RTS
mv "$output_dir/bench-range.hp" "$output_dir/heap-type.hp"
run_profile heap-retainer +RTS -hr -l "-ol$output_dir/heap-retainer.eventlog" -RTS
mv "$output_dir/bench-range.hp" "$output_dir/heap-retainer.hp"

# Ticky counters require a separately rebuilt executable. This is deliberately
# last because the reconfiguration replaces the profile-built benchmark binary.
run_logged ticky-build \
  stack bench range:bench:bench-range --no-run-benchmarks \
    --ghc-options=-ticky --reconfigure --force-dirty
run_profile ticky-text +RTS "-r$output_dir/ticky.txt" -RTS
run_profile ticky-eventlog +RTS -lT "-ol$output_dir/ticky.eventlog" -RTS

echo "Profiling outputs written to: $output_dir"
