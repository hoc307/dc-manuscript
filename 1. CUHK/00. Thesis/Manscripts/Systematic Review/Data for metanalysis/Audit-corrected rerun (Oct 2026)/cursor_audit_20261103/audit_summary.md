# Independent SRMA accuracy audit — Nov02c / v2

**Date:** 2026-11-03 (Asia/Hong_Kong)  
**Auditor role:** checking only (no edits to PDFs, CSVs, R, or .docx)  
**Output folder:** `Data for metanalysis/Audit-corrected rerun (Oct 2026)/cursor_audit_20261103/`

## Verdict

**No critical errors.** Primary pooled estimates, multilevel results, and manuscript Table 2 / Abstract / Results numbers rematch `R_outputs_v2/`. Independent Python recomputation of all 87 effect sizes and six REML+HKSJ pools agrees; a full R re-run into `r_rerun/` produced CSVs identical to `R_outputs_v2/`.

**Three major** extraction/label issues remain in the analysis-ready CSV (study-level HIV wording ×2; one excluded-row mean). None change the six primary pooled *g* values as currently computed.

## Scope

| Stage | What was checked |
|-------|------------------|
| 1 | Every `Yes (pooled)` row vs PDF text (`pdftotext`), by DOI→PDF map; changelog v2; Reback 2014 exclusion |
| 2 | Recompute *yi*/*vi* in Python (no R) vs `00_effect_rows_computed.csv` |
| 3 | Six primary REML+HKSJ pools in Python; R script re-run → `r_rerun/` |
| 4 | MS + Supplement plain-text copies vs R outputs (counts, Tables 1–3, Results, Abstract, pub bias) |

**Sources:** `20261102_MA_analysis_ready_v2.csv`, `chemsex_MA_long_audit_corrected.R`, `R_outputs_v2/`, `DAD_MS_Chemsex_SRMA_Nov02c_clean.docx`, `DAD_Supplementary_Chemsex_SRMA_Nov02c_clean.docx`, PDFs under `Full-text pdfs/`.

## Counts by stage and status (curated `audit_log.csv`)

| Stage | match | mismatch | rounding | unverifiable |
|-------|------:|---------:|---------:|-------------:|
| 1 PDF→data | 30 | 5 | 1 | 2 |
| 2 data→ES | 1 | 0 | 0 | 0 |
| 3 ES→pool | 2 | 0 | 0 | 0 |
| 4 R→MS | 5 | 0 | 0 | 0 |
| **Total** | **38** | **5** | **1** | **2** |

Detail flags from batch field-level logs: `audit_log_detail_flags.csv` (20 rows).

Internal consistency confirmed: **28** included studies, **20** pooled study-arm comparisons, **87** effect estimates, **78** comparison-level analysis-set rows.

---

## Mismatches (critical first)

### Critical

*None.*

### Major

1. **Choi 2023 — `hiv_status` (and likely `hiv_status_cat`)**  
   - **File:** `20261102_MA_analysis_ready_v2.csv` (all Choi rows)  
   - **Current:** `100% HIV-negative (self-reported; HIV-positive at baseline excluded…)` with `hiv_status_cat = HIV- or unknown only`  
   - **Correct:** Serostatus not required for eligibility; Table 1 has no HIV column; footnote j excludes HIV+ **only from the HIV-testing analysis** (`choi_et_al_2023.txt`).  
   - **Fix:** Replace with NR/mixed wording; reconsider `hiv_status_cat` (feeds HIV subgroup models). **Does not change primary pooled *g*.**

2. **Coffin 2018 — effect_id 20 `mean_int`**  
   - **Current:** `47.0` (week-12 XRNTX urine positivity %)  
   - **Correct:** **70** (Abstract/Results: positivity 78→**70%** XRNTX, 74→**64%** placebo; `Coffin_2017.txt`). `mean_ctrl=64` already correct; `n_int=47` is completer *n*, not the %.  
   - **Fix:** `mean_int` 47 → 70.  
   - **Impact:** effect_id 20 is **excluded** from pooling (duplicate of primary IRR eid 17). Primary *g* unchanged.

3. **Santos 2016 — `hiv_status` arm labels swapped**  
   - **Current:** `Naltrexone 33.3% (5/15), Placebo 46.7% (7/15)`  
   - **Correct (Table 1, Placebo \| Naltrexone):** Placebo **5 (33.3%)**, Naltrexone **7 (46.7%)**, overall 12 (40%) — `Santos_2016.txt` L294–309.  
   - **Fix:** Swap arm labels. `hiv_status_cat=Mixed` stays. **No change to *yi*.**

### Minor

4. **Schnall 2022 — `outcomes_assessed`:** optional add “Sexual partners” for partner-domain rows.  
5. **Reback 2014 — `age`:** `38.5` matches the n=40 column; Study#3 (n=171) age is 39.9 — clarify. Narrative-only.  
6. **Banbury 2024 effect 4 `sd_se_int`:** 4.9 vs 4.90 (rounding only).

---

## Judgment calls to review

| Item | Note |
|------|------|
| **Colfax 2011 effect 16** | Means/SD pathway (*g*≈−0.32) preferred over author RR (known decision) — not an error. |
| **Choi CAS (effect 3)** | Conditional on chemsex at FU (known decision) — changelog n=7 verified. |
| **Mimiaga 2019 BA `n_ctrl` at 6 mo (eids 103, 106, 109)** | CSV uses Table 3 completers (**19**); Table 4 models are n=41 (21/20). Switching to ITT n=20 changes \|Δ*yi*\|≈0.015. Defensible either way; document choice. |
| **Mimiaga model-based SEs** | Known decision — accepted. |
| **Parsons 2018 n=105** | Imputed when per-timepoint *n* missing — known decision. |
| **Reback 2019 shared AO control** | Full `n_ctrl` in CSV; R halves — known decision / Methods-aligned. |
| **Reback 2010 / Mimiaga 102–103 sign flips** | Higher=better outcomes reversed in R — verified. |
| **Mausbach 341 = 170+171** | Known decision vs 340 enrolled. |
| **Starks FU arm completer *n*** | Only overall completers reported; randomized 56/44 used throughout. |
| **Coffin 2018 eids 18 vs 19** | Two baseline urine rows (n=50 vs n=49); both match source; only non-baseline enter pools. |

---

## Unverifiable

- **Coffin 2020 eids 33–38:** `reported_effect` RRs match Table 3; arm *n*/events blank (expected for ratio pathway).  
- **Starks 2022:** arm-specific completer *n* at 3/6 mo not tabulated.  
- Some OCR-noisy Table 2 cells (Coffin 2018 week-12 %) — narrative Abstract/Results used as authority for eid 20.

