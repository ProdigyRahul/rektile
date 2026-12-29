# Rektile, Spaceman, AeroSpace and Rectangle on Apple M4 Pro

29 December 2026 · macOS 26.7.4 · 14 logical cores · 24 GiB · one 1,728 × 996 point work area at 2× · mains power

The first run with [Spaceman](https://github.com/anomalyco/spaceman), and with four rounds instead of three for the layout tasks. Nobody used the Mac during the test.

## Result

**Rektile had the lowest median, p95, CPU time and memory footprint in every task.** All 3,576 actions passed. With 12 windows its lead over AeroSpace is within the noise.

Median / p95 in milliseconds. A dash marks an operation without a comparable command.

| Task | Per manager | Rektile 0.5.0 | Spaceman 0.3.11 | AeroSpace 0.23.0-Beta | Rectangle 2.0.7 |
| --- | ---: | ---: | ---: | ---: | ---: |
| 2 windows | 240 | 6.71 / 10.12 | 9.99 / 14.12 | 9.17 / 12.07 | 10.11 / 13.65 |
| 6 windows | 192 | 13.39 / 19.56 | 21.20 / 26.49 | 19.28 / 24.36 | 24.51 / 29.80 |
| 12 windows | 192 | 21.77 / 28.36 | 24.47 / 33.67 | 22.51 / 30.81 | 31.22 / 41.61 |
| Snapping | 288 | 1.65 / 4.99 | — | — | 4.93 / 8.87 |
| Workspaces | 168 | 6.85 / 12.65 | 35.40 / 51.38 | 12.13 / 17.33 | — |

Mean CPU milliseconds per action / median physical footprint in MiB.

| Task | Rektile 0.5.0 | Spaceman 0.3.11 | AeroSpace 0.23.0-Beta | Rectangle 2.0.7 |
| --- | ---: | ---: | ---: | ---: |
| 2 windows | 1.19 / 5.80 | 7.38 / 8.19 | 4.61 / 10.56 | 1.71 / 7.45 |
| 6 windows | 1.55 / 5.85 | 7.17 / 8.31 | 5.15 / 10.64 | 2.77 / 7.52 |
| 12 windows | 1.88 / 5.88 | 7.13 / 8.52 | 5.44 / 10.69 | 3.33 / 7.58 |
| Snapping | 0.99 / 5.71 | — | — | 1.98 / 7.48 |
| Workspaces | 1.67 / 5.81 | 13.16 / 8.28 | 8.13 / 10.58 | — |

## Limits

- **12 windows against AeroSpace is a tie.** Rektile had the lower median in two of four rounds, and AeroSpace was ahead by at most 0.13 ms in the other two. At this size most of the time goes to the test app redrawing its windows.
- **All windows belong to one app.** A normal desktop has windows of several apps, which a manager can move at the same time. This test cannot show that.
- **Rektile is not the quietest while idle.** It used about 0.1% of one core, Rectangle and AeroSpace almost nothing, and Spaceman 1.1 to 1.3% in this host. Rektile and Spaceman look for changes at intervals, for example when an app did not report one.
- **Rectangle keeps a lower resident memory size,** about 32.5 against 34.2 MiB. That figure mostly counts macOS framework pages shared with other apps. The footprint above is what Activity Monitor shows as Memory.
- **Every manager was slower with six windows than in the [previous run](../aerospace-0.23/README.md),** by 68 to 87%, and used about 2 MiB less memory. That run was on battery power. The exact cause is unknown. Compare products within one run, not across runs.
- **These are controlled builds, not complete apps.** The hosts have no menu bar item, global shortcuts or updater, and they manage only the test windows. We wrote the host for each product and may have missed a faster way to run one of them. One Mac with one display was tested.

## Method

The workloads and timing are the same as before. Each host starts the product's own code. The [Spaceman adapter](../../../Benchmarks/Comparison/Spaceman.rs) runs its agent with its own event loop and sends the action that a shortcut would send. The [build script](../../../Benchmarks/Comparison/build.py) shows the few source edits, which limit each product to the test app. The build used [Spaceman 505f93b](https://github.com/anomalyco/spaceman/tree/505f93bcf6797d69080195eef094ccfe0df5bff8), [AeroSpace fa7f7c0](https://github.com/nikitabobko/AeroSpace/tree/fa7f7c087344477ddf13810760977c7b93fccb6b), [Rectangle 78d51e5](https://github.com/rxhanson/Rectangle/tree/78d51e5aee7859a84c5bf58d1f3556162832eca9) and Rektile 0.5.0. CPU idle at the launch checks ranged from 89.1% to 97.8%, with normal memory pressure and nominal thermal state. No session was interrupted.

[Detailed tables](details.md) · [Summary](summary.csv) · [Sessions](sessions.csv) · [Action timings](actions.csv) · [Matched differences](pairs.csv) · [Raw samples](raw/) · [Package metadata](packages.json) · [Reproduction instructions](../../../Benchmarks/Comparison/README.md)
