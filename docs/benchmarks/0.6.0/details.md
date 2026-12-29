# Detailed results

[Overview](README.md) · [Protocol](../../../Benchmarks/Comparison/README.md)

## Completion and latency in milliseconds

| Task | Manager | Passed | Exact | Median | p95 | p99 | First change |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 2 windows | AeroSpace | 240/240 | 120 | 9.59 | 13.69 | 15.41 | 4.65 |
| 2 windows | Rectangle | 240/240 | 120 | 10.44 | 14.78 | 16.12 | 5.15 |
| 2 windows | Spaceman | 240/240 | 120 | 10.53 | 13.87 | 15.63 | 5.40 |
| 2 windows | Rektile | 240/240 | 120 | 7.13 | 9.63 | 11.33 | 3.23 |
| 6 windows | AeroSpace | 192/192 | 96 | 19.63 | 25.58 | 27.63 | 3.67 |
| 6 windows | Rectangle | 192/192 | 96 | 24.78 | 30.85 | 34.74 | 5.92 |
| 6 windows | Spaceman | 192/192 | 96 | 21.19 | 27.85 | 30.09 | 4.33 |
| 6 windows | Rektile | 192/192 | 96 | 13.38 | 21.33 | 23.12 | 2.98 |
| 12 windows | AeroSpace | 192/192 | 0 | 25.50 | 35.98 | 42.32 | 2.19 |
| 12 windows | Rectangle | 192/192 | 96 | 34.55 | 48.52 | 52.40 | 6.30 |
| 12 windows | Spaceman | 192/192 | 96 | 26.50 | 37.55 | 45.78 | 3.38 |
| 12 windows | Rektile | 192/192 | 96 | 23.49 | 33.97 | 36.91 | 2.53 |
| Snaps | Rectangle | 288/288 | 144 | 5.68 | 9.92 | 11.13 | 4.87 |
| Snaps | Rektile | 288/288 | 144 | 1.86 | 6.36 | 7.77 | 1.74 |
| Workspaces | AeroSpace | 168/168 | 0 | 12.20 | 16.74 | 17.80 | 7.82 |
| Workspaces | Spaceman | 168/168 | 0 | 39.38 | 53.64 | 58.54 | 7.42 |
| Workspaces | Rektile | 168/168 | 0 | 6.98 | 12.81 | 15.56 | 1.53 |
| 6 apps | AeroSpace | 192/192 | 96 | 9.14 | 11.74 | 15.05 | 4.97 |
| 6 apps | Rectangle | 192/192 | 96 | 26.80 | 34.12 | 37.99 | 6.13 |
| 6 apps | Spaceman | 192/192 | 96 | 9.27 | 12.81 | 14.17 | 5.79 |
| 6 apps | Rektile | 192/192 | 96 | 6.70 | 10.87 | 13.41 | 1.39 |

The first-change column is the median time to any frame event. Completion requires all target windows to match within one point. Exact counts require zero final error.

## Sensitivity to run order

| Task | Manager | Sessions | Lowest median (ms) | Highest median (ms) | Lowest CPU idle |
| --- | --- | ---: | ---: | ---: | ---: |
| 2 windows | AeroSpace | 4 | 9.36 | 9.73 | 93.1% |
| 2 windows | Rectangle | 4 | 10.10 | 10.66 | 92.5% |
| 2 windows | Spaceman | 4 | 10.37 | 10.70 | 93.8% |
| 2 windows | Rektile | 4 | 6.96 | 7.24 | 93.1% |
| 6 windows | AeroSpace | 4 | 18.96 | 20.32 | 90.0% |
| 6 windows | Rectangle | 4 | 24.71 | 25.47 | 84.9% |
| 6 windows | Spaceman | 4 | 20.86 | 21.55 | 92.8% |
| 6 windows | Rektile | 4 | 12.40 | 14.13 | 90.5% |
| 12 windows | AeroSpace | 4 | 23.51 | 27.29 | 86.1% |
| 12 windows | Rectangle | 4 | 32.95 | 35.78 | 90.5% |
| 12 windows | Spaceman | 4 | 25.28 | 28.23 | 82.4% |
| 12 windows | Rektile | 4 | 22.54 | 26.74 | 80.9% |
| Snaps | Rectangle | 4 | 5.39 | 5.81 | 93.4% |
| Snaps | Rektile | 4 | 1.79 | 1.96 | 76.8% |
| Workspaces | AeroSpace | 3 | 12.16 | 12.36 | 93.6% |
| Workspaces | Spaceman | 3 | 38.83 | 39.71 | 93.8% |
| Workspaces | Rektile | 3 | 6.61 | 7.21 | 93.3% |
| 6 apps | AeroSpace | 4 | 8.79 | 9.41 | 83.1% |
| 6 apps | Rectangle | 4 | 26.40 | 27.34 | 85.6% |
| 6 apps | Spaceman | 4 | 9.09 | 9.70 | 86.2% |
| 6 apps | Rektile | 4 | 6.44 | 7.02 | 79.4% |

