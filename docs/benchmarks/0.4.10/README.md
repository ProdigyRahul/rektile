# Rektile 0.4.10 performance on Apple M4 Pro

28 December 2026 · macOS 26.7.4 · 14 logical cores · 24 GiB · one 1,728 × 996 point work area at 2×

## Did the 12-window change help?

**Yes, across all four pairs of runs.** The same driver alternated Rektile 0.4.9 and 0.4.10 on the same machine. Each version completed 192 row and column layouts of 12 real AppKit windows. All matched the target within one logical point. The test used the [same isolated command and window path](../../../Benchmarks/Comparison/README.md) as the three-way run below. The test hosts omit the regular app UI and system-wide keyboard registration.

| 12-window measure | 0.4.9 | 0.4.10 | Change |
| --- | ---: | ---: | ---: |
| Median latency | 26.92 ms | 22.76 ms | −15.5% |
| p95 latency | 41.91 ms | 36.35 ms | −13.3% |
| p99 latency | 47.70 ms | 42.31 ms | −11.3% |
| Mean CPU time per action | 4.15 ms | 1.71 ms | −58.8% |
| Median physical footprint | 9.52 MiB | 8.31 MiB | −12.6% |
| Median resident memory | 35.80 MiB | 34.44 MiB | −3.8% |
| Mean move and resize events per action | 35.0 | 23.5 | −32.9% |
| Median host readiness | 129.93 ms | 136.50 ms | +5.1% |

Readiness regressed by about 6.6 ms in this sample. It includes starting the test host and establishing the first layout. The older [three-way report](../three-way/README.md) recorded a 69.11 ms p95 on battery power. In the new matched comparison on AC power, the **old** build already reached 41.91 ms. Only the comparison within this run supports the estimated 13.3% improvement. Four pairs are too few to establish a precise confidence interval.

[Paired raw sessions](cross/) · [Per-session results](crossover-sessions.csv) · [Changes by metric](crossover.csv)

## Three changes tested

1. **Observation and import**. Keep one pending frame scan per burst. Reuse immutable AX attribute keys and write profile data into bounded buffers without clearing unused pages.
2. **Geometry and catalog loading**. Apply the final tile size and position directly where possible and read back the result. Keep staged placement for clamped frames and handle the Dock edge separately. Load the unbound snapping catalog on demand.
3. **Scheduling and feedback**. Serialize AX writes on a dedicated dispatch queue. Ignore matching move and resize echoes only during a write to that exact window, outside a mouse drag. Keep structure and focus changes, other windows and periodic reconciliation active.

The [development runs](passes/) are single exploratory samples of 48 layouts per build. They helped choose changes to retain. The matched release tests above provide the comparison. A trial that moved a full-height window downward before shrinking it produced an 88-point Dock error. It failed the warm-up and was discarded. The corrected placement has a native regression test.

| Exploratory 12-window runs | Median ms | p95 ms | CPU ms/action | Footprint MiB | Events/action |
| --- | ---: | ---: | ---: | ---: | ---: |
| Baseline | 23.22 | 33.69 | 3.85 | 9.91 | 35 |
| Pass 1 | 30.24 | 38.16 | 2.27 | 8.94 | 35 |
| Pass 2, Dock correction | 22.21 | 44.66 | 2.16 | 8.63 | 28.5 |
| Pass 3 | 22.27 | 33.25 | 1.64 | 8.38 | 23.5 |

The power source changed during exploratory tests. Interpret these as development observations only. A size-optimized compiler experiment, a diagnostic build that omitted configuration import and an undo-buffer sharing experiment are excluded from the release results. The standard release compiler flags, full importer and 40-step undo history remain in use.

## Fresh comparison

**2,428 of 2,428** actions passed in 43 completed sessions. Every successful action changed a frame, reached the expected bounds and settled within one logical point. Workspace tests also verified visibility and focus. Each manager ran first, second and third once in the three-way layouts. The two-way tests alternated order over four runs.

At 12 windows, Rektile used **41.0% less CPU time** per layout than Rectangle. Rektile’s physical footprint was **0.234 MiB higher** than Rectangle’s before rounding the table values. Its median resident memory was 34.42 MiB versus 32.81 MiB. The memory goal was not reached.

### Time to the target layout

Each cell gives median / p95 in milliseconds. A dash marks an operation without a comparable command.

| Task | Per manager | Rectangle | AeroSpace | Rektile |
| --- | ---: | ---: | ---: | ---: |
| 2 windows | 180 | 9.69 / 14.52 | 9.13 / 13.97 | 6.40 / 9.76 |
| 6 windows | 144 | 20.11 / 32.62 | 15.25 / 27.62 | 10.82 / 21.38 |
| 12 windows | 144 | 30.42 / 50.32 | 23.34 / 37.03 | 21.32 / 37.09 |
| Snapping | 288 | 5.26 / 8.74 | — | 1.64 / 6.73 |
| Workspaces | 224 | — | 11.54 / 15.33 | 8.02 / 13.87 |

### Cost per operation

Values are mean CPU milliseconds per action / median active physical footprint in MiB. CPU includes follow-up activity over the full observation interval of at least 150 ms.

