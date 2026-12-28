# Checks for per-action regressions

The sessions alternate between 0.4.11 and 0.4.12. Entries are median / p95 in milliseconds, with mean CPU milliseconds per action in separate columns. Counts are per release. The number of repeats of each command is small. Compare the two versions within this table, separately from the three-way run.

| Task | Action | Attempts | 0.4.11 | 0.4.12 | CPU 0.4.11 | CPU 0.4.12 | Failures old / new |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| workspace | All workspace actions | 224 | 6.36 / 12.05 | 6.47 / 11.84 | 1.6 | 1.637 | 0 / 0 |
| workspace | send | 32 | 7.46 / 12.26 | 6.75 / 11.78 | 1.932 | 1.981 | 0 / 0 |
| workspace | switch | 32 | 7.49 / 14.10 | 7.49 / 11.97 | 1.787 | 1.81 | 0 / 0 |
| workspace | follow-home | 32 | 5.47 / 6.40 | 5.73 / 8.67 | 1.304 | 1.343 | 0 / 0 |
| workspace | follow-away | 32 | 4.33 / 4.79 | 4.22 / 4.76 | 1.271 | 1.287 | 0 / 0 |
| workspace | back-home | 32 | 7.71 / 12.30 | 7.67 / 12.80 | 1.879 | 1.944 | 0 / 0 |
| workspace | back-away | 32 | 5.23 / 8.96 | 5.72 / 11.43 | 1.687 | 1.747 | 0 / 0 |
| workspace | follow-return | 32 | 5.69 / 7.54 | 5.82 / 7.99 | 1.34 | 1.347 | 0 / 0 |
| snap | All snap actions | 288 | 1.59 / 4.51 | 1.59 / 4.56 | 0.938 | 0.947 | 0 / 0 |
| snap | left-half | 24 | 2.89 / 3.69 | 2.90 / 3.80 | 1.097 | 1.059 | 0 / 0 |
| snap | right-half | 24 | 1.57 / 1.77 | 1.59 / 1.67 | 0.882 | 0.955 | 0 / 0 |
| snap | top-half | 24 | 3.74 / 4.42 | 3.70 / 4.26 | 0.954 | 0.96 | 0 / 0 |
| snap | bottom-half | 24 | 1.43 / 1.59 | 1.43 / 1.56 | 0.871 | 0.886 | 0 / 0 |
| snap | top-left | 24 | 4.55 / 5.29 | 4.60 / 5.09 | 0.921 | 0.943 | 0 / 0 |
| snap | bottom-right | 24 | 1.42 / 1.70 | 1.43 / 1.61 | 0.883 | 0.887 | 0 / 0 |
| snap | top-right | 24 | 1.42 / 1.46 | 1.42 / 1.72 | 0.863 | 0.905 | 0 / 0 |
| snap | bottom-left | 24 | 1.41 / 1.60 | 1.41 / 1.53 | 0.899 | 0.879 | 0 / 0 |
| snap | first-third | 24 | 3.90 / 4.10 | 3.91 / 4.06 | 0.941 | 0.959 | 0 / 0 |
| snap | center-third | 24 | 1.44 / 1.60 | 1.44 / 1.62 | 0.949 | 0.921 | 0 / 0 |
| snap | last-third | 24 | 1.40 / 1.59 | 1.40 / 1.51 | 1.007 | 1.035 | 0 / 0 |
| snap | maximize | 24 | 3.64 / 4.09 | 3.60 / 4.01 | 0.982 | 0.975 | 0 / 0 |
