# Comparing window placement on a Mac

This benchmark measures a request to position the focused window. The same foreground window receives both products’ [temporary custom commands](https://manual.raycast.com/window-management). Raktile’s app, native bridge, release optimizations, Accessibility writer and control flow are unchanged. A compile-time test scope restricts discovery to one parent process, selects manual placement with zero gaps, and disables global keys and pointer handling. No other windows may be managed by this build. Its bundle ID and URL scheme differ from the installed app.

## Run

Use an unlocked Apple Silicon Mac with the pinned developer tools and prior Accessibility permission for the runner. The benchmark never requests permission. It stops when the fixture loses focus.

```sh
make setup
make bench-host
Benchmarks/run.sh "$PWD/.build/benchmarks/raktile-only.json"
RAKTILE_COMPARE=1 RAKTILE_ROUNDS=20 RAKTILE_IDLE=20 \
  Benchmarks/run.sh "$PWD/.build/benchmarks/pair.json"
python3 Benchmarks/report.py .build/benchmarks/pair.json --out .build/benchmarks
```

The optional comparison requires an existing running copy of Raycast at `/Applications/Raycast.app`. This script never launches it when absent, quits it, changes its preferences, simulates keyboard input, captures the screen, or inspects other windows. It issues temporary geometry links only while its own disposable window has focus. Each product’s own permissions, settings and support for links can affect a run. A permission problem, interrupted focus, shutdown or failed warm-up invalidates a paired run. Keep the raw file for diagnosis.

## Protocol

1. Launch one ordinary AppKit window with no title. Launch a dedicated Raktile host from the fixture and verify the parent process, app identities and live model. Record time to first selected window, including setup. Raycast remains warm throughout.
2. Start measurements only after a two-second sample reaches at least 75% system idle CPU, normal memory pressure and nominal or fair thermal state. Record the load gate, display dimensions, scale and versions. Avoid builds and other heavy work during the run.
3. Send one excluded warm-up placement per application. Sample idle counters every half second before and after the workload.
4. Exercise 12 geometries per round. Rotate case order by five positions. Alternate which product goes first for each case across rounds. Reset to the same starting frame and allow 185 ms for notifications before each timed invocation.
5. Use `NSWorkspace.open` with the destination app explicitly specified and activation disabled. Start the clock immediately before submission. Observe the fixture’s frame through AppKit move and resize callbacks, with a one-millisecond polling fallback. Stop timing at the first observation within one point on all four components. Check the final geometry again after a minimum of 160 ms. Time out at 1.5 seconds or after 500 ms without progress on a wrong frame.
6. Keep successes, failures, exact matches, worst point error and the time to first movement. Report p50, p95, p99, extremes, mean and population standard deviation on successful placements. Estimate the median within-pair difference and a 95% percentile bootstrap interval by resampling whole rounds 4,000 times with a fixed seed.

`Usage.c` samples macOS resource counters for the main process and identifiable product descendants. Process totals exclude the separate fixture. The footprint is the macOS physical memory charge. RSS also counts resident shared pages. Peak values are sampled peaks. CPU percentages use one logical core as 100%. Active CPU time covers the entire observation interval, including asynchronous follow-up work and unrelated background activity. The idle-adjusted column subtracts the measured idle rate across the interval. It can be noisy or negative. Wakeups, disk accounting, energy, CPU cycles and instructions are OS estimates. A zero can mean an unsupported counter.

The CSV report separates main-process and product-family measurements. Raycast includes a launcher and background services. Do not interpret a family-level difference as the incremental cost of a single command. This experiment covers link-to-frame response on one Mac. It does not measure shortcut registration, cold launch of Raycast, native Spaces, or an entire desktop session. `make bench` measures Blood policy separately.
