# Detailed results

[Overview](README.md) · [Protocol](../../../Benchmarks/Comparison/README.md)

## Completion and latency in milliseconds

| Task | Manager | Passed | Exact | Median | p95 | p99 | First change |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 2 windows | AeroSpace | 240/240 | 120 | 9.17 | 12.07 | 14.31 | 4.26 |
| 2 windows | Rectangle | 240/240 | 120 | 10.11 | 13.65 | 15.24 | 4.70 |
| 2 windows | Spaceman | 240/240 | 120 | 9.99 | 14.12 | 16.80 | 4.94 |
| 2 windows | Rektile | 240/240 | 120 | 6.71 | 10.12 | 13.27 | 3.04 |
| 6 windows | AeroSpace | 192/192 | 96 | 19.28 | 24.36 | 26.27 | 4.02 |
| 6 windows | Rectangle | 192/192 | 96 | 24.51 | 29.80 | 35.55 | 5.98 |
| 6 windows | Spaceman | 192/192 | 96 | 21.20 | 26.49 | 28.61 | 4.77 |
| 6 windows | Rektile | 192/192 | 96 | 13.39 | 19.56 | 20.99 | 2.91 |
| 12 windows | AeroSpace | 192/192 | 0 | 22.51 | 30.81 | 36.29 | 2.57 |
| 12 windows | Rectangle | 192/192 | 96 | 31.22 | 41.61 | 48.93 | 6.32 |
| 12 windows | Spaceman | 192/192 | 96 | 24.47 | 33.67 | 41.07 | 3.41 |
| 12 windows | Rektile | 192/192 | 96 | 21.77 | 28.36 | 36.73 | 2.74 |
| Snaps | Rectangle | 288/288 | 144 | 4.93 | 8.87 | 10.27 | 4.31 |
| Snaps | Rektile | 288/288 | 144 | 1.65 | 4.99 | 6.87 | 1.51 |
| Workspaces | AeroSpace | 168/168 | 0 | 12.13 | 17.33 | 19.41 | 7.53 |
| Workspaces | Spaceman | 168/168 | 0 | 35.40 | 51.38 | 56.93 | 5.76 |
| Workspaces | Rektile | 168/168 | 0 | 6.85 | 12.65 | 15.30 | 1.47 |

The first-change column is the median time to any frame event. Completion requires all target windows to match within one point. Exact counts require zero final error.

## Sensitivity to run order

| Task | Manager | Sessions | Lowest median (ms) | Highest median (ms) | Lowest CPU idle |
| --- | --- | ---: | ---: | ---: | ---: |
| 2 windows | AeroSpace | 4 | 8.79 | 9.69 | 92.8% |
| 2 windows | Rectangle | 4 | 9.84 | 10.67 | 90.2% |
| 2 windows | Spaceman | 4 | 9.67 | 10.68 | 92.3% |
| 2 windows | Rektile | 4 | 6.20 | 7.44 | 92.8% |
| 6 windows | AeroSpace | 4 | 18.36 | 20.07 | 89.1% |
| 6 windows | Rectangle | 4 | 23.72 | 25.09 | 91.5% |
| 6 windows | Spaceman | 4 | 20.43 | 22.21 | 90.8% |
| 6 windows | Rektile | 4 | 12.53 | 15.12 | 90.0% |
| 12 windows | AeroSpace | 4 | 21.92 | 22.78 | 90.9% |
| 12 windows | Rectangle | 4 | 30.03 | 32.11 | 92.1% |
| 12 windows | Spaceman | 4 | 23.85 | 26.21 | 89.4% |
| 12 windows | Rektile | 4 | 19.72 | 22.39 | 92.8% |
| Snaps | Rectangle | 4 | 4.49 | 5.82 | 91.5% |
| Snaps | Rektile | 4 | 1.56 | 1.79 | 93.5% |
| Workspaces | AeroSpace | 3 | 11.45 | 12.31 | 91.3% |
| Workspaces | Spaceman | 3 | 33.52 | 37.30 | 90.2% |
| Workspaces | Rektile | 3 | 6.40 | 7.26 | 92.2% |

Each range spans session medians. These are observations on one machine, with too few independent sessions to estimate precise population intervals.

## Active process cost

