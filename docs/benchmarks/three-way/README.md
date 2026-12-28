# Rectangle, AeroSpace and Rektile on Apple M4 Pro

28 December 2026 · macOS 26.7.4 (25G422) · 14 logical cores · 24 GiB memory · battery power · 1,728 × 996 usable points at 2×

**Measured on this Mac** with [Rectangle 2.0.7](https://github.com/rxhanson/Rectangle/tree/v2.0.7), [AeroSpace 0.20.3-Beta](https://github.com/nikitabobko/AeroSpace/tree/v0.20.3-Beta) and Rektile 0.4.9. The comparison used release-optimized source builds and disposable AppKit windows. The three test hosts use the products’ own layout and window-writing code with discovery restricted to the fixture. Global hotkey registration, personal settings, menus, update services, and display scanout are outside the comparison.

## What we saw

- **Workspace switching and snapping** were Rektile’s clearest strengths. Rektile had the lower median in every paired run for both workflows. Move-and-follow took 5.41 ms versus 10.44 ms for AeroSpace. Manual snaps took 1.30 ms versus 4.04 ms for Rectangle.
- **Two and six windows** favored Rektile on median latency in every round. At six windows, AeroSpace had a lower p95, 23.74 ms versus Rektile’s 26.21 ms.
- **Twelve windows** showed no consistent latency winner. Rektile’s pooled median was lowest, but the median of its three paired differences against AeroSpace was only −0.045 ms. Rectangle had the best p95 at 49.46 ms. Rektile’s p95 of 69.11 ms is the clearest area to investigate.
- **Resource use** favored Rectangle for tiling. It had the lowest average CPU time per layout and the smallest median physical footprint at all three window counts. The memory numbers below describe the test hosts. A full desktop session includes other services and more applications.

## Matched timings

Each cell gives **median / p95** in milliseconds from sending the command to the first matching set of frames. The last check must still pass. A dash indicates no comparable command in this protocol.

| Task | Per manager | Rectangle | AeroSpace | Rektile |
| --- | ---: | ---: | ---: | ---: |
| 2 windows | 180 | 7.76 / 13.66 | 7.43 / 12.88 | 6.45 / 12.07 |
| 6 windows | 144 | 16.23 / 27.94 | 13.53 / 23.74 | 12.07 / 26.21 |
| 12 windows | 144 | 33.27 / 49.46 | 27.77 / 58.75 | 26.89 / 69.11 |
| 12 snaps | 288 | 4.04 / 7.60 | — | 1.30 / 5.65 |
| Workspace actions | 224 | — | 9.90 / 15.07 | 6.73 / 11.31 |

**2,428 of 2,428** measured actions met the test criteria in 43 completed sessions. A result had to change the frame, reach the target and finish within one logical point on every coordinate and dimension. The workspace test also checked which window was visible and focused. [AeroSpace deliberately reserves a point of height in its layout](https://github.com/nikitabobko/AeroSpace/blob/6dde91ba43f62b407b2faf3739b837318266e077/Sources/AppBundle/layout/layoutRecursive.swift#L5-L11). The [detailed tables](details.md) show exact matches separately.

## Window transfers

The two apps ran the same seven-step sequence 32 times each. The three follow steps and two back-and-forth steps are grouped by action below. Rectangle’s manual snapping commands do not implement this virtual workspace sequence.

| Action | Per manager | AeroSpace median / p95 | Rektile median / p95 |
| --- | ---: | ---: | ---: |
| Send without following | 32 | 11.56 / 16.09 ms | 7.38 / 11.64 ms |
| Switch to destination | 32 | 9.36 / 14.06 ms | 7.07 / 12.92 ms |
| Move and follow | 96 | 10.44 / 13.42 ms | 5.41 / 9.25 ms |
| Previous workspace | 64 | 8.29 / 12.26 ms | 7.14 / 11.86 ms |

## Work and memory per manager

Process CPU time is the mean per operation over the full observation period of at least 150 ms. Memory is the median physical footprint after each operation. Both refer to the isolated host. The fixture, macOS WindowServer and unrelated helpers are excluded.

| Task | Rectangle CPU ms / MiB | AeroSpace CPU ms / MiB | Rektile CPU ms / MiB |
| --- | ---: | ---: | ---: |
| 2 windows | 1.31 / 8.00 | 4.33 / 10.94 | 1.55 / 9.50 |
| 6 windows | 2.12 / 7.97 | 5.33 / 10.94 | 2.59 / 9.53 |
| 12 windows | 2.52 / 8.08 | 6.14 / 11.03 | 3.47 / 9.53 |
| 12 snaps | 1.51 / 8.06 | — | 1.14 / 8.73 |
| Workspace actions | — | 6.17 / 10.99 | 2.28 / 9.48 |

## Bundle sizes

These values come from [separate package checks](packages.json). They count the bytes of ordinary files, excluding symlinks. Rectangle was inspected from a checksum-verified release ZIP. AeroSpace and Rektile were inspected at their installed paths. Both upstream releases include Intel and Apple Silicon code, while this Rektile build contains only Apple Silicon code.

| App | Bundle | Main executable | Architectures |
| --- | ---: | ---: | --- |
| Rectangle | 11.88 MiB | 5.32 MiB | x86_64, arm64 |
| AeroSpace | 19.45 MiB | 18.99 MiB | x86_64, arm64 |
| Rektile | 10.79 MiB | 5.72 MiB | arm64 |

## Interpretation and reproducibility

Builds used Xcode 27.3 and Swift 6.4.4. System CPU idle at the launch checks ranged from 75.3% to 87.0%. All completed sessions passed the memory and thermal checks. The order rotated over three sessions per manager for the shared layouts and four for the paired tests. Each session included an untimed warm-up cycle. One 12-window Rectangle session lost focus and stopped before it could produce a valid report. That session was rerun in its assigned position.

The tests use one screen, one window-owning process and resizable windows. They do not measure global shortcut conflicts, multiple physical monitors, native Spaces, app launch at login, animation smoothness or performance across different window-owning processes. The number of sessions is small. Use the ranges in the detailed report to judge repeatability. Do not compare these pipe timings directly with the [Raycast URL experiment](../0.4.6/README.md).

[Test method and source pins](../../../Benchmarks/Comparison/README.md) · [All tables](details.md) · [Summary CSV](summary.csv) · [Per session](sessions.csv) · [Per action](actions.csv) · [Paired differences](pairs.csv) · [Raw samples](raw/)
