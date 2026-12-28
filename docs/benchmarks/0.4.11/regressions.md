# Checks for per-action regressions

The sessions alternate between 0.4.10 and 0.4.11. Entries are median / p95 in milliseconds, with mean CPU milliseconds per action in separate columns. Counts are per release. The number of repeats of each command is small. Compare the two versions within this table, separately from the three-way run.

| Task | Action | Attempts | 0.4.10 | 0.4.11 | CPU 0.4.10 | CPU 0.4.11 | Failures old / new |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| workspace | All workspace actions | 224 | 7.75 / 14.15 | 6.49 / 11.70 | 2.843 | 1.603 | 0 / 0 |
| workspace | send | 32 | 8.74 / 13.83 | 6.93 / 11.82 | 3.478 | 1.932 | 0 / 0 |
| workspace | switch | 32 | 9.95 / 13.98 | 7.74 / 11.76 | 3.267 | 1.814 | 0 / 0 |
| workspace | follow-home | 32 | 7.08 / 8.01 | 5.46 / 7.54 | 1.645 | 1.286 | 0 / 0 |
| workspace | follow-away | 32 | 5.66 / 6.20 | 4.25 / 4.91 | 3.221 | 1.266 | 0 / 0 |
| workspace | back-home | 32 | 9.85 / 17.28 | 7.51 / 12.18 | 3.335 | 1.889 | 0 / 0 |
| workspace | back-away | 32 | 6.66 / 11.09 | 5.25 / 9.83 | 3.37 | 1.698 | 0 / 0 |
| workspace | follow-return | 32 | 7.31 / 8.29 | 5.83 / 7.12 | 1.583 | 1.339 | 0 / 0 |
| snap | All snap actions | 288 | 1.55 / 5.53 | 1.60 / 4.68 | 0.952 | 0.945 | 0 / 0 |
| snap | left-half | 24 | 2.85 / 3.91 | 2.98 / 3.87 | 1.148 | 1.018 | 0 / 0 |
| snap | right-half | 24 | 1.57 / 1.72 | 1.59 / 1.73 | 0.889 | 0.938 | 0 / 0 |
| snap | top-half | 24 | 5.12 / 5.38 | 3.76 / 4.46 | 0.993 | 0.96 | 0 / 0 |
| snap | bottom-half | 24 | 1.45 / 1.52 | 1.47 / 1.65 | 0.871 | 0.883 | 0 / 0 |
| snap | top-left | 24 | 4.51 / 4.76 | 4.68 / 5.22 | 0.914 | 0.939 | 0 / 0 |
| snap | bottom-right | 24 | 1.43 / 1.51 | 1.44 / 1.68 | 0.873 | 0.885 | 0 / 0 |
| snap | top-right | 24 | 1.41 / 1.54 | 1.41 / 1.54 | 0.872 | 0.881 | 0 / 0 |
| snap | bottom-left | 24 | 1.42 / 1.54 | 1.42 / 1.57 | 0.89 | 0.892 | 0 / 0 |
| snap | first-third | 24 | 5.59 / 7.11 | 3.93 / 4.26 | 1.038 | 0.98 | 0 / 0 |
| snap | center-third | 24 | 1.40 / 1.51 | 1.46 / 1.64 | 0.919 | 0.969 | 0 / 0 |
| snap | last-third | 24 | 1.38 / 1.63 | 1.41 / 1.61 | 1.006 | 0.996 | 0 / 0 |
| snap | maximize | 24 | 3.63 / 4.20 | 3.59 / 4.21 | 1.009 | 0.998 | 0 / 0 |
