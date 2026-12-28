# Detailed results

[Overview](README.md) · [Protocol](../../../Benchmarks/Comparison/README.md)

## Completion and latency in milliseconds

| Task | Manager | Passed | Exact | Median | p95 | p99 | First change |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 2 windows | AeroSpace | 180/180 | 90 | 9.54 | 13.20 | 15.86 | 4.56 |
| 2 windows | Rectangle | 180/180 | 90 | 9.83 | 13.97 | 17.56 | 4.66 |
| 2 windows | Rektile | 180/180 | 90 | 6.47 | 8.15 | 8.95 | 3.00 |
| 6 windows | AeroSpace | 144/144 | 72 | 20.50 | 24.65 | 25.50 | 4.59 |
| 6 windows | Rectangle | 144/144 | 72 | 23.93 | 26.96 | 30.24 | 5.95 |
| 6 windows | Rektile | 144/144 | 72 | 13.48 | 19.05 | 20.52 | 2.89 |
| 12 windows | AeroSpace | 144/144 | 0 | 22.49 | 28.61 | 32.25 | 3.14 |
| 12 windows | Rectangle | 144/144 | 72 | 30.45 | 43.64 | 49.50 | 6.48 |
| 12 windows | Rektile | 144/144 | 72 | 22.02 | 26.26 | 29.98 | 2.92 |
| Snaps | Rectangle | 288/288 | 144 | 4.65 | 7.45 | 8.97 | 4.02 |
| Snaps | Rektile | 288/288 | 144 | 1.60 | 4.52 | 4.81 | 1.44 |
| Workspaces | AeroSpace | 224/224 | 0 | 11.57 | 14.70 | 15.87 | 7.59 |
| Workspaces | Rektile | 224/224 | 0 | 6.40 | 12.09 | 15.97 | 1.46 |

The first-change column is the median time to any frame event. Completion requires all target windows to match within one point. Exact counts require zero final error.

## Sensitivity to run order

| Task | Manager | Sessions | Lowest median (ms) | Highest median (ms) | Lowest CPU idle |
| --- | --- | ---: | ---: | ---: | ---: |
| 2 windows | AeroSpace | 3 | 9.27 | 9.95 | 93.4% |
| 2 windows | Rectangle | 3 | 9.54 | 10.33 | 93.8% |
| 2 windows | Rektile | 3 | 6.14 | 7.02 | 93.7% |
| 6 windows | AeroSpace | 3 | 20.29 | 21.36 | 94.1% |
| 6 windows | Rectangle | 3 | 23.83 | 24.26 | 97.1% |
| 6 windows | Rektile | 3 | 13.21 | 13.59 | 97.1% |
| 12 windows | AeroSpace | 3 | 22.00 | 23.02 | 96.7% |
| 12 windows | Rectangle | 3 | 30.16 | 31.85 | 95.8% |
| 12 windows | Rektile | 3 | 21.59 | 22.49 | 96.7% |
| Snaps | Rectangle | 4 | 4.10 | 5.48 | 94.3% |
| Snaps | Rektile | 4 | 1.60 | 1.62 | 96.4% |
| Workspaces | AeroSpace | 4 | 10.79 | 12.04 | 96.9% |
| Workspaces | Rektile | 4 | 5.87 | 6.46 | 95.6% |

Each range spans session medians. These are observations on one machine, with too few independent sessions to estimate precise population intervals.

## Active process cost

| Task | Manager | CPU ms/action | Footprint MiB | Peak MiB | RSS MiB | Frame events/action |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| 2 windows | AeroSpace | 5.43 | 10.74 | 10.84 | 40.80 | 4.00 |
| 2 windows | Rectangle | 1.80 | 7.86 | 8.00 | 32.60 | 4.00 |
| 2 windows | Rektile | 1.18 | 5.95 | 6.08 | 33.75 | 3.50 |
| 6 windows | AeroSpace | 6.74 | 10.86 | 10.95 | 40.92 | 16.00 |
| 6 windows | Rectangle | 2.92 | 7.89 | 8.03 | 32.61 | 16.00 |
| 6 windows | Rektile | 1.69 | 5.99 | 6.06 | 33.83 | 11.50 |
| 12 windows | AeroSpace | 6.72 | 10.94 | 11.08 | 41.02 | 34.00 |
| 12 windows | Rectangle | 3.64 | 7.95 | 8.23 | 32.67 | 34.00 |
| 12 windows | Rektile | 1.95 | 6.08 | 6.14 | 33.91 | 23.50 |
| Snaps | Rectangle | 1.99 | 7.92 | 7.98 | 32.83 | 1.33 |
| Snaps | Rektile | 0.95 | 6.02 | 6.11 | 33.70 | 1.33 |
| Workspaces | AeroSpace | 8.21 | 10.86 | 11.00 | 43.41 | 3.00 |
| Workspaces | Rektile | 1.62 | 6.05 | 6.17 | 33.91 | 3.00 |

Memory columns use medians of end-of-action samples. Peak is the largest sampled footprint. CPU time covers the entire observation interval and excludes the driver and macOS WindowServer.

## Readiness and idle resources

