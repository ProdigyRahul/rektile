# Rektile 0.4.11 performance on Apple M4 Pro

28 December 2026 · macOS 26.7.4 · 14 logical cores · 24 GiB · one 1,728 × 996 point work area at 2× · battery power

## What changed since 0.4.10?

**Workspace switches use 44% less CPU time and finish 16% sooner. The slowest snaps are quicker. Layouts of 12 windows take the same time.** The same driver alternated both releases over four pairs of runs per workload. All 1,408 actions passed.

| Matched pairs | 0.4.10 | 0.4.11 | Change | Lower in |
| --- | ---: | ---: | ---: | ---: |
| Workspaces, median | 7.75 ms | 6.49 ms | −16.4% | 4 of 4 |
| Workspaces, p95 | 14.15 ms | 11.70 ms | −17.3% | 4 of 4 |
| Workspaces, CPU per action | 2.84 ms | 1.60 ms | −43.6% | 4 of 4 |
| Snaps, median | 1.55 ms | 1.60 ms | +3.5% | 0 of 4 |
| Snaps, p95 | 5.53 ms | 4.68 ms | −15.5% | 4 of 4 |
| Snaps, CPU per action | 0.95 ms | 0.94 ms | −0.7% | 3 of 4 |
| 12 windows, median | 22.00 ms | 22.05 ms | +0.2% | 2 of 4 |
| 12 windows, p95 | 26.39 ms | 26.58 ms | +0.7% | 1 of 4 |
| 12 windows, CPU per action | 1.93 ms | 1.93 ms | −0.3% | 2 of 4 |

- **Snap median.** Snaps that only move the window were up to 0.06 ms slower. The two snaps that used to resize twice, top half and first third, went from 5.12 to 3.76 ms and from 5.59 to 3.93 ms. The mean over all 12 snaps fell from 2.64 to 2.45 ms.
- **Host readiness** was 1.3%, 4.8% and 6.3% higher for layouts, workspaces and snaps. Runs of the same build differ by more than that, and 0.4.11 was lower in 4 of the 12 pairs. A small slowdown cannot be ruled out.
- **Separate runs are not comparable.** The 12-window p95 is 37.09 ms in the [0.4.10 report](../0.4.10/README.md) and 26.77 ms below. Rectangle and AeroSpace improved by a similar share between the same two runs, so that difference comes from the machine.

[Per-action results](regressions.md) · Changes by metric: [layouts](crossover.csv), [workspaces](workspace.csv), [snaps](snap.csv)

## Against Rectangle and AeroSpace

**2,428 of 2,428** actions passed in 43 sessions. The [adapters, workloads, driver and timing code](../../../Benchmarks/Comparison/README.md) are unchanged since 0.4.10.

Median / p95 in milliseconds. A dash marks an operation without a comparable command.

| Task | Per manager | Rectangle | AeroSpace | Rektile |
| --- | ---: | ---: | ---: | ---: |
| 2 windows | 180 | 9.90 / 14.49 | 9.35 / 11.54 | 6.33 / 8.48 |
| 6 windows | 144 | 23.89 / 26.78 | 20.73 / 24.50 | 13.40 / 19.12 |
| 12 windows | 144 | 30.48 / 40.55 | 22.81 / 28.89 | 22.23 / 26.77 |
| Snapping | 288 | 4.90 / 7.87 | — | 1.60 / 4.54 |
| Workspaces | 224 | — | 11.35 / 13.97 | 6.39 / 11.73 |

Mean CPU milliseconds per action / median physical footprint in MiB.

| Task | Rectangle | AeroSpace | Rektile |
| --- | ---: | ---: | ---: |
| 2 windows | 1.83 / 7.63 | 5.36 / 10.69 | 1.16 / 7.91 |
| 6 windows | 2.89 / 7.75 | 6.61 / 10.75 | 1.68 / 7.95 |
| 12 windows | 3.59 / 7.86 | 6.86 / 10.83 | 1.91 / 7.98 |
| Snapping | 2.07 / 7.70 | — | 0.94 / 8.04 |
| Workspaces | — | 8.14 / 10.78 | 1.60 / 8.00 |

