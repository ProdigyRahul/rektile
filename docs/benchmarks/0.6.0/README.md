# Rektile, Spaceman, AeroSpace and Rectangle on Apple M4 Pro

29 December 2026 · macOS 26.7.4 · 14 logical cores · 24 GiB · one 1,728 × 996 point work area at 2× · mains power

The first run with windows of six different apps, as on a normal desktop. Everything else is the same as in the [previous run](../0.5.0/README.md).

## Result

**Rektile had the lowest median, p95, CPU time and memory footprint in every task, and the lowest median in every single round.** All 4,344 actions passed.

Median / p95 in milliseconds. A dash marks an operation without a comparable command.

| Task | Per manager | Rektile 0.6.0 | Spaceman 0.3.11 | AeroSpace 0.23.0-Beta | Rectangle 2.0.7 |
| --- | ---: | ---: | ---: | ---: | ---: |
| 2 windows | 240 | 7.13 / 9.63 | 10.53 / 13.87 | 9.59 / 13.69 | 10.44 / 14.78 |
| 6 windows | 192 | 13.38 / 21.33 | 21.19 / 27.85 | 19.63 / 25.58 | 24.78 / 30.85 |
| 12 windows | 192 | 23.49 / 33.97 | 26.50 / 37.55 | 25.50 / 35.98 | 34.55 / 48.52 |
| 6 windows of 6 apps | 192 | 6.70 / 10.87 | 9.27 / 12.81 | 9.14 / 11.74 | 26.80 / 34.12 |
| Snapping | 288 | 1.86 / 6.36 | — | — | 5.68 / 9.92 |
| Workspaces | 168 | 6.98 / 12.81 | 39.38 / 53.64 | 12.20 / 16.74 | — |

Mean CPU milliseconds per action / median physical footprint in MiB.

| Task | Rektile 0.6.0 | Spaceman 0.3.11 | AeroSpace 0.23.0-Beta | Rectangle 2.0.7 |
| --- | ---: | ---: | ---: | ---: |
| 2 windows | 1.25 / 6.23 | 7.44 / 8.72 | 4.49 / 10.88 | 1.72 / 7.91 |
| 6 windows | 1.63 / 6.19 | 7.33 / 8.83 | 5.03 / 10.95 | 2.74 / 7.91 |
| 12 windows | 1.94 / 6.25 | 7.25 / 9.00 | 5.37 / 11.05 | 3.45 / 7.95 |
| 6 windows of 6 apps | 2.06 / 6.36 | 11.05 / 8.91 | 9.76 / 11.49 | 2.69 / 7.94 |
| Snapping | 1.18 / 6.17 | — | — | 2.16 / 7.88 |
| Workspaces | 1.78 / 6.16 | 14.58 / 8.75 | 8.15 / 10.94 | — |

## Limits

- **The lead with 12 windows is small.** Rektile was ahead of AeroSpace by 0.6 to 3.4 ms in the four rounds. AeroSpace was faster at arranging 12 windows in columns, 20.4 against 21.5 ms, and slower in rows. At this size most of the time goes to the test app redrawing its windows.
- **Rektile is not the quietest while idle.** It used about 0.1% of one core, Rectangle and AeroSpace almost nothing, and Spaceman 1.1 to 1.3% in this host. Rektile and Spaceman look for changes at intervals, for example when an app did not report one.
- **Rectangle keeps a lower resident memory size,** about 32.6 against 34.6 MiB. That figure mostly counts macOS framework pages shared with other apps. The footprint above is what Activity Monitor shows as Memory.
- **All four managers were a little slower with 12 windows and used about 0.4 MiB more memory than in the previous run.** Compare products within one run, not across runs.
- **Files were edited on the Mac during the run,** without builds and without using its keyboard, mouse or windows. CPU idle at the launch checks ranged from 76.8% to 94.4%, with normal memory pressure and nominal thermal state. No session was interrupted.
- **These are controlled builds, not complete apps.** The hosts have no menu bar item, global shortcuts or updater, and they manage only the test windows. We wrote the host for each product and may have missed a faster way to run one of them. One Mac with one display was tested.

## Method

The workloads and timing are the same as before, plus the case with six apps of one window each. Each host starts the product's own code. The [Spaceman adapter](../../../Benchmarks/Comparison/Spaceman.rs) runs its agent with its own event loop and sends the action that a shortcut would send. The [build script](../../../Benchmarks/Comparison/build.py) shows the few source edits, which limit each product to the test app. The build used [Spaceman 505f93b](https://github.com/anomalyco/spaceman/tree/505f93bcf6797d69080195eef094ccfe0df5bff8), [AeroSpace fa7f7c0](https://github.com/nikitabobko/AeroSpace/tree/fa7f7c087344477ddf13810760977c7b93fccb6b), [Rectangle 78d51e5](https://github.com/rxhanson/Rectangle/tree/78d51e5aee7859a84c5bf58d1f3556162832eca9) and [Rektile 57df9de](https://github.com/ProdigyRahul/rektile/commit/57df9de). Version 0.6.0 adds one option after that commit, which resizes snapped windows together and is off by default.

[Detailed tables](details.md) · [Summary](summary.csv) · [Sessions](sessions.csv) · [Action timings](actions.csv) · [Matched differences](pairs.csv) · [Raw samples](raw/) · [Package metadata](packages.json) · [Reproduction instructions](../../../Benchmarks/Comparison/README.md)
