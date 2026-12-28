# Detailed results

[Overview](README.md) · [Protocol](../../../Benchmarks/Comparison/README.md)

## Completion and latency in milliseconds

| Task | Manager | Passed | Exact | Median | p95 | p99 | First change |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 2 windows | AeroSpace | 180/180 | 90 | 7.43 | 12.88 | 14.67 | 3.91 |
| 2 windows | Rectangle | 180/180 | 90 | 7.76 | 13.66 | 15.37 | 3.74 |
| 2 windows | Rektile | 180/180 | 90 | 6.45 | 12.07 | 14.61 | 2.11 |
| 6 windows | AeroSpace | 144/144 | 72 | 13.53 | 23.74 | 31.03 | 3.42 |
| 6 windows | Rectangle | 144/144 | 72 | 16.23 | 27.94 | 35.50 | 4.47 |
| 6 windows | Rektile | 144/144 | 72 | 12.07 | 26.21 | 29.80 | 1.93 |
| 12 windows | AeroSpace | 144/144 | 0 | 27.77 | 58.75 | 109.88 | 2.47 |
| 12 windows | Rectangle | 144/144 | 72 | 33.27 | 49.46 | 55.04 | 5.44 |
| 12 windows | Rektile | 144/144 | 72 | 26.89 | 69.11 | 86.61 | 1.69 |
| Snaps | Rectangle | 288/288 | 144 | 4.04 | 7.60 | 9.16 | 3.56 |
| Snaps | Rektile | 288/288 | 144 | 1.30 | 5.65 | 7.07 | 1.25 |
| Workspaces | AeroSpace | 224/224 | 0 | 9.90 | 15.07 | 16.96 | 6.33 |
| Workspaces | Rektile | 224/224 | 0 | 6.73 | 11.31 | 13.90 | 1.36 |

The first-change column is the median time to any frame event. Completion requires all target windows to match within one point. Exact counts require zero final error.

## Sensitivity to run order

| Task | Manager | Sessions | Lowest median (ms) | Highest median (ms) | Lowest CPU idle |
| --- | --- | ---: | ---: | ---: | ---: |
| 2 windows | AeroSpace | 3 | 7.20 | 8.23 | 75.8% |
| 2 windows | Rectangle | 3 | 7.28 | 9.12 | 77.9% |
| 2 windows | Rektile | 3 | 6.27 | 7.47 | 79.9% |
| 6 windows | AeroSpace | 3 | 11.80 | 15.77 | 78.5% |
| 6 windows | Rectangle | 3 | 14.90 | 18.77 | 76.0% |
| 6 windows | Rektile | 3 | 10.35 | 15.40 | 80.7% |
| 12 windows | AeroSpace | 3 | 23.19 | 34.19 | 81.7% |
| 12 windows | Rectangle | 3 | 27.92 | 36.19 | 82.9% |
| 12 windows | Rektile | 3 | 24.43 | 34.14 | 75.3% |
| Snaps | Rectangle | 4 | 3.79 | 4.29 | 80.0% |
| Snaps | Rektile | 4 | 1.20 | 1.32 | 79.5% |
| Workspaces | AeroSpace | 4 | 9.12 | 10.50 | 82.9% |
| Workspaces | Rektile | 4 | 6.59 | 7.07 | 80.8% |

Each range spans session medians. These are observations on one machine, with too few independent sessions to estimate precise population intervals.

## Active process cost

| Task | Manager | CPU ms/action | Footprint MiB | Peak MiB | RSS MiB | Frame events/action |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| 2 windows | AeroSpace | 4.33 | 10.94 | 11.08 | 40.94 | 4.00 |
| 2 windows | Rectangle | 1.31 | 8.00 | 8.14 | 32.67 | 4.00 |
| 2 windows | Rektile | 1.55 | 9.50 | 9.63 | 35.55 | 5.00 |
| 6 windows | AeroSpace | 5.33 | 10.94 | 11.11 | 40.94 | 16.00 |
| 6 windows | Rectangle | 2.12 | 7.97 | 8.16 | 32.67 | 16.00 |
| 6 windows | Rektile | 2.59 | 9.53 | 9.67 | 35.58 | 17.00 |
| 12 windows | AeroSpace | 6.14 | 11.03 | 11.20 | 41.03 | 34.00 |
| 12 windows | Rectangle | 2.52 | 8.08 | 8.19 | 32.77 | 34.00 |
| 12 windows | Rektile | 3.47 | 9.53 | 9.61 | 35.61 | 35.00 |
| Snaps | Rectangle | 1.51 | 8.06 | 8.13 | 32.94 | 1.33 |
| Snaps | Rektile | 1.14 | 8.73 | 8.89 | 34.62 | 1.50 |
| Workspaces | AeroSpace | 6.17 | 10.99 | 11.09 | 43.45 | 3.00 |
| Workspaces | Rektile | 2.28 | 9.48 | 9.67 | 35.58 | 3.00 |

Memory columns use medians of end-of-action samples. Peak is the largest sampled footprint. CPU time covers the entire observation interval and excludes the driver and macOS WindowServer.

## Readiness and idle resources

