# Paper 1 — decisions log

## 2026-12-12 — CES-D primary reporting in points (JAMA Psychiatry style)

**Decision.** Primary CES-D trajectory estimands are reported as **mean differences on the harmonized CES-D sum (points)**, not Wave IV SD units and not unlabeled regression βs. Binary outcomes remain **percentage-point** prevalence differences. Optional standardized mean differences (points ÷ Wave IV weighted SD) are written to an eTable for the Supplement.

**Reason.** JAMA Psychiatry / JAMA Network Instructions for Authors ask for absolute differences with 95% CIs in the outcome’s units for continuous scales; SD/SMD is secondary when a single instrument is used. Doug requested JAMA-typical reporting (2026-12-12).

**Code.** `paper1-psychiatric-disparities.R`: `svyglm` / LMM / MI / sensitivity CES-D models use `cesd`; Figures 1–3 and `Table2_jama.csv` use points / percentage points; `eTable_cesd_gaps_smd.csv` holds SMDs.
