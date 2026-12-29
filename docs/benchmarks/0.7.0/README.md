# Rektile, Spaceman, AeroSpace and Rectangle on Apple M4 Pro

29 December 2026 · macOS 26.7.4 · 14 logical cores · 24 GiB · one 1,728 × 996 point work area at 2× · mains power

The first run with the new version of Spaceman that is written in Blood. Its project calls it a beta and had not released it yet, so this is a build of its public source. Everything else is the same as in the [previous run](../0.6.0/README.md), with one more round for the layouts.

## Result

**Rektile had the lowest median, p95, CPU time and memory footprint in every task, and the lowest median and p95 in every single round.** All 6,572 actions passed.

Median / p95 in milliseconds. A dash marks an operation without a comparable command.

| Task | Per manager | Rektile 0.7.0 | Spaceman 0.3.11 | Spaceman in Blood, beta | AeroSpace 0.23.0-Beta | Rectangle 2.0.7 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 2 windows | 300 | 6.15 / 7.89 | 9.62 / 11.16 | 10.38 / 11.92 | 8.85 / 10.22 | 9.94 / 11.15 |
| 6 windows | 240 | 12.86 / 18.95 | 21.61 / 26.17 | 20.73 / 26.40 | 20.66 / 24.65 | 23.84 / 27.76 |
| 12 windows | 240 | 20.82 / 25.63 | 24.84 / 33.09 | 24.98 / 31.81 | 22.64 / 30.11 | 30.68 / 39.82 |
| 6 windows of 6 apps | 240 | 6.49 / 8.85 | 9.53 / 10.93 | 9.52 / 11.16 | 9.03 / 10.65 | 26.00 / 30.19 |
| Snapping | 288 | 1.70 / 4.58 | — | — | — | 4.68 / 7.13 |
| Workspaces | 224 | 6.26 / 11.67 | 34.71 / 48.64 | 33.98 / 45.94 | 11.93 / 15.09 | — |

Mean CPU milliseconds per action / median physical footprint in MiB.

| Task | Rektile 0.7.0 | Spaceman 0.3.11 | Spaceman in Blood, beta | AeroSpace 0.23.0-Beta | Rectangle 2.0.7 |
| --- | ---: | ---: | ---: | ---: | ---: |
| 2 windows | 1.40 / 6.41 | 7.64 / 8.83 | 8.95 / 12.88 | 4.94 / 11.00 | 1.80 / 7.92 |
| 6 windows | 1.90 / 6.45 | 7.56 / 8.92 | 8.83 / 12.97 | 5.71 / 11.05 | 2.90 / 8.02 |
| 12 windows | 2.15 / 6.50 | 7.52 / 9.16 | 8.21 / 13.08 | 5.54 / 11.16 | 3.57 / 8.06 |
| 6 windows of 6 apps | 2.47 / 6.64 | 10.55 / 9.08 | 11.86 / 13.09 | 10.23 / 11.61 | 2.89 / 8.02 |
| Snapping | 1.18 / 6.41 | — | — | — | 2.02 / 8.02 |
| Workspaces | 1.93 / 6.49 | 14.64 / 8.89 | 13.50 / 12.94 | 8.71 / 11.08 | — |

## Limits

- **The lead with 12 windows is small.** Rektile was ahead of AeroSpace by 1.6 to 2.1 ms in the five rounds. Arranging 12 windows in columns was a tie at 22.1 ms, and AeroSpace had the lower p95 there, 25.0 against 25.9 ms. At this size most of the time goes to the test app redrawing its windows.
- **Version 0.7.0 does a little more per action than 0.6.0.** Runs that alternated both versions showed 1 to 6% more CPU time and up to 0.13 MiB more memory, and no clear difference in speed. Part of the extra work was removed after this run.
- **Rektile is not the quietest while idle.** It used 0.06 to 0.24% of one core, Rectangle and AeroSpace almost nothing, and both versions of Spaceman 1.0 to 1.3% in this host. Rektile looks for changes that an app did not report.
- **Rectangle keeps a lower resident memory size,** about 32.6 against 35.0 MiB. That figure mostly counts macOS framework pages shared with other apps. The footprint above is what Activity Monitor shows as Memory.
- **The beta may change before its release.** It is built from one commit with its own optimized build settings, and its results only describe that commit.
- **Files were read and edited on the Mac during the run,** without builds and without using its keyboard, mouse or windows. CPU idle at the launch checks ranged from 86.9% to 97.9%. No session was interrupted. Compare products within one run, not across runs.
- **These are controlled builds, not complete apps.** The hosts have no menu bar item, global shortcuts or updater, and they manage only the test windows. We wrote the host for each product and may have missed a faster way to run one of them. One Mac with one display was tested.

## Method

The workloads and timing are the same as before. Each host starts the product's own code. The [adapter for Spaceman in Blood](../../../Benchmarks/Comparison/SpacemanBlood.m) runs its agent with its own main loop and sends the event that a shortcut would send. The [build script](../../../Benchmarks/Comparison/build.py) shows the few source edits, which limit each product to the test app. The build used [Spaceman 505f93b](https://github.com/anomalyco/spaceman/tree/505f93bcf6797d69080195eef094ccfe0df5bff8), [Spaceman in Blood 199d83e](https://github.com/anomalyco/spaceman/tree/199d83e2df7e5a304e4da9517520d4d1958e1efd), [AeroSpace fa7f7c0](https://github.com/nikitabobko/AeroSpace/tree/fa7f7c087344477ddf13810760977c7b93fccb6b), [Rectangle 78d51e5](https://github.com/rxhanson/Rectangle/tree/78d51e5aee7859a84c5bf58d1f3556162832eca9) and [Rektile a0e5c9b](https://github.com/ProdigyRahul/rektile/commit/a0e5c9b).

[Detailed tables](details.md) · [Summary](summary.csv) · [Sessions](sessions.csv) · [Action timings](actions.csv) · [Matched differences](pairs.csv) · [Raw samples](raw/) · [Package metadata](packages.json) · [Reproduction instructions](../../../Benchmarks/Comparison/README.md)
