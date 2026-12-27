# Performance policy

[The layout benchmark](layout_benchmark.dart) measures the pure Dart engine. It reports
median and p95 timings in microseconds and the change in resident memory in bytes.
Each scenario has two warmup runs. Layout, resize and focus runs reuse prepared trees.
Preparation includes validation, indexes, normalized branch totals and global color extrema.

Run from `packages/any_treemap` with the pinned SDK after resolving the workspace.

```console
fvm dart run benchmark/layout_benchmark.dart
fvm dart run benchmark/layout_benchmark.dart --verify
```

CI uses `--verify` to fail when a scenario exceeds its p95 budget or increases
resident memory by more than 256 MiB. These limits catch large regressions on shared runners.

| Scenario | p95 budget |
|---|---:|
| 100/1,000/10,000-node preparation | 50/250/2,500 ms |
| 100-node layout | 50 ms |
| 1,000-node layout | 250 ms |
| 10,000-node layout | 2,500 ms |
| 1,000-node resize | 300 ms |
| focused zoom | 100 ms |
| 1,000-level hierarchy | 500 ms |
| 30-frame 1,000-node transition | 1,500 ms |

For a local comparison, run both revisions on the same hardware with the same SDK.
To measure native AOT performance, compile the same workloads with
`fvm dart compile exe benchmark/layout_benchmark.dart` and run the resulting executable.
For Flutter frame timings, profile the interactive example in DevTools.
