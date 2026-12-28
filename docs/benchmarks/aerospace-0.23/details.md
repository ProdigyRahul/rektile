# Detailed results

[Overview](README.md) · [Protocol](../../../Benchmarks/Comparison/README.md)

## Completion and latency in milliseconds

| Task | Manager | Passed | Exact | Median | p95 | p99 | First change |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 2 windows | AeroSpace | 180/180 | 90 | 7.97 | 13.31 | 19.13 | 4.42 |
| 2 windows | Rectangle | 180/180 | 90 | 8.11 | 15.43 | 19.56 | 4.60 |
| 2 windows | Rektile | 180/180 | 90 | 5.79 | 7.49 | 9.09 | 3.14 |
| 6 windows | AeroSpace | 144/144 | 72 | 11.18 | 14.86 | 17.23 | 4.04 |
| 6 windows | Rectangle | 144/144 | 72 | 13.09 | 18.76 | 26.63 | 5.02 |
| 6 windows | Rektile | 144/144 | 72 | 7.96 | 11.27 | 14.78 | 2.98 |
| 12 windows | AeroSpace | 144/144 | 0 | 21.96 | 32.52 | 36.20 | 2.12 |
| 12 windows | Rectangle | 144/144 | 72 | 30.37 | 42.97 | 47.40 | 6.07 |
| 12 windows | Rektile | 144/144 | 72 | 20.58 | 29.12 | 32.29 | 3.00 |
| Snaps | Rectangle | 288/288 | 144 | 4.99 | 6.75 | 8.01 | 4.50 |
| Snaps | Rektile | 288/288 | 144 | 1.81 | 4.55 | 5.45 | 1.70 |
| Workspaces | AeroSpace | 224/224 | 0 | 10.62 | 13.92 | 16.34 | 6.98 |
| Workspaces | Rektile | 224/224 | 0 | 6.02 | 11.23 | 12.59 | 1.72 |

The first-change column is the median time to any frame event. Completion requires all target windows to match within one point. Exact counts require zero final error.

## Sensitivity to run order

| Task | Manager | Sessions | Lowest median (ms) | Highest median (ms) | Lowest CPU idle |
| --- | --- | ---: | ---: | ---: | ---: |
| 2 windows | AeroSpace | 3 | 7.05 | 9.88 | 92.7% |
| 2 windows | Rectangle | 3 | 7.35 | 11.25 | 89.9% |
| 2 windows | Rektile | 3 | 5.75 | 5.83 | 91.8% |
| 6 windows | AeroSpace | 3 | 10.43 | 11.73 | 94.9% |
| 6 windows | Rectangle | 3 | 12.36 | 14.66 | 93.6% |
| 6 windows | Rektile | 3 | 7.45 | 8.72 | 94.2% |
| 12 windows | AeroSpace | 3 | 21.75 | 22.05 | 90.6% |
| 12 windows | Rectangle | 3 | 29.18 | 30.88 | 93.9% |
| 12 windows | Rektile | 3 | 18.88 | 23.86 | 94.5% |
| Snaps | Rectangle | 4 | 4.80 | 5.27 | 89.8% |
| Snaps | Rektile | 4 | 1.64 | 1.85 | 91.3% |
| Workspaces | AeroSpace | 4 | 9.64 | 12.22 | 95.1% |
| Workspaces | Rektile | 4 | 5.86 | 6.80 | 92.2% |

Each range spans session medians. These are observations on one machine, with too few independent sessions to estimate precise population intervals.

## Active process cost

| Task | Manager | CPU ms/action | Footprint MiB | Peak MiB | RSS MiB | Frame events/action |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| 2 windows | AeroSpace | 4.65 | 12.81 | 12.97 | 42.61 | 4.00 |
| 2 windows | Rectangle | 1.77 | 9.58 | 9.81 | 32.48 | 4.00 |
| 2 windows | Rektile | 1.13 | 7.78 | 7.94 | 33.69 | 3.50 |
| 6 windows | AeroSpace | 5.51 | 12.91 | 12.97 | 42.69 | 16.00 |
| 6 windows | Rectangle | 2.59 | 9.66 | 9.75 | 32.45 | 16.00 |
| 6 windows | Rektile | 1.39 | 7.88 | 7.95 | 33.69 | 11.50 |
| 12 windows | AeroSpace | 5.52 | 12.97 | 13.11 | 42.73 | 34.00 |
| 12 windows | Rectangle | 3.45 | 9.70 | 9.84 | 32.50 | 34.00 |
| 12 windows | Rektile | 1.91 | 7.91 | 8.06 | 33.75 | 23.50 |
| Snaps | Rectangle | 2.18 | 9.57 | 9.63 | 32.59 | 1.33 |
| Snaps | Rektile | 0.97 | 7.92 | 8.00 | 33.64 | 1.33 |
| Workspaces | AeroSpace | 8.27 | 12.83 | 12.94 | 42.72 | 3.00 |
| Workspaces | Rektile | 1.63 | 7.86 | 7.92 | 33.73 | 3.00 |

Memory columns use medians of end-of-action samples. Peak is the largest sampled footprint. CPU time covers the entire observation interval and excludes the driver and macOS WindowServer.

## Readiness and idle resources

