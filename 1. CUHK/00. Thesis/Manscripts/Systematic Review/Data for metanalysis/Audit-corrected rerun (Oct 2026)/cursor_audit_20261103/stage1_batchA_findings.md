# Stage 1 PDF→data findings — Batch A

Studies: Choi 2023, Banbury 2024, Colfax 2011, Coffin 2018 (XR-NTX), Coffin 2020 (mirtazapine).  
Source CSV: `20261102_MA_analysis_ready_v2.csv` (post-changelog).  
Detail rows: `stage1_batchA.csv`.

## Status counts (audit rows)

| Status | n |
|--------|--:|
| match | 211 |
| mismatch | 2 |
| rounding | 1 |
| unverifiable | 6 |

Effects audited: IDs 1–38 (all `in_meta_analysis` starting with Yes).

## Mismatches (exact fixes)

1. **Choi 2023 / study-level `hiv_status` (major)**  
   - Data: `100% HIV-negative (self-reported; HIV-positive at baseline excluded…)`  
   - Source: eligibility does not require HIV-neg; Table 1 has no serostatus; footnote j says HIV+ at baseline were excluded from the **HIV-testing** analysis only (`choi_et_al_2023.txt` ~L179–182, Table 1, ~L500).  
   - **Fix:** Replace with NR/mixed wording, e.g. `HIV serostatus NR in Table 1; eligibility not HIV-restricted; HIV+ at baseline excluded from HIV-testing outcome only (footnote j)`. Revisit `hiv_status_cat` if it assumed HIV− only.

2. **Coffin 2018 effect_id 20 / `mean_int` (major)**  
   - Data: `47.0` (XRNTX week-12 urine positivity %).  
   - Source: Abstract + Results: positivity declined **78→70%** XRNTX and **74→64%** placebo (`Coffin_2017.txt`). Table 2 OCR shows week 12 `47 (47%)` / `45 (64%)` — conflicts with narrative for XRNTX.  
   - **Fix (prefer Abstract/Results):** `mean_int` **47 → 70**; keep `n_int=47`, `mean_ctrl=64`, `n_ctrl=45`. Re-check against a clean Table 2 image if available.

## Rounding

- **Banbury 2024 effect 4 `sd_se_int`:** 4.9 vs Table 3 **4.90** — trailing zero only; no numeric change needed.

## Unverifiable

- **Coffin 2020 effects 33–38** (`CAS w/ serodiscordant`, `No. male partners`): `reported_effect` RRs match Table 3; **n / events / means blank** and not reconstructible from RR alone (`Coffin_2019.txt` Table 3). Blank fields are expected, not extraction errors.

## Changelog checks (not errors)

| Change | Verdict |
|--------|---------|
| Choi eid 3 `n_int`/`n_total_int` 27→7; CAS 6/7 | Correct (Table 2 FU; footnote l) |
| Choi eid 3 `reported_effect` → group×time OR; n=31 subgroup | Correct |
| Colfax eid 7 baseline n 27→30 | Correct (22/30, 20/30) |
| Coffin 2018 eid 19 events 49/50→38/37 | Correct (78% of 49; 74% of 50) |
| Banbury `study_label` → 2024 | Correct (journal year 2024) |

## Known decisions (not errors)

- **Colfax effect 16:** means/SD used for pooling despite `reported_effect` RR 0.20 — accepted.  
- **Choi CAS (effect 3):** conditional on chemsex at FU (n=31) — accepted.

## Judgment calls

- **Coffin 2018 effects 18 vs 19:** both Yes(pooled) baseline urine rows (denominators 50 vs Week-0 n=49). Values each match source; risk of double-counting if both enter the same pool.  
- **Colfax / Coffin 2018 continuous sexual rows:** visit-specific n not tabulated; randomized N used — reasonable ITT convention.  
- **Choi effect 2 `reported_effect`:** number matches time-by-group OR; label omits “time-by-group” (wording only).

## Measure direction (all match)

Higher = more risk/use for chemsex engagement, chemsex scale, meth-positive urine, UAS/CAS, partner counts.