Each range spans session medians. These are observations on one machine, with too few independent sessions to estimate precise population intervals.

## Active process cost

| Task | Manager | CPU ms/action | Footprint MiB | Peak MiB | RSS MiB | Frame events/action |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| 2 windows | AeroSpace | 4.49 | 10.88 | 11.00 | 42.59 | 4.00 |
| 2 windows | Rectangle | 1.72 | 7.91 | 8.02 | 32.53 | 4.00 |
| 2 windows | Spaceman | 7.44 | 8.72 | 8.81 | 36.19 | 4.00 |
| 2 windows | Rektile | 1.25 | 6.23 | 6.31 | 34.61 | 3.50 |
| 6 windows | AeroSpace | 5.03 | 10.95 | 11.06 | 42.66 | 16.00 |
| 6 windows | Rectangle | 2.74 | 7.91 | 8.17 | 32.53 | 16.00 |
| 6 windows | Spaceman | 7.33 | 8.83 | 8.94 | 36.30 | 16.00 |
| 6 windows | Rektile | 1.63 | 6.19 | 6.36 | 34.61 | 11.50 |
| 12 windows | AeroSpace | 5.37 | 11.05 | 11.19 | 42.77 | 34.00 |
| 12 windows | Rectangle | 3.45 | 7.95 | 8.05 | 32.58 | 34.00 |
| 12 windows | Spaceman | 7.25 | 9.00 | 9.11 | 36.47 | 34.00 |
| 12 windows | Rektile | 1.94 | 6.25 | 6.36 | 34.73 | 23.50 |
| Snaps | Rectangle | 2.16 | 7.88 | 7.92 | 32.70 | 1.33 |
| Snaps | Rektile | 1.18 | 6.17 | 6.25 | 34.48 | 1.33 |
| Workspaces | AeroSpace | 8.15 | 10.94 | 11.08 | 42.77 | 3.00 |
| Workspaces | Spaceman | 14.58 | 8.75 | 8.80 | 36.30 | 4.00 |
| Workspaces | Rektile | 1.78 | 6.16 | 6.23 | 34.62 | 3.00 |
| 6 apps | AeroSpace | 9.76 | 11.49 | 11.53 | 43.17 | 16.00 |
| 6 apps | Rectangle | 2.69 | 7.94 | 8.05 | 32.56 | 16.00 |
| 6 apps | Spaceman | 11.05 | 8.91 | 9.03 | 36.42 | 16.00 |
| 6 apps | Rektile | 2.06 | 6.36 | 6.52 | 34.91 | 11.50 |

Memory columns use medians of end-of-action samples. Peak is the largest sampled footprint. CPU time covers the entire observation interval and excludes the driver and macOS WindowServer.

## Readiness and idle resources

| Task | Manager | Ready ms | Idle seconds | One core | Footprint MiB | RSS MiB | Threads | Wakeups/s |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 2 windows | AeroSpace | 128.66 | 25.1 | 0.001% | 10.94 | 42.65 | 6.0 | 0.16 |
| 2 windows | Rectangle | 114.11 | 25.0 | 0.001% | 7.91 | 32.54 | 5.0 | 0.04 |
| 2 windows | Spaceman | 116.30 | 25.0 | 1.203% | 8.73 | 36.20 | 11.5 | 41.00 |
| 2 windows | Rektile | 103.10 | 24.9 | 0.076% | 6.19 | 34.61 | 6.5 | 0.36 |
| 6 windows | AeroSpace | 130.56 | 25.1 | 0.001% | 10.99 | 42.68 | 6.5 | 0.16 |
| 6 windows | Rectangle | 121.91 | 25.0 | 0.000% | 7.93 | 32.55 | 4.5 | 0.00 |
| 6 windows | Spaceman | 126.96 | 25.1 | 1.178% | 8.88 | 36.34 | 12.0 | 41.20 |
| 6 windows | Rektile | 108.91 | 25.1 | 0.090% | 6.17 | 34.61 | 7.0 | 0.48 |
| 12 windows | AeroSpace | 156.09 | 25.1 | 0.001% | 11.06 | 42.77 | 6.5 | 0.16 |
| 12 windows | Rectangle | 142.50 | 25.1 | 0.000% | 7.96 | 32.59 | 4.5 | 0.00 |
| 12 windows | Spaceman | 133.34 | 25.2 | 1.104% | 8.94 | 36.41 | 12.5 | 41.06 |
| 12 windows | Rektile | 115.99 | 24.9 | 0.083% | 6.24 | 34.71 | 6.5 | 0.48 |
| Snaps | Rectangle | 105.59 | 25.0 | 0.002% | 7.92 | 32.73 | 4.0 | 0.12 |
| Snaps | Rektile | 103.26 | 25.0 | 0.177% | 6.19 | 34.45 | 6.0 | 0.96 |
| Workspaces | AeroSpace | 125.59 | 18.7 | 0.002% | 10.99 | 42.81 | 5.5 | 0.21 |
| Workspaces | Spaceman | 115.22 | 18.8 | 1.313% | 8.78 | 36.33 | 12.0 | 41.02 |
| Workspaces | Rektile | 100.23 | 18.7 | 0.084% | 6.13 | 34.60 | 6.5 | 0.32 |
| 6 apps | AeroSpace | 171.18 | 25.0 | 0.001% | 11.46 | 43.15 | 12.0 | 0.16 |
| 6 apps | Rectangle | 173.82 | 25.0 | 0.000% | 7.93 | 32.55 | 4.5 | 0.00 |
| 6 apps | Spaceman | 153.58 | 25.0 | 1.194% | 8.91 | 36.42 | 12.0 | 41.02 |
| 6 apps | Rektile | 153.37 | 25.0 | 0.112% | 6.31 | 34.84 | 9.0 | 0.64 |

