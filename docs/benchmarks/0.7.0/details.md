# Detailed results

[Overview](README.md) · [Protocol](../../../Benchmarks/Comparison/README.md)

## Completion and latency in milliseconds

| Task | Manager | Passed | Exact | Median | p95 | p99 | First change |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 2 windows | AeroSpace | 300/300 | 150 | 8.85 | 10.22 | 11.60 | 4.05 |
| 2 windows | Rectangle | 300/300 | 150 | 9.94 | 11.15 | 12.33 | 4.54 |
| 2 windows | Spaceman | 300/300 | 150 | 9.62 | 11.16 | 13.68 | 4.74 |
| 2 windows | Spaceman Blood | 300/300 | 150 | 10.38 | 11.92 | 12.36 | 5.38 |
| 2 windows | Rektile | 300/300 | 150 | 6.15 | 7.89 | 8.92 | 2.99 |
| 6 windows | AeroSpace | 240/240 | 120 | 20.66 | 24.65 | 27.69 | 4.19 |
| 6 windows | Rectangle | 240/240 | 120 | 23.84 | 27.76 | 29.06 | 5.98 |
| 6 windows | Spaceman | 240/240 | 120 | 21.61 | 26.17 | 30.83 | 4.95 |
| 6 windows | Spaceman Blood | 240/240 | 120 | 20.73 | 26.40 | 27.35 | 5.54 |
| 6 windows | Rektile | 240/240 | 120 | 12.86 | 18.95 | 20.14 | 2.97 |
| 12 windows | AeroSpace | 240/240 | 0 | 22.64 | 30.11 | 35.39 | 2.65 |
| 12 windows | Rectangle | 240/240 | 120 | 30.68 | 39.82 | 45.18 | 6.66 |
| 12 windows | Spaceman | 240/240 | 120 | 24.84 | 33.09 | 36.21 | 3.65 |
| 12 windows | Spaceman Blood | 240/240 | 120 | 24.98 | 31.81 | 36.51 | 4.31 |
| 12 windows | Rektile | 240/240 | 120 | 20.82 | 25.63 | 27.58 | 3.14 |
| Snaps | Rectangle | 288/288 | 144 | 4.68 | 7.13 | 7.86 | 4.14 |
| Snaps | Rektile | 288/288 | 144 | 1.70 | 4.58 | 5.19 | 1.54 |
| Workspaces | AeroSpace | 224/224 | 0 | 11.93 | 15.09 | 15.55 | 6.79 |
| Workspaces | Spaceman | 224/224 | 0 | 34.71 | 48.64 | 50.12 | 5.72 |
| Workspaces | Spaceman Blood | 224/224 | 0 | 33.98 | 45.94 | 49.55 | 8.97 |
| Workspaces | Rektile | 224/224 | 0 | 6.26 | 11.67 | 12.59 | 1.58 |
| 6 apps | AeroSpace | 240/240 | 120 | 9.03 | 10.65 | 12.02 | 4.87 |
| 6 apps | Rectangle | 240/240 | 120 | 26.00 | 30.19 | 34.16 | 6.55 |
| 6 apps | Spaceman | 240/240 | 120 | 9.53 | 10.93 | 12.61 | 5.59 |
| 6 apps | Spaceman Blood | 240/240 | 120 | 9.52 | 11.16 | 12.15 | 6.18 |
| 6 apps | Rektile | 240/240 | 120 | 6.49 | 8.85 | 10.24 | 1.58 |

The first-change column is the median time to any frame event. Completion requires all target windows to match within one point. Exact counts require zero final error.

## Sensitivity to run order

