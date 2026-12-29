# Window management on Apple M4 Pro

The [current comparison](0.7.0/README.md) measures Rektile 0.7.0 against Spaceman 0.3.11, its coming version in Blood, AeroSpace 0.23.0-Beta and Rectangle 2.0.7. The [feature comparison](../Comparison.md) covers everything else.

The [0.6.0 report](0.6.0/README.md) and the [0.5.0 report](0.5.0/README.md) measure the same releases of the other apps.

An [earlier comparison](aerospace-0.23/README.md) measures Rektile 0.4.12 against AeroSpace 0.23.0-Beta and Rectangle 2.0.7.

The [0.4.12 report](0.4.12/README.md) explains the smaller memory footprint and repeats the run of all three managers.

The [0.4.11 report](0.4.11/README.md) compares workspaces, snaps and layouts with 0.4.10, repeats the run of all three managers and examines how precise the memory figures are.

The [0.4.10 report](0.4.10/README.md) includes an alternating 12-window comparison against 0.4.9, a fresh run of all three managers, and CPU and memory measurements.

See [Rectangle, AeroSpace and Rektile 0.4.9](three-way/README.md) for the three-way layout comparison, single-window snaps and virtual workspace actions. That experiment uses identical command pipes instead of the URL route measured below.

Historical reports use the current project name for consistency. The recorded timings and release numbers are unchanged.

The [0.4.6 report](0.4.6/README.md) covers keyboard transfers, real window focus, recovery checks and a new paired Raycast comparison. The original 0.4.0–0.4.5 series follows below.

28 December 2026 · macOS 26.7.4 · Apple Silicon · 14 CPU cores · 24 GiB RAM · 1,728 × 996 usable points at 2×

Rektile 0.4.5 and the installed Raycast 2.18.1.0 placed the same disposable AppKit window using temporary custom links. There were 20 repetitions of 12 placements per app, alternating which product went first. The two warm-up calls are excluded. See the [test protocol](../../Benchmarks/README.md), [feature comparison](../reference/Raycast.md) and [raw observations](raw/0.4.5.json).

## Results on this Mac

- **Accuracy.** Rektile passed 240/240 requests and Raycast passed 240/240. Each app matched the requested frame exactly in 160 cases. Maximum error was one logical point. The common difference was an AppKit limit at the bottom of full-height windows.
- **Latency.** The main series produced medians of 28.18 ms for Rektile and 22.65 ms for Raycast. Moving the benchmark host to a fresh staging directory and repeating old and new builds changed the timings materially. See the order checks below. A blanket speed ranking would overstate the evidence.
- **Resource use.** Rektile used 2.43 ms of main-process CPU per observation versus 7.10 ms for Raycast. Rektile had a smaller physical footprint and higher resident memory than the Raycast main process. Including the separate Raycast Backend changes the memory and CPU totals considerably.
- **Change since 0.4.0.** Rektile’s median fell 6.3% and main-process CPU time per observation fell 64.9%. The p95 changed from 35.33 to 36.75 ms. The time taken by macOS to deliver a link varied substantially between sessions.

## Time from request to frame

| Statistic | Rektile 0.4.5 | Raycast 2.18.1.0 |
| --- | ---: | ---: |
| Median to first movement, ms | 25.72 | 21.12 |
| Median to within 1 point, ms | 28.18 | 22.65 |
| 95th percentile, ms | 36.75 | 29.20 |
| 99th percentile, ms | 53.21 | 34.35 |
| Mean, ms | 28.78 | 22.56 |
| Population standard deviation, ms | 6.66 | 4.48 |
| Fastest, ms | 16.39 | 11.15 |
| Slowest, ms | 78.47 | 39.47 |
| Median to last observed frame change, ms | 28.20 | 22.65 |

The median within-pair difference was **+5.59 ms** (Rektile minus Raycast). The 95% round-bootstrap interval was +5.07 to +5.93 ms, based on 240 successful pairs. This interval describes within-session variability. It does not include the larger changes seen between sessions.

