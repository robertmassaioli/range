# Project brief

## Purpose

`range` is a Haskell library for constructing and efficiently querying sets of ranges over any `Ord` type, including integers and version numbers. It supports membership, union, intersection, difference, inversion, and range enumeration.

## Goals

- Provide a clear range and set-operation API for arbitrary ordered values.
- Keep membership and range-set operations efficient, with benchmark coverage for performance-sensitive paths.
- Preserve correctness across inclusive and exclusive bounds, infinite ranges, and canonicalized results.

## Non-goals

- Restricting the library to numeric or enumerable types.
- Treating the AI planning archive as normative API documentation; source and published package documentation remain authoritative.

## Constraints

- The library is written in Haskell and currently builds with Stack.
- Range endpoints are compared using `Ord`; enumeration additionally depends on the relevant type's enumeration support.
- Performance claims should be supported by the benchmark and profiling records under `ai/hill-climb/` and `ai/profiling/`.

## Current status

The repository contains the library, tests, benchmarks, historical proposals and investigations, and recorded optimization/profiling campaigns. Start with [README.markdown](../README.markdown); see [the hill-climb registry](./hill-climb/registry.md) and the [profiling archive](./profiling/).