| Task | Manager | CPU ms/action | Footprint MiB | Peak MiB | RSS MiB | Frame events/action |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| 2 windows | AeroSpace | 4.61 | 10.56 | 10.70 | 42.61 | 4.00 |
| 2 windows | Rectangle | 1.71 | 7.45 | 7.56 | 32.39 | 4.00 |
| 2 windows | Spaceman | 7.38 | 8.19 | 8.42 | 35.98 | 4.00 |
| 2 windows | Rektile | 1.19 | 5.80 | 5.88 | 34.17 | 3.50 |
| 6 windows | AeroSpace | 5.15 | 10.64 | 10.73 | 42.69 | 16.00 |
| 6 windows | Rectangle | 2.77 | 7.52 | 7.66 | 32.45 | 16.00 |
| 6 windows | Spaceman | 7.17 | 8.31 | 8.39 | 36.11 | 16.00 |
| 6 windows | Rektile | 1.55 | 5.85 | 5.94 | 34.25 | 11.50 |
| 12 windows | AeroSpace | 5.44 | 10.69 | 10.83 | 42.72 | 34.00 |
| 12 windows | Rectangle | 3.33 | 7.58 | 7.70 | 32.53 | 34.00 |
| 12 windows | Spaceman | 7.13 | 8.52 | 8.74 | 36.31 | 34.00 |
| 12 windows | Rektile | 1.88 | 5.88 | 5.97 | 34.30 | 23.50 |
| Snaps | Rectangle | 1.98 | 7.48 | 7.52 | 32.59 | 1.33 |
| Snaps | Rektile | 0.99 | 5.71 | 5.88 | 34.08 | 1.33 |
| Workspaces | AeroSpace | 8.13 | 10.58 | 10.72 | 42.72 | 3.00 |
| Workspaces | Spaceman | 13.16 | 8.28 | 8.31 | 36.16 | 4.00 |
| Workspaces | Rektile | 1.67 | 5.81 | 5.92 | 34.22 | 3.00 |

Memory columns use medians of end-of-action samples. Peak is the largest sampled footprint. CPU time covers the entire observation interval and excludes the driver and macOS WindowServer.

## Readiness and idle resources

| Task | Manager | Ready ms | Idle seconds | One core | Footprint MiB | RSS MiB | Threads | Wakeups/s |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 2 windows | AeroSpace | 127.25 | 25.0 | 0.001% | 10.63 | 42.66 | 6.0 | 0.16 |
| 2 windows | Rectangle | 110.59 | 25.1 | 0.000% | 7.52 | 32.45 | 4.5 | 0.04 |
| 2 windows | Spaceman | 108.11 | 25.0 | 1.175% | 8.19 | 35.98 | 12.0 | 41.25 |
| 2 windows | Rektile | 100.12 | 25.1 | 0.072% | 5.77 | 34.16 | 6.0 | 0.28 |
| 6 windows | AeroSpace | 126.56 | 25.0 | 0.001% | 10.64 | 42.68 | 5.5 | 0.16 |
| 6 windows | Rectangle | 109.00 | 24.9 | 0.000% | 7.53 | 32.47 | 4.5 | 0.00 |
| 6 windows | Spaceman | 115.22 | 25.1 | 1.070% | 8.27 | 36.06 | 12.0 | 41.16 |
| 6 windows | Rektile | 100.13 | 25.0 | 0.075% | 5.81 | 34.23 | 5.0 | 0.56 |
| 12 windows | AeroSpace | 135.49 | 25.0 | 0.001% | 10.75 | 42.77 | 6.0 | 0.16 |
| 12 windows | Rectangle | 129.59 | 25.1 | 0.000% | 7.59 | 32.53 | 5.5 | 0.00 |
| 12 windows | Spaceman | 129.59 | 25.1 | 1.142% | 8.54 | 36.33 | 12.0 | 41.29 |
| 12 windows | Rektile | 110.96 | 24.9 | 0.086% | 5.83 | 34.26 | 6.0 | 0.56 |
| Snaps | Rectangle | 97.37 | 25.1 | 0.002% | 7.52 | 32.64 | 4.0 | 0.12 |
| Snaps | Rektile | 98.56 | 25.1 | 0.132% | 5.75 | 34.09 | 5.0 | 0.96 |
| Workspaces | AeroSpace | 126.69 | 18.9 | 0.002% | 10.60 | 42.75 | 5.5 | 0.26 |
| Workspaces | Spaceman | 114.05 | 18.8 | 1.275% | 8.28 | 36.16 | 12.0 | 41.44 |
| Workspaces | Rektile | 109.45 | 18.8 | 0.092% | 5.80 | 34.21 | 6.0 | 0.32 |