| Task | Manager | Ready ms | Idle seconds | One core | Footprint MiB | RSS MiB | Threads | Wakeups/s |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 2 windows | AeroSpace | 205.20 | 18.9 | 0.001% | 10.77 | 40.84 | 5.5 | 0.16 |
| 2 windows | Rectangle | 97.35 | 18.8 | 0.000% | 7.93 | 32.65 | 5.0 | 0.00 |
| 2 windows | Rektile | 89.35 | 18.9 | 0.001% | 5.95 | 33.74 | 5.0 | 0.05 |
| 6 windows | AeroSpace | 216.29 | 18.7 | 0.001% | 10.88 | 40.95 | 5.5 | 0.16 |
| 6 windows | Rectangle | 98.59 | 18.9 | 0.000% | 7.91 | 32.62 | 5.0 | 0.00 |
| 6 windows | Rektile | 96.85 | 18.8 | 0.025% | 6.02 | 33.84 | 5.5 | 0.37 |
| 12 windows | AeroSpace | 228.06 | 19.0 | 0.001% | 10.96 | 41.04 | 6.0 | 0.16 |
| 12 windows | Rectangle | 110.23 | 18.9 | 0.003% | 7.99 | 32.71 | 5.0 | 0.00 |
| 12 windows | Rektile | 102.41 | 18.8 | 0.028% | 6.08 | 33.91 | 6.0 | 0.37 |
| Snaps | Rectangle | 90.62 | 25.2 | 0.004% | 7.98 | 32.89 | 4.0 | 0.08 |
| Snaps | Rektile | 95.07 | 25.2 | 0.047% | 6.05 | 33.70 | 5.0 | 0.72 |
| Workspaces | AeroSpace | 207.18 | 25.1 | 0.002% | 10.88 | 43.42 | 5.5 | 0.24 |
| Workspaces | Rektile | 91.70 | 25.2 | 0.001% | 6.03 | 33.88 | 6.0 | 0.08 |

Ready is the median from process launch to host readiness, including initial tiling where applicable. Very small idle percentages round to zero over these short samples.

## 2 windows by action, median / p95 in milliseconds

| Action | Per manager | AeroSpace | Rectangle | Rektile |
| --- | --- | ---: | ---: | ---: |
| rows | 90 | 9.50 / 12.95 | 9.97 / 12.87 | 6.94 / 8.67 |
| columns | 90 | 9.60 / 13.28 | 9.71 / 14.68 | 5.92 / 7.02 |

## 6 windows by action, median / p95 in milliseconds

| Action | Per manager | AeroSpace | Rectangle | Rektile |
| --- | --- | ---: | ---: | ---: |
| rows | 72 | 21.02 / 24.74 | 23.74 / 26.92 | 13.83 / 19.59 |
| columns | 72 | 20.28 / 24.01 | 24.29 / 27.09 | 13.06 / 18.13 |

## 12 windows by action, median / p95 in milliseconds

| Action | Per manager | AeroSpace | Rectangle | Rektile |
| --- | --- | ---: | ---: | ---: |
| rows | 72 | 22.08 / 29.71 | 33.71 / 48.42 | 18.77 / 26.90 |
| columns | 72 | 22.64 / 25.54 | 29.03 / 34.60 | 23.11 / 25.89 |

## Snaps by action, median / p95 in milliseconds

| Action | Per manager | Rectangle | Rektile |
| --- | --- | ---: | ---: |
| left-half | 24 | 5.05 / 6.62 | 2.97 / 3.62 |
| right-half | 24 | 4.39 / 5.65 | 1.60 / 1.72 |
| top-half | 24 | 5.76 / 6.52 | 3.81 / 4.28 |
| bottom-half | 24 | 3.72 / 5.98 | 1.44 / 1.65 |
| top-left | 24 | 7.27 / 9.02 | 4.70 / 4.83 |
| bottom-right | 24 | 3.66 / 4.62 | 1.45 / 1.68 |
| top-right | 24 | 3.66 / 6.97 | 1.44 / 1.60 |
| bottom-left | 24 | 3.69 / 4.49 | 1.41 / 1.57 |
| first-third | 24 | 5.79 / 7.58 | 3.91 / 4.21 |
| center-third | 24 | 4.23 / 5.31 | 1.43 / 1.53 |
| last-third | 24 | 4.20 / 6.38 | 1.40 / 1.50 |
| maximize | 24 | 5.45 / 6.36 | 3.71 / 4.23 |

## Workspaces by action, median / p95 in milliseconds

| Action | Per manager | AeroSpace | Rektile |
| --- | --- | ---: | ---: |
| send | 32 | 13.23 / 16.02 | 7.29 / 12.17 |
| switch | 32 | 10.51 / 14.16 | 8.03 / 13.58 |
| follow-home | 32 | 12.14 / 13.48 | 5.63 / 7.06 |
| follow-away | 32 | 10.90 / 12.64 | 4.32 / 4.81 |
| back-home | 32 | 10.21 / 13.35 | 7.55 / 15.32 |
| back-away | 32 | 8.61 / 11.37 | 5.14 / 9.20 |
| follow-return | 32 | 12.30 / 13.04 | 5.69 / 7.83 |
