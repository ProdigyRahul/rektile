# Detailed results

[Overview](README.md) · [Protocol](../../../Benchmarks/Comparison/README.md)

## Completion and latency in milliseconds

| Task | Manager | Passed | Exact | Median | p95 | p99 | First change |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 2 windows | AeroSpace | 180/180 | 90 | 9.13 | 13.97 | 15.48 | 4.66 |
| 2 windows | Rectangle | 180/180 | 90 | 9.69 | 14.52 | 17.91 | 4.71 |
| 2 windows | Rektile | 180/180 | 90 | 6.40 | 9.76 | 13.11 | 2.99 |
| 6 windows | AeroSpace | 144/144 | 72 | 15.25 | 27.62 | 35.01 | 3.82 |
| 6 windows | Rectangle | 144/144 | 72 | 20.11 | 32.62 | 38.89 | 5.37 |
| 6 windows | Rektile | 144/144 | 72 | 10.82 | 21.38 | 24.34 | 2.81 |
| 12 windows | AeroSpace | 144/144 | 0 | 23.34 | 37.03 | 47.81 | 2.15 |
| 12 windows | Rectangle | 144/144 | 72 | 30.42 | 50.32 | 55.24 | 4.96 |
| 12 windows | Rektile | 144/144 | 72 | 21.32 | 37.09 | 42.81 | 2.46 |
| Snaps | Rectangle | 288/288 | 144 | 5.26 | 8.74 | 11.01 | 4.62 |
| Snaps | Rektile | 288/288 | 144 | 1.64 | 6.73 | 10.29 | 1.55 |
| Workspaces | AeroSpace | 224/224 | 0 | 11.54 | 15.33 | 17.42 | 7.50 |
| Workspaces | Rektile | 224/224 | 0 | 8.02 | 13.87 | 17.79 | 2.38 |

The first-change column is the median time to any frame event. Completion requires all target windows to match within one point. Exact counts require zero final error.

## Sensitivity to run order

| Task | Manager | Sessions | Lowest median (ms) | Highest median (ms) | Lowest CPU idle |
| --- | --- | ---: | ---: | ---: | ---: |
| 2 windows | AeroSpace | 3 | 8.69 | 9.55 | 87.0% |
| 2 windows | Rectangle | 3 | 9.31 | 10.02 | 90.6% |
| 2 windows | Rektile | 3 | 6.12 | 6.54 | 89.7% |
| 6 windows | AeroSpace | 3 | 14.52 | 15.64 | 91.0% |
| 6 windows | Rectangle | 3 | 18.70 | 20.88 | 91.1% |
| 6 windows | Rektile | 3 | 10.78 | 10.90 | 90.2% |
| 12 windows | AeroSpace | 3 | 23.09 | 24.15 | 90.8% |
| 12 windows | Rectangle | 3 | 29.62 | 32.59 | 89.3% |
| 12 windows | Rektile | 3 | 20.42 | 22.67 | 90.6% |
| Snaps | Rectangle | 4 | 5.14 | 5.44 | 90.1% |
| Snaps | Rektile | 4 | 1.61 | 1.68 | 89.5% |
| Workspaces | AeroSpace | 4 | 11.25 | 11.87 | 89.1% |
| Workspaces | Rektile | 4 | 7.22 | 8.52 | 90.7% |

Each range spans session medians. These are observations on one machine, with too few independent sessions to estimate precise population intervals.

## Active process cost

| Task | Manager | CPU ms/action | Footprint MiB | Peak MiB | RSS MiB | Frame events/action |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| 2 windows | AeroSpace | 5.01 | 10.95 | 11.08 | 40.95 | 4.00 |
| 2 windows | Rectangle | 1.68 | 7.94 | 8.11 | 32.61 | 4.00 |
| 2 windows | Rektile | 1.01 | 8.27 | 8.31 | 34.31 | 3.50 |
| 6 windows | AeroSpace | 5.95 | 11.06 | 11.13 | 41.05 | 16.00 |
| 6 windows | Rectangle | 2.63 | 8.06 | 8.20 | 32.73 | 16.00 |
| 6 windows | Rektile | 1.36 | 8.31 | 8.47 | 34.33 | 11.50 |
| 12 windows | AeroSpace | 6.51 | 11.08 | 11.16 | 41.06 | 34.00 |
| 12 windows | Rectangle | 3.01 | 8.14 | 8.28 | 32.81 | 34.00 |
| 12 windows | Rektile | 1.77 | 8.38 | 8.48 | 34.42 | 23.50 |
| Snaps | Rectangle | 2.04 | 8.00 | 8.11 | 32.86 | 1.33 |
| Snaps | Rektile | 0.83 | 8.56 | 8.64 | 34.48 | 1.50 |
| Workspaces | AeroSpace | 7.23 | 11.03 | 11.13 | 43.48 | 3.00 |
| Workspaces | Rektile | 2.57 | 8.48 | 8.58 | 34.55 | 3.00 |

Memory columns use medians of end-of-action samples. Peak is the largest sampled footprint. CPU time covers the entire observation interval and excludes the driver and macOS WindowServer.

## Readiness and idle resources