---

## Stage 2–3 recomputation

| Check | Result |
|-------|--------|
| Python *yi*/*vi* vs R (87 rows) | All match (max \|Δ*yi*\| 8.5×10⁻⁵) — `stage2_effect_comparison.csv` |
| Python REML+HKSJ × 6 models | Match `01_pooled_results_summary.csv` — `stage3_pool_comparison.csv` |
| `Rscript … corrected` → `r_rerun/` | All 17 analysis CSVs **identical** to `R_outputs_v2/` |

Scripts: `scripts/stage2_recompute_effects.py`, `scripts/stage3_recompute_pools.py`, `scripts/stage1_pdf_verify.py`.

## Stage 4 — manuscript fidelity

- Abstract / Results primary *g*, CI, *p*, I², *k* match R (including Substance earliest −0.17 / 59.5% / p=0.077).  
- Three-level Substance CR2 *p*=0.040 and Egger / trim-and-fill figures match `01b` / `04`.  
- All 78 analysis-set comparison *g* values (2 dp) appear in MS or Supplement.  
- Direction language consistent with *g* < 0 favoring intervention.  
- Banbury labeled **2024** in MS (aligned with changelog).

## Deliverables in this folder

1. `audit_log.csv` — curated checks  
2. `audit_summary.md` — this file  
3. `scripts/` — Python recomputation / helpers  
4. Supporting: `docx_text/`, `pdf_text/`, `r_rerun/`, `stage2_*.csv`, `stage3_*.csv`, batch findings, `pdf_study_map.json`
