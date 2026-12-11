# Paper 1 — decisions log

## 2026-12-12 — Sourcery review fixes (analysis pipeline)

**Decision / fixes applied (no change to pre-registered estimands).** Address Sourcery’s 13 findings in `paper1-psychiatric-disparities.R`:

1. **CES-D scale** — Primary CES-D is the same 3-item sum (blues, depressed, sad; 0–9) at every wave (`cesd_harmonized_3`), so age trajectories are not driven by 4- vs 5-item totals.
2. **MI retention IPW** — Impute Wave I covariates on all GSWGT1>0 Wave I persons (retained and not); fit retention glm each draw; apply IPW only to retained analytic rows.
3. **Adult SO eligibility** — `so_master` is the AID union across identity waves; `has_adult_so` / primary exposure use W4–W6 only (Wave III is time-varying sensitivity only).
4. **Discordance NA** — `ssa_adult` / `ssp_adult` are 0 only when ≥1 relevant report is observed and none positive; otherwise NA (missing does not become concordant).
5. **Disclosure** — Table 1, diagnosis eTable, attempt counts, and discordance tables suppress on distinct person counts (<10); every separately reported count is gated.
6. **MI pooling** — Require ≥2 successful draws; MI failure deletes stale MI artifacts and stops.
7. **Fail-open → fail-closed** — Table 1 / diagnosis / binary change / attempt model errors stop the run rather than writing empty “complete” tables.
8. **Outputs** — Per-run lock on `ADDHEALTH_OUT`; clear tables/figures at start; run stamp written.
9. **Sensitivity design** — Rebase splines on the full design frame, then `subset()` (do not rebuild from filtered rows alone).
10. **LMM CIs** — When prediction SEs fail, export NA confidence limits (not zero-width intervals).
11. **Env booleans** — `parse_env_bool()` accepts 1/0 and true/false; unrecognized values stop.

**Reason.** Sourcery PR review on #1; incorrect weighting/MI/CES-D/suppression would write wrong reproducible estimates into manuscript tables.

## 2026-12-12 — CES-D primary reporting in points (JAMA Psychiatry style)

**Decision.** Primary CES-D trajectory estimands are reported as **mean differences on the harmonized CES-D sum (points)**, not Wave IV SD units and not unlabeled regression βs. Binary outcomes remain **percentage-point** prevalence differences. Optional standardized mean differences (points ÷ Wave IV weighted SD) are written to an eTable for the Supplement.

**Reason.** JAMA Psychiatry / JAMA Network Instructions for Authors ask for absolute differences with 95% CIs in the outcome’s units for continuous scales; SD/SMD is secondary when a single instrument is used. Doug requested JAMA-typical reporting (2026-12-12).

**Code.** `paper1-psychiatric-disparities.R`: `svyglm` / LMM / MI / sensitivity CES-D models use `cesd`; Figures 1–3 and `Table2_jama.csv` use points / percentage points; `eTable_cesd_gaps_smd.csv` holds SMDs.

## 2026-12-12 — Code audit fixes (docs/code_audit_2026-12-12.md)

- **Nativity:** H1GI11 code 7 (legitimate skip: lived at current address since birth) is now coded as born in the US. Previously it was NA, which dropped about 1,000 persons from the IPW and analytic sample.
- **Parental education:** codes 10 (never went to school) → lowest category and 11 (level unknown) → NA, applied before taking the maximum across parents.
- **Wave IV drug use:** now past-30-day marijuana (H4TO71) or favorite other drug (H4TO99), replacing the lifetime "ever used" checklist (H4TO65B–E, kept as `drug_ever_w4`, unused).
- **CES-D:** Doug's 03:02 change to a 3-item harmonized score (blues, depressed, sad) at every wave already resolves the item-count mismatch.
- Backup of the pre-fix (03:02) script: paper1-psychiatric-disparities_backup_2026-12-12_0302.R.

## 2026-12-12 — Remaining audit items

- **Retention IPW (item 8):** the model now includes Wave I race and ethnicity, parental education, family structure, nativity, same-sex attraction, suicidal ideation and CES-D. Missing values get a "missing" level, or a 0 plus an indicator for CES-D, so every Wave I respondent receives a weight. The weight distribution, including how many probabilities were truncated at 0.05 and 0.95, is written to `tables/etable_retention_weight_summary.csv`.
- **Time-varying identity sensitivity (item 7):** this analysis now builds its survey design on the full frame and then subsets, like the other sensitivity analyses.
- **Refusals in binge drinking and drug use (item 5):** not fixable. The ICPSR .rda files store refusals, don't-knows and legitimate skips alike as NA. Refusals are about 0.1–0.3% of cases; disclose in Limitations or eTable 1.
- Backup before these edits: paper1-psychiatric-disparities_backup_2026-12-12_prefix2.R.
