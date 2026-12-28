# Rektile, AeroSpace 0.23 and Rectangle on Apple M4 Pro

29 December 2026 · macOS 26.7.4 · 14 logical cores · 24 GiB · one 1,728 × 996 point work area at 2× · battery power

This run repeats the [0.4.12 comparison](../0.4.12/README.md) with the AeroSpace release that was current on this date. Earlier reports used AeroSpace 0.20.3-Beta.

## Result

**Rektile had the lowest median, p95, CPU time and memory footprint in every task.** All 2,428 actions passed.

Median / p95 in milliseconds. A dash marks an operation without a comparable command.

| Task | Per manager | Rektile 0.4.12 | AeroSpace 0.23.0-Beta | Rectangle 2.0.7 |
| --- | ---: | ---: | ---: | ---: |
| 2 windows | 180 | 5.79 / 7.49 | 7.97 / 13.31 | 8.11 / 15.43 |
| 6 windows | 144 | 7.96 / 11.27 | 11.18 / 14.86 | 13.09 / 18.76 |
| 12 windows | 144 | 20.58 / 29.12 | 21.96 / 32.52 | 30.37 / 42.97 |
| Snapping | 288 | 1.81 / 4.55 | — | 4.99 / 6.75 |
| Workspaces | 224 | 6.02 / 11.23 | 10.62 / 13.92 | — |

Mean CPU milliseconds per action / median physical footprint in MiB.

| Task | Rektile 0.4.12 | AeroSpace 0.23.0-Beta | Rectangle 2.0.7 |
| --- | ---: | ---: | ---: |
| 2 windows | 1.13 / 7.78 | 4.65 / 12.81 | 1.77 / 9.58 |
| 6 windows | 1.39 / 7.88 | 5.51 / 12.91 | 2.59 / 9.66 |
| 12 windows | 1.91 / 7.91 | 5.52 / 12.97 | 3.45 / 9.70 |
| Snapping | 0.97 / 7.92 | — | 2.18 / 9.57 |
| Workspaces | 1.63 / 7.86 | 8.27 / 12.83 | — |

## Limits

- **12 windows against AeroSpace is close.** Rektile had the lower median in two of three rounds and the higher one in the third: 23.86 against 21.75 ms. At this size most of the time goes to the test app redrawing its windows.
- **Rectangle keeps a lower resident memory size,** about 32.5 against 33.7 MiB. That figure mostly counts macOS framework pages shared with other apps. The footprint above is what Activity Monitor shows as Memory.
- **Footprints moved between runs.** All three were 1.6 to 2.1 MiB higher than in the 0.4.12 run a few hours earlier. The cause is unknown. Compare products within one run, not across runs.
- **Part of Rektile's memory lead is one allocator setting.** It asks macOS for a space-efficient allocator, which the other two could do as well. See [where the memory went](../0.4.12/README.md#where-the-memory-went).
- **These are controlled builds, not complete apps.** The hosts have no menu bar item, global shortcuts or updater, and they manage only the test windows. One Mac with one display was tested.

## Method

The workloads, driver and timing are unchanged from 0.4.12. The [AeroSpace adapter](../../../Benchmarks/Comparison/Aero.swift) follows the startup sequence of 0.23.0-Beta. Its [build script](../../../Benchmarks/Comparison/build.py) shows the few source edits, which limit window discovery to the test app. The build used [AeroSpace fa7f7c0](https://github.com/nikitabobko/AeroSpace/tree/fa7f7c087344477ddf13810760977c7b93fccb6b), [Rectangle 78d51e5](https://github.com/rxhanson/Rectangle/tree/78d51e5aee7859a84c5bf58d1f3556162832eca9) and Rektile 0.4.12. CPU idle at the launch checks ranged from 89.8% to 97.2%, with normal memory pressure and nominal thermal state.

[Detailed tables](details.md) · [Summary](summary.csv) · [Sessions](sessions.csv) · [Action timings](actions.csv) · [Matched differences](pairs.csv) · [Raw samples](raw/) · [Package metadata](packages.json) · [Reproduction instructions](../../../Benchmarks/Comparison/README.md)