The fixture reports AppKit move and resize events and polls its own frame as a fallback. It cannot measure the physical display refresh or perceived animation. URL timings include the OS dispatch path. They cannot be used as global-key latency.

### Per placement

| Target | Rektile median | Raycast median | Rektile p95 | Raycast p95 | Exact, Rektile / Raycast |
| --- | ---: | ---: | ---: | ---: | ---: |
| 500 × 400 centered | 28.10 | 22.71 | 31.91 | 25.74 | 20 / 20 |
| Left half | 28.34 | 22.53 | 33.32 | 34.01 | 0 / 0 |
| Right half | 28.55 | 22.85 | 31.31 | 27.10 | 0 / 0 |
| Top half | 28.23 | 23.88 | 33.88 | 33.77 | 20 / 20 |
| Bottom half | 28.01 | 22.94 | 37.29 | 29.71 | 20 / 20 |
| Upper-left quarter | 28.28 | 21.75 | 35.26 | 27.73 | 20 / 20 |
| First third | 28.36 | 22.72 | 51.02 | 29.69 | 0 / 0 |
| Upper-left sixth | 28.15 | 22.62 | 34.16 | 27.03 | 20 / 20 |
| Maximize | 27.57 | 23.53 | 31.02 | 28.53 | 0 / 0 |
| 60% centered | 28.04 | 22.47 | 34.79 | 29.20 | 20 / 20 |
| 520 × 380 at (100, 70) | 28.01 | 22.88 | 30.64 | 27.21 | 20 / 20 |
| 500 × 50% centered | 28.35 | 21.61 | 50.44 | 26.89 | 20 / 20 |

All timing columns are milliseconds. Exact counts are out of 20 per app. The [per-placement CSV](placements.csv) includes earlier versions, p99 and geometry errors.

## Process counters

Main-process figures give the closest comparison of the apps performing the placement. The family column adds the identifiable Raycast Backend process. The backend was active before any requests and supplies other Raycast features, so its entire cost cannot be assigned to window management. The Rektile benchmark host had no product helper in these observations.

| Metric | Rektile | Raycast main | Raycast family |
| --- | ---: | ---: | ---: |
| Idle CPU, % of one core | 0.047 | 0.040 | 30.260 |
| Idle physical footprint, MiB | 12.41 | 40.60 | 221.19 |
| Idle resident memory, MiB | 67.61 | 39.08 | 331.39 |
| Idle threads | 5 | 37 | 79 |
| Idle wakeup counters per second | 1.17 | 4.24 | 34.15 |
| Idle OS power estimate, mW | 0.121 | 0.113 | 621.642 |
| Active physical footprint, MiB | 12.50 | 40.56 | 217.38 |
| Sampled peak footprint, MiB | 12.55 | 40.64 | 270.47 |
| Active resident memory, MiB | 67.69 | 39.09 | 330.12 |
| Active sampled peak resident, MiB | 67.73 | 39.14 | 332.03 |
| Average measurement interval, ms | 161.58 | 161.84 | 161.84 |
| CPU per interval, ms | 2.432 | 7.096 | 54.785 |
| User CPU per interval, ms | 1.849 | 5.176 | 33.277 |
| Kernel CPU per interval, ms | 0.583 | 1.920 | 21.508 |
| Average CPU, % of one core | 1.505 | 4.384 | 33.850 |
| Wakeup counters per second | 12.20 | 14.11 | 60.60 |
| Instructions per interval, millions | 3.37 | 11.71 | 352.00 |
| Cycles per interval, millions | 5.97 | 15.69 | 154.27 |
| OS power estimate, mW | 3.52 | 19.53 | 586.52 |
| Disk read, bytes across intervals | 0 | 0 | 10,100,736 |
| Disk written, bytes across intervals | 0 | 0 | 61,440 |
| Page-ins across intervals | 0 | 0 | 13 |
| Before workload, idle footprint MiB | 12.38 | 40.63 | 248.02 |
| After workload, idle footprint MiB | 12.42 | 40.59 | 216.22 |

