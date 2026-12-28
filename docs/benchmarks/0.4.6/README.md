# Rektile 0.4.6 on Apple M4 Pro

28 December 2026 · macOS 26.7.4 · 14 CPU cores · 24 GiB RAM · 1,728 × 996 usable points at 2×

## Shortcut and recovery checks

The imported file contained 54 main, 8 resize and 12 service bindings. All matched the running app’s command list, including the order of multi-command sequences. The test reserved each combination independently through Carbon, delivered an event directly to the test process and checked the resulting binding. It also checked rejection of stale event IDs. No keystrokes were sent to other applications.

AppKit key events in the isolated preview checked the effects of all 74 shortcuts. For transfers this covered 90 ordered source and destination pairs, both tiled and floating, across one- and two-display models. The preview verified service-mode Backspace against sample windows.

Two independent AppKit processes also exercised all 90 routes twice on the one physical display. The 180 trips included focus handoff between apps, gathering both windows of one app without moving the other app, and native frame and recovery checks. Only the test processes were eligible for discovery. The foreground PID and app activation were simulated. AX window selection, placement and visibility were measured against real windows. The monitor checks divided that same display into two regions, both horizontally and vertically, then returned to a single work area.

All 74 bindings also ran through the native shortcut callback. The service-mode close test admitted only three windows of its own child process. It confirmed that the selected window and a fourth, non-resizable window survived. Additional tests covered delayed focus on an empty workspace, immediately moving a different window of the same app, a five-key burst, a blocked recovery file and restoring original positions.

## Moving between workspaces

Rektile 0.4.6 completed **1,400 of 1,400** measured actions on three disposable AppKit windows. Version 0.4.5 completed the same workload. The median time across all four actions fell **13.1%**. The median was lower for the new build in all 20 pairs of runs.

| Action | Per build | 0.4.5 median | 0.4.6 median | 0.4.5 p95 | 0.4.6 p95 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Send without following | 200 | 3.328 ms | 2.022 ms | 6.598 ms | 5.608 ms |
| Move and follow | 600 | 1.858 ms | 1.773 ms | 6.232 ms | 6.218 ms |
| Switch workspace | 200 | 3.521 ms | 2.542 ms | 6.538 ms | 5.719 ms |
| Previous workspace | 400 | 2.210 ms | 1.828 ms | 6.052 ms | 5.660 ms |
| All actions | 1,400 | 2.174 ms | 1.890 ms | 6.350 ms | 5.894 ms |

Each sample starts at the global shortcut callback and ends when the Accessibility writer finishes. It includes the new focus verification for keyboard transfers. The test checks the actual focused AX window and visible window count after dispatch. It uses the current profile and the same release compiler settings on both versions, with the foreground PID supplied by the test. Physical key delivery, assertions and display refresh are outside the interval. The installed app has its own macOS permission state.

Each pair used the same 70 actions. Order alternated between builds after an untimed warm-up. All 40 measured runs began with normal memory pressure and 78.8–91.0% idle CPU. The larger changes were in sending and returning to the previous workspace. For move-and-follow the median improved modestly and the p95 was almost identical.

### How repeatable was the difference?

For each pair, subtract the older median from the newer median, then take the median of the 20 differences. The 95% intervals below use 4,000 bootstrap resamples of whole pairs. Negative values favor 0.4.6. The interval for switching includes zero, so the difference for that action is uncertain.

| Action | Pairs faster in 0.4.6 | Median paired difference | 95% interval |
| --- | ---: | ---: | ---: |
| Send | 15 of 20 | −0.892 ms | −1.382 to −0.458 ms |
| Follow | 14 of 20 | −0.075 ms | −0.190 to −0.007 ms |
| Switch | 13 of 20 | −0.501 ms | −1.155 to +0.381 ms |
| Previous | 18 of 20 | −0.422 ms | −0.730 to −0.276 ms |
| All actions | 20 of 20 | −0.337 ms | −0.393 to −0.223 ms |

