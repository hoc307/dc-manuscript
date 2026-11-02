# Stage 1 PDF→data verification — Batch C

Independent auditor (read-only). Source CSV: `20261102_MA_analysis_ready_v2.csv`. PDF texts under `cursor_audit_20261103/pdf_text/`. Field log: `stage1_batchC.csv`.

## Scope

| Study | DOI | PDF | Pooled effects |
|-------|-----|-----|----------------|
| Carrico 2018 | 10.1016/j.drugalcdep.2018.07.029 | Carrico_2018.txt | 85–86 (n=2) |
| Carrico 2015 | 10.1037/adb0000031 | Carrico_2015.txt | 87–93 (n=7) |
| Mausbach 2007 | 10.1016/j.drugalcdep.2006.08.026 | Mausbach_2007-nihms20570.txt | 94–97 (n=4) |
| Mimiaga 2019-2 (BA) | 10.1080/09540121.2019.1595518 | Mimiaga_2019-AIDS_Care.txt | 98–109 (n=12) |
| Mimiaga 2019-1 (group) | 10.1007/s10508-018-1326-0 | Mimiaga_2019.txt | 110–117 (n=8) |
| Schnall 2022 | 10.1001/jamanetworkopen.2022.31853 | Schnall_et_al_2022.txt | 118–127 (n=10) |

**Total pooled rows audited: 43**

DOI→PDF mapping verified for both Mimiaga papers (BA = AIDS Care; group = Archives).

## Counts (`stage1_batchC.csv`)

| Status | Field-checks |
|--------|--------------|
| match | 368 |
| known_decision | 16 |
| note | 9 |
| mismatch | 4 |
| unverifiable | 6 |
| **Total** | **403** |

- Effects with ≥1 **mismatch**: 4 (103, 106, 109, 118)
- Effects with hard numeric extraction errors (means/SD/SE/events/reported_effect wrong): **0**
- Unverifiable: NIH/RoB coding only (1 flag × 6 studies)

## Known decisions (confirmed, not errors)

1. **Mimiaga 2019-2 (BA) model-based SEs** — Table 4 means(SE) from Poisson/regression; `sd_is_se=SE` correct for effects 102–103, 105–106, 108–109.
2. **Mausbach sample_size 341** — PDF: “340 enrolled… 170… EDGE and 171… D&E”; CSV `341 (170 int / 171 ctrl)` = randomized sum. OK.

## Changelog verification — Schnall sample_size

Changelog corrected `763 (320 int / 339 ctrl)` → `763 (382 int / 381 ctrl)`.

**Verified against Abstract + Fig 1:** 382 intervention / 381 delayed = randomized arms; 320/339 are 3-month completers. All Schnall rows 118–127 carry the corrected sample_size. **Pass.**

## Mismatches with fixes

### M1 — medium: Mimiaga 2019-2 Table 4 `n_ctrl` at 6 months (effects 103, 106, 109)

| Field | CSV | PDF |
|-------|-----|-----|
| `n_ctrl` | 19 | Table 4 = model estimates for n=41 (per-arm NR). 19 = Table 3 **6-month completers** only |

Companion **3-month** Table 4 rows (102, 105, 108) use randomized `n_ctrl=20`. Means/SEs match Table 4 exactly.

**Fix:** Set `n_ctrl=20` (randomized) on effects **103, 106, 109** for ITT consistency with other Table 4 rows. Optionally document that Table 4 analytic n is model/ITT (n=41), not completers.

### M2 — low: Schnall `outcomes_assessed` (effect 118 study-level)

CSV: `CAS, Substance use`. Paper Table 2 also reports **No. of sex partners**, pooled as effects 125–127.

**Fix (optional):** Append `, Sexual partners` to Schnall `outcomes_assessed`.

## Notes (not mismatches)

- **Carrico 2018 reported_effect (86):** CSV signed d −0.46 (−0.86, −0.05) matches Results text; Table 3 prints absolute d 0.46 (0.05, 0.86) per footnote. Direction correct (int lower use).
- **Carrico 2015 (88):** Cohen’s d −0.75 is **within-RAP** change; correctly labeled. Between-group means at 1 month still favor int (2.9 vs 9.1).
- **Carrico 2015 (93):** Partners-on-meth: within-RAP decrease but int mean 0.2 > ctrl 0.0 at 3 months — correctly noted in `reported_effect`.
- **Mimiaga group (113):** AUDIT ctrl CI transcribed as `(2.54, 2.21)` matching PDF typography (likely missing minus on −2.54). Table d=0.03 used (body text says 0.13).
- **Float display:** Schnall 3-mo `mean_ctrl` 1.1 = paper 1.10; several SEs 0.1/0.2 = 0.10/0.20 — values match.
- **Mausbach interaction (97):** t=−2.17, p=.030 confirmed in Results.

## Unverifiable from PDF

- `nih` / `rob` for all six studies — assessor coding, not Stage-1 extractables.

## Study-level fields (extractable) — pass

Ages, sample sizes, session counts/duration (Mausbach 8×90 min; Schnall 21 modules; Mimiaga group 4×2 h), HIV status, countries, timepoint/`fu_weeks` mappings verified where stated in PDFs.

## Bottom line

Batch C numeric extraction is **clean**. Only actionable item is **Mimiaga BA Table 4 `n_ctrl` 19→20** on three 6-month model-based rows; Schnall outcomes label is a minor completeness tweak. Schnall changelog 382/381 confirmed. No PR opened (read-only audit; deliverables are audit artifacts only).