| Task | Rectangle | AeroSpace | Rektile |
| --- | ---: | ---: | ---: |
| 2 windows | 1.68 / 7.94 | 5.01 / 10.95 | 1.01 / 8.27 |
| 6 windows | 2.63 / 8.06 | 5.95 / 11.06 | 1.36 / 8.31 |
| 12 windows | 3.01 / 8.14 | 6.51 / 11.08 | 1.77 / 8.38 |
| Snapping | 2.04 / 8.00 | — | 0.83 / 8.56 |
| Workspaces | — | 7.23 / 11.03 | 2.57 / 8.48 |

### Switching and moving windows

The seven-step sequence includes three move-and-follow actions and two returns to the previous workspace. Times are median / p95 in milliseconds.

| Task | Per manager | AeroSpace | Rektile |
| --- | ---: | ---: | ---: |
| Send | 32 | 14.21 / 17.62 | 9.30 / 14.77 |
| Switch | 32 | 11.97 / 15.31 | 9.50 / 14.50 |
| Move and follow | 96 | 11.54 / 14.82 | 6.74 / 10.40 |
| Previous workspace | 64 | 9.63 / 14.34 | 8.17 / 16.76 |

System CPU idle at the launch checks ranged from 87.0% to 94.6%. Both endpoints had normal memory pressure in every run. The controller measured the host processes only. Memory consumed by macOS WindowServer, the test driver, and the installed app's normal UI is outside these numbers.

## Regression checks

All 1,024 additional workspace and snap actions passed across both releases. The same driver alternated builds over four pairs for each workload. The CPU and footprint improvements held in every pair. Latency was mixed.

| Workload | 0.4.9 median / p95 | 0.4.10 median / p95 | CPU ms/action, old → new | Footprint MiB, old → new |
| --- | ---: | ---: | ---: | ---: |
| Snaps | 1.62 / 6.45 ms | 1.68 / 7.12 ms | 1.42 → 0.88 | 8.56 → 8.31 |
| Workspaces | 7.69 / 14.40 ms | 7.74 / 14.92 ms | 2.89 → 2.46 | 9.34 → 8.11 |

Snap median latency was higher in all four pairs. Snap and workspace p95 were each higher in two of four pairs. Top-half snapping and switching to another workspace were slower in these samples. The number of observations per individual command is small.

The app tests covered layout changes, rapid focus switches, sending windows, following them, restoration after pause, preserving all 40 undo steps, handling settings errors and maintaining the imported shortcut priorities. An intentionally malformed settings file reproduced an issue that assigned ⌥H to both a focus command and a snap. The fix preserves the imported binding.

[Per-action results](regressions.md) · [Snap checks](snap.csv) · [Raw snap samples](snap/) · [Workspace checks](workspace.csv) · [Raw workspace samples](workspace/)

## Installed menu bar app

The installed process was measured separately with the control window closed, the personal profile active, Accessibility enabled and three managed windows at the start and end of each sample. The [sampling script](../../../Benchmarks/Comparison/installed.py) verifies the executable and collects 31 readings about one second apart.

| Live session | CPU, one core | Physical footprint | Resident memory |
| --- | ---: | ---: | ---: |
| [0.4.9 before update](installed-0.4.9.json) | 0.210% | 14.99 MiB | 64.50 MiB |
| [0.4.10 after update](installed-0.4.10.json) | 0.164% | 13.58 MiB | 68.78 MiB |

The newer process used less CPU and had a smaller median footprint, but its resident memory was higher. The older session had been running longer. The new sample was taken just after launch. These two observations cannot establish a long-term memory trend. Use the isolated comparison above for cross-product numbers.

## Method and interpretation

The measured hosts use [Rectangle 2.0.7](https://github.com/rxhanson/Rectangle/tree/v2.0.7), [AeroSpace 0.20.3-Beta](https://github.com/nikitabobko/AeroSpace/tree/v0.20.3-Beta) and Rektile 0.4.10. The previous Rektile control used [dffe58d](https://github.com/ProdigyRahul/rektile/commit/dffe58dc93458f1427f621de8f6b479d471c457e) and the candidate used [2a3167f](https://github.com/ProdigyRahul/rektile/commit/2a3167f0940b34bcf950177030fd87f00a136679). The layout driver, adapters, workloads and timing logic are unchanged across those revisions. After the timed layout runs, a regression test exposed duplicate shortcut assignments when general settings were invalid but the imported keymap was valid. [10b5b96](https://github.com/ProdigyRahul/rektile/commit/10b5b96) corrects this error path and is the installation build. The additional snap and workspace comparisons use that final build. The invalid-settings fallback was never entered during timing. Each test starts at the command pipe, measures time to the first geometry match and checks again at the end of the observation interval. CPU milliseconds include follow-up work throughout that interval. Physical footprint and resident memory are separate macOS counters.

Each host controls only its parent’s test windows. The foreground guard aborts if another app takes focus. No hotkeys are posted and no window titles are collected. These tests do not measure perceived animation smoothness, multi-display performance, complete shipping-app overhead or every combination of third-party window constraints.

[Detailed tables](details.md) · [Summary CSV](summary.csv) · [Sessions](sessions.csv) · [Action timings](actions.csv) · [Matched differences](pairs.csv) · [Raw samples](raw/) · [Historical changes](historical.csv) · [Package metadata](packages.json) · [Reproduction instructions](../../../Benchmarks/Comparison/README.md)