Memory is the median of sampled values unless marked peak. Physical footprint is the OS memory charge. Resident size includes shared memory. CPU times include follow-up work in the sampling window. The raw system counters are estimates and do not measure total battery impact. Zero disk counters do not establish that no filesystem calls occurred.

The load gate saw 78.0% total CPU idle, normal memory pressure and a nominal thermal state. Total idle observation time was 41.79 s. The restricted Rektile host started and selected the fixture in 585.97 ms. This is one launch with setup. Raycast was already running and was never restarted, so no cold-launch comparison is available.

### Installed application

A separate [30.49-second sample](raw/installed-preview-0.4.5.json) of the installed 0.4.5 process with its control window open, the personal keymap selected and sample windows in preview measured **41.53 MiB physical footprint**, **109.63 MiB RSS**, six median threads and **0.013% of one CPU core**. This was a 31-reading idle check. Live tiling of private applications was never enabled. The lower footprint in the paired experiment comes from a different configuration with the control window closed and one managed fixture. Raycast’s visible UI was not measured in this check.

The release bundle occupied 10.8 MiB on disk and Raycast occupied 281.8 MiB according to `du -sk`. Raycast includes a launcher and other functionality. App sizes are independent of the memory figures.

## Version history

| Rektile build | Rektile median ms | Raycast median ms | Rektile p95 ms | Idle CPU % | CPU ms / interval | Idle MiB |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| [0.4.0](raw/0.4.0.json) | 30.08 | 22.50 | 35.33 | 0.126 | 6.94 | 12.47 |
| [0.4.1](raw/0.4.1.json) | 27.77 | 23.00 | 36.37 | 0.049 | 2.43 | 12.63 |
| [0.4.2](raw/0.4.2.json) | 27.56 | 22.62 | 35.91 | 0.044 | 2.40 | 12.34 |
| [0.4.3](raw/0.4.3.json) | 27.34 | 22.50 | 35.57 | 0.046 | 2.38 | 12.27 |
| [0.4.4](raw/0.4.4.json) | 27.34 | 22.77 | 35.82 | 0.047 | 2.36 | 12.30 |
| [0.4.5](raw/0.4.5.json) | 28.18 | 22.65 | 36.75 | 0.047 | 2.43 | 12.41 |

The first pass removed redundant native updates and dispatch delay. The second pass reduced Blood’s repeated focus and reconciliation work. The third changed Quick Actions construction, filtering, row creation and panel lifetime. Patches 0.4.4 and 0.4.5 corrected startup, restoration and edge placement. The [full counters](summary.csv) include both products on every run, including slow outcomes.

## Order and location checks

The repeat protocol stages two existing hosts at the same new temporary path in A/B/B/A order. Each session exercises eight rounds of the same 12 cases against the running Raycast, with 10 seconds of idle sampling at each end. The old and new Rektile hosts use one unchanged fixture executable. These checks are reported separately because run order, path and session length differ from the primary series.

| Session | Build | Rektile median ms | Raycast median ms | Rektile p95 ms | Raycast p95 ms | Rektile CPU ms | Raycast CPU ms |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| [repeat 1](repeat/1-0.4.0.json) | 0.4.0 | 14.56 | 21.88 | 16.86 | 25.50 | 6.87 | 6.89 |
| [repeat 2](repeat/2-0.4.4.json) | 0.4.4 | 12.37 | 22.68 | 13.76 | 29.69 | 2.45 | 7.15 |
| [repeat 3](repeat/3-0.4.4.json) | 0.4.4 | 12.52 | 22.11 | 14.38 | 28.90 | 2.43 | 6.98 |
| [repeat 4](repeat/4-0.4.0.json) | 0.4.0 | 14.17 | 21.44 | 16.81 | 27.42 | 6.82 | 6.93 |
| [repeat-final 1](repeat-final/1-0.4.0.json) | 0.4.0 | 14.48 | 21.64 | 16.84 | 27.65 | 6.89 | 6.97 |
| [repeat-final 2](repeat-final/2-0.4.5.json) | 0.4.5 | 12.36 | 21.32 | 13.87 | 26.41 | 2.42 | 6.85 |
| [repeat-final 3](repeat-final/3-0.4.5.json) | 0.4.5 | 12.29 | 21.83 | 13.58 | 28.65 | 2.40 | 6.78 |
| [repeat-final 4](repeat-final/4-0.4.0.json) | 0.4.0 | 14.30 | 21.83 | 16.07 | 27.97 | 6.69 | 7.00 |

