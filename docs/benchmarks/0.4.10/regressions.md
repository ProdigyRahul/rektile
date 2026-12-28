# Checks for per-action regressions

The sessions alternate between 0.4.9 and 0.4.10. Entries are median / p95 in milliseconds, with mean CPU milliseconds per action in separate columns. Counts are per release. The number of repeats of each command is small. Compare the two versions within this table, separately from the three-way run.

| Task | Action | Attempts | 0.4.9 | 0.4.10 | CPU 0.4.9 | CPU 0.4.10 | Failures old / new |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| workspace | All workspace actions | 224 | 7.69 / 14.40 | 7.74 / 14.92 | 2.893 | 2.459 | 0 / 0 |
| workspace | send | 32 | 8.40 / 16.38 | 9.22 / 12.33 | 3.236 | 2.991 | 0 / 0 |
| workspace | switch | 32 | 10.50 / 16.40 | 10.97 / 18.22 | 3.083 | 2.96 | 0 / 0 |
| workspace | follow-home | 32 | 7.20 / 12.28 | 7.03 / 10.58 | 2.295 | 1.362 | 0 / 0 |
| workspace | follow-away | 32 | 5.76 / 7.93 | 6.20 / 7.64 | 3.05 | 2.841 | 0 / 0 |
| workspace | back-home | 32 | 9.39 / 17.74 | 9.04 / 17.99 | 3.148 | 2.825 | 0 / 0 |
| workspace | back-away | 32 | 7.47 / 11.32 | 7.35 / 10.36 | 3.186 | 2.968 | 0 / 0 |
| workspace | follow-return | 32 | 7.22 / 11.25 | 6.79 / 11.63 | 2.255 | 1.267 | 0 / 0 |
| snap | All snap actions | 288 | 1.62 / 6.45 | 1.68 / 7.12 | 1.421 | 0.875 | 0 / 0 |
| snap | left-half | 24 | 3.23 / 6.00 | 2.94 / 4.11 | 1.28 | 0.98 | 0 / 0 |
| snap | right-half | 24 | 1.34 / 1.67 | 1.44 / 1.77 | 1.329 | 0.905 | 0 / 0 |
| snap | top-half | 24 | 4.52 / 6.08 | 5.19 / 9.45 | 1.504 | 0.879 | 0 / 0 |
| snap | bottom-half | 24 | 1.25 / 1.63 | 1.34 / 1.60 | 1.31 | 0.782 | 0 / 0 |
| snap | top-left | 24 | 4.55 / 7.66 | 4.99 / 5.69 | 1.521 | 0.858 | 0 / 0 |
| snap | bottom-right | 24 | 1.40 / 1.75 | 1.46 / 1.74 | 1.393 | 0.817 | 0 / 0 |
| snap | top-right | 24 | 1.44 / 1.81 | 1.47 / 1.74 | 1.382 | 0.827 | 0 / 0 |
| snap | bottom-left | 24 | 1.30 / 1.67 | 1.35 / 1.64 | 1.421 | 0.768 | 0 / 0 |
| snap | first-third | 24 | 5.95 / 10.62 | 5.91 / 10.48 | 1.67 | 0.94 | 0 / 0 |
| snap | center-third | 24 | 1.33 / 1.63 | 1.44 / 1.81 | 1.367 | 0.848 | 0 / 0 |
| snap | last-third | 24 | 1.37 / 1.66 | 1.58 / 1.75 | 1.324 | 1.012 | 0 / 0 |
| snap | maximize | 24 | 3.52 / 5.77 | 3.84 / 7.80 | 1.552 | 0.889 | 0 / 0 |
