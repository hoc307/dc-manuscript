# Stage 1 Batch D — Reback 2019 / 2010 / 2014, Starks 2022

Verified against PDF text extracts in `pdf_text/`.

## Summary

| Study | Rows | Core numeric result |
|-------|-----:|---------------------|
| Reback 2019 | 9 | Table 2 arm Ns and meth-days means match; CAI rows correctly excluded from ES |
| Reback 2010 | 8 | Table 3 JPI → events via round(p×N); N=64/67; higher=better handled in R |
| Starks 2022 | 6 | Table 2 means/SDs and B CIs match; randomized 56/44 |
| Reback 2014 | 8 | Correctly `No (narrative…)`; non-randomized known decision |

## Known decisions (not errors)

- Reback 2019 shared AO: full `n_ctrl` in CSV; R halves per arm.
- Reback 2010 eids 151–158: higher = better (drug-free); sign reversed in analysis.
- Reback 2014: review-included, MA-excluded.

## Minor / judgment

- Reback 2014 `age` 38.5 = n=40 column; n=171 column is 39.9.
- Reback 2014 `sample_size` 211 = 171+40 for one contrast; alternate arm n=46 → 217.
- Starks arm-specific completer *n* at FU not tabulated (overall 82/79 only).

## Unverifiable

- Starks per-arm completer denominators at 3 and 6 months.