| Task | Manager | Sessions | Lowest median (ms) | Highest median (ms) | Lowest CPU idle |
| --- | --- | ---: | ---: | ---: | ---: |
| 2 windows | AeroSpace | 5 | 8.72 | 9.45 | 96.5% |
| 2 windows | Rectangle | 5 | 9.75 | 10.35 | 93.5% |
| 2 windows | Spaceman | 5 | 9.42 | 9.76 | 91.3% |
| 2 windows | Spaceman Blood | 5 | 10.13 | 10.96 | 97.3% |
| 2 windows | Rektile | 5 | 6.08 | 6.26 | 93.8% |
| 6 windows | AeroSpace | 5 | 19.64 | 21.30 | 95.2% |
| 6 windows | Rectangle | 5 | 23.02 | 24.86 | 96.4% |
| 6 windows | Spaceman | 5 | 19.62 | 22.26 | 92.3% |
| 6 windows | Spaceman Blood | 5 | 19.42 | 21.45 | 93.5% |
| 6 windows | Rektile | 5 | 12.55 | 13.19 | 95.4% |
| 12 windows | AeroSpace | 5 | 21.28 | 23.16 | 93.1% |
| 12 windows | Rectangle | 5 | 28.04 | 31.77 | 93.6% |
| 12 windows | Spaceman | 5 | 24.06 | 25.86 | 94.0% |
| 12 windows | Spaceman Blood | 5 | 24.56 | 25.59 | 95.6% |
| 12 windows | Rektile | 5 | 19.45 | 21.09 | 86.9% |
| Snaps | Rectangle | 4 | 4.45 | 5.11 | 97.2% |
| Snaps | Rektile | 4 | 1.65 | 1.71 | 93.8% |
| Workspaces | AeroSpace | 4 | 11.84 | 12.02 | 96.9% |
| Workspaces | Spaceman | 4 | 34.15 | 35.00 | 93.0% |
| Workspaces | Spaceman Blood | 4 | 33.46 | 34.15 | 95.5% |
| Workspaces | Rektile | 4 | 6.11 | 6.46 | 97.0% |
| 6 apps | AeroSpace | 5 | 8.89 | 9.15 | 96.2% |
| 6 apps | Rectangle | 5 | 25.52 | 26.61 | 96.4% |
| 6 apps | Spaceman | 5 | 9.44 | 9.60 | 94.8% |
| 6 apps | Spaceman Blood | 5 | 9.33 | 9.59 | 88.5% |
| 6 apps | Rektile | 5 | 6.26 | 7.31 | 95.6% |

Each range spans session medians. These are observations on one machine, with too few independent sessions to estimate precise population intervals.

## Active process cost

| Task | Manager | CPU ms/action | Footprint MiB | Peak MiB | RSS MiB | Frame events/action |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| 2 windows | AeroSpace | 4.94 | 11.00 | 11.30 | 42.64 | 4.00 |
| 2 windows | Rectangle | 1.80 | 7.92 | 8.05 | 32.50 | 4.00 |
| 2 windows | Spaceman | 7.64 | 8.83 | 8.88 | 36.25 | 4.00 |
| 2 windows | Spaceman Blood | 8.95 | 12.88 | 13.03 | 51.66 | 4.00 |
| 2 windows | Rektile | 1.40 | 6.41 | 6.48 | 34.83 | 3.50 |
| 6 windows | AeroSpace | 5.71 | 11.05 | 11.19 | 42.72 | 16.00 |
| 6 windows | Rectangle | 2.90 | 8.02 | 8.14 | 32.59 | 16.00 |
| 6 windows | Spaceman | 7.56 | 8.92 | 9.00 | 36.34 | 16.00 |
| 6 windows | Spaceman Blood | 8.83 | 12.97 | 13.17 | 51.75 | 16.00 |
| 6 windows | Rektile | 1.90 | 6.45 | 6.55 | 34.92 | 11.50 |
| 12 windows | AeroSpace | 5.54 | 11.16 | 11.25 | 42.81 | 34.00 |
| 12 windows | Rectangle | 3.57 | 8.06 | 8.33 | 32.64 | 34.00 |
| 12 windows | Spaceman | 7.52 | 9.16 | 9.25 | 36.58 | 34.00 |
| 12 windows | Spaceman Blood | 8.21 | 13.08 | 13.24 | 51.86 | 34.00 |
| 12 windows | Rektile | 2.15 | 6.50 | 6.66 | 35.09 | 23.50 |
| Snaps | Rectangle | 2.02 | 8.02 | 8.06 | 32.77 | 1.33 |
| Snaps | Rektile | 1.18 | 6.41 | 6.47 | 34.77 | 1.33 |
| Workspaces | AeroSpace | 8.71 | 11.08 | 11.22 | 42.86 | 3.00 |
| Workspaces | Spaceman | 14.64 | 8.89 | 8.98 | 36.39 | 4.00 |
| Workspaces | Spaceman Blood | 13.50 | 12.94 | 13.06 | 51.84 | 4.00 |
| Workspaces | Rektile | 1.93 | 6.49 | 6.63 | 34.97 | 3.00 |
| 6 apps | AeroSpace | 10.23 | 11.61 | 11.64 | 43.22 | 16.00 |
| 6 apps | Rectangle | 2.89 | 8.02 | 8.20 | 32.59 | 16.00 |
| 6 apps | Spaceman | 10.55 | 9.08 | 9.22 | 36.55 | 16.00 |
| 6 apps | Spaceman Blood | 11.86 | 13.09 | 13.24 | 51.88 | 16.00 |
| 6 apps | Rektile | 2.47 | 6.64 | 6.72 | 35.17 | 11.50 |

