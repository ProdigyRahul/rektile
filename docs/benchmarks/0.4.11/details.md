# Detailed results

[Overview](README.md) · [Protocol](../../../Benchmarks/Comparison/README.md)

## Completion and latency in milliseconds

| Task | Manager | Passed | Exact | Median | p95 | p99 | First change |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 2 windows | AeroSpace | 180/180 | 90 | 9.35 | 11.54 | 13.32 | 4.46 |
| 2 windows | Rectangle | 180/180 | 90 | 9.90 | 14.49 | 16.56 | 4.69 |
| 2 windows | Rektile | 180/180 | 90 | 6.33 | 8.48 | 9.73 | 2.99 |
| 6 windows | AeroSpace | 144/144 | 72 | 20.73 | 24.50 | 25.34 | 4.60 |
| 6 windows | Rectangle | 144/144 | 72 | 23.89 | 26.78 | 28.28 | 5.94 |
| 6 windows | Rektile | 144/144 | 72 | 13.40 | 19.12 | 19.68 | 2.89 |
| 12 windows | AeroSpace | 144/144 | 0 | 22.81 | 28.89 | 33.18 | 3.26 |
| 12 windows | Rectangle | 144/144 | 72 | 30.48 | 40.55 | 44.62 | 6.57 |
| 12 windows | Rektile | 144/144 | 72 | 22.23 | 26.77 | 29.43 | 2.98 |
| Snaps | Rectangle | 288/288 | 144 | 4.90 | 7.87 | 10.08 | 4.18 |
| Snaps | Rektile | 288/288 | 144 | 1.60 | 4.54 | 4.96 | 1.45 |
| Workspaces | AeroSpace | 224/224 | 0 | 11.35 | 13.97 | 15.72 | 7.39 |
| Workspaces | Rektile | 224/224 | 0 | 6.39 | 11.73 | 14.08 | 1.43 |

The first-change column is the median time to any frame event. Completion requires all target windows to match within one point. Exact counts require zero final error.

## Sensitivity to run order

| Task | Manager | Sessions | Lowest median (ms) | Highest median (ms) | Lowest CPU idle |
| --- | --- | ---: | ---: | ---: | ---: |
| 2 windows | AeroSpace | 3 | 9.21 | 9.49 | 92.3% |
| 2 windows | Rectangle | 3 | 9.62 | 10.29 | 93.8% |
| 2 windows | Rektile | 3 | 6.07 | 6.79 | 94.4% |
| 6 windows | AeroSpace | 3 | 19.16 | 20.98 | 97.3% |
| 6 windows | Rectangle | 3 | 23.70 | 24.05 | 95.8% |
| 6 windows | Rektile | 3 | 13.04 | 13.80 | 97.1% |
| 12 windows | AeroSpace | 3 | 22.41 | 22.94 | 96.5% |
| 12 windows | Rectangle | 3 | 29.93 | 30.63 | 96.8% |
| 12 windows | Rektile | 3 | 21.71 | 22.65 | 97.0% |
| Snaps | Rectangle | 4 | 4.40 | 5.86 | 91.5% |
| Snaps | Rektile | 4 | 1.59 | 1.62 | 93.9% |
| Workspaces | AeroSpace | 4 | 10.92 | 11.89 | 96.3% |
| Workspaces | Rektile | 4 | 6.10 | 6.53 | 96.7% |

Each range spans session medians. These are observations on one machine, with too few independent sessions to estimate precise population intervals.

## Active process cost

| Task | Manager | CPU ms/action | Footprint MiB | Peak MiB | RSS MiB | Frame events/action |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| 2 windows | AeroSpace | 5.36 | 10.69 | 10.78 | 40.95 | 4.00 |
| 2 windows | Rectangle | 1.83 | 7.63 | 7.77 | 32.48 | 4.00 |
| 2 windows | Rektile | 1.16 | 7.91 | 8.11 | 34.11 | 3.50 |
| 6 windows | AeroSpace | 6.61 | 10.75 | 10.84 | 41.00 | 16.00 |
| 6 windows | Rectangle | 2.89 | 7.75 | 7.84 | 32.59 | 16.00 |
| 6 windows | Rektile | 1.68 | 7.95 | 8.03 | 34.16 | 11.50 |
| 12 windows | AeroSpace | 6.86 | 10.83 | 11.02 | 41.09 | 34.00 |
| 12 windows | Rectangle | 3.59 | 7.86 | 8.00 | 32.70 | 34.00 |
| 12 windows | Rektile | 1.91 | 7.98 | 8.06 | 34.20 | 23.50 |
| Snaps | Rectangle | 2.07 | 7.70 | 7.73 | 32.73 | 1.33 |
| Snaps | Rektile | 0.94 | 8.04 | 8.23 | 34.10 | 1.33 |
| Workspaces | AeroSpace | 8.14 | 10.78 | 10.88 | 43.50 | 3.00 |
| Workspaces | Rektile | 1.60 | 8.00 | 8.14 | 34.23 | 3.00 |

Memory columns use medians of end-of-action samples. Peak is the largest sampled footprint. CPU time covers the entire observation interval and excludes the driver and macOS WindowServer.

## Readiness and idle resources

