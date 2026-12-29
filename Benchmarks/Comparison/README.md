# Mac window manager benchmark

[Current results](../../docs/benchmarks/0.7.0/README.md) · [0.6.0 results](../../docs/benchmarks/0.6.0/README.md) · [0.5.0 results](../../docs/benchmarks/0.5.0/README.md) · [0.4.12 with AeroSpace 0.23.0](../../docs/benchmarks/aerospace-0.23/README.md) · [0.4.12 results](../../docs/benchmarks/0.4.12/README.md) · [0.4.11 results](../../docs/benchmarks/0.4.11/README.md) · [0.4.10 results](../../docs/benchmarks/0.4.10/README.md) · [0.4.9 results](../../docs/benchmarks/three-way/README.md) · [AeroSpace 0.23.0-Beta](https://github.com/nikitabobko/AeroSpace/tree/fa7f7c087344477ddf13810760977c7b93fccb6b) · [Rectangle 2.0.7](https://github.com/rxhanson/Rectangle/tree/78d51e5aee7859a84c5bf58d1f3556162832eca9) · [Spaceman 0.3.11](https://github.com/anomalyco/spaceman/tree/505f93bcf6797d69080195eef094ccfe0df5bff8)

## What runs

An AppKit process owns every test window, except in the case with several apps, where five helper processes own one window each. It launches one release-optimized host at a time and sends one byte through a pipe per operation. Each byte selects a fixed command. The host must be a direct child of this foreground accessory app. It checks the parent's identifier, PID and existing Accessibility trust before accepting requests. It exits when the pipe closes. The driver stops if focus leaves the fixture. It never sends a global shortcut, grants a permission, reads personal window titles or changes the installed managers.

These are **controlled source builds**. Each product's normal app entry point is replaced. The comparison excludes global event delivery, menu bars, login items, updaters, welcome flows and arbitrary desktop discovery. Compare the cost of actions on known windows, including the actual macOS frame updates. Allow for additional work in a full installation. Cold starts, visible animation, display scanout and total system CPU would require separate experiments.

- [AeroSpace adapter](Aero.swift) runs the upstream startup refresh and light sessions, including native AX operations and scheduled refreshes. Its two discovery paths accept only the fixture's processes. The [build script](build.py) shows the temporary source edits. It selects zero gaps and persistent workspaces 1 and 2 with no user hooks.
- [Rectangle adapter](Rectangle.swift) calls the upstream WindowManager for individual snap actions and MultiWindowManager for tiling. It supplies only the child-visible AX windows and the matching Core Graphics records from the parent. Both band limits equal the tested window count, so each action requests one row or column of all windows.
- [Spaceman adapter](Spaceman.rs) starts the upstream agent with its own event loop and wake-up path, the Columns layout, no gaps, and no menu bar icon, overlay or trackpad swipes. It [sends the action](SpacemanPort.rs) that a delivered shortcut would send. The edits in the build script limit its window and application lists to the fixture and skip registering shortcuts. It needs Rust 1.100.
- [Spaceman Blood adapter](SpacemanBlood.m) starts the agent of the rewrite in Blood, which its project describes as a beta and had not released when this was written. Its own main loop, worker and settings stay as they are. The table of shortcuts is kept instead of registered, and an action adds the same event to the agent's queue as a delivered shortcut. The settings and the edits to its lists match the adapter above.
- [Rektile adapter](Rektile.swift) starts the ordinary Controller with a temporary settings store and the fixture as the only application. The automatic sessions use two persistent workspaces and zero gaps. The snap sessions select the manual Rectangle profile. The release Blood library, native observation, placement and recovery journal remain active.

The installed versions of AeroSpace and Rektile and the checksum-verified official Rectangle ZIP are used separately for the [package comparison](packages.py). That step inspects file metadata and signatures only.

The driver starts each host itself. It applies the `LSEnvironment` values from that product's own `Info.plist`, as macOS does when it opens an app. Only Rektile sets one.

**Do not script the complete apps.** A temporary home directory does not isolate preferences, because macOS writes them through a system service for the signed-in account. The first launch of Rectangle offers to turn off window tiling in macOS, and accepting it changes the real setting.

The reports up to 0.4.12 used AeroSpace 0.20.3-Beta. To repeat one of them, use the adapter and the pinned revision from the matching Rektile tag.

## Reproduce

Use an unlocked Apple Silicon Mac with one display, Xcode, Python 3.10+, Git, Rust 1.100 and an already-authorized test runner. Keep the Mac available for the whole test. The fixture will repeatedly bring its blank windows forward. Use a clean checkout, leave background applications in the same state between sessions and avoid typing during the run. A 1,728 × 996 point usable area at 2× scale matches the recorded run.

```sh
make setup
python3 -B Benchmarks/Comparison/build.py
python3 -Bu Benchmarks/Comparison/run.py .build/compare/pilot --pilot
python3 -Bu Benchmarks/Comparison/run.py .build/compare/results
python3 -B Benchmarks/Comparison/report.py .build/compare/results --out .build/compare/tables
python3 -B Benchmarks/Comparison/chart.py .build/compare/tables/summary.csv --out .build/compare/tables
```

The build uses the pinned upstream revisions and their build dependencies. It builds everything in `.build/compare`. Each benchmark run starts a new host with an isolated home directory. The first build needs network access. For a partial build, select one or more of `aero rectangle spaceman spaceman-blood rektile fixture` after `build.py`. Use `--resume` only when continuing the same run with unchanged code and machine settings. It preserves completed sessions. Use a fresh directory after a code change. If the display would sleep during the test, run the measurement command under `caffeinate -di`. The runner waits before each session until nobody has used the keyboard or pointer for a minute. A session that loses focus writes no results. The runner starts it again from the beginning up to six times and lists it in `interruptions.txt` next to the raw results.

Compare installed package sizes separately with `python3 -B Benchmarks/Comparison/packages.py .build/compare/packages.json`. The defaults expect AeroSpace 0.23.0-Beta and Rektile 0.7.0. Pass `--aerospace-version` or `--rektile-version` for other releases. Use `--aerospace` or `--rektile` to provide a different path. Sizes sum ordinary files, excluding symbolic links.

## Protocol

The full protocol has 124 sessions, each with a fresh manager process, an untimed action cycle, three seconds of idle sampling before and after the workload, and one measured block. The order rotates, so for a given workload each product runs equally often in every position.

| Workload | Products | Sessions per product | Actions per session | Measured total |
| --- | --- | ---: | ---: | ---: |
| Two windows, rows and columns | All five | 5 | 60 | 1,500 |
| Six windows, rows and columns | All five | 5 | 48 | 1,200 |
| Twelve windows, rows and columns | All five | 5 | 48 | 1,200 |
| Six apps with one window each, rows and columns | All five | 5 | 48 | 1,200 |
| One window, 12 snap actions | Rectangle, Rektile | 4 | 72 | 576 |
| Two windows, 7 workspace actions | AeroSpace, both versions of Spaceman, Rektile | 4 | 56 | 896 |

- **Split** starts with columns and alternates rows and columns. The driver checks every target slot on the same visible screen, ignoring which application-specific tree order filled it.
- **Apps** repeats the split test with every window in a process of its own, as on a normal desktop. The helpers send each frame with its time from the system-wide clock. The reports up to 0.5.0 did not include it.
- **Snap** cycles through left, right, top and bottom halves, the four corners, three thirds and maximize. These are manual frame requests. AeroSpace and both versions of Spaceman have different window-management semantics.
- **Workspace** sends the selected window to 2, visits it, follows it to 1 and back to 2, alternates workspaces twice and follows the window home. The driver checks the identity of the key window, visible geometry and whether the other window is parked. Rectangle has no corresponding virtual workspace commands.

Each host launches after one second at ≥75% system CPU idle with normal memory pressure and nominal or fair thermal state. Load failures can retry before measurement. The offline validator checks both endpoint pressure readings, both thermal readings, action order, session counts, counters and successful geometry. The load check is per session, not continuous. Repeated runs on one Mac are too few for a precise population confidence interval. Use the per-session range and the paired results to assess sensitivity to order.

The timer starts immediately before writing to the command pipe. AppKit move/resize callbacks and polling of the fixture’s own frames detect the first match within one logical point on every coordinate and dimension. A valid observation must start off target, produce a frame event, match and still be correct at the final check. The minimum observation period is 150 ms. A missing match times out at about one second. Failed actions count against accuracy. Latency percentiles use successes and linear interpolation. CPU time includes follow-up work in the whole observation interval.

[Shared counters](../Usage.c) use macOS process statistics. CPU milliseconds sum user and kernel time for the tested host. Idle CPU is normalized to one core. Footprint is the system's physical memory charge. Resident memory includes shared pages. Peak values are sample maxima. Wakeups and disk I/O are OS counters, not energy use or the number of API calls. Startup ends after host readiness and the initial tile layout, or after readiness for manual snaps. This is warm-cache host readiness, not first launch of the distributed application.

## Check the committed data without opening any windows

```sh
python3 -B Benchmarks/Comparison/report.py docs/benchmarks/0.7.0/raw --out .build/compare/offline
python3 -B -m unittest discover -s Benchmarks -p 'test_*.py'
```

The CSV files contain aggregate distributions, individual sessions, per-action measurements and matched differences. In `pairs.csv`, a negative delta means the second product had a lower value. The runner samples sizes and times only for its own temporary test windows and process counters. No third-party source trees or binaries are included in this repository.

## Paired release comparison

Use the same CPU mode, screen and fixture for both builds. The following commands check out the earlier release in a temporary worktree. They run both isolated hosts through the same driver. The installed app stays in place.

```sh
make setup
python3 -B Benchmarks/Comparison/build.py rektile fixture
previous=$(mktemp -d)
git worktree add --detach "$previous" dffe58dc93458f1427f621de8f6b479d471c457e
(cd "$previous" && python3 -B Benchmarks/Comparison/build.py rektile)
python3 -Bu Benchmarks/Comparison/crossover.py "$previous/.build/compare/Local.app" .build/compare/cross
python3 -B Benchmarks/Comparison/changes.py .build/compare/cross --out .build/compare/tables
git worktree remove "$previous"
```

Each pair contains one run of each release. The starting release alternates, giving old/new, new/old, old/new, new/old. By default the command records four pairs of 48 actions per release. It uses the same two untimed warm-up actions and six seconds of idle sampling per host as the standard 12-window workload. To check other operations, pass `--case workspace` or `--case snap` to both the crossover runner and the analysis script, with a separate results directory per workload. These run 56 or 72 measured actions per session, respectively. Incomplete runs stop at the first failed check. Use `--resume` only for the same unchanged build pair.

To recompute the published analysis offline, supply the earlier and current raw datasets. The historical comparison spans two sessions with different system conditions. Use the crossover for attributing the 12-window changes to the release.

```sh
python3 -B Benchmarks/Comparison/changes.py docs/benchmarks/0.4.10/cross \
  --earlier docs/benchmarks/three-way/raw --current docs/benchmarks/0.4.10/raw \
  --out .build/compare/tables
python3 -B Benchmarks/Comparison/report.py docs/benchmarks/0.4.10/raw --out .build/compare/tables
for mode in workspace snap; do
  python3 -B Benchmarks/Comparison/changes.py "docs/benchmarks/0.4.10/$mode" \
    --case "$mode" --out .build/compare/tables
done
```

### Installed process sample

For a separate, read-only check of the menu bar app, close its control window and run `python3 -B Benchmarks/Comparison/installed.py .build/installed.json` while Rektile is already live. The script verifies the path and process, checks system load and collects 31 samples about one second apart. It records the app version, counters and managed window counts at the boundaries. It does not record window or document names. Compare samples only with similar desktop activity. Keep full-app memory figures separate from the isolated host tables.