Memory columns use medians of end-of-action samples. Peak is the largest sampled footprint. CPU time covers the entire observation interval and excludes the driver and macOS WindowServer.

## Readiness and idle resources

| Task | Manager | Ready ms | Idle seconds | One core | Footprint MiB | RSS MiB | Threads | Wakeups/s |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 2 windows | AeroSpace | 123.43 | 31.3 | 0.001% | 11.06 | 42.71 | 5.5 | 0.16 |
| 2 windows | Rectangle | 100.51 | 31.5 | 0.000% | 7.96 | 32.54 | 5.0 | 0.00 |
| 2 windows | Spaceman | 107.23 | 31.4 | 1.179% | 8.84 | 36.27 | 12.0 | 41.11 |
| 2 windows | Spaceman Blood | 127.51 | 31.3 | 1.046% | 12.83 | 51.66 | 14.0 | 40.36 |
| 2 windows | Rektile | 93.73 | 31.4 | 0.061% | 6.38 | 34.84 | 6.5 | 0.32 |
| 6 windows | AeroSpace | 123.18 | 31.4 | 0.002% | 11.09 | 42.75 | 7.0 | 0.16 |
| 6 windows | Rectangle | 104.71 | 31.5 | 0.000% | 8.04 | 32.61 | 5.0 | 0.00 |
| 6 windows | Spaceman | 112.46 | 31.3 | 1.131% | 8.96 | 36.38 | 12.0 | 41.16 |
| 6 windows | Spaceman Blood | 133.74 | 31.4 | 1.061% | 12.91 | 51.74 | 14.0 | 40.12 |
| 6 windows | Rektile | 95.82 | 31.5 | 0.113% | 6.42 | 34.91 | 6.5 | 0.48 |
| 12 windows | AeroSpace | 128.80 | 31.3 | 0.001% | 11.19 | 42.83 | 6.0 | 0.16 |
| 12 windows | Rectangle | 113.92 | 31.3 | 0.000% | 8.09 | 32.66 | 5.0 | 0.00 |
| 12 windows | Spaceman | 123.14 | 31.3 | 1.151% | 9.14 | 36.56 | 11.5 | 41.33 |
| 12 windows | Spaceman Blood | 142.65 | 31.3 | 1.129% | 12.98 | 51.82 | 14.0 | 40.12 |
| 12 windows | Rektile | 102.20 | 31.4 | 0.101% | 6.50 | 35.05 | 6.5 | 0.48 |
| Snaps | Rectangle | 94.67 | 25.0 | 0.004% | 8.05 | 32.81 | 4.0 | 0.16 |
| Snaps | Rektile | 88.96 | 25.2 | 0.235% | 6.43 | 34.78 | 5.0 | 0.99 |
| Workspaces | AeroSpace | 113.32 | 25.2 | 0.001% | 11.13 | 42.91 | 6.0 | 0.20 |
| Workspaces | Spaceman | 104.94 | 25.2 | 1.308% | 8.92 | 36.42 | 12.5 | 41.30 |
| Workspaces | Spaceman Blood | 127.59 | 25.1 | 1.117% | 12.88 | 51.84 | 14.0 | 39.89 |
| Workspaces | Rektile | 88.87 | 25.1 | 0.089% | 6.49 | 34.97 | 6.5 | 0.36 |
| 6 apps | AeroSpace | 156.22 | 31.3 | 0.001% | 11.61 | 43.23 | 12.0 | 0.16 |
| 6 apps | Rectangle | 156.99 | 31.3 | 0.000% | 8.05 | 32.63 | 5.5 | 0.00 |
| 6 apps | Spaceman | 143.62 | 31.4 | 1.231% | 9.09 | 36.56 | 13.0 | 40.99 |
| 6 apps | Spaceman Blood | 180.29 | 31.6 | 1.097% | 13.04 | 51.88 | 14.0 | 39.92 |
| 6 apps | Rektile | 139.99 | 31.3 | 0.120% | 6.60 | 35.12 | 9.5 | 0.54 |

Ready is the median from process launch to host readiness, including initial tiling where applicable. Very small idle percentages round to zero over these short samples.