Ready is the median from process launch to host readiness, including initial tiling where applicable. Very small idle percentages round to zero over these short samples.

## 2 windows by action, median / p95 in milliseconds

| Action | Per manager | AeroSpace | Rectangle | Spaceman | Rektile |
| --- | --- | ---: | ---: | ---: | ---: |
| rows | 120 | 9.02 / 11.46 | 10.21 / 13.55 | 9.93 / 14.52 | 6.98 / 11.28 |
| columns | 120 | 9.36 / 12.58 | 10.05 / 13.65 | 10.02 / 13.66 | 6.38 / 9.93 |

## 6 windows by action, median / p95 in milliseconds

| Action | Per manager | AeroSpace | Rectangle | Spaceman | Rektile |
| --- | --- | ---: | ---: | ---: | ---: |
| rows | 96 | 19.66 / 24.63 | 25.08 / 31.50 | 21.31 / 26.91 | 13.37 / 19.08 |
| columns | 96 | 18.82 / 23.79 | 23.73 / 27.95 | 21.01 / 26.13 | 13.53 / 19.71 |

## 12 windows by action, median / p95 in milliseconds

| Action | Per manager | AeroSpace | Rectangle | Spaceman | Rektile |
| --- | --- | ---: | ---: | ---: | ---: |
| rows | 96 | 24.19 / 32.61 | 33.79 / 42.58 | 26.43 / 37.20 | 19.63 / 29.72 |
| columns | 96 | 21.91 / 25.34 | 28.81 / 34.49 | 24.01 / 27.18 | 23.18 / 27.52 |

## Snaps by action, median / p95 in milliseconds

| Action | Per manager | Rectangle | Rektile |
| --- | --- | ---: | ---: |
| left-half | 24 | 5.07 / 6.28 | 2.89 / 3.53 |
| right-half | 24 | 4.75 / 8.90 | 1.52 / 1.79 |
| top-half | 24 | 5.81 / 8.80 | 3.96 / 5.22 |
| bottom-half | 24 | 3.74 / 4.53 | 1.46 / 1.56 |
| top-left | 24 | 7.24 / 10.56 | 4.69 / 6.73 |
| bottom-right | 24 | 3.72 / 4.97 | 1.43 / 1.68 |
| top-right | 24 | 3.87 / 8.51 | 1.49 / 1.82 |
| bottom-left | 24 | 4.08 / 6.16 | 1.44 / 1.74 |
| first-third | 24 | 5.94 / 9.47 | 3.96 / 6.43 |
| center-third | 24 | 4.66 / 6.92 | 1.50 / 1.87 |
| last-third | 24 | 4.81 / 7.87 | 1.46 / 1.82 |
| maximize | 24 | 5.93 / 9.11 | 3.70 / 5.42 |

## Workspaces by action, median / p95 in milliseconds

| Action | Per manager | AeroSpace | Spaceman | Rektile |
| --- | --- | ---: | ---: | ---: |
| send | 24 | 13.52 / 15.96 | 21.12 / 29.34 | 7.12 / 13.55 |
| switch | 24 | 13.38 / 19.22 | 45.15 / 51.45 | 8.64 / 14.06 |
| follow-home | 24 | 12.27 / 16.96 | 32.36 / 41.78 | 5.92 / 8.99 |
| follow-away | 24 | 10.80 / 13.94 | 45.30 / 56.13 | 4.77 / 6.56 |
| back-home | 24 | 12.14 / 16.98 | 35.40 / 42.96 | 7.64 / 15.69 |
| back-away | 24 | 10.31 / 15.33 | 38.96 / 52.93 | 6.35 / 12.41 |
| follow-return | 24 | 12.19 / 16.94 | 32.57 / 38.99 | 6.51 / 9.05 |