[Raw timings](workspaces.json) · [Protocol and rerun instructions](../../../Benchmarks/README.md#workspace-navigation) · [Shortcut reference](../../reference/Navigation.md)

```sh
python3 -B Benchmarks/navigation.py --report docs/benchmarks/0.4.6/workspaces.json
```

## Shared placements with Raycast

Rektile 0.4.6 and Raycast 2.18.1.0 each positioned the same disposable window 240 times across 12 cases. Both matched **240 of 240** requested frames within one logical point, with 160 exact matches each. The run began at 84.8% idle CPU, normal memory pressure and nominal thermal state.

| Main run | Rektile benchmark host | Raycast |
| --- | ---: | ---: |
| Median link to frame | 27.50 ms | 21.78 ms |
| p95 | 44.80 ms | 27.86 ms |
| p99 | 55.88 ms | 32.22 ms |
| Main process idle CPU, one core | 0.043% | 0.062% |
| Main process idle physical footprint | 12.41 MiB | 40.61 MiB |
| Main process idle resident memory | 67.61 MiB | 43.61 MiB |
| Main process CPU time per observation | 2.42 ms | 6.81 ms |

The paired median difference was +6.14 ms for Rektile, with a 95% round-bootstrap interval of +5.59 to +6.61 ms. Observation windows averaged about 162 ms. CPU time covers the whole observation. Physical footprint measures the system's memory charge. Resident memory includes shared pages. The [full results](summary.csv) include process trees separately because Raycast’s helpers perform other background work.

### Repeating both releases from the same temporary path

We repeated eight rounds of the 12 cases per session using the same driver and a fresh staging path. The order was old, new, new, old. Both apps passed all 96 requests per session.

| Session | Rektile version | Rektile median | Raycast median | Rektile p95 | Raycast p95 |
| --- | --- | ---: | ---: | ---: | ---: |
| 1 | 0.4.5 | 11.40 ms | 21.55 ms | 12.96 ms | 26.09 ms |
| 2 | 0.4.6 | 11.69 ms | 21.42 ms | 13.36 ms | 26.91 ms |
| 3 | 0.4.6 | 11.74 ms | 20.91 ms | 13.36 ms | 25.36 ms |
| 4 | 0.4.5 | 11.75 ms | 20.87 ms | 13.62 ms | 27.64 ms |

Raycast was faster in the main run. Rektile was faster in these four repeats. Rektile’s link latency varied much more between the main and repeat setups than between releases within the repeats. The experiment includes macOS URL routing and cannot isolate the cause. These measurements support no general claim that either product is faster across Macs, applications or interfaces.

[Main observations](0.4.6.json) · [Per-placement details](placements.csv) · [Repeat results](repeats/summary.csv) · [Repeat details](repeats/placements.csv) · [Feature comparison](../../reference/Raycast.md)

## Installed app resource use

The [installed 0.4.6 process](installed-waiting.json) with its control window open and the personal keymap selected waited for Accessibility throughout a 30.4-second sample. It averaged 0.023% of one CPU core with a median physical footprint of 44.69 MiB, 113.33 MiB resident memory and five threads. It was checking permission and had no live desktop to manage. The isolated benchmark host above runs without the control window and manages one fixture. Neither measurement establishes the load of managing a full personal desktop.

## Blood and Swift costs

The same benchmark functions ran in both releases, including the new follow measurement. The [initial Blood run for 0.4.5](blood-0.4.5.txt) and [0.4.6](blood-0.4.6.txt) used 21 samples after 150 ms of warm-up with a 40 ms minimum per sample. The [Swift control for 0.4.5](interaction-0.4.5.json) and [0.4.6](interaction-0.4.6.json) used release builds and matched checksums.

Quick Actions took 8.90 ms on 0.4.5 and 10.74 ms on 0.4.6 in that first comparison. To investigate, we repeated both suites in six more pairs, alternating the order and waiting for the same load gate before each build. The table reports the median of six run medians per build. [Repeated samples](control-repeats.json) include the idle fraction, individual Swift samples and Blood median and p95 in nanoseconds for each case.

| Operation | 0.4.5 | 0.4.6 | Pairs faster in 0.4.6 |
| --- | ---: | ---: | ---: |
| Blood move and follow, 12 windows | 343.1 ns | 208.3 ns | 6 of 6 |
| Blood named workspace, 12 windows | 229.9 ns | 171.9 ns | 6 of 6 |
| Blood nested focus, 12 windows | 154.7 ns | 149.8 ns | 4 of 6 |
| Blood reconcile, 32 windows | 748.1 ns | 739.6 ns | 5 of 6 |
| Swift to Blood move and follow | 1.771 µs | 1.388 µs | 6 of 6 |
| Swift to Blood workspace | 1.540 µs | 1.283 µs | 6 of 6 |
| Swift to Blood focus | 1.102 µs | 1.067 µs | 4 of 6 |
| Swift to Blood custom placement | 1.226 µs | 1.221 µs | 3 of 6 |
| Invoke a focus shortcut | 2.713 µs | 2.746 µs | 3 of 6 |
| Build the actions list | 79.75 µs | 79.77 µs | 2 of 6 |
| Filter seven prefixes | 1.500 ms | 1.511 ms | 2 of 6 |
| Construct and lay out Quick Actions | 10.115 ms | 9.867 ms | 2 of 6 |

The two navigation operations improved in every pair. Panel construction ranged from 8.46 to 10.26 ms on the older version and 8.54 to 13.56 ms on the new one. Four of six paired panel runs were slower on 0.4.6. The data do not show a consistent panel speedup. These measurements exclude Accessibility placement.