## 2 windows by action, median / p95 in milliseconds

| Action | Per manager | AeroSpace | Rectangle | Spaceman | Spaceman Blood | Rektile |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| rows | 150 | 8.82 / 10.17 | 9.88 / 11.17 | 9.47 / 10.96 | 10.42 / 11.88 | 6.59 / 8.26 |
| columns | 150 | 8.98 / 10.22 | 10.02 / 11.14 | 9.74 / 11.56 | 10.36 / 11.94 | 5.90 / 6.85 |

## 6 windows by action, median / p95 in milliseconds

| Action | Per manager | AeroSpace | Rectangle | Spaceman | Spaceman Blood | Rektile |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| rows | 120 | 20.90 / 25.22 | 24.02 / 28.14 | 21.19 / 26.72 | 21.19 / 26.39 | 12.95 / 18.63 |
| columns | 120 | 20.34 / 24.19 | 23.75 / 27.36 | 21.72 / 26.10 | 20.09 / 26.52 | 12.56 / 19.22 |

## 12 windows by action, median / p95 in milliseconds

| Action | Per manager | AeroSpace | Rectangle | Spaceman | Spaceman Blood | Rektile |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| rows | 120 | 23.93 / 32.18 | 32.10 / 40.87 | 25.10 / 33.89 | 25.16 / 33.59 | 18.98 / 24.63 |
| columns | 120 | 22.10 / 25.02 | 29.71 / 34.70 | 24.61 / 30.73 | 24.88 / 28.01 | 22.10 / 25.86 |

## Snaps by action, median / p95 in milliseconds

| Action | Per manager | Rectangle | Rektile |
| --- | --- | ---: | ---: |
| left-half | 24 | 5.05 / 6.67 | 2.98 / 3.88 |
| right-half | 24 | 4.38 / 5.17 | 1.70 / 1.83 |
| top-half | 24 | 5.81 / 6.52 | 3.84 / 4.00 |
| bottom-half | 24 | 3.72 / 5.05 | 1.55 / 1.69 |
| top-left | 24 | 7.08 / 7.72 | 4.57 / 5.16 |
| bottom-right | 24 | 3.70 / 4.17 | 1.55 / 1.70 |
| top-right | 24 | 3.75 / 4.63 | 1.54 / 1.70 |
| bottom-left | 24 | 3.72 / 5.14 | 1.52 / 1.78 |
| first-third | 24 | 5.90 / 7.42 | 3.90 / 4.43 |
| center-third | 24 | 4.25 / 5.20 | 1.53 / 1.64 |
| last-third | 24 | 4.32 / 5.04 | 1.50 / 1.58 |
| maximize | 24 | 5.55 / 6.34 | 3.76 / 4.37 |

## Workspaces by action, median / p95 in milliseconds

| Action | Per manager | AeroSpace | Spaceman | Spaceman Blood | Rektile |
| --- | --- | ---: | ---: | ---: | ---: |
| send | 32 | 11.62 / 14.58 | 22.94 / 33.09 | 19.39 / 27.11 | 7.13 / 11.76 |
| switch | 32 | 13.25 / 15.45 | 45.52 / 50.44 | 37.46 / 44.16 | 7.94 / 12.10 |
| follow-home | 32 | 12.29 / 13.63 | 32.11 / 39.65 | 33.93 / 40.87 | 5.68 / 7.19 |
| follow-away | 32 | 11.04 / 11.87 | 42.91 / 49.12 | 42.66 / 50.74 | 4.41 / 5.10 |
| back-home | 32 | 11.98 / 14.64 | 35.00 / 42.92 | 30.25 / 36.88 | 7.48 / 12.32 |
| back-away | 32 | 10.01 / 13.50 | 36.40 / 42.81 | 33.58 / 39.53 | 5.11 / 8.65 |
| follow-return | 32 | 12.13 / 13.66 | 32.58 / 40.97 | 33.97 / 38.28 | 6.07 / 8.08 |

## 6 apps by action, median / p95 in milliseconds

| Action | Per manager | AeroSpace | Rectangle | Spaceman | Spaceman Blood | Rektile |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| rows | 120 | 9.14 / 11.01 | 26.25 / 30.53 | 9.44 / 10.98 | 9.51 / 11.16 | 6.50 / 8.96 |
| columns | 120 | 8.96 / 10.52 | 25.71 / 29.16 | 9.58 / 10.92 | 9.55 / 11.00 | 6.49 / 8.78 |