| Task | Manager | Ready ms | Idle seconds | One core | Footprint MiB | RSS MiB | Threads | Wakeups/s |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 2 windows | AeroSpace | 224.84 | 18.7 | 0.001% | 10.96 | 40.98 | 6.0 | 0.16 |
| 2 windows | Rectangle | 123.23 | 18.7 | 0.000% | 7.99 | 32.66 | 5.0 | 0.00 |
| 2 windows | Rektile | 119.86 | 18.8 | 0.000% | 8.29 | 34.33 | 6.0 | 0.00 |
| 6 windows | AeroSpace | 245.18 | 18.8 | 0.001% | 11.08 | 41.06 | 5.5 | 0.16 |
| 6 windows | Rectangle | 136.23 | 18.6 | 0.000% | 8.09 | 32.78 | 5.5 | 0.00 |
| 6 windows | Rektile | 117.94 | 18.7 | 0.023% | 8.32 | 34.34 | 5.0 | 0.32 |
| 12 windows | AeroSpace | 253.28 | 18.6 | 0.004% | 11.10 | 41.09 | 5.5 | 0.21 |
| 12 windows | Rectangle | 147.58 | 18.7 | 0.000% | 8.16 | 32.83 | 4.5 | 0.00 |
| 12 windows | Rektile | 133.44 | 18.7 | 0.029% | 8.37 | 34.41 | 5.0 | 0.37 |
| Snaps | Rectangle | 118.74 | 25.0 | 0.003% | 8.03 | 32.89 | 4.0 | 0.16 |
| Snaps | Rektile | 116.23 | 24.8 | 0.045% | 8.59 | 34.52 | 5.0 | 0.68 |
| Workspaces | AeroSpace | 234.63 | 25.0 | 0.002% | 11.07 | 43.52 | 5.5 | 0.28 |
| Workspaces | Rektile | 121.61 | 24.8 | 0.001% | 8.44 | 34.53 | 6.0 | 0.04 |

Ready is the median from process launch to host readiness, including initial tiling where applicable. Very small idle percentages round to zero over these short samples.

## 2 windows by action, median / p95 in milliseconds

| Action | Per manager | AeroSpace | Rectangle | Rektile |
| --- | --- | ---: | ---: | ---: |
| rows | 90 | 9.38 / 14.01 | 9.76 / 15.34 | 6.87 / 11.01 |
| columns | 90 | 8.91 / 13.92 | 9.66 / 13.69 | 5.97 / 8.68 |

## 6 windows by action, median / p95 in milliseconds

| Action | Per manager | AeroSpace | Rectangle | Rektile |
| --- | --- | ---: | ---: | ---: |
| rows | 72 | 15.94 / 29.50 | 20.88 / 35.47 | 11.36 / 21.60 |
| columns | 72 | 14.50 / 23.85 | 19.43 / 29.08 | 10.40 / 18.98 |

## 12 windows by action, median / p95 in milliseconds

| Action | Per manager | AeroSpace | Rectangle | Rektile |
| --- | --- | ---: | ---: | ---: |
| rows | 72 | 27.99 / 39.87 | 44.01 / 53.65 | 23.71 / 38.74 |
| columns | 72 | 21.43 / 27.01 | 25.65 / 34.27 | 19.47 / 33.76 |

## Snaps by action, median / p95 in milliseconds

| Action | Per manager | Rectangle | Rektile |
| --- | --- | ---: | ---: |
| left-half | 24 | 5.91 / 8.88 | 2.99 / 5.36 |
| right-half | 24 | 5.09 / 8.08 | 1.43 / 1.91 |
| top-half | 24 | 6.28 / 8.42 | 5.32 / 6.90 |
| bottom-half | 24 | 4.23 / 6.13 | 1.41 / 1.88 |
| top-left | 24 | 7.83 / 10.43 | 5.02 / 8.12 |
| bottom-right | 24 | 4.78 / 8.12 | 1.36 / 1.78 |
| top-right | 24 | 4.12 / 6.22 | 1.52 / 1.75 |
| bottom-left | 24 | 4.03 / 5.64 | 1.40 / 1.83 |
| first-third | 24 | 6.21 / 9.32 | 5.58 / 11.65 |
| center-third | 24 | 4.66 / 6.95 | 1.32 / 1.69 |
| last-third | 24 | 4.93 / 7.92 | 1.37 / 1.77 |
| maximize | 24 | 5.93 / 8.26 | 3.51 / 5.31 |

## Workspaces by action, median / p95 in milliseconds

| Action | Per manager | AeroSpace | Rektile |
| --- | --- | ---: | ---: |
| send | 32 | 14.21 / 17.62 | 9.30 / 14.77 |
| switch | 32 | 11.97 / 15.31 | 9.50 / 14.50 |
| follow-home | 32 | 11.83 / 15.42 | 7.65 / 10.38 |
| follow-away | 32 | 10.71 / 13.77 | 6.22 / 10.63 |
| back-home | 32 | 10.45 / 15.36 | 8.77 / 18.48 |
| back-away | 32 | 8.87 / 12.45 | 7.44 / 11.81 |
| follow-return | 32 | 11.63 / 14.79 | 6.98 / 10.17 |