| Task | Manager | Ready ms | Idle seconds | One core | Footprint MiB | RSS MiB | Threads | Wakeups/s |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 2 windows | AeroSpace | 210.60 | 18.8 | 0.004% | 10.70 | 40.98 | 6.0 | 0.16 |
| 2 windows | Rectangle | 108.63 | 18.8 | 0.000% | 7.67 | 32.53 | 5.0 | 0.00 |
| 2 windows | Rektile | 90.19 | 18.8 | 0.001% | 7.92 | 34.11 | 5.5 | 0.05 |
| 6 windows | AeroSpace | 228.88 | 18.8 | 0.001% | 10.77 | 41.02 | 5.5 | 0.16 |
| 6 windows | Rectangle | 106.28 | 18.9 | 0.000% | 7.77 | 32.61 | 5.0 | 0.00 |
| 6 windows | Rektile | 89.50 | 18.8 | 0.023% | 7.94 | 34.14 | 5.5 | 0.32 |
| 12 windows | AeroSpace | 225.56 | 18.8 | 0.001% | 10.87 | 41.13 | 5.5 | 0.16 |
| 12 windows | Rectangle | 116.51 | 18.9 | 0.000% | 7.87 | 32.71 | 5.0 | 0.00 |
| 12 windows | Rektile | 99.48 | 18.7 | 0.026% | 7.99 | 34.21 | 5.0 | 0.32 |
| Snaps | Rectangle | 90.89 | 25.1 | 0.003% | 7.73 | 32.75 | 4.0 | 0.12 |
| Snaps | Rektile | 88.79 | 24.9 | 0.046% | 8.04 | 34.10 | 5.0 | 0.72 |
| Workspaces | AeroSpace | 209.20 | 25.1 | 0.002% | 10.81 | 43.53 | 5.5 | 0.24 |
| Workspaces | Rektile | 91.60 | 25.1 | 0.002% | 8.02 | 34.25 | 6.0 | 0.04 |

Ready is the median from process launch to host readiness, including initial tiling where applicable. Very small idle percentages round to zero over these short samples.

## 2 windows by action, median / p95 in milliseconds

| Action | Per manager | AeroSpace | Rectangle | Rektile |
| --- | --- | ---: | ---: | ---: |
| rows | 90 | 9.38 / 11.69 | 10.09 / 14.84 | 6.74 / 8.69 |
| columns | 90 | 9.22 / 11.41 | 9.67 / 13.75 | 5.89 / 7.21 |

## 6 windows by action, median / p95 in milliseconds

| Action | Per manager | AeroSpace | Rectangle | Rektile |
| --- | --- | ---: | ---: | ---: |
| rows | 72 | 21.06 / 24.86 | 24.03 / 26.70 | 13.72 / 18.93 |
| columns | 72 | 19.24 / 23.40 | 23.77 / 26.70 | 12.93 / 19.30 |

## 12 windows by action, median / p95 in milliseconds

| Action | Per manager | AeroSpace | Rectangle | Rektile |
| --- | --- | ---: | ---: | ---: |
| rows | 72 | 23.00 / 30.88 | 32.00 / 43.27 | 19.60 / 26.24 |
| columns | 72 | 22.75 / 26.06 | 28.93 / 35.10 | 23.52 / 26.99 |

## Snaps by action, median / p95 in milliseconds

| Action | Per manager | Rectangle | Rektile |
| --- | --- | ---: | ---: |
| left-half | 24 | 5.24 / 5.79 | 3.03 / 3.95 |
| right-half | 24 | 4.46 / 6.85 | 1.59 / 1.69 |
| top-half | 24 | 5.79 / 7.05 | 3.74 / 4.37 |
| bottom-half | 24 | 3.69 / 4.65 | 1.46 / 1.72 |
| top-left | 24 | 7.38 / 9.99 | 4.57 / 4.92 |
| bottom-right | 24 | 3.76 / 5.63 | 1.44 / 1.63 |
| top-right | 24 | 3.96 / 5.76 | 1.42 / 1.60 |
| bottom-left | 24 | 3.77 / 5.00 | 1.42 / 1.51 |
| first-third | 24 | 5.99 / 10.30 | 3.90 / 4.16 |
| center-third | 24 | 4.57 / 5.99 | 1.45 / 1.67 |
| last-third | 24 | 4.34 / 6.59 | 1.43 / 1.65 |
| maximize | 24 | 5.94 / 7.92 | 3.63 / 4.33 |

## Workspaces by action, median / p95 in milliseconds

| Action | Per manager | AeroSpace | Rektile |
| --- | --- | ---: | ---: |
| send | 32 | 13.16 / 15.69 | 6.71 / 11.95 |
| switch | 32 | 10.82 / 13.80 | 8.06 / 11.93 |
| follow-home | 32 | 11.81 / 13.19 | 5.59 / 7.23 |
| follow-away | 32 | 10.55 / 12.31 | 4.30 / 4.65 |
| back-home | 32 | 10.40 / 13.09 | 7.42 / 13.88 |
| back-away | 32 | 7.53 / 11.35 | 5.08 / 9.11 |
| follow-return | 32 | 12.18 / 13.47 | 5.64 / 7.65 |