| Task | Manager | Ready ms | Idle seconds | One core | Footprint MiB | RSS MiB | Threads | Wakeups/s |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 2 windows | AeroSpace | 122.95 | 18.9 | 0.002% | 12.85 | 42.62 | 5.5 | 0.21 |
| 2 windows | Rectangle | 105.40 | 18.7 | 0.000% | 9.62 | 32.51 | 5.0 | 0.00 |
| 2 windows | Rektile | 97.49 | 18.7 | 0.000% | 7.77 | 33.69 | 5.0 | 0.00 |
| 6 windows | AeroSpace | 120.31 | 18.7 | 0.002% | 12.91 | 42.70 | 6.0 | 0.21 |
| 6 windows | Rectangle | 108.46 | 18.9 | 0.000% | 9.67 | 32.47 | 4.5 | 0.00 |
| 6 windows | Rektile | 100.09 | 18.8 | 0.027% | 7.88 | 33.70 | 5.5 | 0.37 |
| 12 windows | AeroSpace | 131.57 | 18.7 | 0.005% | 12.98 | 42.73 | 6.0 | 0.27 |
| 12 windows | Rectangle | 114.83 | 18.9 | 0.000% | 9.73 | 32.52 | 5.0 | 0.00 |
| 12 windows | Rektile | 102.17 | 18.7 | 0.025% | 7.89 | 33.73 | 5.5 | 0.48 |
| Snaps | Rectangle | 96.00 | 25.0 | 0.002% | 9.60 | 32.67 | 4.0 | 0.08 |
| Snaps | Rektile | 96.97 | 25.0 | 0.051% | 7.94 | 33.66 | 5.0 | 0.76 |
| Workspaces | AeroSpace | 115.87 | 25.0 | 0.001% | 12.86 | 42.74 | 5.5 | 0.16 |
| Workspaces | Rektile | 96.05 | 25.0 | 0.002% | 7.84 | 33.72 | 6.0 | 0.04 |

Ready is the median from process launch to host readiness, including initial tiling where applicable. Very small idle percentages round to zero over these short samples.

## 2 windows by action, median / p95 in milliseconds

| Action | Per manager | AeroSpace | Rectangle | Rektile |
| --- | --- | ---: | ---: | ---: |
| rows | 90 | 8.05 / 13.85 | 9.19 / 15.23 | 6.29 / 8.16 |
| columns | 90 | 7.97 / 11.73 | 7.87 / 15.78 | 5.41 / 6.52 |

## 6 windows by action, median / p95 in milliseconds

| Action | Per manager | AeroSpace | Rectangle | Rektile |
| --- | --- | ---: | ---: | ---: |
| rows | 72 | 11.44 / 15.50 | 13.65 / 22.64 | 8.07 / 11.12 |
| columns | 72 | 10.92 / 14.21 | 12.58 / 17.78 | 7.83 / 12.17 |

## 12 windows by action, median / p95 in milliseconds

| Action | Per manager | AeroSpace | Rectangle | Rektile |
| --- | --- | ---: | ---: | ---: |
| rows | 72 | 25.77 / 35.03 | 35.18 / 44.19 | 21.15 / 30.74 |
| columns | 72 | 18.96 / 23.00 | 26.95 / 34.90 | 19.50 / 27.81 |

## Snaps by action, median / p95 in milliseconds

| Action | Per manager | Rectangle | Rektile |
| --- | --- | ---: | ---: |
| left-half | 24 | 5.49 / 6.20 | 2.96 / 3.51 |
| right-half | 24 | 4.84 / 6.42 | 1.79 / 1.91 |
| top-half | 24 | 5.64 / 6.30 | 4.01 / 4.49 |
| bottom-half | 24 | 4.23 / 5.07 | 1.68 / 1.86 |
| top-left | 24 | 6.50 / 8.40 | 4.82 / 5.56 |
| bottom-right | 24 | 4.18 / 4.53 | 1.62 / 1.76 |
| top-right | 24 | 4.24 / 5.29 | 1.57 / 1.77 |
| bottom-left | 24 | 4.05 / 4.73 | 1.62 / 1.85 |
| first-third | 24 | 6.09 / 7.48 | 4.07 / 4.46 |
| center-third | 24 | 4.75 / 6.93 | 1.66 / 1.86 |
| last-third | 24 | 4.92 / 5.77 | 1.59 / 1.77 |
| maximize | 24 | 5.73 / 6.67 | 3.92 / 4.39 |

## Workspaces by action, median / p95 in milliseconds

| Action | Per manager | AeroSpace | Rektile |
| --- | --- | ---: | ---: |
| send | 32 | 9.84 / 14.43 | 7.15 / 12.27 |
| switch | 32 | 11.39 / 14.32 | 7.52 / 11.42 |
| follow-home | 32 | 11.21 / 13.30 | 5.41 / 6.94 |
| follow-away | 32 | 10.26 / 12.27 | 4.56 / 5.16 |
| back-home | 32 | 10.31 / 15.06 | 7.26 / 12.78 |
| back-away | 32 | 8.82 / 13.89 | 5.66 / 8.97 |
| follow-return | 32 | 10.83 / 13.34 | 5.73 / 7.72 |