| Task | Manager | Ready ms | Idle seconds | One core | Footprint MiB | RSS MiB | Threads | Wakeups/s |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 2 windows | AeroSpace | 222.66 | 18.7 | 0.001% | 10.99 | 40.98 | 6.5 | 0.16 |
| 2 windows | Rectangle | 112.49 | 18.7 | 0.000% | 8.04 | 32.71 | 5.0 | 0.00 |
| 2 windows | Rektile | 121.45 | 18.6 | 0.000% | 9.45 | 35.49 | 6.0 | 0.00 |
| 6 windows | AeroSpace | 245.45 | 18.7 | 0.001% | 10.95 | 40.96 | 5.5 | 0.16 |
| 6 windows | Rectangle | 129.04 | 18.7 | 0.000% | 7.99 | 32.68 | 5.0 | 0.00 |
| 6 windows | Rektile | 119.84 | 18.5 | 0.019% | 9.52 | 35.57 | 6.0 | 0.32 |
| 12 windows | AeroSpace | 329.07 | 18.6 | 0.001% | 11.05 | 41.05 | 6.0 | 0.16 |
| 12 windows | Rectangle | 162.06 | 18.7 | 0.001% | 8.07 | 32.76 | 5.0 | 0.00 |
| 12 windows | Rektile | 202.00 | 18.7 | 0.020% | 9.47 | 35.56 | 6.5 | 0.32 |
| Snaps | Rectangle | 114.86 | 25.1 | 0.002% | 8.06 | 32.94 | 4.0 | 0.20 |
| Snaps | Rektile | 127.67 | 24.9 | 0.018% | 8.73 | 34.61 | 6.0 | 0.32 |
| Workspaces | AeroSpace | 243.43 | 24.9 | 0.001% | 10.99 | 43.45 | 5.5 | 0.20 |
| Workspaces | Rektile | 122.93 | 24.9 | 0.000% | 9.48 | 35.55 | 6.0 | 0.00 |

Ready is the median from process launch to host readiness, including initial tiling where applicable. Very small idle percentages round to zero over these short samples.

## 2 windows by action, median / p95 in milliseconds

| Action | Per manager | AeroSpace | Rectangle | Rektile |
| --- | --- | ---: | ---: | ---: |
| rows | 90 | 7.51 / 12.73 | 7.78 / 12.60 | 6.27 / 11.27 |
| columns | 90 | 7.42 / 12.87 | 7.71 / 14.16 | 6.64 / 12.78 |

## 6 windows by action, median / p95 in milliseconds

| Action | Per manager | AeroSpace | Rectangle | Rektile |
| --- | --- | ---: | ---: | ---: |
| rows | 72 | 13.55 / 24.68 | 16.40 / 30.01 | 11.56 / 26.73 |
| columns | 72 | 13.46 / 21.60 | 15.80 / 25.08 | 12.50 / 23.88 |

## 12 windows by action, median / p95 in milliseconds

| Action | Per manager | AeroSpace | Rectangle | Rektile |
| --- | --- | ---: | ---: | ---: |
| rows | 72 | 32.10 / 70.76 | 37.67 / 51.79 | 28.40 / 69.96 |
| columns | 72 | 24.83 / 52.24 | 28.90 / 41.41 | 25.76 / 50.82 |

## Snaps by action, median / p95 in milliseconds

| Action | Per manager | Rectangle | Rektile |
| --- | --- | ---: | ---: |
| left-half | 24 | 4.29 / 8.37 | 2.30 / 3.73 |
| right-half | 24 | 3.91 / 6.21 | 1.19 / 1.37 |
| top-half | 24 | 5.48 / 7.91 | 4.66 / 6.53 |
| bottom-half | 24 | 3.39 / 5.36 | 1.08 / 1.33 |
| top-left | 24 | 5.56 / 8.77 | 3.13 / 5.16 |
| bottom-right | 24 | 3.36 / 5.48 | 0.96 / 1.36 |
| top-right | 24 | 3.32 / 5.80 | 1.15 / 1.33 |
| bottom-left | 24 | 3.19 / 5.56 | 1.23 / 1.36 |
| first-third | 24 | 5.09 / 7.81 | 5.01 / 8.46 |
| center-third | 24 | 4.08 / 6.83 | 1.21 / 1.32 |
| last-third | 24 | 4.11 / 7.73 | 1.17 / 1.33 |
| maximize | 24 | 4.65 / 6.76 | 3.24 / 4.25 |

## Workspaces by action, median / p95 in milliseconds

| Action | Per manager | AeroSpace | Rektile |
| --- | --- | ---: | ---: |
| send | 32 | 11.56 / 16.09 | 7.38 / 11.64 |
| switch | 32 | 9.36 / 14.06 | 7.07 / 12.92 |
| follow-home | 32 | 11.08 / 12.94 | 6.33 / 9.28 |
| follow-away | 32 | 9.85 / 14.29 | 4.98 / 7.80 |
| back-home | 32 | 9.59 / 13.29 | 7.27 / 12.66 |
| back-away | 32 | 7.49 / 10.70 | 6.89 / 11.48 |
| follow-return | 32 | 10.78 / 13.56 | 6.67 / 9.35 |