Rektile had the lowest median, p95 and CPU time in every task. At 12 windows its lead over AeroSpace is small: 0.58 ms on the median, and lower in two of three rounds. **Rectangle had the lowest memory footprint in every task of this run.**

## Is the memory difference real?

A single build per product cannot settle differences this small. Signing the same program with another identifier moved its footprint by up to about 0.2 MiB, because the macOS allocator then spreads the same objects over different pages. An AppKit app that does nothing measured about 7.8 MiB on this Mac, so all but a few hundred KiB is common to every product.

To average this out, Rectangle, 0.4.10 and 0.4.11 were each copied and signed with the same eight identifiers. The table shows the mean difference from Rectangle with its standard error.

| Task | 0.4.10 | 0.4.11 |
| --- | ---: | ---: |
| 2 windows | +0.14 ± 0.05 MiB | +0.04 ± 0.05 MiB |
| 12 windows | +0.12 ± 0.04 MiB | −0.03 ± 0.04 MiB |
| Snapping | +0.45 ± 0.02 MiB | +0.09 ± 0.03 MiB |

**For tiling, 0.4.11 and Rectangle use the same amount of memory within the error of this test. For snapping, Rektile still uses slightly more.** The goal of using less memory than Rectangle was not reached. Extra copies also enlarged the app database that macOS loads into some processes, which raised all three builds together by about 2 MiB for some identifiers. Use only the differences. These runs used a development copy of the driver that also counts instructions.

[Footprint by identifier](identity.csv)

## Installed menu bar app

The [sampling script](../../../Benchmarks/Comparison/installed.py) read the installed process 31 times, about a second apart, with the control window closed and one managed window.

| Live session | CPU, one core | Physical footprint | Resident memory |
| --- | ---: | ---: | ---: |
| [0.4.10 before the update](installed-0.4.10.json) | 0.217% | 13.89 MiB | 64.02 MiB |
| [0.4.11 after the update](installed-0.4.11.json) | 0.075% | 11.88 MiB | 67.13 MiB |
| [0.4.11 again](installed-0.4.11-repeat.json) | 0.075% | 11.78 MiB | 67.14 MiB |

Earlier versions listed every running application every four seconds, which took about 5 ms of CPU time. 0.4.11 does this after a change and every 32 seconds. The old process had been running for almost four hours and the new one for about a minute, so part of the memory difference may disappear over time.

## What was changed

1. **One resize per window.** An app lays out and draws its window again for each resize, which takes the test app about 1 ms. Rektile now picks an order of moves that needs only one.
2. **Recovery record.** Rektile saves where windows belong before it parks them. Replacing that file took 1.0–1.6 ms of each switch. Writing to an open file takes about 0.1 ms.
3. **Fewer scans.** Rektile no longer reads every window again after its own focus changes and parking moves.
4. **Less memory.** Engine replies are read directly, the snapping catalog is part of the engine, and undo steps share unchanged tables.

Several ideas were measured and dropped. Sending requests from two or four threads, postponing the readback and raising the queue priority made no clear difference to 12-window layouts. Most of that time is spent inside the app whose windows are moving. Returning engine memory after every step cost 4–7% more CPU time without a measurable saving.

## Method

The hosts use [Rectangle 2.0.7](https://github.com/rxhanson/Rectangle/tree/v2.0.7), [AeroSpace 0.20.3-Beta](https://github.com/nikitabobko/AeroSpace/tree/v0.20.3-Beta), Rektile 0.4.11 and, for the pairs, [Rektile 2a3167f](https://github.com/ProdigyRahul/rektile/commit/2a3167f0940b34bcf950177030fd87f00a136679). CPU idle at the launch checks ranged from 91.5% to 98.0%, with normal memory pressure and nominal thermal state throughout. These are isolated hosts without menu bars or global shortcuts, on one Mac with one display. They do not measure animation smoothness, multiple displays or the complete shipping apps.

[Detailed tables](details.md) · [Summary](summary.csv) · [Sessions](sessions.csv) · [Action timings](actions.csv) · [Matched differences](pairs.csv) · [Raw samples](raw/) · [Changes since the 0.4.10 run](historical.csv) · [Package metadata](packages.json) · [Reproduction instructions](../../../Benchmarks/Comparison/README.md)
