# Paper 1 — decisions log

## 2026-12-12 — Sourcery review fixes (analysis pipeline)

**Decision / fixes applied (no change to pre-registered estimands).** Address Sourcery’s 13 findings in `paper1-psychiatric-disparities.R`:

1. **CES-D scale** — Superseded by audit #3: primary CES-D is now the 4-item common sum (0–12) via `cesd_harmonized_4` (not mixed 4/5-item or the interim 3-item score).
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

- **Nativity:** code maps 1 and 7 → US-born when present. **Caveat:** the public-use ICPSR `.rda` factor for H1GI11 only has levels 0/1; the ~1,298 legitimate-skip (code 7) cases are already stored as NA in that file, so they cannot be recovered from `.rda` alone. Those persons stay in the analytic sample via the retention missing-indicator IPW (audit #8), not via restored nativity.
- **Parental education:** codes 10 (never went to school) → lowest category and 11 (level unknown) → NA, applied before taking the maximum across parents.
- **Wave IV drug use:** now past-30-day marijuana (H4TO71) or favorite other drug (H4TO99), replacing the lifetime "ever used" checklist (H4TO65B–E, kept as `drug_ever_w4`, unused).
- **CES-D (audit #3):** primary score is the 4 items common to every wave (blues, depressed, happy/enjoyed life reverse-coded, sad; 0–12). "Life not worth living" omitted (absent at W3–IV). W3 positive item is enjoyed life (H3SP11).
- Backup of the pre-fix (03:02) script: paper1-psychiatric-disparities_backup_2026-12-12_0302.R.

## 2026-12-12 — Remaining audit items (completed)

- **Retention IPW (item 8):** Wave I race/ethnicity, parental education, family structure, nativity, SSA, suicidal ideation and CES-D; missing indicators; weight distribution in `etable_retention_weight_summary.csv` (p truncated at 0.05–0.95).
- **Sensitivity designs (item 7):** `export_sens_cesd` builds on the full PSU frame then `subset()`; `so_tv` uses `.sens_keep` on the full frame.
- **Refusals (item 5):** disclosed only — ICPSR .rda collapses refusal/DK/skip to NA; small bias toward the null.
- **Drug contents (item 6):** `table0_drug_window_by_wave.csv` now includes a `content_note` per wave.
- **Binary standardization (item 9):** Primary estimands average over person-wave rows (disclosed). Sensitivity exports `sens_personavg_{sui_ideation,binge,drug}_gaps_by_age.csv` average over one row per AID.
- **W6 age (item 10):** mid-year (`IYEAR6 + 0.5`) documented in code.
- **TV discordance (item 11):** `so_group_tv` uses that wave's attraction/partners (plus Wave I SSA).
- **W3 CES-D wording (item 12):** enjoyed life (H3SP11) named in harmonization comments.

## 2026-12-12 — Next code pass (MI retention + drug/person sens)

**Decision.** No change to primary estimands.

1. **MI retention glm** now matches complete-case audit #8 predictors: sex, race/ethnicity, parental education, family structure, nativity, SSA, Wave I suicidal ideation, Wave I CES-D (imputed each draw rather than missing-indicator).
2. **Wave IV lifetime drug sensitivity:** `drug_ever_w4` (H4TO65B–E) replaces past-30-day `drug_bin` on Wave IV rows only; exports `sens_drug_ever_w4_*`. Primary drug outcome stays past-30-day (H4TO71/H4TO99).
3. **Person-averaged binary gaps (audit #9):** sensitivity for ideation, binge, and drug using one analytic row per AID.

**Reason.** Close the remaining audit code gaps after the full M=20 re-run; keep primary analysis unchanged.

## 2026-12-12 — Sourcery follow-up on the remaining-audit pass

**Decision.** Primary estimands unchanged.

1. **`drug_ever_w4`:** a yes on any H4TO65 item is ever-used; all four observed and none yes is never; any incomplete checklist with no yes stays missing. The lifetime sensitivity sets Wave IV `drug_bin` to missing when `drug_ever_w4` is missing (no fallback to past-30-day). `any_yes()` itself is unchanged, so primary drug and diagnosis composites are unchanged.
2. **Person-averaged gaps:** standardization rows are the fitted model-frame rows (that sex and outcome-complete sample), then one row per AID.
3. **MI retention:** `ssa_w1` is not imputed. Missing attraction is a modeled level (`ssa_w1_f`), matching the complete-case missing-indicator retention model, so those persons still receive a weight.
4. **Output lock:** exclusive create (`open = "wx"`) so two runs cannot both pass a non-atomic existence check.

## 2026-12-12 — Retention glm weight scale (Table 1 race)

**Decision.** The pre-specified analysis weight stays GSWGT1 × retention IPW, with predicted retention truncated to [0.05, 0.95]. The race/ethnicity coding is unchanged (H1GI4 and H1GI6A–E).

**Bug.** `glm(..., family = quasibinomial(), weights = GSWGT1)` did not converge. GSWGT1 is about 10^2–10^4, and the coefficients exploded (~1e14), so predicted retention collapsed to 0 or 1. Truncation then set IPW to 20 or about 1.05 for essentially every retained person, in a sex-by-race pattern. Weighted Table 1 race for exclusively heterosexual women was about 30% White and 62% Black. The same GSWGT1 design, without that IPW, is about 65% White and 15% Black for both sexes. The multiple-imputation retention glm had the same unscaled weight.

**Fix.** `fit_retention_glm()` divides GSWGT1 by its mean before `glm()`. That does not change the weighted score equations, and the fit is required to converge. Both the complete-case IPW and each MI draw use it.
