# Rektile 0.4.12 memory and performance on Apple M4 Pro

29 December 2026 · macOS 26.7.4 · 14 logical cores · 24 GiB · one 1,728 × 996 point work area at 2× · battery power

## Result

**Rektile now needs 24–25% less memory than Rectangle 2.0.7 in the same test, at the same speed as 0.4.11.** It also had the lowest median, p95 and CPU time in every task. All 2,428 actions of the three-way run passed.

Median / p95 in milliseconds. A dash marks an operation without a comparable command.

| Task | Per manager | Rectangle | AeroSpace | Rektile |
| --- | ---: | ---: | ---: | ---: |
| 2 windows | 180 | 9.83 / 13.97 | 9.54 / 13.20 | 6.47 / 8.15 |
| 6 windows | 144 | 23.93 / 26.96 | 20.50 / 24.65 | 13.48 / 19.05 |
| 12 windows | 144 | 30.45 / 43.64 | 22.49 / 28.61 | 22.02 / 26.26 |
| Snapping | 288 | 4.65 / 7.45 | — | 1.60 / 4.52 |
| Workspaces | 224 | — | 11.57 / 14.70 | 6.40 / 12.09 |

Mean CPU milliseconds per action / median physical footprint in MiB.

| Task | Rectangle | AeroSpace | Rektile |
| --- | ---: | ---: | ---: |
| 2 windows | 1.80 / 7.86 | 5.43 / 10.74 | 1.18 / 5.95 |
| 6 windows | 2.92 / 7.89 | 6.74 / 10.86 | 1.69 / 5.99 |
| 12 windows | 3.64 / 7.95 | 6.72 / 10.94 | 1.95 / 6.08 |
| Snapping | 1.99 / 7.92 | — | 0.95 / 6.02 |
| Workspaces | — | 8.21 / 10.86 | 1.62 / 6.05 |

- **12 windows against AeroSpace is close.** Rektile was 0.47 ms lower on the median and lower in two of three rounds.
- **Rectangle keeps a lower resident memory size,** about 32.7 against 33.9 MiB. That figure mostly counts macOS framework pages shared with other apps. The footprint above is what Activity Monitor shows as Memory.
- **Host readiness** against Rectangle is about level: 95 against 91 ms for snapping, and slightly lower for tiling.

## Against 0.4.11

The same driver alternated both releases over four pairs of runs per workload. All 1,408 actions passed.

| Matched pairs | 0.4.11 | 0.4.12 | Change | Lower in |
| --- | ---: | ---: | ---: | ---: |
| 12 windows, footprint | 7.98 MiB | 6.06 MiB | −24.1% | 4 of 4 |
| Workspaces, footprint | 8.07 MiB | 6.06 MiB | −24.9% | 4 of 4 |
| Snaps, footprint | 8.06 MiB | 6.02 MiB | −25.4% | 4 of 4 |
| 12 windows, median / p95 | 22.18 / 26.14 ms | 22.02 / 26.10 ms | −0.7 / −0.1% | 2 / 3 of 4 |
| Workspaces, median / p95 | 6.36 / 12.05 ms | 6.47 / 11.84 ms | +1.8 / −1.8% | 0 / 3 of 4 |
| Snaps, median / p95 | 1.59 / 4.51 ms | 1.59 / 4.56 ms | +0.3 / +1.1% | 1 / 2 of 4 |
| CPU: 12 windows / workspaces / snaps | 1.91 / 1.60 / 0.94 ms | 1.97 / 1.64 / 0.95 ms | +2.8 / +2.3 / +1.0% | 0 / 1 / 1 of 4 |

**The smaller footprint costs 0.01–0.05 ms of CPU time per action.** Host readiness was 1–5% higher.

[Per-action results](regressions.md) · Changes by metric: [layouts](crossover.csv), [workspaces](workspace.csv), [snaps](snap.csv)

## Where the memory went

The engine, controller and first scan of the windows add about 0.4 MiB to an empty AppKit app. Nearly everything else belongs to macOS frameworks and its allocator, so the [0.4.11 report](../0.4.11/README.md) concluded that little was left to save. That was wrong, because it took the default allocator settings as given.

1. **Allocator.** `Info.plist` now sets `MallocSpaceEfficient` for apps opened by macOS. An empty AppKit app went from 6.7 to 5.0 MiB with it. The variable is not documented by Apple. If macOS stops reading it, memory use returns to the earlier level and nothing else changes.
2. **Application menu.** It is only visible together with a window, and now it is created with the first one. It cost 0.7 MiB in a test app.
3. **Preview wallpaper.** The decoded picture kept 6 MB after the control window closed.
4. **Menu bar menu.** Its items are released once the menu closes.

**This is not an advantage of a language or a layout algorithm.** Rectangle and AeroSpace could set the same variable and would save a similar amount. The driver starts hosts directly, so since this release it applies the launch environment from each product's own `Info.plist`, as macOS does when it opens an app. Neither of the other two sets one.

## Complete apps

These are single observations, not part of the controlled run.

| App in the menu bar | Physical footprint |
| --- | ---: |
| Rektile 0.4.12, live with one managed window | [7.9 MiB](installed-0.4.12.json) |
| Rektile 0.4.11 shortly after launch | [11.9 MiB](../0.4.11/installed-0.4.11.json) |
| Rektile 0.4.11 after 1 hour 46 minutes of use | [20.5 MiB](installed-0.4.11.json) |
| Rectangle 2.0.7, built from source, idle, three launches | 13 MB |

- In preview mode, opening and closing the control window once left 0.4.11 at 42 MB and 0.4.12 at 25 MB. SwiftUI and the graphics driver keep most of the rest until the app quits.
- Average CPU use of the live app was the same within the error of this sample: 0.062% before and 0.066% after. Rectangle used no measurable CPU time while idle, as it does not watch for new windows to tile.

## Method

The [adapters, workloads and timing code](../../../Benchmarks/Comparison/README.md) are unchanged since 0.4.10, apart from the launch environment. The hosts use [Rectangle 2.0.7](https://github.com/rxhanson/Rectangle/tree/v2.0.7), [AeroSpace 0.20.3-Beta](https://github.com/nikitabobko/AeroSpace/tree/v0.20.3-Beta) and Rektile 0.4.12. The pairs use Rektile 0.4.11 built from [v0.4.11](https://github.com/ProdigyRahul/rektile/tree/v0.4.11). CPU idle at the launch checks ranged from 93.4% to 98.0%, with normal memory pressure and nominal thermal state throughout. The hosts have no menu bar item or global shortcuts and ran on one Mac with one display.

[Detailed tables](details.md) · [Summary](summary.csv) · [Sessions](sessions.csv) · [Action timings](actions.csv) · [Matched differences](pairs.csv) · [Raw samples](raw/) · [Changes since the 0.4.11 run](historical.csv) · [Package metadata](packages.json) · [Reproduction instructions](../../../Benchmarks/Comparison/README.md)