Ready is the median from process launch to host readiness, including initial tiling where applicable. Very small idle percentages round to zero over these short samples.

## 2 windows by action, median / p95 in milliseconds

| Action | Per manager | AeroSpace | Rectangle | Spaceman | Rektile |
| --- | --- | ---: | ---: | ---: | ---: |
| rows | 120 | 9.60 / 13.06 | 10.41 / 14.00 | 10.53 / 14.24 | 7.38 / 9.54 |
| columns | 120 | 9.55 / 13.95 | 10.58 / 14.79 | 10.52 / 13.51 | 6.89 / 9.63 |

## 6 windows by action, median / p95 in milliseconds

| Action | Per manager | AeroSpace | Rectangle | Spaceman | Rektile |
| --- | --- | ---: | ---: | ---: | ---: |
| rows | 96 | 19.92 / 26.17 | 25.75 / 31.11 | 21.87 / 28.27 | 13.42 / 20.57 |
| columns | 96 | 19.05 / 24.45 | 24.49 / 28.77 | 20.40 / 25.72 | 13.25 / 21.79 |

## 12 windows by action, median / p95 in milliseconds

| Action | Per manager | AeroSpace | Rectangle | Spaceman | Rektile |
| --- | --- | ---: | ---: | ---: | ---: |
| rows | 96 | 30.42 / 38.23 | 40.94 / 49.73 | 31.75 / 38.97 | 25.82 / 34.54 |
| columns | 96 | 20.36 / 27.89 | 27.38 / 35.97 | 22.76 / 28.98 | 21.53 / 29.91 |

## Snaps by action, median / p95 in milliseconds

| Action | Per manager | Rectangle | Rektile |
| --- | --- | ---: | ---: |
| left-half | 24 | 5.49 / 8.74 | 3.19 / 4.72 |
| right-half | 24 | 5.29 / 10.10 | 1.75 / 2.03 |
| top-half | 24 | 7.13 / 9.88 | 4.34 / 6.80 |
| bottom-half | 24 | 4.16 / 7.93 | 1.52 / 1.73 |
| top-left | 24 | 8.17 / 11.32 | 5.35 / 7.23 |
| bottom-right | 24 | 4.36 / 6.73 | 1.68 / 1.92 |
| top-right | 24 | 4.65 / 7.43 | 1.71 / 1.98 |
| bottom-left | 24 | 4.56 / 5.86 | 1.69 / 1.94 |
| first-third | 24 | 7.79 / 10.21 | 4.25 / 8.61 |
| center-third | 24 | 5.03 / 7.58 | 1.62 / 1.97 |
| last-third | 24 | 5.33 / 8.06 | 1.75 / 2.06 |
| maximize | 24 | 7.39 / 10.76 | 4.45 / 7.29 |

## Workspaces by action, median / p95 in milliseconds

| Action | Per manager | AeroSpace | Spaceman | Rektile |
| --- | --- | ---: | ---: | ---: |
| send | 24 | 12.88 / 15.62 | 24.33 / 29.82 | 7.87 / 13.46 |
| switch | 24 | 12.83 / 16.92 | 48.47 / 59.22 | 8.16 / 14.06 |
| follow-home | 24 | 11.99 / 16.39 | 34.23 / 44.28 | 6.02 / 7.78 |
| follow-away | 24 | 10.33 / 16.02 | 44.65 / 57.34 | 4.73 / 6.04 |
| back-home | 24 | 14.25 / 15.57 | 38.15 / 46.56 | 8.15 / 15.05 |
| back-away | 24 | 12.61 / 15.08 | 42.74 / 48.28 | 5.75 / 10.41 |
| follow-return | 24 | 11.59 / 17.26 | 37.22 / 45.91 | 6.41 / 10.79 |

## 6 apps by action, median / p95 in milliseconds

| Action | Per manager | AeroSpace | Rectangle | Spaceman | Rektile |
| --- | --- | ---: | ---: | ---: | ---: |
| rows | 96 | 9.49 / 11.71 | 27.82 / 35.86 | 9.31 / 12.51 | 7.05 / 10.03 |
| columns | 96 | 8.65 / 12.16 | 26.13 / 31.74 | 9.23 / 13.10 | 6.16 / 11.10 |