For the final build, 432 placements per application were measured across the main session and two repeats. Each product hit all 432 targets within one point and 288 exactly. In the two fresh-path runs, Rektile 0.4.5 reached the target in 12.36 and 12.29 ms median. Raycast reached it in 21.32 and 21.83 ms. The original 0.4.0 host also ran faster in the same staging arrangement. These are separate sessions and should not be pooled into a single figure. See [the full crossover counters](repeat-final/summary.csv).

In a diagnostic build, the delay before the operating system delivered the request changed by roughly 16 ms between groups of trials. Replacing the standard URL handler did not consistently reduce that time. These runs cannot identify a single cause. Compare the original and candidate builds within the same group. The main-process CPU improvement was more stable than the wall-clock comparison.

## Engine and control panel

These local tests omit macOS link delivery. Blood ran 21 samples per case with a 150 ms warm-up and 40 ms minimum sample time. Swift UI measurements used an offscreen panel and a fixed 265-choice catalog. The panel measurement covers construction and layout, with three warm-up iterations excluded. It does not measure drawing to the physical screen.

| Blood only · median ns | 0.4.0 | 0.4.5 | Change |
| --- | ---: | ---: | ---: |
| Custom frame 1 | 206.700 | 168.300 | -18.6% |
| Focus 12 | 314.200 | 57.500 | -81.7% |
| Halves 12 | 381.100 | 276.200 | -27.5% |
| Layout cycle 12 | 274.800 | 271.900 | -1.1% |
| Named workspace 12 | 337.700 | 226.300 | -33.0% |
| Nested focus 12 | 2,243.900 | 141.400 | -93.7% |
| Reconcile 32 | 1,466.600 | 757.800 | -48.3% |

| Swift release · median µs | 0.4.2 | 0.4.5 | Change |
| --- | ---: | ---: | ---: |
| Build actions | 1,092.908 | 81.358 | -92.6% |
| Filter seven prefixes | 6,504.341 | 1,469.308 | -77.4% |
| Open and layout panel | 147,871.334 | 9,035.250 | -93.9% |
| Invoke focus | 2.657 | 2.753 | +3.6% |
| Bridge workspace | 1.485 | 1.608 | +8.3% |
| Bridge focus | 1.074 | 1.035 | -3.6% |
| Bridge custom | 1.238 | 1.205 | -2.7% |

Quick Actions panel construction and initial layout fell from 147.87 to 9.04 ms median. Filtering seven prefixes fell from 6.50 to 1.47 ms. These are local UI costs. Rektile’s keyboard bindings can also dispatch directly without link delivery.

The [microbenchmarks CSV](microbenchmarks.csv) contains every recorded case, including small regressions. Checksums for the matching Swift test cases were identical. The trailing numbers in the Blood case names are window counts. The 32-window case is an unchanged-order snapshot. The nested focus case is a 12-window tree with no geometry-changing effects. Neither substitutes for the end-to-end tests.

## Reproduce and inspect

Read the [method and commands](../../Benchmarks/README.md). Each primary version links to its raw report. The fixture checks foreground ownership before every placement and stops if focus changes. It measures one ordinary, resizable AppKit window on one display. Multi-monitor placement, individual app constraints, input contention and real user key conflicts require separate testing. The optimized host is limited to the fixture by design. No personal window inventory or titles appear in these files.
