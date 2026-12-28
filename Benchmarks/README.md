# Comparing window placement on a Mac

For Rectangle, AeroSpace and Rektile, see the [three-way protocol](Comparison/README.md) and [Mac measurements](../docs/benchmarks/three-way/README.md). The separate Raycast experiment below includes URL routing and uses a different timer.

This benchmark measures a request to position the focused window. The same foreground window receives both products’ [temporary custom commands](https://manual.raycast.com/window-management). Rektile’s app, native bridge, release optimizations, Accessibility writer and control flow are unchanged. A compile-time test scope restricts discovery to one parent process, selects manual placement with zero gaps, and disables global keys and pointer handling. No other windows may be managed by this build. Its bundle ID and URL scheme differ from the installed app.

## Run

Use an unlocked Apple Silicon Mac with the pinned developer tools and prior Accessibility permission for the runner. The benchmark never requests permission. It stops when the fixture loses focus.

```sh
make setup
make bench-host
Benchmarks/run.sh "$PWD/.build/benchmarks/rektile-only.json"
REKTILE_COMPARE=1 REKTILE_ROUNDS=20 REKTILE_IDLE=20 \
  Benchmarks/run.sh "$PWD/.build/benchmarks/pair.json"
python3 Benchmarks/report.py .build/benchmarks/pair.json --out .build/benchmarks
```

The optional comparison requires an existing running copy of Raycast at `/Applications/Raycast.app`. This script never launches it when absent, quits it, changes its preferences, simulates keyboard input, captures the screen, or inspects other windows. It issues temporary geometry links only while its own disposable window has focus. Each product’s own permissions, settings and support for links can affect a run. A permission problem, interrupted focus, shutdown or failed warm-up invalidates a paired run. Keep the raw file for diagnosis.

## Protocol

1. Launch one ordinary AppKit window with no title. Launch a dedicated Rektile host from the fixture and verify the parent process, app identities and live model. Record time to first selected window, including setup. Raycast remains warm throughout.
2. Start measurements only after a two-second sample reaches at least 75% system idle CPU, normal memory pressure and nominal or fair thermal state. Record the load gate, display dimensions, scale and versions. Avoid builds and other heavy work during the run.
3. Send one excluded warm-up placement per application. Sample idle counters every half second before and after the workload.
4. Exercise 12 geometries per round. Rotate case order by five positions. Alternate which product goes first for each case across rounds. Reset to the same starting frame and allow 185 ms for notifications before each timed invocation.
5. Use `NSWorkspace.open` with the destination app explicitly specified and activation disabled. Start the clock immediately before submission. Observe the fixture’s frame through AppKit move and resize callbacks, with a one-millisecond polling fallback. Stop timing at the first observation within one point on all four components. Check the final geometry again after a minimum of 160 ms. Time out at 1.5 seconds or after 500 ms without progress on a wrong frame.
6. Keep successes, failures, exact matches, worst point error and the time to first movement. Report p50, p95, p99, extremes, mean and population standard deviation on successful placements. Estimate the median within-pair difference and a 95% percentile bootstrap interval by resampling whole rounds 4,000 times with a fixed seed.

`Usage.c` samples macOS resource counters for the main process and identifiable product descendants. Process totals exclude the separate fixture. The footprint is the macOS physical memory charge. RSS also counts resident shared pages. Peak values are sampled peaks. CPU percentages use one logical core as 100%. Active CPU time covers the entire observation interval, including asynchronous follow-up work and unrelated background activity. The idle-adjusted column subtracts the measured idle rate across the interval. It can be noisy or negative. Wakeups, disk accounting, energy, CPU cycles and instructions are OS estimates. A zero can mean an unsupported counter.

The CSV report separates main-process and product-family measurements. Raycast includes a launcher and background services. Do not interpret a family-level difference as the incremental cost of a single command. This experiment covers link-to-frame response on one Mac. It does not measure shortcut registration, cold launch of Raycast, native Spaces, or an entire desktop session. `make bench` measures Blood policy separately.

## Repeat old and new versions in both orders

Prepare the host for each revision in a separate checkout with `make setup bench-host`. Use the two resulting `.build/benchmarks/Rektile Benchmark.app` paths. The driver checks the host identifier and signatures. The temporary directory contains only copies of benchmark hosts. The regular installation and the two source builds remain untouched.

```sh
Benchmarks/crossover.sh "$old_host" "$new_host" "$PWD/.build/repeat"
python3 Benchmarks/report.py .build/repeat/*.json --out .build/repeat
```

The crossover uses A/B/B/A order, eight rounds per session and ten seconds of idle sampling at each end by default. Each session includes the already running Raycast. A fresh test host path can change OS delivery time. Keep these sessions separate from the 20-round main experiments. A different path or cache state is a potential confounder.

## Reproduce the engine and control-surface samples

```sh
blood bench --samples 21 --min-ms 40 --warmup-ms 150
make bench-ui
python3 -B Benchmarks/test_report.py
python3 Benchmarks/report.py docs/benchmarks/raw/0.4.*.json --out docs/benchmarks
```

`make bench-ui` prints one JSON record after each `MEASUREMENT` marker. Each value is the per-iteration duration of a batch in nanoseconds. The first three batches are excluded. The UI suite constructs an offscreen panel and a fixed set of sample windows. It uses no global keyboard or mouse hooks. Supplementary `blood-VERSION.txt` and `interaction-VERSION.json` files in the input folder populate the separate microbenchmark table. Check that the action count and checksums agree before comparing releases.

## Workspace navigation

`make test-navigation` is an opt-in check for a three-mode AeroSpace profile with 74 bindings. It expects digit workspaces including `0`, ⌘ to switch, ⇧⌘ to send, ⌃⌘ to follow, ⌥Tab to go back, ⌥R for resize, ⌥⇧Semicolon for service, and workspace 1 pinned to the built-in display. For other personal mappings, use `REKTILE_CHECK_PERSONAL=1 make test` for the generic replay.

The test dispatches physical key positions inside the preview and checks 360 ordered transfers across one- and two-display models. The native tests use disposable AppKit processes to verify geometry, visibility, native focus and restoration. A second test splits four windows from two processes across all 90 ordered routes, then repeats with a floating window. It checks the chosen foreground PID, each process’s focused window when selected, app-wide transfers and the recovery file. Only the test runner needs prior Accessibility access for these fixture checks. No key is posted to the system. To probe conflicts on a Mac with all tilers stopped, use `REKTILE_CHECK_REGISTRATION=1 make test-navigation`. It briefly reserves each combination individually, sends a Carbon notification directly to the test process to check the command ID, checks rejection of the previous ID and unregisters the chord. No command runs during this probe.

`make bench-navigation` requires the same local keymap, Accessibility access for the test runner and the local Git history for v0.4.5. It builds the prior release in a temporary directory, copies the current fixture into that checkout and excludes checks that rely on newer APIs. Both versions run one warm-up followed by twelve alternating pairs, first control then candidate and then the reverse. Before each run the script requires normal memory pressure and at least 75% idle CPU over two seconds.

Each run sends ten windows, switches ten times, follows a window thirty times and goes back twenty times. Timing starts at the global binding callback and ends after the placement task finishes. The harness checks the actual AX state after each timed operation. The interval excludes physical key delivery, the registration system, display scanout and the cost of the assertions. It includes the new asynchronous focus check. Each build controls only the fixture PID. The test simulates a foreground PID and never activates personal apps.

The default output is `.build/workspace-timings.json`. An even number of pairs is required. The offline report command validates completeness, action counts, order, memory pressure and CPU load before reporting pooled medians and 95th percentiles. It also computes the median change across pairs and a 95% bootstrap interval from 4,000 resamples of those pairs.

```sh
python3 -B Benchmarks/navigation.py --pairs 20 --out .build/timings.json
python3 -B Benchmarks/navigation.py --report .build/timings.json
```
