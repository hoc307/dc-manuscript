# Code audit: paper1-psychiatric-disparities.R (2,983 lines), 12 Dec 2026

**Status (12 Dec 2026, later the same day).** Items below are the original findings. Current primary Wave IV drug use is past-30-day marijuana or favorite other drug (H4TO71 / H4TO99). The lifetime checklist (H4TO65B–E) is a sensitivity only (`drug_ever_w4`; incomplete checklists stay missing). See `docs/decisions_log.md`.

How the audit was done: I read the script and checked item codes and wording against the ICPSR 21600 v27 codebooks. Raw value distributions were checked against `r0_reserved_code_audit.csv`. Outputs were checked from `Restricted_data/Results/paper1_smoke/tables`. No data files were opened. Line numbers refer to the 12 Dec 02:24 version.

## Errors that change results (fix before the final run)

1. **Nativity: about 1,000 US-born participants are coded as missing (line 579).** `H1GI11` code 7 means "Legitimate skip (lived at current address since birth)", which covers 1,293 respondents who were born in the US. `to_na_codes(H1GI11, c(6,7,8,9))` turns them into NA. Effects:
   - nativity is missing for 1,032 eligible persons (`sens_mi_missingness_diagnostic.csv`);
   - the retention model can't predict for them, so `ret_ipw` and `analysis_weight` are NA and they drop out of the primary analysis. This is a large part of why the primary sample is 3,749 rather than about 5,000;
   - the "complete-case" sample is selected by whether the respondent moved house.

   **Fix:** `born_us = case_when(ah_num(H1GI11) %in% c(1, 7) ~ 1, ah_num(H1GI11) == 0 ~ 0, TRUE ~ NA_real_)`.
2. **Parental education: `pmax()` picks up the non-substantive codes (line 1070).** In H1RM1/H1RF1/PA12, code 10 means "never went to school" and code 11 means "went to school, level not known". As the highest codes, `pmax` returns them over a real answer from the other parent, and the category then becomes NA. **Fix:** recode 10 → 1 (less than high school) and 11 → NA before `pmax`.
3. **CES-D: 5 items at Waves I, II, V and VI but 4 items at Waves III and IV (lines 595, 641, 709, 768, 826, 889).** The "life not worth living" item isn't asked at Waves III–IV, and the score is an unscaled sum, so Wave III–IV scores are lower by construction. Because that item is likely more common in the comparison groups, gaps at roughly ages 18–34 are probably understated relative to other ages. The age curves and the 20→45 change mix true change with this artifact. **Fix:** use the 4 items common to every wave (blues, depressed, happy/enjoyed life, sad; range 0–12) at all waves. Alternatively, prorate to a 5-item metric and show the 4-item version as a sensitivity analysis.
4. **Drug use at Wave IV is lifetime use (lines 752–755, 772).** H4TO65B–E ask "Have you ever used…", while every other wave uses past-30-day or past-year windows. Lifetime use at ages 24–34 is much higher and favors groups with any experimentation, which inflates drug-use gaps around ages 25–32. **Fix:** drop Wave IV from the drug outcome, or use the Wave IV past-30-day items if they exist. Report the current version only as a sensitivity analysis.

## Issues worth fixing or disclosing

5. **Binge drinking and drug use: refusals and don't-knows are coded as "no".** `as.integer(!is.na(x) & ...)` turns any NA into 0. Coding legitimate skips (non-drinkers) as 0 is correct, but refusals should stay missing. These are few cases, so the bias is small and toward the null.
6. **The drug outcome has different contents across waves.** Wave II is marijuana only; Wave I includes other illicit drugs; Waves III, V and VI include nonmedical prescription use. Disclose in eTable 1 (the drug-window table already exists).
7. **Sensitivity designs are rebuilt from filtered data (`export_sens_cesd`, `build_design(dat_sub)`).** The primary analysis correctly subsets the full design, but the GSW13456, web-only, drop-Wave-I and time-varying-identity runs rebuild `svydesign` on the subset. That is the "filter before design" error the guidelines warn about. The effect on SEs is probably small, but use `subset(des_all, ...)` for consistency.
8. **The retention model is thin.** It uses sex, race and ethnicity, parental education, nativity and Wave I same-sex attraction; it omits Wave I CES-D, suicidality and family structure. Weights are truncated at p = 0.05–0.95 without saying so. Consider adding Wave I mental health predictors and reporting the weight distribution.
9. **Binary-outcome standardization uses person-wave rows.** Prevalence differences are averaged over the person-wave covariate mix, which gives more weight to people observed more often. Say so in Methods, or average over persons.
10. **Wave VI age uses mid-year (IYEAR6 + 0.5).** This is acceptable but should be stated. Wave II and III ages use the integer CALCAGE values.
11. **Discordant heterosexual (time-varying version).** `so_group_tv` uses attraction and partner information from any adult wave, not that wave's own report, so the time-varying exposure is only partly time-varying.
12. **The CES-D Wave III item is "enjoyed life", not "happy".** This is fine, but name it in the item list.

## Checked and correct

- Reserved codes: the ICPSR .rda files already store 96/97/98 as NA. Attempt items have no 7/97 codes; H5TO15's 97 is explicitly set to NA.
- Binge coding direction: W1–II use 1–6 = some days and 7 = never; W3–V use 0 = none; W6 uses 1 = none, with sex-specific 4+/5+. All are coded correctly.
- Attempt skip logic: W1–IV 0 = none; W5–VI 1 = none; respondents skipped after no ideation are coded 0.
- Design: CLUSTER2, no strata, `nest = TRUE`; the primary analysis subsets the full Wave I-weighted design (`des_all` → `subset`), per the guidelines.
- CES-D gaps use exact linear contrasts (`svycontrast`), with the change estimand in the same contrast matrix, so its covariance is handled.
- Binary gaps use weighted `avg_comparisons`, and the change uses `avg_predictions` plus `hypotheses`, with row-order assertions.
- Multiple imputation now starts from the broader eligible sample and has nonzero between-imputation variance.
- Wave VI longitudinal weight: GSW13456 is used with Wave II excluded (R4).
- Small-cell suppression keeps row labels.

## Recommended order
Fix 1, 2, 3 and 4 → rerun the full model (PAPER1_SMOKE=0, m = 20) → update the manuscript numbers. The sample size, Table 1 and every estimate will change after fixes 1–2, and CES-D levels will change after fix 3.
