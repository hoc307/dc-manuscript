################################################################################
# Paper 1 — The 30-year course of psychiatric disparities (Add Health)
#
# Purpose
#   Estimate sexual-orientation gaps in depressive symptoms (primary) and
#   related psychiatric / substance outcomes across ages ~15–45 using stacked
#   Waves I–VI public-use files (ICPSR 21600), sex-stratified, with survey
#   design CLUSTER2 + analysis weight.
#
# How to run (RStudio)
#   1. Open this script.
#   2. Confirm DATA_DIR points at your ICPSR_21600 folder (or set env
#      ADDHEALTH_DIR).
#   3. Source the script, or run sections top to bottom.
#
# RUN_MODE
#   Only "real" is supported. Synthetic toy data has been removed per analyst
#   request (2026-12-10).
#
# Design references
#   - Guidelines for Analyzing Add Health Data (2020 / Wave VI update):
#     public-use PSU = CLUSTER2; no strata; with-replacement design.
#   - Weights used here follow the Paper 1 plan: GSWGT1 × retention IPW on the
#     stacked person-wave file. Sensitivity: Wave VI longitudinal GSW13456 /
#     GSW1456 (see Section 10).
#   - Build svydesign() on the full Wave I–weighted stacked file, then subset()
#     for analytic / sex / sensitivity restrictions (Add Health guidelines).
#
# Revisions (2026-12-11; JAMA outline + paper1-code-revisions.r)
#   R0 reserved-code audit; R1 skip-aware attempts (+ W5/VI 1=none map);
#   R2 split dx_dep / dx_anx / dx_both; R3 subpopulation design; R4 GSW13456
#   drop Wave II; R5 svycontrast / weighted avg_comparisons SEs; R6 pooled
#   attempt with age spline; R7 LMM labeled unweighted model-based; R8–R9
#   Table 1–2 / Figures 1–3; R10 antidep ah_num + med-file non-listed = 0.
#
# Manuscript QA fixes (2026-12-12; Claude draft comments)
#   Q1 MI: impute missing mode_cov (missing_mode→NA in MI only) + person-level
#      covs; Rubin's rules; missingness / draw-meta diagnostics (B was 0 because
#      prior MI often had nothing to impute).
#   Q2 Binary Table 2 change CIs: hypotheses() on intact avg_predictions (do not
#      filter/arrange — strips vcov in marginaleffects 1.0).
#   Q3 LMM gap SEs: marginaleffects::predictions(..., re.form=NA) + hypotheses.
#   Q4 Table 1 Asian: fold into other_multiracial for display (race_eth_tab).
#   Q5 suppress_small_cells: protect stage/n_waves labels; factors→character.
#
# JAMA presentation (2026-12-12; Doug request)
#   Primary CES-D estimands in harmonized sum points (not SD / unlabeled β).
#   Binary gaps in percentage points. Table1_jama / Table2_jama formatted
#   "estimate (95% CI, lo to hi)". Figures use theme_jama (Age, y; units; A/B).
#   Optional eTable SMD = points / Wave IV SD.
#
# Disclosure
#   Printed tables suppress any unweighted cell count < 10.
#
# Code audit fixes (2026-12-12; docs/code_audit_2026-12-12.md)
#   #1 Nativity: H1GI11 code 7 (lived here since birth) = US-born.
#   #2 Parent ed: codes 10→1, 11→NA before pmax.
#   #3 CES-D: 4 common items (blues, depressed, happy/enjoyed reverse, sad; 0–12).
#   #4 W4 drug: past-30d mj / favorite drug (not lifetime ever-used).
#   #5 Binge/drug: ICPSR NA collapses refusal with skip; disclosed (small, to null).
#   #6 Drug contents differ by wave; see table0_drug_window_by_wave.csv.
#   #7 Sensitivity: full PSU design then subset() (export_sens_cesd).
#   #8 Retention IPW: + family, CES-D, ideation; missing indicators; weight eTable.
#   #9 Primary binary gaps: person-wave mix. Sensitivity: one row per AID.
#   #10 W6 age = mid-year (no IMONTH6).
#   #11 so_group_tv discordance uses that wave's attraction/partners.
#   #12 W3 CES-D positive item = "enjoyed life" (H3SP11), not "happy".
################################################################################

## 0. Mode and paths -----------------------------------------------------------

RUN_MODE <- "real"
stopifnot(identical(RUN_MODE, "real"))

# Default: Doug's ICPSR_21600 checkout on this machine. Override with
# Sys.setenv(ADDHEALTH_DIR = "...") or edit DATA_DIR below.
DATA_DIR <- Sys.getenv(
  "ADDHEALTH_DIR",
  unset = path.expand(file.path(
    "~/Library/Mobile Documents/com~apple~CloudDocs",
    "Research/ADDhealth_bioage/Restricted_data/Raw/ICPSR_21600"
  ))
)

OUT_DIR <- Sys.getenv(
  "ADDHEALTH_OUT",
  unset = path.expand(file.path(
    "~/Library/Mobile Documents/com~apple~CloudDocs",
    "Research/ADDhealth_bioage/Restricted_data/Results/paper1"
  ))
)

dir.create(OUT_DIR, recursive = TRUE, showWarnings = FALSE)
dir.create(file.path(OUT_DIR, "tables"), recursive = TRUE, showWarnings = FALSE)
dir.create(file.path(OUT_DIR, "figures"), recursive = TRUE, showWarnings = FALSE)

SEED <- 20261210
set.seed(SEED)
options(survey.lonely.psu = "adjust", warn = 1)

# MI and sensitivity toggles
# Manuscript default: PAPER1_MI_M=20. Faster smoke: PAPER1_SMOKE=1 (MI_M=3).
parse_env_bool <- function(name, default = "1") {
  raw <- Sys.getenv(name, unset = default)
  v <- tolower(trimws(as.character(raw)))
  if (v %in% c("1", "true", "t", "yes", "y")) return(TRUE)
  if (v %in% c("0", "false", "f", "no", "n", "")) return(FALSE)
  stop("Unrecognized boolean for ", name, ": '", raw, "'. Use 1/0 or true/false.")
}
PAPER1_SMOKE <- parse_env_bool("PAPER1_SMOKE", "0")
RUN_MI <- parse_env_bool("PAPER1_RUN_MI", "1")
MI_M_default <- if (isTRUE(PAPER1_SMOKE)) "3" else "20"
MI_M <- as.integer(Sys.getenv("PAPER1_MI_M", unset = MI_M_default))
if (is.na(MI_M) || MI_M < 1L) stop("PAPER1_MI_M must be a positive integer")
RUN_SENSITIVITY <- parse_env_bool("PAPER1_RUN_SENS", "1")
message(
  "Toggles: PAPER1_SMOKE=", PAPER1_SMOKE,
  " RUN_MI=", RUN_MI, " MI_M=", MI_M,
  " RUN_SENSITIVITY=", RUN_SENSITIVITY
)

# Prevent concurrent writers to the same ADDHEALTH_OUT.
# Exclusive create ("wx") is atomic: the loser errors instead of both passing
# a file.exists() check and then mixing outputs.
LOCK_FILE <- file.path(OUT_DIR, ".paper1_run.lock")
lock_con <- tryCatch(
  file(LOCK_FILE, open = "wx"),
  error = function(e) NULL
)
if (is.null(lock_con)) {
  stop(
    "Another Paper 1 run appears active (lock: ", LOCK_FILE, "). ",
    "Delete the lock if stale, or set ADDHEALTH_OUT to a different folder."
  )
}
writeLines(c(as.character(Sys.getpid()), format(Sys.time(), tz = "UTC")), lock_con)
close(lock_con)
on.exit({
  unlink(LOCK_FILE, force = TRUE)
}, add = TRUE)

# Fresh outputs for this run (Sourcery #9): clear prior tables/figures so stale
# artifacts cannot look like the current run.
unlink(list.files(file.path(OUT_DIR, "tables"), full.names = TRUE))
unlink(list.files(file.path(OUT_DIR, "figures"), full.names = TRUE))
writeLines(
  c(
    paste0("run_started=", format(Sys.time(), tz = "Asia/Hong_Kong")),
    paste0("pid=", Sys.getpid()),
    paste0("MI_M=", MI_M),
    paste0("RUN_MI=", RUN_MI),
    paste0("RUN_SENSITIVITY=", RUN_SENSITIVITY)
  ),
  file.path(OUT_DIR, "tables", "run_stamp.txt")
)

## 1. Packages -----------------------------------------------------------------

needed <- c(
  "survey", "srvyr", "tidyverse", "forcats", "haven", "mice", "mitools", "lme4",
  "splines", "marginaleffects", "sandwich", "lmtest", "patchwork"
)
for (pkg in needed) {
  if (!requireNamespace(pkg, quietly = TRUE)) {
    install.packages(pkg, repos = "https://cloud.r-project.org")
  }
}

library(survey)
library(srvyr)
library(tidyverse)
library(haven)
library(mice)
library(mitools)
library(lme4)
library(splines)
library(marginaleffects)
library(sandwich)
library(lmtest)
library(patchwork)
library(grid) # for unit() in legends

## 2. Helpers ------------------------------------------------------------------

`%||%` <- function(a, b) if (!is.null(a)) a else b

load_icpsr_rda <- function(part) {
  # part e.g. "0001" -> DS0001/21600-0001-Data.rda -> da21600.0001
  f <- file.path(DATA_DIR, sprintf("DS%s", part), sprintf("21600-%s-Data.rda", part))
  if (!file.exists(f)) stop("Missing data file: ", f)
  e <- new.env(parent = emptyenv())
  load(f, envir = e)
  obj <- ls(e)
  if (length(obj) != 1L) stop("Expected one object in ", f, "; found: ", paste(obj, collapse = ", "))
  as_tibble(e[[obj]])
}

upper_names <- function(df) {
  names(df) <- toupper(names(df))
  df
}

# Expand 2-digit years from ICPSR labels (74 -> 1974; 95 -> 1995)
full_year <- function(y) {
  y <- ah_num(y)
  case_when(
    is.na(y) ~ NA_real_,
    y < 100 & y >= 90 ~ 1900 + y, # 1990–1999 interview years
    y < 90 ~ 1900 + y,            # birth years 1974–1983
    TRUE ~ y
  )
}

# Keep AID as trimmed character
fix_aid <- function(x) {
  x <- as.character(x)
  x <- trimws(x)
  x[x %in% c("", "NA", "NaN")] <- NA_character_
  x
}

# ICPSR public-use .rda files often store categoricals as factors whose labels
# look like "(1) (1) Male" or "(95) (95) 1995". as.numeric() on those factors
# returns level indices, NOT the codebook values. Extract the leading code.
ah_num <- function(x) {
  if (is.null(x)) return(numeric())
  if (is.numeric(x) && !is.factor(x)) return(as.numeric(x))
  if (inherits(x, "haven_labelled")) {
    return(as.numeric(haven::zap_labels(x)))
  }
  ch <- trimws(as.character(x))
  out <- rep(NA_real_, length(ch))
  ok <- !is.na(ch) & ch != "" & !ch %in% c("NA", "NaN", "NULL")
  # Prefer leading "(code)" pattern
  m <- regexec("^\\(([0-9]+)\\)", ch[ok])
  captured <- regmatches(ch[ok], m)
  has_paren <- lengths(captured) > 0L
  if (any(has_paren)) {
    out[ok][has_paren] <- as.numeric(vapply(captured[has_paren], function(z) z[2], character(1)))
  }
  # Fallback: plain numeric string
  need <- ok & is.na(out)
  if (any(need)) {
    out[need] <- suppressWarnings(as.numeric(ch[need]))
  }
  out
}

# Item-specific missing codes -> NA (never blanket >=96)
to_na_codes <- function(x, codes) {
  x <- ah_num(x)
  x[x %in% codes] <- NA_real_
  x
}

# CES-D response: Waves I–IV use 0–3; Waves V–VI use 1–4. Harmonize to 0–3.
cesd_to_03 <- function(x, from_scale = c("0-3", "1-4")) {
  from_scale <- match.arg(from_scale)
  if (identical(from_scale, "1-4")) {
    x <- ah_num(x)
    x[x < 1 | x > 4] <- NA_real_
    x <- x - 1
  } else {
    x <- to_na_codes(x, codes = c(6, 7, 8, 9, 96, 97, 98, 99))
    x[x < 0 | x > 3] <- NA_real_
  }
  x
}

reverse_03 <- function(x) ifelse(is.na(x), NA_real_, 3 - x)

# Sum CES-D items; NA if more than max_miss items missing
sum_cesd <- function(..., max_miss = 1L) {
  mats <- list(...)
  M <- do.call(cbind, mats)
  n_miss <- rowSums(is.na(M))
  s <- rowSums(M, na.rm = TRUE)
  s[n_miss > max_miss] <- NA_real_
  # if all missing, NA
  s[n_miss == ncol(M)] <- NA_real_
  s
}

# Harmonized CES-D for trajectories (audit 2026-12-12 #3): the 4 items asked
# at EVERY Wave I–VI — blues, depressed, happy/enjoyed life (reverse-coded),
# sad; each 0–3 → sum 0–12. "Life not worth living" is omitted (absent at
# W3–IV). Wave III uses "enjoyed life" (H3SP11) in place of "happy".
cesd_harmonized_4 <- function(c_blues, c_dep, c_happy, c_sad, max_miss = 1L) {
  sum_cesd(c_blues, c_dep, reverse_03(c_happy), c_sad, max_miss = max_miss)
}

suppress_small_cells <- function(tab, n_col = "n_unw", threshold = 10L,
                                  label_cols = NULL) {
  # Suppress counts/estimates when unweighted n < threshold, but NEVER blank
  # grouping labels (stage, n_waves, so_group, etc.). Factors must be converted
  # to character first — assigning "<10" into a factor yields NA.
  out <- tibble::as_tibble(tab)
  if (!n_col %in% names(out)) return(out)
  label_cols <- unique(c(
    label_cols,
    "sex", "so_group", "so_label", "family_structure", "drug_window",
    "age", "wave", "term", "contrast", "contrast_so", "contrast_label",
    "stage", "n_waves", "variable", "panel", "group", "AID"
  ))
  label_cols <- intersect(label_cols, names(out))
  for (lc in label_cols) {
    if (is.factor(out[[lc]])) out[[lc]] <- as.character(out[[lc]])
  }
  n_num <- suppressWarnings(as.numeric(as.character(out[[n_col]])))
  small <- !is.na(n_num) & n_num < threshold
  est_cols <- setdiff(names(out), c(n_col, label_cols))
  for (cl in est_cols) {
    if (is.factor(out[[cl]])) out[[cl]] <- as.character(out[[cl]])
    if (is.numeric(out[[cl]])) {
      out[[cl]][small] <- NA_real_
    } else if (cl %in% names(out)) {
      out[[cl]][small] <- NA_character_
    }
  }
  out[[n_col]] <- ifelse(small, paste0("<", threshold), as.character(out[[n_col]]))
  out
}

# Human-readable SO labels for tables/figures (internal codes stay snake_case)
SO_LABELS <- c(
  het = "Exclusively heterosexual",
  mostly_het = "Mostly heterosexual",
  sm = "Sexual minority",
  discordant_het = "Discordant heterosexual",
  not_attracted = "Not sexually attracted"
)
SO_LEVELS_LABELED <- unname(SO_LABELS[c("het", "mostly_het", "sm", "discordant_het")])
SO_LINETYPES <- c(
  "Exclusively heterosexual" = "solid",
  "Mostly heterosexual" = "dashed",
  "Sexual minority" = "dotted",
  "Discordant heterosexual" = "longdash"
)

label_so <- function(x) {
  labs <- unname(SO_LABELS[as.character(x)])
  factor(labs, levels = unname(SO_LABELS))
}

sex_lab <- function(x) {
  dplyr::recode(
    as.character(x),
    male = "Men", female = "Women",
    .default = as.character(x)
  )
}

# JAMA Psychiatry–style figure theme (Instructions for Authors: labeled axes with
# units; point estimates as markers/lines with uncertainty; no standalone P).
theme_jama <- function(base_size = 10) {
  theme_bw(base_size = base_size) +
    theme(
      plot.title = element_blank(),
      plot.subtitle = element_blank(),
      legend.position = "bottom",
      legend.title = element_blank(),
      legend.key.width = grid::unit(2.0, "cm"),
      strip.background = element_blank(),
      strip.placement = "outside",
      strip.text = element_text(face = "bold", hjust = 0),
      panel.grid.minor = element_blank(),
      axis.title = element_text(size = base_size),
      axis.text = element_text(color = "black")
    )
}

# Format estimate (95% CI, lo to hi) for JAMA manuscript tables
fmt_est_ci <- function(est, lo, hi, digits = 2, mult = 1) {
  ok <- is.finite(est) & is.finite(lo) & is.finite(hi)
  out <- rep(NA_character_, length(est))
  out[ok] <- sprintf(
    paste0("%.", digits, "f (%.", digits, "f to %.", digits, "f)"),
    est[ok] * mult, lo[ok] * mult, hi[ok] * mult
  )
  out
}

fmt_pct <- function(p, digits = 1) {
  ok <- is.finite(p)
  out <- rep(NA_character_, length(p))
  out[ok] <- sprintf(paste0("%.", digits, "f"), 100 * p[ok])
  out
}

# Any-yes helper across several 0/1 indicators (NA if all missing)
any_yes <- function(...) {
  M <- cbind(...)
  out <- as.integer(rowSums(M == 1, na.rm = TRUE) > 0)
  out[rowSums(!is.na(M)) == 0] <- NA_integer_
  out
}

# Wave I household roster → family structure (H1HR6A–T parent detail codes)
# H1HR6: 1=bio father; 2–6=other father figures; 7=bio mother; 8–12=other mother figures
code_family_from_roster <- function(df) {
  stopifnot("AID" %in% names(df))
  letters_roster <- LETTERS[1:20] # A–T
  hr6_cols <- paste0("H1HR6", letters_roster)
  hr6_cols <- intersect(hr6_cols, names(df))
  if (length(hr6_cols) == 0L) {
    warning("No H1HR6* columns found; family_structure set to NA")
    return(tibble(AID = fix_aid(df$AID), family_structure = factor(NA_character_)))
  }
  mat <- sapply(hr6_cols, function(nm) ah_num(df[[nm]]))
  if (is.null(dim(mat))) mat <- cbind(mat)
  has_bio_dad <- apply(mat, 1, function(r) any(r %in% 1, na.rm = TRUE))
  has_bio_mom <- apply(mat, 1, function(r) any(r %in% 7, na.rm = TRUE))
  has_oth_dad <- apply(mat, 1, function(r) any(r %in% c(2, 3, 4, 5, 6), na.rm = TRUE))
  has_oth_mom <- apply(mat, 1, function(r) any(r %in% c(8, 9, 10, 11, 12), na.rm = TRUE))
  # Fallback: H1HR3* relationship 11=father, 14=mother (when H1HR6 skipped)
  hr3_cols <- intersect(paste0("H1HR3", letters_roster), names(df))
  if (length(hr3_cols) > 0L) {
    mat3 <- sapply(hr3_cols, function(nm) ah_num(df[[nm]]))
    if (is.null(dim(mat3))) mat3 <- cbind(mat3)
    has_father_rel <- apply(mat3, 1, function(r) any(r %in% 11, na.rm = TRUE))
    has_mother_rel <- apply(mat3, 1, function(r) any(r %in% 14, na.rm = TRUE))
    # Count as other parent figure if relationship present but no H1HR6 detail
    has_oth_dad <- has_oth_dad | (has_father_rel & !has_bio_dad)
    has_oth_mom <- has_oth_mom | (has_mother_rel & !has_bio_mom)
  }
  fam <- dplyr::case_when(
    has_bio_mom & has_bio_dad ~ "two_biological_parents",
    (has_bio_mom | has_bio_dad) & !(has_bio_mom & has_bio_dad) &
      !(has_oth_mom | has_oth_dad) ~ "single_biological_parent",
    (has_bio_mom | has_bio_dad) & (has_oth_mom | has_oth_dad) ~ "step_or_blended",
    has_oth_mom | has_oth_dad ~ "other_parent_figures",
    TRUE ~ "no_resident_parent"
  )
  tibble(
    AID = fix_aid(df$AID),
    family_structure = factor(
      fam,
      levels = c(
        "two_biological_parents", "single_biological_parent",
        "step_or_blended", "other_parent_figures", "no_resident_parent"
      )
    ),
    has_bio_mom = as.integer(has_bio_mom),
    has_bio_dad = as.integer(has_bio_dad)
  )
}

# Drug recall window label by wave (harmonization caveat for tables)
drug_window_label <- function(wave) {
  # Audit #6: contents differ by wave — disclosed in table0_drug_window_by_wave.csv
  # W1: past-30d mj/cocaine/inhalants/other illicit
  # W2: past-30d marijuana only
  # W3: past-year / since-1995 illicit + nonmedical Rx
  # W4: past-30d marijuana or favorite other drug (not lifetime ever-used)
  # W5–VI: past-30d illicit + nonmedical Rx
  dplyr::case_when(
    wave == 1L ~ "past_30d_mj_coc_inh_oth",
    wave == 2L ~ "past_30d_marijuana_only",
    wave == 3L ~ "past_year_or_since_1995_illicit_rx",
    wave == 4L ~ "past_30d_mj_or_favorite_drug",
    wave %in% c(5L, 6L) ~ "past_30d_illicit_plus_nonmedical_rx",
    TRUE ~ NA_character_
  )
}

# Greyscale trajectory plot (JAMA: units on axes; linetype only; legend below)
plot_traj_linetype <- function(df, y, ymin, ymax, group, title, ylab, outfile) {
  d <- df
  d[[group]] <- factor(as.character(d[[group]]), levels = SO_LEVELS_LABELED)
  p <- ggplot(d, aes(x = age, y = .data[[y]], group = .data[[group]], linetype = .data[[group]])) +
    geom_ribbon(aes(ymin = .data[[ymin]], ymax = .data[[ymax]]), alpha = 0.15, fill = "grey70", color = NA) +
    geom_line(color = "black", linewidth = 0.8) +
    scale_linetype_manual(values = SO_LINETYPES, drop = FALSE) +
    facet_wrap(~sex) +
    labs(y = ylab, x = "Age, y") +
    theme_jama()
  ggsave(outfile, p, width = 7, height = 4.5)
  invisible(p)
}

plot_gap_linetype <- function(df, title, ylab, outfile) {
  d <- df
  d$contrast_label <- factor(as.character(d$contrast_label), levels = SO_LEVELS_LABELED[-1])
  p <- ggplot(d, aes(x = age, y = estimate, group = contrast_label, linetype = contrast_label)) +
    geom_hline(yintercept = 0, linetype = "solid", color = "grey40", linewidth = 0.4) +
    geom_ribbon(aes(ymin = conf.low, ymax = conf.high), alpha = 0.15, fill = "grey70", color = NA) +
    geom_line(color = "black", linewidth = 0.8) +
    scale_linetype_manual(
      values = SO_LINETYPES[names(SO_LINETYPES) != "Exclusively heterosexual"],
      drop = FALSE
    ) +
    facet_wrap(~sex) +
    labs(y = ylab, x = "Age, y") +
    theme_jama()
  ggsave(outfile, p, width = 7, height = 4.5)
  invisible(p)
}

# GSWGT1 is about 10^2–10^4. As a raw glm() frequency weight, IRLS diverges
# (coefficients ~1e14; predicted retention collapses to 0 or 1). The 0.05–0.95
# cap then assigns IPW 20 or ~1.05 in a sex-by-race pattern and distorts
# Table 1. Dividing by the mean leaves the weighted score equations unchanged.
fit_retention_glm <- function(formula, data, weight = "GSWGT1") {
  w <- as.numeric(data[[weight]])
  if (length(w) != nrow(data) || any(!is.finite(w) | w <= 0)) {
    stop("Retention weights must be positive and finite")
  }
  data$.ret_w <- w / mean(w)
  fit <- stats::glm(
    formula = formula,
    data = data,
    family = quasibinomial(),
    weights = .ret_w,
    control = stats::glm.control(maxit = 100, epsilon = 1e-8)
  )
  if (!isTRUE(fit$converged)) {
    stop("Retention glm did not converge after scaling ", weight, " to mean 1")
  }
  fit
}

build_design <- function(dat, weight_var = "analysis_weight") {
  # Guidelines: ids = CLUSTER2; no strata in public use; nest = TRUE.
  # Prefer building on the full file then subset(); this helper remains for
  # MI draws / temporary standardized CES-D means where a filtered frame is OK.
  dat <- dat[!is.na(dat[[weight_var]]) & dat[[weight_var]] > 0, , drop = FALSE]
  survey::svydesign(
    ids = ~CLUSTER2,
    weights = as.formula(paste0("~", weight_var)),
    data = dat,
    nest = TRUE
  )
}

# R0: tabulate raw codes (before to_na_codes) to confirm reserved values.
check_codes <- function(df, vars) {
  bind_rows(lapply(vars, function(v) {
    if (!v %in% names(df)) {
      return(tibble(var = v, value = "MISSING_COL", n = NA_integer_))
    }
    x <- ah_num(df[[v]])
    xv <- ifelse(is.na(x), "<NA>", as.character(x))
    as_tibble(as.data.frame(table(xv, useNA = "no"), stringsAsFactors = FALSE)) |>
      transmute(var = v, value = xv, n = as.integer(Freq))
  }))
}

# R1: skip-aware attempt. W1–IV: 0 = none, >=1 = attempt.
# W5–VI: 1 = none, >=2 = attempt (map before this rule via none_code).
code_attempt <- function(attempt_n, ideation, none_code = 0) {
  dplyr::case_when(
    !is.na(attempt_n) & attempt_n > none_code ~ 1L,
    !is.na(attempt_n) & attempt_n == none_code ~ 0L,
    !is.na(ideation) & ideation == 0 ~ 0L, # skipped because no ideation
    TRUE ~ NA_integer_
  )
}

# R2 helpers for diagnosis split
dx_cat_from <- function(dx_dep, dx_anx) {
  dplyr::case_when(
    dx_dep == 1 & dx_anx == 1 ~ "both",
    dx_dep == 1 ~ "depression_only",
    dx_anx == 1 ~ "anxiety_only",
    dx_dep == 0 & dx_anx == 0 ~ "neither",
    TRUE ~ NA_character_
  )
}

## 3. File map (ICPSR 21600 v27 public-use on this machine) --------------------
# DS0001 Wave I in-home          DS0004 Wave I weights (AID, CLUSTER2, GSWGT1)
# DS0005 Wave II in-home         DS0007 Wave II weights
# DS0008 Wave III in-home        DS0021 Wave III weights (GSWGT3_2)
# DS0022 Wave IV in-home         DS0031 Wave IV weights (GSWGT4_2)
# DS0032 Wave V mixed-mode       DS0042 Wave V weights (GSW5, GSW12345, ...)
# DS0043 Wave VI mixed-mode      DS0051 Wave VI weights (GSW6, GSW13456, GSW1456)
# DS0040 Wave V medication       DS0050 Wave VI medication

message("DATA_DIR = ", DATA_DIR)
stopifnot(dir.exists(DATA_DIR))

## 3b. R0 reserved-code audit (raw files, before recodes) ----------------------
# Confirmed 2026-12-11: attempt items have no 7/97/997; H5TO15 still has 97;
# W5/VI attempt uses 1=none. Audit CSV is rewritten each run.
r0_specs <- list(
  list(part = "0001", vars = c("H1SU1", "H1SU2", "H1TO17")),
  list(part = "0005", vars = c("H2SU1", "H2SU2", "H2TO21")),
  list(part = "0008", vars = c("H3TO130", "H3TO131", "H3TO40")),
  list(part = "0022", vars = c("H4SE1", "H4SE2", "H4TO37", "H4SE13", "H4SE19", "H4ID5H", "H4ID5J")),
  list(part = "0032", vars = c("H5MN8", "H5MN9", "H5TO15", "H5SE7", "H5SE10", "H5ID6G", "H5ID6I")),
  list(part = "0043", vars = c("H6MN1", "H6MN2", "H6TO22", "H6TO23", "H6SE2", "H6SE3", "H6ID7G", "H6ID7I"))
)
r0_audit <- bind_rows(lapply(r0_specs, function(sp) {
  check_codes(load_icpsr_rda(sp$part) |> upper_names(), sp$vars) |>
    mutate(part = sp$part, .before = 1)
}))
write_csv(r0_audit, file.path(OUT_DIR, "tables", "r0_reserved_code_audit.csv"))
r0_hits <- r0_audit |>
  filter(value %in% c("7", "97", "997", "9997"))
message(
  "R0: wrote reserved-code audit; 7/97/997/9997 hits = ",
  nrow(r0_hits), " (see tables/r0_reserved_code_audit.csv)"
)

## 4. Load design / weights ----------------------------------------------------

w1_w <- load_icpsr_rda("0004") |> upper_names() |>
  transmute(AID = fix_aid(AID), CLUSTER2 = as.integer(ah_num(CLUSTER2)), GSWGT1 = ah_num(GSWGT1))
w2_w <- load_icpsr_rda("0007") |> upper_names() |>
  transmute(AID = fix_aid(AID), GSWGT2 = ah_num(GSWGT2))
w3_w <- load_icpsr_rda("0021") |> upper_names() |>
  transmute(AID = fix_aid(AID), GSWGT3_2 = ah_num(GSWGT3_2))
w4_w <- load_icpsr_rda("0031") |> upper_names() |>
  transmute(AID = fix_aid(AID), GSWGT4_2 = ah_num(GSWGT4_2), GSWGT134 = ah_num(GSWGT134))
w5_w <- load_icpsr_rda("0042") |> upper_names() |>
  transmute(
    AID = fix_aid(AID),
    GSW5 = ah_num(GSW5),
    GSW12345 = ah_num(GSW12345),
    GSW1345 = ah_num(GSW1345),
    GSW145 = ah_num(GSW145)
  )
w6_w <- load_icpsr_rda("0051") |> upper_names() |>
  transmute(
    AID = fix_aid(AID),
    GSW6 = ah_num(GSW6),
    GSW1456 = ah_num(GSW1456),
    GSW13456 = ah_num(GSW13456)
  )

## 5. Load wave questionnaires (selected columns only) -------------------------

# --- Wave I ---
# Keep full W1 for household roster (H1HR*), then select analysis columns
w1_full <- load_icpsr_rda("0001") |> upper_names()
fam_w1 <- code_family_from_roster(w1_full)
if (anyDuplicated(fam_w1$AID)) stop("fam_w1: duplicate AID")

w1 <- w1_full |>
  transmute(
    AID = fix_aid(AID),
    IMONTH = ah_num(IMONTH),
    IYEAR = full_year(IYEAR),
    birth_m = to_na_codes(H1GI1M, c(96, 98, 99)),
    birth_y = to_na_codes(H1GI1Y, c(96, 98, 99)),
    # birth year in Add Health W1 is often coded as 2-digit year (77–83)
    sex_w1 = to_na_codes(BIO_SEX, c(6, 8, 9)),
    # romantic attraction (for ssa_w1 / discordant sensitivity)
    attr_f = to_na_codes(H1NR1, c(6, 8, 9)),
    attr_m = to_na_codes(H1NR2, c(6, 8, 9)),
    # CES-D 5-item overlap with later waves (0–3)
    c_blues = cesd_to_03(H1FS3, "0-3"),
    c_dep   = cesd_to_03(H1FS6, "0-3"),
    c_happy = cesd_to_03(H1FS11, "0-3"),
    c_sad   = cesd_to_03(H1FS16, "0-3"),
    c_worth = cesd_to_03(H1FS19, "0-3"),
    # suicidality past 12 months
    sui_ideation = to_na_codes(H1SU1, c(6, 8, 9)),
    sui_attempt_n = to_na_codes(H1SU2, c(6, 8, 9, 96, 98, 99)),
    # binge: days had 5+ drinks in a row (past year frequency codes)
    binge_freq = to_na_codes(H1TO17, c(96, 97, 98, 99)),
    # drug: past-30-day marijuana or other illicit (prefer recent over lifetime)
    mj_30 = to_na_codes(H1TO32, c(996, 997, 998, 999)),
    coc_30 = to_na_codes(H1TO36, c(996, 997, 998, 999)),
    inh_30 = to_na_codes(H1TO39, c(996, 997, 998, 999)),
    oth_30 = to_na_codes(H1TO42, c(996, 997, 998, 999)),
    # Wave I confounders
    hispanic = to_na_codes(H1GI4, c(6, 8, 9)),
    race_w = to_na_codes(H1GI6A, c(6, 8, 9)),
    race_b = to_na_codes(H1GI6B, c(6, 8, 9)),
    race_n = to_na_codes(H1GI6C, c(6, 8, 9)),
    race_a = to_na_codes(H1GI6D, c(6, 8, 9)),
    race_o = to_na_codes(H1GI6E, c(6, 8, 9)),
    # AUDIT FIX 1 (2026-12-12): code 7 = legitimate skip because respondent lived at
    # current address since birth -> born in the US. Keep 7; recoded in cov_w1.
    born_us = to_na_codes(H1GI11, c(6, 8, 9)),
    mom_ed = to_na_codes(H1RM1, c(96, 97, 98, 99)),
    dad_ed = to_na_codes(H1RF1, c(96, 97, 98, 99)),
    # parent questionnaire education (respondent parent) — optional
    pa12 = to_na_codes(PA12, c(96, 97, 98, 99))
  ) |>
  mutate(
    wave = 1L,
    mode = NA_character_, # in-person only at W1
    # Age at interview (decimal years). H1GI1Y is typically 2-digit (e.g. 80).
    birth_year_full = full_year(birth_y),
    age = if_else(
      !is.na(birth_year_full) & !is.na(IYEAR),
      (IYEAR + coalesce(IMONTH, 6) / 12) - (birth_year_full + coalesce(birth_m, 6) / 12),
      NA_real_
    ),
    cesd = cesd_harmonized_4(c_blues, c_dep, c_happy, c_sad),
    sui_ideation_bin = as.integer(sui_ideation == 1),
    sui_attempt_bin = code_attempt(sui_attempt_n, sui_ideation, none_code = 0),
    binge_bin = as.integer(!is.na(binge_freq) & binge_freq >= 1 & binge_freq <= 6),
    # Recent use: any past-30-day marijuana / cocaine / inhalants / other illicit
    drug_bin = any_yes(
      as.integer(!is.na(mj_30) & mj_30 > 0),
      as.integer(!is.na(coc_30) & coc_30 > 0),
      as.integer(!is.na(inh_30) & inh_30 > 0),
      as.integer(!is.na(oth_30) & oth_30 > 0)
    ),
    binge_4 = NA_real_,
    binge_5 = NA_real_,
    dx_dep = NA_real_,
    dx_anx = NA_real_,
    dx_dep_bin = NA_real_,
    dx_anx_bin = NA_real_,
    dx_both = NA_real_,
    dx_cat = NA_character_,
    dx_dep_anx = NA_real_,   # adult waves only
    drug_ever_w4 = NA_real_, # W4 lifetime checklist only
    antidep = NA_real_       # W5/W6 medication files
  )

rm(w1_full); gc(verbose = FALSE)

# --- Wave II ---
w2 <- load_icpsr_rda("0005") |> upper_names() |>
  transmute(
    AID = fix_aid(AID),
    IMONTH = ah_num(IMONTH2),
    IYEAR = full_year(IYEAR2),
    age_pre = ah_num(CALCAGE2),
    c_blues = cesd_to_03(H2FS3, "0-3"),
    c_dep   = cesd_to_03(H2FS6, "0-3"),
    c_happy = cesd_to_03(H2FS11, "0-3"),
    c_sad   = cesd_to_03(H2FS16, "0-3"),
    c_worth = cesd_to_03(H2FS19, "0-3"),
    sui_ideation = to_na_codes(H2SU1, c(6, 8, 9)),
    sui_attempt_n = to_na_codes(H2SU2, c(6, 8, 9, 96, 98, 99)),
    binge_freq = to_na_codes(H2TO21, c(96, 97, 98, 99)), # 5+ drinks in a row
    mj_30 = to_na_codes(H2TO46, c(996, 997, 998, 999))
  ) |>
  mutate(
    wave = 2L,
    mode = NA_character_,
    age = age_pre,
    cesd = cesd_harmonized_4(c_blues, c_dep, c_happy, c_sad),
    sui_ideation_bin = as.integer(sui_ideation == 1),
    sui_attempt_bin = code_attempt(sui_attempt_n, sui_ideation, none_code = 0),
    binge_bin = as.integer(!is.na(binge_freq) & binge_freq >= 1 & binge_freq <= 6),
    drug_bin = as.integer(!is.na(mj_30) & mj_30 > 0),
    binge_4 = NA_real_,
    binge_5 = NA_real_,
    dx_dep = NA_real_,
    dx_anx = NA_real_,
    dx_dep_bin = NA_real_,
    dx_anx_bin = NA_real_,
    dx_both = NA_real_,
    dx_cat = NA_character_,
    dx_dep_anx = NA_real_,
    drug_ever_w4 = NA_real_,
    antidep = NA_real_
  )

ah_mode <- function(x) {
  ch <- trimws(as.character(x))
  out <- rep(NA_character_, length(ch))
  ok <- !is.na(ch) & ch != ""
  m <- regexec("^\\(([A-Za-z0-9]+)\\)", ch[ok])
  captured <- regmatches(ch[ok], m)
  has <- lengths(captured) > 0L
  if (any(has)) out[ok][has] <- toupper(vapply(captured[has], function(z) z[2], character(1)))
  need <- ok & is.na(out)
  if (any(need)) out[need] <- toupper(ch[need])
  out
}

# --- Wave III ---
# CES-D note: W3 asks enjoyed life (H3SP11) rather than "happy"; we use enjoyed
# life as the reverse-coded positive item for the 5-item score. W3 has no
# "life not worth living" item in the CES-D block — 4-item core used when
# c_worth is NA for everyone at W3.
w3 <- load_icpsr_rda("0008") |> upper_names() |>
  transmute(
    AID = fix_aid(AID),
    IMONTH = ah_num(IMONTH3),
    IYEAR = full_year(IYEAR3),
    age_pre = ah_num(CALCAGE3),
    so_w3 = to_na_codes(H3SE13, c(6, 8, 9, 96, 98, 99)),
    # Romantic attraction ever (for discordant-het): H3SE11 female, H3SE12 male
    attr_f_w3 = to_na_codes(H3SE11, c(6, 8, 9)),
    attr_m_w3 = to_na_codes(H3SE12, c(6, 8, 9)),
    c_blues = cesd_to_03(H3SP6, "0-3"),
    c_dep   = cesd_to_03(H3SP9, "0-3"),
    c_happy = cesd_to_03(H3SP11, "0-3"), # enjoyed life (proxy for happy)
    c_sad   = cesd_to_03(H3SP12, "0-3"),
    c_worth = NA_real_,                  # not asked in W3 CES-D block
    sui_ideation = to_na_codes(H3TO130, c(6, 8, 9)),
    sui_attempt_n = to_na_codes(H3TO131, c(6, 8, 9, 96, 98, 99)),
    # Past-12-month days with 5+ drinks in a row (freq codes 1–6)
    binge_freq = to_na_codes(H3TO40, c(96, 97, 98, 99)),
    # Past-year / recent drug use
    mj_yr = to_na_codes(H3TO109, c(6, 7, 8, 9)),
    coc_yr = to_na_codes(H3TO112, c(6, 7, 8, 9)),
    meth_yr = to_na_codes(H3TO115, c(6, 7, 8, 9)),
    oth_yr = to_na_codes(H3TO118, c(6, 7, 8, 9)),
    rx_sed = to_na_codes(H3TO105A, c(6, 8, 9)),
    rx_trq = to_na_codes(H3TO105B, c(6, 8, 9)),
    rx_stm = to_na_codes(H3TO105C, c(6, 8, 9)),
    rx_pain = to_na_codes(H3TO105D, c(6, 8, 9))
  ) |>
  mutate(
    wave = 3L,
    mode = NA_character_,
    age = age_pre,
    cesd = cesd_harmonized_4(c_blues, c_dep, c_happy, c_sad),
    sui_ideation_bin = as.integer(sui_ideation == 1),
    sui_attempt_bin = code_attempt(sui_attempt_n, sui_ideation, none_code = 0),
    binge_bin = as.integer(!is.na(binge_freq) & binge_freq >= 1 & binge_freq <= 6),
    drug_bin = any_yes(mj_yr, coc_yr, meth_yr, oth_yr, rx_sed, rx_trq, rx_stm, rx_pain),
    binge_4 = NA_real_,
    binge_5 = NA_real_,
    dx_dep = NA_real_,
    dx_anx = NA_real_,
    dx_dep_bin = NA_real_,
    dx_anx_bin = NA_real_,
    dx_both = NA_real_,
    dx_cat = NA_character_,
    dx_dep_anx = NA_real_,
    drug_ever_w4 = NA_real_,
    antidep = NA_real_
  )

# --- Wave IV ---
# Sexual identity (primary exposure source): H4SE31
# CES-D 10-item block H4MH18–H4MH27; we take the 5 overlapping constructs.
# Suicidality: H4SE1 ideation; H4SE2 attempts.
w4 <- load_icpsr_rda("0022") |> upper_names() |>
  transmute(
    AID = fix_aid(AID),
    IMONTH = ah_num(IMONTH4),
    IYEAR = full_year(IYEAR4),
    birth_m = to_na_codes(H4OD1M, c(96, 98, 99)),
    birth_y = to_na_codes(H4OD1Y, c(9996, 9998, 9999, 96, 98, 99)),
    sex_w4 = to_na_codes(BIO_SEX4, c(6, 8, 9)),
    so_w4 = to_na_codes(H4SE31, c(96, 98, 99)),
    # Discordant-het: attraction + lifetime partner counts by sex of partner
    attr_f_w4 = to_na_codes(H4SE29, c(6, 8, 9)),
    attr_m_w4 = to_na_codes(H4SE30, c(6, 8, 9)),
    n_male_ptnr_w4 = to_na_codes(H4SE13, c(996, 998, 999, 9996, 9998, 9999)),
    n_female_ptnr_w4 = to_na_codes(H4SE19, c(97, 99, 996, 998, 999, 9996, 9998, 9999)),
    c_blues = cesd_to_03(H4MH19, "0-3"),
    c_dep   = cesd_to_03(H4MH22, "0-3"),
    c_happy = cesd_to_03(H4MH24, "0-3"),
    c_sad   = cesd_to_03(H4MH26, "0-3"),
    c_worth = NA_real_, # not in W4 10-item CES-D block
    sui_ideation = to_na_codes(H4SE1, c(6, 8, 9)),
    sui_attempt_n = to_na_codes(H4SE2, c(6, 8, 9, 96, 98, 99)),
    binge_days = to_na_codes(H4TO37, c(96, 98, 99)), # 5+/4+ drinks in a row, past 12 months
    mj = to_na_codes(H4TO65B, c(6, 8, 9)),
    cocaine = to_na_codes(H4TO65C, c(6, 8, 9)),
    meth = to_na_codes(H4TO65D, c(6, 8, 9)),
    other_illicit = to_na_codes(H4TO65E, c(6, 8, 9)),
    # AUDIT FIX 4: past-30-day items. Keep 97 (never-user skip) then map to 0;
    # 96/98/99 (refused/DK/missing) stay NA. ICPSR .rda may already store some as NA.
    mj_30_w4 = to_na_codes(H4TO71, c(96, 98, 99)),
    favdrug_30_w4 = to_na_codes(H4TO99, c(96, 98, 99)),
    dx_dep = to_na_codes(H4ID5H, c(6, 8, 9)),
    dx_anx = to_na_codes(H4ID5J, c(6, 8, 9)) # anxiety or panic disorder
  ) |>
  mutate(
    wave = 4L,
    mode = NA_character_,
    birth_year_full = full_year(birth_y),
    age = if_else(
      !is.na(birth_year_full) & !is.na(IYEAR),
      (IYEAR + coalesce(IMONTH, 6) / 12) - (birth_year_full + coalesce(birth_m, 6) / 12),
      NA_real_
    ),
    cesd = cesd_harmonized_4(c_blues, c_dep, c_happy, c_sad),
    sui_ideation_bin = as.integer(sui_ideation == 1),
    sui_attempt_bin = code_attempt(sui_attempt_n, sui_ideation, none_code = 0),
    # AUDIT NOTE 5: the ICPSR .rda files store refused/don't know and legitimate
    # skips (non-drinkers) alike as NA, so NA -> 0 also codes the few refusals as
    # "no" (W1 H1TO17: 16 of 6,504; W4 H4TO37: 8 refused). Disclosed, not fixable here.
    binge_bin = as.integer(!is.na(binge_days) & binge_days >= 1),
    # AUDIT FIX 4: past-30-day marijuana or favorite other drug (not lifetime ever-used).
    mj_30_w4 = dplyr::if_else(mj_30_w4 == 97, 0, mj_30_w4),
    favdrug_30_w4 = dplyr::if_else(favdrug_30_w4 == 97, 0, favdrug_30_w4),
    drug_bin = as.integer(
      (!is.na(mj_30_w4) & mj_30_w4 > 0) | (!is.na(favdrug_30_w4) & favdrug_30_w4 > 0)
    ),
    # Lifetime ever-used checklist for sensitivity only. A yes on any item is
    # ever-used; all four observed and none yes is never; any gap with no yes
    # stays missing (do not treat an incomplete checklist as nonuse).
    drug_ever_w4 = {
      M <- cbind(mj, cocaine, meth, other_illicit)
      ever <- as.integer(rowSums(M == 1, na.rm = TRUE) > 0)
      ever[rowSums(!is.na(M)) < ncol(M) & ever == 0L] <- NA_integer_
      ever[rowSums(!is.na(M)) == 0L] <- NA_integer_
      ever
    },
    binge_4 = NA_real_,
    binge_5 = NA_real_,
    dx_dep_bin = as.integer(dx_dep == 1),
    dx_anx_bin = as.integer(dx_anx == 1),
    dx_both = as.integer(dx_dep == 1 & dx_anx == 1),
    dx_cat = dx_cat_from(dx_dep, dx_anx),
    dx_dep_anx = any_yes(dx_dep, dx_anx),
    antidep = NA_real_
  )

# --- Wave V ---
# MODE codes (from codebook): I/M/S/T/W (in-person, mail, etc., web)
# SO: H5SE15; CES-D 5 items H5SS0A–E coded 1–4; suicide H5MN8/H5MN9
w5 <- load_icpsr_rda("0032") |> upper_names() |>
  transmute(
    AID = fix_aid(AID),
    IMONTH = ah_num(IMONTH5),
    IYEAR = full_year(IYEAR5),
    birth_m = to_na_codes(H5OD1M, c(96, 98, 99)),
    birth_y = to_na_codes(H5OD1Y, c(9996, 9998, 9999)),
    mode = ah_mode(MODE),
    so_w5 = to_na_codes(H5SE15, c(96, 98, 99)),
    attr_f_w5 = to_na_codes(H5SE13, c(6, 8, 9)),
    attr_m_w5 = to_na_codes(H5SE14, c(6, 8, 9)),
    n_male_ptnr_w5 = to_na_codes(H5SE7, c(996, 998, 999, 9996, 9998, 9999)),
    n_female_ptnr_w5 = to_na_codes(H5SE10, c(996, 998, 999, 9996, 9998, 9999)),
    c_blues = cesd_to_03(H5SS0A, "1-4"),
    c_dep   = cesd_to_03(H5SS0B, "1-4"),
    c_happy = cesd_to_03(H5SS0C, "1-4"),
    c_sad   = cesd_to_03(H5SS0D, "1-4"),
    c_worth = cesd_to_03(H5SS0E, "1-4"),
    sui_ideation = to_na_codes(H5MN8, c(6, 8, 9)),
    sui_attempt_n = to_na_codes(H5MN9, c(6, 8, 9, 96, 98, 99)),
    binge_days = to_na_codes(H5TO15, c(96, 97, 98, 99)), # 97 = never drank / skip
    mj_30 = to_na_codes(H5TO21, c(996, 997, 998, 999)),
    rx_sed = to_na_codes(H5TO26A, c(6, 8, 9)),
    rx_trq = to_na_codes(H5TO26B, c(6, 8, 9)),
    rx_stm = to_na_codes(H5TO26C, c(6, 8, 9)),
    rx_pain = to_na_codes(H5TO26D, c(6, 8, 9)),
    coc_30 = to_na_codes(H5TO27A, c(6, 8, 9)),
    meth_30 = to_na_codes(H5TO27B, c(6, 8, 9)),
    her_30 = to_na_codes(H5TO27C, c(6, 8, 9)),
    oth_30 = to_na_codes(H5TO27D, c(6, 8, 9)),
    dx_dep = to_na_codes(H5ID6G, c(6, 8, 9)),
    dx_anx = to_na_codes(H5ID6I, c(6, 8, 9))
  ) |>
  mutate(
    wave = 5L,
    age = if_else(
      !is.na(birth_y) & !is.na(IYEAR),
      (IYEAR + coalesce(IMONTH, 6) / 12) - (full_year(birth_y) + coalesce(birth_m, 6) / 12),
      NA_real_
    ),
    cesd = cesd_harmonized_4(c_blues, c_dep, c_happy, c_sad),
    sui_ideation_bin = as.integer(sui_ideation == 1),
    # W5 attempt codes: 1 = none, 2 = once, 3–4 = more
    sui_attempt_bin = code_attempt(sui_attempt_n, sui_ideation, none_code = 1),
    binge_bin = as.integer(!is.na(binge_days) & binge_days >= 1),
    drug_bin = any_yes(
      as.integer(!is.na(mj_30) & mj_30 > 0),
      rx_sed, rx_trq, rx_stm, rx_pain, coc_30, meth_30, her_30, oth_30
    ),
    drug_ever_w4 = NA_real_,
    binge_4 = NA_real_,
    binge_5 = NA_real_,
    dx_dep_bin = as.integer(dx_dep == 1),
    dx_anx_bin = as.integer(dx_anx == 1),
    dx_both = as.integer(dx_dep == 1 & dx_anx == 1),
    dx_cat = dx_cat_from(dx_dep, dx_anx),
    dx_dep_anx = any_yes(dx_dep, dx_anx),
    antidep = NA_real_ # filled from medication file below
  )

# --- Wave VI ---
# MODE present; no IMONTH6 in public-use file — age from IYEAR6 - H6OD1Y
# SO: H6SE6; CES-D H6PE1A–E (1–4); suicide H6MN1/H6MN2
w6 <- load_icpsr_rda("0043") |> upper_names() |>
  transmute(
    AID = fix_aid(AID),
    IYEAR = full_year(IYEAR6),
    birth_y = to_na_codes(H6OD1Y, c(9996, 9998, 9999)),
    mode = ah_mode(MODE),
    so_w6 = to_na_codes(H6SE6, c(96, 98, 99)),
    attr_f_w6 = to_na_codes(H6SE4, c(6, 8, 9)),
    attr_m_w6 = to_na_codes(H6SE5, c(6, 8, 9)),
    # Past-12-month partner counts (no lifetime counts in W6 public use)
    n_male_ptnr_w6 = to_na_codes(H6SE2, c(996, 998, 999, 9996, 9998, 9999)),
    n_female_ptnr_w6 = to_na_codes(H6SE3, c(996, 998, 999, 9996, 9998, 9999)),
    c_blues = cesd_to_03(H6PE1A, "1-4"),
    c_dep   = cesd_to_03(H6PE1B, "1-4"),
    c_happy = cesd_to_03(H6PE1C, "1-4"),
    c_sad   = cesd_to_03(H6PE1D, "1-4"),
    c_worth = cesd_to_03(H6PE1E, "1-4"),
    sui_ideation = to_na_codes(H6MN1, c(6, 8, 9)),
    sui_attempt_n = to_na_codes(H6MN2, c(6, 8, 9, 96, 98, 99)),
    binge_4 = to_na_codes(H6TO22, c(96, 98, 99)), # past-12mo days 4+ drinks
    binge_5 = to_na_codes(H6TO23, c(96, 98, 99)), # past-12mo days 5+ drinks
    mj_30 = to_na_codes(H6TO29, c(996, 997, 998, 999)),
    rx_sed = to_na_codes(H6TO36A, c(6, 8, 9)),
    rx_trq = to_na_codes(H6TO36B, c(6, 8, 9)),
    rx_stm = to_na_codes(H6TO36C, c(6, 8, 9)),
    rx_pain = to_na_codes(H6TO36D, c(6, 8, 9)),
    coc_30 = to_na_codes(H6TO44A, c(6, 8, 9)),
    meth_30 = to_na_codes(H6TO44B, c(6, 8, 9)),
    her_30 = to_na_codes(H6TO44C, c(6, 8, 9)),
    oth_30 = to_na_codes(H6TO44E, c(6, 8, 9)),
    dx_dep = to_na_codes(H6ID7G, c(6, 8, 9)),
    dx_anx = to_na_codes(H6ID7I, c(6, 8, 9))
  ) |>
  mutate(
    wave = 6L,
    IMONTH = NA_real_,
    # Audit #10: no IMONTH6 in public use — mid-year age (IYEAR6 + 0.5).
    # W2/W3 use integer CALCAGE; W1/W4/W5 use interview month when available.
    age = if_else(
      !is.na(birth_y) & !is.na(IYEAR),
      IYEAR + 0.5 - full_year(birth_y),
      NA_real_
    ),
    cesd = cesd_harmonized_4(c_blues, c_dep, c_happy, c_sad),
    sui_ideation_bin = as.integer(sui_ideation == 1),
    # W6 attempt codes: 1 = none, 2 = once, 3 = two or more
    sui_attempt_bin = code_attempt(sui_attempt_n, sui_ideation, none_code = 1),
    # Provisional binge until sex is joined (sex-specific 4+/5+ applied after stack)
    binge_bin = as.integer(
      (!is.na(binge_4) & binge_4 >= 1) | (!is.na(binge_5) & binge_5 >= 1)
    ),
    drug_bin = any_yes(
      as.integer(!is.na(mj_30) & mj_30 > 0),
      rx_sed, rx_trq, rx_stm, rx_pain, coc_30, meth_30, her_30, oth_30
    ),
    drug_ever_w4 = NA_real_,
    dx_dep_bin = as.integer(dx_dep == 1),
    dx_anx_bin = as.integer(dx_anx == 1),
    dx_both = as.integer(dx_dep == 1 & dx_anx == 1),
    dx_cat = dx_cat_from(dx_dep, dx_anx),
    dx_dep_anx = any_yes(dx_dep, dx_anx),
    antidep = NA_real_
  )

## 6. Medication files (antidepressant flags) ----------------------------------
# Wave V: H5EADANY (any antidepressant class) in DS0040
# Wave VI: H6EADANY in DS0050
# NOTE: medication extracts are long (multiple rows per AID) and list
# medication reporters only (not all interviewees). Collapse to person-level,
# use ah_num() (H6EADANY is a factor), set non-listed W5/VI respondents to 0.
med5 <- load_icpsr_rda("0040") |> upper_names() |>
  transmute(AID = fix_aid(AID), flag = ah_num(H5EADANY)) |>
  filter(!is.na(AID)) |>
  group_by(AID) |>
  summarise(antidep5 = as.integer(any(flag == 1, na.rm = TRUE)), .groups = "drop")
med6 <- load_icpsr_rda("0050") |> upper_names() |>
  transmute(AID = fix_aid(AID), flag = ah_num(H6EADANY)) |>
  filter(!is.na(AID)) |>
  group_by(AID) |>
  summarise(antidep6 = as.integer(any(flag == 1, na.rm = TRUE)), .groups = "drop")

stopifnot(!anyDuplicated(med5$AID), !anyDuplicated(med6$AID))
message(
  "Med file universe: W5 interviewees=", nrow(w5),
  " med5 unique AID=", nrow(med5),
  " | W6 interviewees=", nrow(w6),
  " med6 unique AID=", nrow(med6),
  " (reporters only → non-listed = 0)"
)

w5 <- w5 |>
  left_join(med5, by = "AID") |>
  mutate(antidep = if_else(is.na(antidep5), 0L, antidep5)) |>
  select(-antidep5)
w6 <- w6 |>
  left_join(med6, by = "AID") |>
  mutate(antidep = if_else(is.na(antidep6), 0L, antidep6)) |>
  select(-antidep6)

## 7. Exposure coding (Wave IV identity applied to all waves) ------------------
# H4SE31 / H3SE13 / H5SE15 / H6SE6 codes (verified in codebooks):
#   1 = 100% heterosexual
#   2 = mostly heterosexual
#   3 = bisexual
#   4 = mostly homosexual
#   5 = 100% homosexual
#   6 = not sexually attracted to either sex

code_so_group <- function(so) {
  factor(
    case_when(
      so == 1 ~ "het",
      so == 2 ~ "mostly_het",
      so %in% c(3, 4, 5) ~ "sm",
      so == 6 ~ "not_attracted",
      TRUE ~ NA_character_
    ),
    levels = c("het", "mostly_het", "sm", "not_attracted", "discordant_het")
  )
}

# Adolescent same-sex attraction at Wave I (sex-specific)
ssa_w1_df <- w1 |>
  transmute(
    AID,
    sex_w1,
    ssa_w1 = case_when(
      sex_w1 == 1 & attr_m == 1 ~ 1L, # males attracted to males
      sex_w1 == 2 & attr_f == 1 ~ 1L, # females attracted to females
      sex_w1 %in% c(1, 2) & !is.na(attr_f) & !is.na(attr_m) ~ 0L,
      TRUE ~ NA_integer_
    )
  )

# Primary SO from Wave IV; fall back to W5/W6 (eligibility). Wave III identity
# is available for time-varying sensitivity only — not for analytic eligibility.
assert_unique_aid <- function(df, label) {
  if (anyDuplicated(df$AID)) stop("Duplicate AID in ", label)
  df
}

# 1 if any positive among observed; 0 if ≥1 observed and none positive; else NA
flag_any_observed <- function(...) {
  M <- cbind(...)
  if (is.null(dim(M))) M <- matrix(M, ncol = 1L)
  has_obs <- rowSums(!is.na(M)) > 0
  has_pos <- rowSums(M == 1, na.rm = TRUE) > 0
  out <- rep(NA_integer_, nrow(M))
  out[has_obs & has_pos] <- 1L
  out[has_obs & !has_pos] <- 0L
  out
}

# Helper: mark discordant among 100% het when same-sex attraction or partners
apply_discordant <- function(so_raw, sex_num, ssa_w1, ssa_adult, ssp_adult) {
  g <- as.character(code_so_group(so_raw))
  disc <- !is.na(so_raw) & so_raw == 1 & (
    (!is.na(ssa_w1) & ssa_w1 == 1L) |
      (!is.na(ssa_adult) & ssa_adult == 1L) |
      (!is.na(ssp_adult) & ssp_adult == 1L)
  )
  g[disc] <- "discordant_het"
  factor(g, levels = c("het", "mostly_het", "sm", "not_attracted", "discordant_het"))
}

# Union of identity-wave AIDs so W5/W6/W3-only respondents are not dropped
so_master <- dplyr::bind_rows(
  w4 |> dplyr::select(AID),
  w5 |> dplyr::select(AID),
  w6 |> dplyr::select(AID),
  w3 |> dplyr::select(AID)
) |>
  dplyr::distinct(AID) |>
  assert_unique_aid("so id union") |>
  dplyr::left_join(
    assert_unique_aid(
      w4 |> dplyr::select(AID, so_w4, attr_f_w4, attr_m_w4, n_male_ptnr_w4, n_female_ptnr_w4),
      "w4 so"
    ),
    by = "AID"
  ) |>
  dplyr::left_join(
    assert_unique_aid(
      w5 |> dplyr::select(AID, so_w5, attr_f_w5, attr_m_w5, n_male_ptnr_w5, n_female_ptnr_w5),
      "w5 so"
    ),
    by = "AID"
  ) |>
  dplyr::left_join(
    assert_unique_aid(
      w6 |> dplyr::select(AID, so_w6, attr_f_w6, attr_m_w6, n_male_ptnr_w6, n_female_ptnr_w6),
      "w6 so"
    ),
    by = "AID"
  ) |>
  dplyr::left_join(
    assert_unique_aid(w3 |> dplyr::select(AID, so_w3, attr_f_w3, attr_m_w3), "w3 so"),
    by = "AID"
  ) |>
  dplyr::left_join(assert_unique_aid(ssa_w1_df, "ssa_w1"), by = "AID") |>
  dplyr::mutate(
    # Eligibility / primary exposure: Waves IV–VI only (not Wave III alone)
    so_raw_primary = dplyr::coalesce(so_w4, so_w5, so_w6),
    has_adult_so = as.integer(!is.na(so_raw_primary)),
    # Adult same-sex attraction: 0 only if observed and never positive
    ssa_adult = dplyr::case_when(
      sex_w1 == 1L ~ flag_any_observed(attr_m_w3, attr_m_w4, attr_m_w5, attr_m_w6),
      sex_w1 == 2L ~ flag_any_observed(attr_f_w3, attr_f_w4, attr_f_w5, attr_f_w6),
      TRUE ~ NA_integer_
    ),
    # Adult same-sex partners (W4/W5 lifetime; W6 past-12mo).
    # Keep NA when the count was never observed (do not coerce missing → 0).
    ssp_adult = dplyr::case_when(
      sex_w1 == 1L ~ flag_any_observed(
        dplyr::if_else(is.na(n_male_ptnr_w4), NA_integer_, as.integer(n_male_ptnr_w4 > 0)),
        dplyr::if_else(is.na(n_male_ptnr_w5), NA_integer_, as.integer(n_male_ptnr_w5 > 0)),
        dplyr::if_else(is.na(n_male_ptnr_w6), NA_integer_, as.integer(n_male_ptnr_w6 > 0))
      ),
      sex_w1 == 2L ~ flag_any_observed(
        dplyr::if_else(is.na(n_female_ptnr_w4), NA_integer_, as.integer(n_female_ptnr_w4 > 0)),
        dplyr::if_else(is.na(n_female_ptnr_w5), NA_integer_, as.integer(n_female_ptnr_w5 > 0)),
        dplyr::if_else(is.na(n_female_ptnr_w6), NA_integer_, as.integer(n_female_ptnr_w6 > 0))
      ),
      TRUE ~ NA_integer_
    ),
    # Plan: 100% het identity + same-sex attraction OR partners (W1 or adult)
    so_group = apply_discordant(
      so_raw_primary, sex_w1, ssa_w1, ssa_adult, ssp_adult
    ),
    discordant_flag = as.integer(so_group == "discordant_het")
  ) |>
  assert_unique_aid("so_master")

fix_ped <- function(x) {
  x <- ah_num(x)
  x[x %in% 10] <- 1
  x[x %in% 11] <- NA_real_
  x
}

## 8. Wave I covariates (time-invariant) ---------------------------------------

cov_w1 <- w1 |>
  transmute(
    AID,
    sex = factor(sex_w1, levels = c(1, 2), labels = c("male", "female")),
    race_eth = factor(case_when(
      hispanic == 1 ~ "hispanic",
      race_b == 1 & race_w == 0 & race_a == 0 & race_n == 0 ~ "black",
      race_a == 1 & race_w == 0 & race_b == 0 ~ "asian",
      race_w == 1 & race_b == 0 & race_a == 0 & race_n == 0 & hispanic == 0 ~ "white",
      TRUE ~ "other_multiracial"
    )),
    # AUDIT FIX 2: 10 = never went to school (-> 1, lowest), 11 = level unknown (-> NA)
    # before pmax, otherwise these top codes override valid reports.
    parent_ed = pmax(fix_ped(mom_ed), fix_ped(dad_ed), fix_ped(pa12), na.rm = TRUE),
    parent_ed = if_else(is.infinite(parent_ed), NA_real_, parent_ed),
    # Collapsed parental education
    parent_ed_cat = factor(case_when(
      parent_ed %in% 1:2 ~ "lt_hs",
      parent_ed %in% 3:5 ~ "hs_ged_vocational",
      parent_ed %in% 6:7 ~ "some_college",
      parent_ed %in% 8:9 ~ "college_plus",
      TRUE ~ NA_character_
    ), levels = c("lt_hs", "hs_ged_vocational", "some_college", "college_plus")),
    nativity_us = dplyr::case_when(born_us %in% c(1, 7) ~ 1L, born_us == 0 ~ 0L, TRUE ~ NA_integer_)
  ) |>
  left_join(fam_w1 |> select(AID, family_structure, has_bio_mom, has_bio_dad), by = "AID")

## 9. Stack person-wave + weights + retention IPW ------------------------------

long_vars <- c(
  "AID", "wave", "age", "mode", "cesd",
  "sui_ideation_bin", "sui_attempt_bin", "binge_bin", "binge_4", "binge_5",
  "drug_bin", "drug_ever_w4", "dx_dep", "dx_anx", "dx_dep_bin", "dx_anx_bin", "dx_both",
  "dx_cat", "dx_dep_anx", "antidep"
)

stacked <- bind_rows(
  w1 |> select(any_of(long_vars)),
  w2 |> select(any_of(long_vars)),
  w3 |> select(any_of(long_vars)),
  w4 |> select(any_of(long_vars)),
  w5 |> select(any_of(long_vars)),
  w6 |> select(any_of(long_vars))
) |>
  left_join(
    so_master |> select(
      AID, so_group, has_adult_so, ssa_w1, ssa_adult, ssp_adult,
      discordant_flag, so_w3, so_w4, so_w5, so_w6,
      attr_f_w3, attr_m_w3, attr_f_w4, attr_m_w4, attr_f_w5, attr_m_w5,
      attr_f_w6, attr_m_w6,
      n_male_ptnr_w4, n_female_ptnr_w4, n_male_ptnr_w5, n_female_ptnr_w5,
      n_male_ptnr_w6, n_female_ptnr_w6, sex_w1
    ),
    by = "AID"
  ) |>
  left_join(cov_w1, by = "AID") |>
  left_join(w1_w, by = "AID") |>
  left_join(w6_w, by = "AID") |>
  mutate(
    in_w1 = AID %in% w1$AID,
    in_wave = 1L,
    # Time-varying identity: this wave's report (W3–VI only; W1–II NA)
    so_raw_tv = case_when(
      wave == 3L ~ so_w3,
      wave == 4L ~ so_w4,
      wave == 5L ~ so_w5,
      wave == 6L ~ so_w6,
      TRUE ~ NA_real_
    ),
    # Audit #11: discordance uses THIS wave's attraction/partners (not any-adult).
    # Wave I SSA still marks discordance (adolescent exposure), per primary rule.
    ssa_adult_tv = dplyr::case_when(
      wave == 3L & sex_w1 == 1L ~ flag_any_observed(attr_m_w3),
      wave == 3L & sex_w1 == 2L ~ flag_any_observed(attr_f_w3),
      wave == 4L & sex_w1 == 1L ~ flag_any_observed(attr_m_w4),
      wave == 4L & sex_w1 == 2L ~ flag_any_observed(attr_f_w4),
      wave == 5L & sex_w1 == 1L ~ flag_any_observed(attr_m_w5),
      wave == 5L & sex_w1 == 2L ~ flag_any_observed(attr_f_w5),
      wave == 6L & sex_w1 == 1L ~ flag_any_observed(attr_m_w6),
      wave == 6L & sex_w1 == 2L ~ flag_any_observed(attr_f_w6),
      TRUE ~ NA_integer_
    ),
    ssp_adult_tv = dplyr::case_when(
      wave == 4L & sex_w1 == 1L ~ flag_any_observed(
        dplyr::if_else(is.na(n_male_ptnr_w4), NA_integer_, as.integer(n_male_ptnr_w4 > 0))
      ),
      wave == 4L & sex_w1 == 2L ~ flag_any_observed(
        dplyr::if_else(is.na(n_female_ptnr_w4), NA_integer_, as.integer(n_female_ptnr_w4 > 0))
      ),
      wave == 5L & sex_w1 == 1L ~ flag_any_observed(
        dplyr::if_else(is.na(n_male_ptnr_w5), NA_integer_, as.integer(n_male_ptnr_w5 > 0))
      ),
      wave == 5L & sex_w1 == 2L ~ flag_any_observed(
        dplyr::if_else(is.na(n_female_ptnr_w5), NA_integer_, as.integer(n_female_ptnr_w5 > 0))
      ),
      wave == 6L & sex_w1 == 1L ~ flag_any_observed(
        dplyr::if_else(is.na(n_male_ptnr_w6), NA_integer_, as.integer(n_male_ptnr_w6 > 0))
      ),
      wave == 6L & sex_w1 == 2L ~ flag_any_observed(
        dplyr::if_else(is.na(n_female_ptnr_w6), NA_integer_, as.integer(n_female_ptnr_w6 > 0))
      ),
      TRUE ~ NA_integer_
    ),
    so_group_tv = apply_discordant(
      so_raw_tv, sex_w1, ssa_w1, ssa_adult_tv, ssp_adult_tv
    )
  )

# Analytic sample: Wave I respondents with a valid adult SO report (W4+)
# Retention: observed at the wave row (everyone in stacked is observed at that wave)
# Simple Wave I → midlife retention IPW for sensitivity / plan weight:
# predict retention to Wave IV+ from Wave I covariates + ssa_w1.
ret_dat <- cov_w1 |>
  assert_unique_aid("cov_w1") |>
  left_join(so_master |> select(AID, ssa_w1, has_adult_so), by = "AID") |>
  left_join(assert_unique_aid(w1_w, "w1_w"), by = "AID") |>
  left_join(
    assert_unique_aid(w1 |> select(AID, cesd_w1 = cesd, sui_ideation_w1 = sui_ideation_bin), "w1 ret"),
    by = "AID"
  ) |>
  mutate(
    retained_adult = as.integer(!is.na(has_adult_so) & has_adult_so),
    # AUDIT FIX 7 (2026-12-12): richer retention model with missing-indicator
    # levels, so persons with incomplete Wave I covariates still receive an IPW
    # (previously NA -> silently dropped from the analytic sample).
    ret_race = forcats::fct_na_value_to_level(factor(race_eth), "missing"),
    ret_ped = forcats::fct_na_value_to_level(factor(parent_ed_cat), "missing"),
    ret_fam = forcats::fct_na_value_to_level(factor(family_structure), "missing"),
    ret_nat = forcats::fct_na_value_to_level(factor(nativity_us), "missing"),
    ret_ssa = forcats::fct_na_value_to_level(factor(ssa_w1), "missing"),
    ret_si = forcats::fct_na_value_to_level(factor(sui_ideation_w1), "missing"),
    ret_cesd_miss = as.integer(is.na(cesd_w1)),
    ret_cesd = if_else(is.na(cesd_w1), 0, cesd_w1)
  ) |>
  assert_unique_aid("ret_dat")

# Fit retention model on cases with GSWGT1 (complete-ish covariates).
# Weights are scaled inside fit_retention_glm(); raw GSWGT1 does not converge.
ret_fit_dat <- ret_dat |>
  filter(!is.na(GSWGT1), GSWGT1 > 0, !is.na(retained_adult), !is.na(sex))
ret_fit <- fit_retention_glm(
  retained_adult ~ sex + ret_race + ret_ped + ret_fam + ret_nat + ret_ssa +
    ret_si + ret_cesd + ret_cesd_miss,
  data = ret_fit_dat,
  weight = "GSWGT1"
)
ret_dat$p_ret <- as.numeric(predict(ret_fit, newdata = ret_dat, type = "response"))
ret_dat$p_ret <- pmin(pmax(ret_dat$p_ret, 0.05), 0.95)
ret_dat$ret_ipw <- ifelse(ret_dat$retained_adult == 1, 1 / ret_dat$p_ret, NA_real_)
# Report the retention-weight distribution (Supplement; truncation at p = 0.05-0.95)
ret_p_raw <- as.numeric(predict(ret_fit, newdata = ret_dat, type = "response"))
ret_wt_summary <- ret_dat |>
  mutate(p_ret_raw = ret_p_raw) |>
  filter(retained_adult == 1, !is.na(GSWGT1)) |>
  summarise(
    n_persons = n(),
    n_p_truncated_low = sum(p_ret_raw < 0.05, na.rm = TRUE),
    n_p_truncated_high = sum(p_ret_raw > 0.95, na.rm = TRUE),
    ipw_min = min(ret_ipw, na.rm = TRUE), ipw_p50 = median(ret_ipw, na.rm = TRUE),
    ipw_p99 = quantile(ret_ipw, 0.99, na.rm = TRUE), ipw_max = max(ret_ipw, na.rm = TRUE),
    final_wt_p50 = median(GSWGT1 * ret_ipw, na.rm = TRUE),
    final_wt_max_over_median = max(GSWGT1 * ret_ipw, na.rm = TRUE) / median(GSWGT1 * ret_ipw, na.rm = TRUE)
  )
write_csv(ret_wt_summary, file.path(OUT_DIR, "tables", "etable_retention_weight_summary.csv"))
message(
  "Retention IPW: n=", ret_wt_summary$n_persons,
  " | p<0.05 truncated=", ret_wt_summary$n_p_truncated_low,
  " | p>0.95 truncated=", ret_wt_summary$n_p_truncated_high,
  " | IPW median=", round(ret_wt_summary$ipw_p50, 3),
  " max=", round(ret_wt_summary$ipw_max, 3)
)

stacked <- stacked |>
  left_join(ret_dat |> select(AID, ret_ipw, retained_adult), by = "AID") |>
  mutate(
    # Primary analysis weight (Paper 1 plan): Wave I weight × retention IPW
    analysis_weight = GSWGT1 * ret_ipw,
    # Sensitivity weights available on the file
    w_gsw13456 = GSW13456,
    mode_cov = factor(case_when(
      wave %in% c(1L, 2L, 3L, 4L) ~ "in_person_or_na",
      mode %in% c("W", "w") ~ "web",
      mode %in% c("I", "i") ~ "in_person",
      mode %in% c("M", "m") ~ "mail",
      is.na(mode) ~ "missing_mode",
      TRUE ~ "other_mode"
    )),
    # Wave VI binge: codes are 1 = none, 2+ = any binge days (factor labels).
    # Sex-specific NIAAA-style 4+ (female) / 5+ (male) items.
    binge_bin = case_when(
      wave == 6L & sex == "male" ~ as.integer(!is.na(binge_5) & binge_5 >= 2),
      wave == 6L & sex == "female" ~ as.integer(!is.na(binge_4) & binge_4 >= 2),
      TRUE ~ as.integer(binge_bin)
    ),
    drug_window = drug_window_label(wave),
    so_label = label_so(so_group),
    cesd_z = as.numeric(scale(cesd)), # temporary; re-standardize to W4 weighted mean below
    analytic = as.integer(
      in_w1 & has_adult_so & !is.na(so_group) &
        so_group != "not_attracted" & # report count separately; exclude from main models
        !is.na(age) & !is.na(sex) & !is.na(CLUSTER2) &
        !is.na(analysis_weight) & analysis_weight > 0
    )
  )

# Wave IV weighted mean/SD among analytic sample (for optional SMD supplement).
# Primary models use the harmonized CES-D sum in points (JAMA style).
CESD_W4_MU <- NA_real_
CESD_W4_SD <- NA_real_
w4_std <- stacked |>
  filter(wave == 4L, analytic == 1L, !is.na(cesd))
if (nrow(w4_std) > 0) {
  des_w4_tmp <- build_design(w4_std, "analysis_weight")
  CESD_W4_MU <- as.numeric(svymean(~cesd, des_w4_tmp, na.rm = TRUE))
  CESD_W4_SD <- sqrt(as.numeric(svyvar(~cesd, des_w4_tmp, na.rm = TRUE)))
  stacked <- stacked |> mutate(cesd_z = (cesd - CESD_W4_MU) / CESD_W4_SD)
  message(sprintf(
    "CES-D Wave IV weighted mean=%.3f, SD=%.3f (SMD = points / SD)",
    CESD_W4_MU, CESD_W4_SD
  ))
}

message(
  "Stacked rows: ", nrow(stacked),
  " | analytic person-waves: ", sum(stacked$analytic == 1, na.rm = TRUE)
)

# Report not_attracted count (unweighted persons), then suppress if <10
n_not_attr <- stacked |>
  filter(wave == 4L | !is.na(so_w4)) |>
  distinct(AID, .keep_all = TRUE) |>
  summarise(n = sum(so_group == "not_attracted", na.rm = TRUE)) |>
  pull(n)
message(
  "not_attracted persons (unweighted, approx): ",
  if (n_not_attr < 10) "<10" else n_not_attr
)

## 10. Fixed age-spline basis + survey design (R3: subpopulation) --------------
# Knots from analytic ages; basis attached to ALL stacked rows. Design is built
# on every Wave I–weighted person-wave, then subset() to analytic / sex / sens.

stacked <- stacked |>
  group_by(AID) |>
  mutate(analytic_person = as.integer(any(analytic == 1L))) |>
  ungroup() |>
  mutate(
    # Rows outside analytic keep a positive weight so their PSU stays in variance
    design_weight = if_else(analytic == 1L, analysis_weight, GSWGT1),
    so_group = factor(
      as.character(so_group),
      levels = c("het", "mostly_het", "sm", "not_attracted", "discordant_het")
    ),
    so_group_tv = factor(
      as.character(so_group_tv),
      levels = c("het", "mostly_het", "sm", "not_attracted", "discordant_het")
    )
  )

age_ok <- stacked$age[stacked$analytic == 1L & is.finite(stacked$age)]
age_knots <- as.numeric(quantile(age_ok, probs = c(0.25, 0.5, 0.75)))
age_bounds <- range(age_ok)

make_age_ns_grid <- function(ages_vec) {
  B <- as.data.frame(
    splines::ns(ages_vec, knots = age_knots, Boundary.knots = age_bounds)
  )
  names(B) <- paste0("age_ns", seq_len(ncol(B)))
  B
}

stacked <- stacked[, setdiff(names(stacked), paste0("age_ns", 1:4)), drop = FALSE]
stacked <- bind_cols(
  stacked,
  make_age_ns_grid(ifelse(is.finite(stacked$age), stacked$age, age_knots[2]))
)
stacked$so_label <- label_so(stacked$so_group)

des_all <- survey::svydesign(
  ids = ~CLUSTER2,
  weights = ~design_weight,
  nest = TRUE,
  data = stacked |> filter(!is.na(GSWGT1), GSWGT1 > 0, !is.na(CLUSTER2))
)
des <- subset(des_all, analytic == 1L)
# Drop unused SO level on the analytic design (not_attracted already excluded)
des$variables$so_group <- droplevels(factor(
  as.character(des$variables$so_group),
  levels = c("het", "mostly_het", "sm", "discordant_het")
))
des$variables$so_label <- label_so(des$variables$so_group)
des_m <- subset(des, sex == "male")
des_f <- subset(des, sex == "female")

# Convenience analytic data frame (still used for descriptives / MI / LMM)
dat_an <- des$variables

## 11. Descriptive tables + JAMA Table 1 (R8) ----------------------------------

desc_tab <- dat_an |>
  distinct(AID, sex, so_group, so_label) |>
  count(sex, so_label, name = "n_unw") |>
  suppress_small_cells()

write_csv(desc_tab, file.path(OUT_DIR, "tables", "table0_n_by_sex_so.csv"))
print(desc_tab)

# Table 1: Wave I characteristics by sex × SO (subpopulation of des_all)
des_w1 <- subset(des_all, wave == 1L & analytic_person == 1L)
# Restrict SO levels in the design variables for svyby
des_w1$variables$so_group <- droplevels(factor(
  as.character(des_w1$variables$so_group),
  levels = c("het", "mostly_het", "sm", "discordant_het")
))
# Manuscript Table 1: fold Asian into other/multiracial (SM cells were 0%).
# Models keep the original race_eth coding; this is display-only.
des_w1$variables$race_eth_tab <- factor(
  ifelse(
    as.character(des_w1$variables$race_eth) == "asian",
    "other_multiracial",
    as.character(des_w1$variables$race_eth)
  ),
  levels = c("white", "black", "hispanic", "other_multiracial")
)
# Distinct respondents per sex × SO (disclosure gate for all Table 1 cells)
tab1_n_raw <- des_w1$variables |>
  distinct(AID, sex, so_group) |>
  count(sex, so_group, name = "n_persons")
tab1_n <- tab1_n_raw |>
  rename(n_unw = n_persons) |>
  suppress_small_cells(n_col = "n_unw")
tab1_vars <- c("race_eth_tab", "parent_ed_cat", "family_structure", "nativity_us")
tab1_cat <- bind_rows(lapply(tab1_vars, function(v) {
  f <- as.formula(paste0("~", v))
  est <- tryCatch(
    survey::svyby(f, ~sex + so_group, des_w1, survey::svymean, na.rm = TRUE),
    error = function(e) {
      stop("Table 1 svyby failed for ", v, ": ", conditionMessage(e))
    }
  )
  out <- as_tibble(est) |> mutate(
    variable = if (identical(v, "race_eth_tab")) "race_eth" else v,
    .before = 1
  )
  # Clean display names when using race_eth_tab (Asian folded into other)
  names(out) <- sub("race_eth_tab", "race_eth", names(out), fixed = TRUE)
  out
}))
# Suppress weighted estimates when the sex × SO cell has <10 persons
if (nrow(tab1_cat) > 0L) {
  tab1_cat <- tab1_cat |>
    left_join(tab1_n_raw, by = c("sex", "so_group")) |>
    suppress_small_cells(n_col = "n_persons")
}
tab1_age <- tryCatch({
  as_tibble(survey::svyby(~age, ~sex + so_group, des_w1, survey::svymean, na.rm = TRUE)) |>
    mutate(variable = "age_w1") |>
    left_join(tab1_n_raw, by = c("sex", "so_group")) |>
    suppress_small_cells(n_col = "n_persons")
}, error = function(e) {
  stop("Table 1 age svyby failed: ", conditionMessage(e))
})
tab1_cesd <- tryCatch({
  as_tibble(survey::svyby(~cesd, ~sex + so_group, des_w1, survey::svymean, na.rm = TRUE)) |>
    mutate(variable = "cesd_w1") |>
    left_join(tab1_n_raw, by = c("sex", "so_group")) |>
    suppress_small_cells(n_col = "n_persons")
}, error = function(e) {
  stop("Table 1 CES-D svyby failed: ", conditionMessage(e))
})
waves_obs <- stacked |>
  filter(analytic_person == 1L) |>
  group_by(AID, sex, so_group) |>
  summarise(n_waves = n_distinct(wave), .groups = "drop") |>
  count(sex, so_group, n_waves, name = "n_unw") |>
  suppress_small_cells()
write_csv(tab1_n, file.path(OUT_DIR, "tables", "Table1_wave1_n_by_sex_so.csv"))
if (!is.null(tab1_cat) && nrow(tab1_cat) > 0L) {
  write_csv(tab1_cat, file.path(OUT_DIR, "tables", "Table1_wave1_by_sex_so.csv"))
}
if (!is.null(tab1_age)) write_csv(tab1_age, file.path(OUT_DIR, "tables", "Table1_wave1_age.csv"))
if (!is.null(tab1_cesd)) write_csv(tab1_cesd, file.path(OUT_DIR, "tables", "Table1_wave1_cesd.csv"))
write_csv(waves_obs, file.path(OUT_DIR, "tables", "Table1_waves_observed.csv"))

# JAMA Table 1 display: long rows Characteristic × Sex × SO with N / % or mean (SE)
tab1_jama_rows <- list()
tab1_jama_rows[[1]] <- tab1_n |>
  mutate(
    Characteristic = "Unweighted No.",
    Level = "",
    Sex = sex_lab(sex),
    `Sexual orientation` = label_so(so_group),
    Estimate = as.character(n_unw)
  ) |>
  select(Characteristic, Level, Sex, `Sexual orientation`, Estimate)
if (!is.null(tab1_age) && nrow(tab1_age) > 0L) {
  tab1_jama_rows[[length(tab1_jama_rows) + 1L]] <- tab1_age |>
    transmute(
      Characteristic = "Age at Wave I, mean (SE), y",
      Level = "",
      Sex = sex_lab(sex),
      `Sexual orientation` = label_so(so_group),
      Estimate = ifelse(
        is.finite(as.numeric(age)) & is.finite(as.numeric(se)),
        sprintf("%.1f (%.2f)", as.numeric(age), as.numeric(se)),
        NA_character_
      )
    )
}
if (!is.null(tab1_cesd) && nrow(tab1_cesd) > 0L) {
  tab1_jama_rows[[length(tab1_jama_rows) + 1L]] <- tab1_cesd |>
    transmute(
      Characteristic = "CES-D score, mean (SE), points",
      Level = "",
      Sex = sex_lab(sex),
      `Sexual orientation` = label_so(so_group),
      Estimate = ifelse(
        is.finite(as.numeric(cesd)) & is.finite(as.numeric(se)),
        sprintf("%.2f (%.2f)", as.numeric(cesd), as.numeric(se)),
        NA_character_
      )
    )
}
# Categorical proportions from wide svyby output
if (!is.null(tab1_cat) && nrow(tab1_cat) > 0L) {
  level_labs <- list(
    race_eth = c(
      race_ethwhite = "White", race_ethblack = "Black",
      race_ethhispanic = "Hispanic", race_ethother_multiracial = "Other / multiracial"
    ),
    parent_ed_cat = c(
      parent_ed_catlt_hs = "Less than high school",
      parent_ed_caths_ged_vocational = "High school / GED / vocational",
      parent_ed_catsome_college = "Some college",
      parent_ed_catcollege_plus = "College or higher"
    ),
    family_structure = c(
      family_structuretwo_biological_parents = "Two biological parents",
      family_structuresingle_biological_parent = "Single biological parent",
      family_structurestep_or_blended = "Step / blended",
      family_structureother_parent_figures = "Other parent figures",
      family_structureno_resident_parent = "No resident parent"
    ),
    nativity_us = c(nativity_us = "Born in the US")
  )
  char_labs <- c(
    race_eth = "Race and ethnicity, %",
    parent_ed_cat = "Parental education, %",
    family_structure = "Family structure, %",
    nativity_us = "Nativity, %"
  )
  for (v in unique(tab1_cat$variable)) {
    rows_v <- tab1_cat |> filter(variable == v)
    labs_v <- level_labs[[v]]
    if (is.null(labs_v)) next
    for (nm in names(labs_v)) {
      se_nm <- paste0("se.", nm)
      if (!nm %in% names(rows_v)) next
      p <- rows_v[[nm]]
      s <- if (se_nm %in% names(rows_v)) rows_v[[se_nm]] else rep(NA_real_, nrow(rows_v))
      tab1_jama_rows[[length(tab1_jama_rows) + 1L]] <- tibble(
        Characteristic = unname(char_labs[[v]] %||% v),
        Level = unname(labs_v[[nm]]),
        Sex = sex_lab(rows_v$sex),
        `Sexual orientation` = label_so(rows_v$so_group),
        Estimate = ifelse(
          is.finite(p) & is.finite(s),
          sprintf("%.1f (%.1f)", 100 * p, 100 * s),
          ifelse(is.finite(p), sprintf("%.1f", 100 * p), NA_character_)
        )
      )
    }
  }
}
tab1_jama <- bind_rows(tab1_jama_rows)
write_csv(tab1_jama, file.path(OUT_DIR, "tables", "Table1_jama.csv"))
message("Table 1 components written (including Table1_jama.csv)")

# Discordant composition (person-level flags among analytic sample)
disc_comp <- dat_an |>
  distinct(AID, sex, so_group, ssa_w1, ssa_adult, ssp_adult, discordant_flag) |>
  summarise(
    n_persons = n(),
    n_discordant = sum(so_group == "discordant_het", na.rm = TRUE),
    n_ssa_w1 = sum(ssa_w1 == 1L, na.rm = TRUE),
    n_ssa_adult = sum(ssa_adult == 1L, na.rm = TRUE),
    n_ssp_adult = sum(ssp_adult == 1L, na.rm = TRUE),
    .by = sex
  )
# Suppress every reported count when that count is <10 (not only n_discordant)
for (cn in c("n_discordant", "n_ssa_w1", "n_ssa_adult", "n_ssp_adult")) {
  disc_comp <- suppress_small_cells(disc_comp, n_col = cn)
}
write_csv(disc_comp, file.path(OUT_DIR, "tables", "table0_discordant_composition.csv"))
print(disc_comp)

fam_tab <- dat_an |>
  distinct(AID, sex, family_structure) |>
  count(sex, family_structure, name = "n_unw") |>
  suppress_small_cells()
write_csv(fam_tab, file.path(OUT_DIR, "tables", "table0_n_by_sex_family_structure.csv"))
print(fam_tab)

drug_window_tab <- dat_an |>
  count(wave, drug_window, name = "n_unw") |>
  suppress_small_cells() |>
  mutate(
    content_note = dplyr::case_when(
      wave == 1L ~ "marijuana, cocaine, inhalants, other illicit (past 30d)",
      wave == 2L ~ "marijuana only (past 30d)",
      wave == 3L ~ "illicit + nonmedical Rx (past year / since 1995)",
      wave == 4L ~ "marijuana or favorite other drug (past 30d; not lifetime)",
      wave %in% c(5L, 6L) ~ "illicit + nonmedical Rx (past 30d)",
      TRUE ~ NA_character_
    )
  )
write_csv(drug_window_tab, file.path(OUT_DIR, "tables", "table0_drug_window_by_wave.csv"))

## 12. Primary model — CES-D trajectory ----------------------------------------
# g{E(Y)} = f(age) + SO + f(age)×SO + Wave I confounders + mode
# f(age) = natural cubic spline, df = 4; sex-stratified.
# Outcome = harmonized CES-D sum in points (JAMA: mean differences on the
# instrument scale). Optional SMD = points / CESD_W4_SD in the Supplement.

fit_cesd_sex <- function(design) {
  survey::svyglm(
    cesd ~ (age_ns1 + age_ns2 + age_ns3 + age_ns4) * so_group +
      race_eth + parent_ed_cat + family_structure + nativity_us + mode_cov,
    design = design
  )
}

message("Fitting CES-D models (male / female)...")
fit_m <- fit_cesd_sex(des_m)
fit_f <- fit_cesd_sex(des_f)

## 13. Estimands at ages 15,20,25,30,35,40,45 + gap(45)-gap(20) (R5) ------------

ages <- c(15, 20, 25, 30, 35, 40, 45)
so_levels_main <- c("het", "mostly_het", "sm", "discordant_het")
contrast_so_main <- c("mostly_het", "sm", "discordant_het")

most_common <- function(x) {
  x <- droplevels(factor(x))
  names(sort(table(x, useNA = "no"), decreasing = TRUE))[1]
}

ref_profile <- function(d0) {
  list(
    race_eth = most_common(d0$race_eth),
    parent_ed_cat = most_common(na.omit(d0$parent_ed_cat)),
    family_structure = most_common(d0$family_structure),
    mode_cov = most_common(d0$mode_cov)
  )
}

build_pred_grid <- function(d0, ages_vec, so_vec) {
  d0$so_group <- droplevels(d0$so_group)
  d0$race_eth <- droplevels(d0$race_eth)
  d0$parent_ed_cat <- droplevels(d0$parent_ed_cat)
  d0$family_structure <- droplevels(d0$family_structure)
  d0$mode_cov <- droplevels(factor(d0$mode_cov))
  age_lo <- min(d0$age, na.rm = TRUE)
  age_hi <- max(d0$age, na.rm = TRUE)
  ages_use <- ages_vec[ages_vec >= floor(age_lo) & ages_vec <= ceiling(age_hi)]
  if (length(ages_use) < 2L) ages_use <- ages_vec
  so_use <- intersect(so_vec, levels(d0$so_group))
  rp <- ref_profile(d0)
  base_grid <- tidyr::expand_grid(
    age = ages_use,
    so_group = factor(so_use, levels = levels(d0$so_group)),
    race_eth = factor(rp$race_eth, levels = levels(d0$race_eth)),
    parent_ed_cat = factor(rp$parent_ed_cat, levels = levels(d0$parent_ed_cat)),
    family_structure = factor(rp$family_structure, levels = levels(d0$family_structure)),
    nativity_us = 1L,
    mode_cov = factor(rp$mode_cov, levels = levels(d0$mode_cov))
  )
  bind_cols(base_grid, make_age_ns_grid(base_grid$age))
}

predict_curves <- function(fit, sex_label) {
  d0 <- fit$survey.design$variables
  grid <- build_pred_grid(d0, ages, so_levels_main)
  marginaleffects::predictions(fit, newdata = grid, type = "response") |>
    as_tibble() |>
    mutate(sex = sex_label)
}

# R5a: CES-D gaps as exact linear contrasts (accounts for coefficient covariance)
cesd_gap_contrasts <- function(fit, g, ages_vec = ages) {
  b <- coef(fit)
  nm <- names(b)
  B <- as.matrix(make_age_ns_grid(ages_vec))
  so_main <- paste0("so_group", g)
  so_int <- paste0("age_ns", 1:4, ":so_group", g)
  # treatment contrasts may also appear as so_groupg:age_ns*
  so_int_alt <- paste0("so_group", g, ":age_ns", 1:4)
  L <- lapply(seq_along(ages_vec), function(i) {
    v <- setNames(numeric(length(b)), nm)
    if (so_main %in% nm) v[so_main] <- 1
    for (j in 1:4) {
      if (so_int[j] %in% nm) v[so_int[j]] <- B[i, j]
      else if (so_int_alt[j] %in% nm) v[so_int_alt[j]] <- B[i, j]
    }
    v
  })
  names(L) <- paste0("gap_", ages_vec)
  if (all(c(20, 45) %in% ages_vec)) {
    L[["change_45_minus_20"]] <- L[["gap_45"]] - L[["gap_20"]]
  }
  # Drop contrasts that are all zero (level absent)
  L <- L[vapply(L, function(v) any(abs(v) > 0), logical(1))]
  if (!length(L)) return(tibble())
  est <- survey::svycontrast(fit, L)
  tibble::tibble(
    term = names(L),
    contrast_so = g,
    contrast_label = label_so(g),
    age = dplyr::case_when(
      grepl("^gap_", names(L)) ~ as.numeric(sub("^gap_", "", names(L))),
      TRUE ~ NA_real_
    ),
    estimate = as.numeric(coef(est)),
    std.error = as.numeric(survey::SE(est)),
    conf.low = estimate - 1.96 * std.error,
    conf.high = estimate + 1.96 * std.error
  )
}

# R5b: binary prevalence differences averaged over observed covariates.
# Note: for survey::svyglm, avg_comparisons(..., by = "age_t") collapses; use
# per-age comparisons for gaps and avg_predictions + hypotheses for change.
cf_at_ages <- function(fit, ages_vec) {
  mf <- model.frame(fit)
  mf$w <- weights(fit, type = "prior")
  B <- make_age_ns_grid(ages_vec)
  dplyr::bind_rows(lapply(seq_along(ages_vec), function(i) {
    d <- mf
    d[paste0("age_ns", 1:4)] <- B[rep(i, nrow(d)), ]
    d$age_t <- ages_vec[i]
    d
  }))
}

cf_at_ages_so <- function(fit, ages_vec, so_levels) {
  mf <- model.frame(fit)
  mf$w <- weights(fit, type = "prior")
  B <- make_age_ns_grid(ages_vec)
  dplyr::bind_rows(lapply(seq_along(ages_vec), function(i) {
    dplyr::bind_rows(lapply(so_levels, function(s) {
      d <- mf
      d[paste0("age_ns", 1:4)] <- B[rep(i, nrow(d)), ]
      d$age_t <- ages_vec[i]
      d$so_group <- factor(s, levels = levels(mf$so_group))
      d
    }))
  }))
}

binary_gap <- function(fit, g, ages_vec = ages) {
  dplyr::bind_rows(lapply(ages_vec, function(a) {
    marginaleffects::avg_comparisons(
      fit,
      newdata = cf_at_ages(fit, a),
      variables = list(so_group = c("het", g)),
      wts = "w"
    ) |>
      as_tibble() |>
      mutate(
        age = a,
        contrast_so = g,
        contrast_label = label_so(g)
      )
  }))
}

binary_change <- function(fit, g) {
  # Do NOT filter/arrange the predictions object — that strips the vcov and
  # leaves change CIs as NA (marginaleffects 1.0). Restrict newdata to het/g
  # so by= returns exactly 4 rows in age_t × so_group order.
  nd <- cf_at_ages_so(fit, c(20, 45), c("het", g))
  # Force so_group level order so rows are: 20 het, 20 g, 45 het, 45 g
  nd$so_group <- factor(as.character(nd$so_group), levels = c("het", g))
  pr <- marginaleffects::avg_predictions(
    fit, newdata = nd, by = c("age_t", "so_group"), wts = "w"
  )
  if (nrow(pr) != 4L) {
    stop(
      "expected 4 prediction rows for change estimand; got ", nrow(pr),
      " — order: ", paste(pr$age_t, pr$so_group, collapse = "; ")
    )
  }
  # Assert order before positional hypothesis
  stopifnot(
    identical(as.numeric(pr$age_t), c(20, 20, 45, 45)),
    identical(as.character(pr$so_group), c("het", g, "het", g))
  )
  h <- marginaleffects::hypotheses(pr, hypothesis = "(b4 - b3) - (b2 - b1) = 0")
  as_tibble(h) |>
    mutate(
      contrast_so = g,
      contrast_label = label_so(g),
      gap45_minus_gap20 = estimate,
      se_change = std.error,
      conf.low = conf.low,
      conf.high = conf.high
    )
}

# Audit #9 sensitivity: average over persons (one row per AID), not person-waves.
# Restrict to the fitted estimation sample (model-frame rows), then keep the
# first row per AID so other sexes and outcome-incomplete rows are excluded.
cf_at_ages_person <- function(fit, ages_vec) {
  v <- fit$survey.design$variables
  mf <- model.frame(fit)
  if (!"AID" %in% names(v)) {
    stop("cf_at_ages_person: AID missing from the survey design")
  }
  # Row names survive survey::subset(); they are not positions in the
  # subsetted data frame, so match by name rather than as.integer().
  rn <- rownames(mf)
  if (is.null(rn) || !length(rn) || !all(rn %in% rownames(v))) {
    stop("cf_at_ages_person: model-frame rows do not index the survey design")
  }
  est <- v[rn, , drop = FALSE]
  est$.row_id <- match(rn, rownames(v))
  one <- est |>
    dplyr::filter(!is.na(analysis_weight), analysis_weight > 0) |>
    dplyr::arrange(AID, .row_id) |>
    dplyr::distinct(AID, .keep_all = TRUE)
  if (nrow(one) < 2L) stop("cf_at_ages_person: fewer than 2 persons in the estimation sample")
  for (nm in intersect(
    c("so_group", "race_eth", "parent_ed_cat", "family_structure", "mode_cov"),
    names(mf)
  )) {
    one[[nm]] <- factor(as.character(one[[nm]]), levels = levels(mf[[nm]]))
  }
  one$w <- one$analysis_weight
  B <- make_age_ns_grid(ages_vec)
  dplyr::bind_rows(lapply(seq_along(ages_vec), function(i) {
    d <- one
    d[paste0("age_ns", 1:4)] <- B[rep(i, nrow(d)), ]
    d$age_t <- ages_vec[i]
    d
  }))
}

binary_gap_person <- function(fit, g, ages_vec = ages) {
  dplyr::bind_rows(lapply(ages_vec, function(a) {
    marginaleffects::avg_comparisons(
      fit,
      newdata = cf_at_ages_person(fit, a),
      variables = list(so_group = c("het", g)),
      wts = "w"
    ) |>
      as_tibble() |>
      mutate(
        age = a,
        contrast_so = g,
        contrast_label = label_so(g)
      )
  }))
}

finalize_preds <- function(pred_df) {
  pred_df |> mutate(so_label = label_so(so_group))
}

export_outcome_results <- function(prefix, preds, gaps, cmp_all, cmp_change, gap_change,
                                   title_curve, ylab_curve, title_gap, ylab_gap) {
  write_csv(preds, file.path(OUT_DIR, "tables", paste0(prefix, "_predicted_means_by_age_so_sex.csv")))
  write_csv(gaps, file.path(OUT_DIR, "tables", paste0(prefix, "_gaps_vs_het_by_age_sex.csv")))
  write_csv(cmp_all, file.path(OUT_DIR, "tables", paste0(prefix, "_comparisons_by_age.csv")))
  write_csv(cmp_change, file.path(OUT_DIR, "tables", paste0(prefix, "_gap45_minus_gap20.csv")))
  if (!is.null(gap_change) && nrow(gap_change) > 0L) {
    write_csv(gap_change, file.path(OUT_DIR, "tables", paste0(prefix, "_gap_change_from_predictions.csv")))
  }
  plot_traj_linetype(
    preds, "estimate", "conf.low", "conf.high", "so_label",
    title_curve, ylab_curve,
    file.path(OUT_DIR, "figures", paste0("fig_", prefix, "_curves.pdf"))
  )
  if (nrow(cmp_all) > 0L) {
    plot_gap_linetype(
      cmp_all, title_gap, ylab_gap,
      file.path(OUT_DIR, "figures", paste0("fig_", prefix, "_gaps.pdf"))
    )
  }
}

run_age_trajectory <- function(fit_m, fit_f, outcome_name, family_label = "gaussian") {
  pred_m <- predict_curves(fit_m, "male")
  pred_f <- predict_curves(fit_f, "female")
  preds <- finalize_preds(bind_rows(pred_m, pred_f))
  # Descriptive point gaps from predictions (not used for inference)
  gaps <- preds |>
    select(sex, age, so_group, so_label, estimate, conf.low, conf.high) |>
    group_by(sex, age) |>
    mutate(gap = estimate - estimate[so_group == "het"]) |>
    ungroup() |>
    filter(so_group != "het")
  ages_in_preds <- sort(unique(preds$age))
  message(outcome_name, " prediction ages: ", paste(ages_in_preds, collapse = ", "))
  gap_change <- gaps |>
    filter(age %in% intersect(c(20, 45), ages_in_preds)) |>
    select(sex, so_label, age, gap) |>
    tidyr::pivot_wider(names_from = age, values_from = gap, names_prefix = "gap_")
  if (all(c("gap_20", "gap_45") %in% names(gap_change))) {
    gap_change <- gap_change |> mutate(gap45_minus_gap20 = gap_45 - gap_20)
  }

  if (identical(family_label, "gaussian")) {
    cmp_all <- bind_rows(
      lapply(contrast_so_main, function(g) {
        bind_rows(
          cesd_gap_contrasts(fit_f, g) |> mutate(sex = "female"),
          cesd_gap_contrasts(fit_m, g) |> mutate(sex = "male")
        )
      })
    ) |>
      filter(!is.na(age))
    cmp_change <- bind_rows(
      lapply(contrast_so_main, function(g) {
        bind_rows(
          cesd_gap_contrasts(fit_f, g) |> mutate(sex = "female"),
          cesd_gap_contrasts(fit_m, g) |> mutate(sex = "male")
        )
      })
    ) |>
      filter(term == "change_45_minus_20") |>
      transmute(
        sex, contrast_so, contrast_label,
        gap45_minus_gap20 = estimate,
        se_change = std.error,
        conf.low, conf.high
      )
  } else {
    cmp_all <- bind_rows(
      lapply(contrast_so_main, function(g) {
        bind_rows(
          binary_gap(fit_f, g) |> mutate(sex = "female"),
          binary_gap(fit_m, g) |> mutate(sex = "male")
        )
      })
    )
    if (nrow(cmp_all) > 0L) {
      cmp_all <- cmp_all |>
        transmute(
          sex, age, contrast_so, contrast_label,
          estimate, std.error, conf.low, conf.high
        )
    }
    cmp_change <- bind_rows(
      lapply(contrast_so_main, function(g) {
        bind_rows(
          binary_change(fit_f, g) |> mutate(sex = "female"),
          binary_change(fit_m, g) |> mutate(sex = "male")
        )
      })
    )
    if (nrow(cmp_change) > 0L) {
      cmp_change <- cmp_change |>
        transmute(
          sex, contrast_so, contrast_label,
          gap45_minus_gap20, se_change,
          conf.low, conf.high
        )
    }
  }

  list(
    preds = preds, gaps = gaps, cmp_all = cmp_all,
    cmp_change = cmp_change, gap_change = gap_change,
    family_label = family_label
  )
}

cesd_res <- run_age_trajectory(fit_m, fit_f, "CES-D")
preds <- cesd_res$preds
gaps <- cesd_res$gaps
cmp_all <- cesd_res$cmp_all
cmp_change <- cesd_res$cmp_change
gap_change <- cesd_res$gap_change

export_outcome_results(
  "cesd", preds, gaps, cmp_all, cmp_change, gap_change,
  "CES-D: predicted means by age and sexual orientation",
  "Predicted mean CES-D score, points",
  "Orientation gap vs exclusively heterosexual (CES-D)",
  "Mean difference, points"
)
message("Primary CES-D estimands written to ", file.path(OUT_DIR, "tables"))

## 14–15. Other outcomes (same estimand pipeline where data allow) -------------

fit_outcome_sex <- function(design, outcome, binary = TRUE) {
  rhs <- "(age_ns1 + age_ns2 + age_ns3 + age_ns4) * so_group + race_eth + parent_ed_cat + family_structure + nativity_us + mode_cov"
  fml <- as.formula(paste(outcome, "~", rhs))
  if (isTRUE(binary)) {
    survey::svyglm(fml, design = design, family = quasipoisson())
  } else {
    survey::svyglm(fml, design = design)
  }
}

droplevels_design <- function(design) {
  # Ensure factor levels match the estimation sample (critical for W5/VI-only outcomes)
  v <- design$variables
  for (nm in c("so_group", "race_eth", "parent_ed_cat", "family_structure", "mode_cov", "sex")) {
    if (nm %in% names(v) && (is.factor(v[[nm]]) || is.character(v[[nm]]))) {
      v[[nm]] <- droplevels(factor(v[[nm]]))
    }
  }
  design$variables <- v
  design
}

run_binary_pipeline <- function(outcome, prefix, title_stem, ylab_curve, ylab_gap) {
  # Audit #9: estimands average over the person-wave covariate distribution
  # (more frequently observed persons contribute more rows).
  message("Fitting / exporting outcome: ", outcome)
  ok_m <- !is.na(des_m$variables[[outcome]])
  ok_f <- !is.na(des_f$variables[[outcome]])
  if (sum(ok_m) < 50L || sum(ok_f) < 50L) {
    warning(outcome, ": too few non-missing rows after design subset; skipping age trajectory.")
    return(invisible(NULL))
  }
  fit_m_o <- fit_outcome_sex(droplevels_design(subset(des_m, ok_m)), outcome, binary = TRUE)
  fit_f_o <- fit_outcome_sex(droplevels_design(subset(des_f, ok_f)), outcome, binary = TRUE)
  res <- run_age_trajectory(fit_m_o, fit_f_o, outcome, family_label = "quasipoisson")
  export_outcome_results(
    prefix, res$preds, res$gaps, res$cmp_all, res$cmp_change, res$gap_change,
    paste0(title_stem, ": predicted prevalence by age and sexual orientation"),
    ylab_curve,
    paste0("Orientation gap vs exclusively heterosexual (", title_stem, ")"),
    ylab_gap
  )
  invisible(res)
}

# Store results for JAMA main-text figures / Table 2
jama_store <- new.env(parent = emptyenv())

# Co-primary / secondary binaries with age trajectories
jama_store$ideation <- run_binary_pipeline(
  "sui_ideation_bin", "sui_ideation", "Suicidal ideation (past 12 months)",
  "Predicted prevalence", "Prevalence difference"
)
jama_store$binge <- run_binary_pipeline(
  "binge_bin", "binge", "Heavy episodic drinking",
  "Predicted prevalence", "Prevalence difference"
)
jama_store$drug <- run_binary_pipeline(
  "drug_bin", "drug", "Illicit / nonmedical drug use",
  "Predicted prevalence", "Prevalence difference"
)

# Adult-wave outcomes (R2: depression, anxiety, both, either)
run_binary_pipeline(
  "dx_dep_bin", "dx_dep", "Diagnosed depression (ever)",
  "Predicted prevalence", "Prevalence difference"
)
run_binary_pipeline(
  "dx_anx_bin", "dx_anx", "Diagnosed anxiety or panic disorder (ever)",
  "Predicted prevalence", "Prevalence difference"
)
run_binary_pipeline(
  "dx_both", "dx_both", "Diagnosed depression and anxiety (ever)",
  "Predicted prevalence", "Prevalence difference"
)
run_binary_pipeline(
  "dx_dep_anx", "dx_dep_anx", "Diagnosed depression or anxiety (ever)",
  "Predicted prevalence", "Prevalence difference"
)
run_binary_pipeline(
  "antidep", "antidep", "Antidepressant use",
  "Predicted prevalence", "Prevalence difference"
)

# Diagnosis eTable: weighted % of dx_cat by sex × group at W4/W5/W6
message("Writing diagnosis split eTable...")
des_dx <- subset(des, wave %in% 4:6 & !is.na(dx_cat))
des_dx$variables$so_group <- droplevels(factor(
  as.character(des_dx$variables$so_group),
  levels = c("het", "mostly_het", "sm", "discordant_het")
))
des_dx$variables$dx_cat <- factor(
  des_dx$variables$dx_cat,
  levels = c("neither", "depression_only", "anxiety_only", "both")
)
dx_n_raw <- des_dx$variables |>
  distinct(AID, sex, so_group, wave) |>
  count(sex, so_group, wave, name = "n_persons")
dx_etable <- tryCatch({
  as_tibble(survey::svyby(
    ~dx_cat, ~sex + so_group + wave, des_dx, survey::svymean, na.rm = TRUE
  )) |>
    left_join(dx_n_raw, by = c("sex", "so_group", "wave")) |>
    suppress_small_cells(n_col = "n_persons")
}, error = function(e) {
  stop("dx eTable svyby failed: ", conditionMessage(e))
})
write_csv(dx_etable, file.path(OUT_DIR, "tables", "etable_dx_cat_by_sex_so_wave.csv"))
# Count yes→no flips for "ever" diagnosis items (report, do not recode)
dx_flip <- dat_an |>
  filter(wave %in% 4:6, !is.na(dx_dep_bin) | !is.na(dx_anx_bin)) |>
  arrange(AID, wave) |>
  group_by(AID) |>
  summarise(
    dep_yes_then_no = any(dx_dep_bin == 1 & lead(dx_dep_bin) == 0, na.rm = TRUE),
    anx_yes_then_no = any(dx_anx_bin == 1 & lead(dx_anx_bin) == 0, na.rm = TRUE),
    .groups = "drop"
  ) |>
  summarise(
    n_persons = n(),
    n_dep_yes_then_no = sum(dep_yes_then_no, na.rm = TRUE),
    n_anx_yes_then_no = sum(anx_yes_then_no, na.rm = TRUE)
  )
for (cn in c("n_dep_yes_then_no", "n_anx_yes_then_no")) {
  dx_flip <- suppress_small_cells(dx_flip, n_col = cn)
}
write_csv(dx_flip, file.path(OUT_DIR, "tables", "etable_dx_yes_to_no_flips.csv"))

# R6: Suicide attempt — event counts + pooled model with age spline
message("Suicide attempt event counts and pooled model (R6)...")
att_counts <- dat_an |>
  filter(!is.na(sui_attempt_bin)) |>
  mutate(stage = cut(
    age, c(-Inf, 21, 32, Inf),
    labels = c("adolescence", "young_adult", "midlife")
  )) |>
  group_by(sex, so_group, stage) |>
  summarise(
    person_waves = n(),
    n_unw = sum(sui_attempt_bin),
    # Distinct respondents with an attempt event (disclosure gate)
    persons = n_distinct(AID[sui_attempt_bin == 1]),
    .groups = "drop"
  ) |>
  # Suppress on distinct persons with events, not person-wave event totals
  suppress_small_cells(n_col = "persons")
write_csv(att_counts, file.path(OUT_DIR, "tables", "sui_attempt_event_counts.csv"))
print(att_counts)

fit_att <- tryCatch({
  survey::svyglm(
    sui_attempt_bin ~ (age_ns1 + age_ns2 + age_ns3 + age_ns4) + so_group + sex +
      race_eth + parent_ed_cat + family_structure + nativity_us + mode_cov,
    design = subset(des, !is.na(sui_attempt_bin)),
    family = quasipoisson()
  )
}, error = function(e) {
  stop("Attempt pooled model failed: ", conditionMessage(e))
})

att_pd <- tibble()
att_pr <- tibble()
if (!is.null(fit_att)) {
  mf_att <- model.frame(fit_att)
  mf_att$w <- weights(fit_att, type = "prior")
  att_pd <- tryCatch({
    marginaleffects::avg_comparisons(
      fit_att, newdata = mf_att, wts = "w",
      variables = list(so_group = "reference")
    ) |>
      as_tibble() |>
      mutate(
        # contrasts look like "mostly_het - het"
        contrast_so = sub(" - .*", "", contrast),
        contrast_label = label_so(contrast_so)
      )
  }, error = function(e) {
    stop("Attempt prevalence differences failed: ", conditionMessage(e))
  })
  att_pr <- tryCatch({
    marginaleffects::avg_comparisons(
      fit_att, newdata = mf_att, wts = "w",
      variables = list(so_group = "reference"),
      comparison = "ratio"
    ) |>
      as_tibble() |>
      mutate(
        contrast_so = sub(" - .*", "", contrast),
        contrast_label = label_so(contrast_so)
      )
  }, error = function(e) {
    stop("Attempt prevalence ratios failed: ", conditionMessage(e))
  })
  write_csv(att_pd, file.path(OUT_DIR, "tables", "sui_attempt_pooled_comparisons.csv"))
  write_csv(att_pr, file.path(OUT_DIR, "tables", "sui_attempt_pooled_prevalence_ratios.csv"))
}

# Person-level any attempt during follow-up (offset for waves observed)
pers_att <- dat_an |>
  filter(!is.na(sui_attempt_bin)) |>
  group_by(AID) |>
  summarise(
    ever_attempt = max(sui_attempt_bin),
    waves = n(),
    sex = first(sex),
    so_group = first(so_group),
    race_eth = first(race_eth),
    parent_ed_cat = first(parent_ed_cat),
    family_structure = first(family_structure),
    nativity_us = first(nativity_us),
    CLUSTER2 = first(CLUSTER2),
    design_weight = first(analysis_weight),
    .groups = "drop"
  ) |>
  mutate(log_waves = log(pmax(waves, 1)))
des_pers_att <- survey::svydesign(
  ids = ~CLUSTER2, weights = ~design_weight, nest = TRUE, data = pers_att
)
fit_pers_att <- tryCatch({
  survey::svyglm(
    ever_attempt ~ so_group + sex + race_eth + parent_ed_cat +
      family_structure + nativity_us + offset(log_waves),
    design = des_pers_att, family = quasipoisson()
  )
}, error = function(e) {
  warning("person-level attempt model: ", e$message); NULL
})
if (!is.null(fit_pers_att)) {
  pers_pd <- tryCatch({
    marginaleffects::avg_comparisons(
      fit_pers_att, variables = list(so_group = "reference")
    ) |> as_tibble()
  }, error = function(e) tibble())
  if (nrow(pers_pd) > 0L) {
    write_csv(pers_pd, file.path(OUT_DIR, "tables", "sui_attempt_person_level_comparisons.csv"))
  }
}

# Sex-specific attempt contrasts only if every sex × group cell has >= 10 events
att_sex_totals <- dat_an |>
  filter(!is.na(sui_attempt_bin)) |>
  group_by(sex, so_group) |>
  summarise(n_unw = sum(sui_attempt_bin), .groups = "drop")
if (nrow(att_sex_totals) > 0L && all(att_sex_totals$n_unw >= 10)) {
  message("All sex × group attempt cells >= 10; fitting sex-specific contrasts...")
  # optional — skipped when sparse (locked by plan)
} else {
  message(
    "Sex-specific attempt models skipped (sparse cells). ",
    "Male mostly_het / sm stages often <10; primary = pooled."
  )
}

## 15b. JAMA main-text Figure 1–3 and Table 2 (R9) -------------------------------
message("Building JAMA main-text figures and Table 2...")

# Figure 1: CES-D predicted means (points) + gaps (points)
fig1_data <- bind_rows(
  preds |>
    transmute(
      sex = sex_lab(sex), age, group = so_label, estimate, conf.low, conf.high,
      panel = "A  Predicted CES-D score, points"
    ),
  cmp_all |>
    transmute(
      sex = sex_lab(sex), age, group = contrast_label, estimate, conf.low, conf.high,
      panel = "B  Mean difference vs exclusively heterosexual, points"
    )
)
fig1 <- ggplot(fig1_data, aes(age, estimate, linetype = group)) +
  geom_ribbon(
    aes(ymin = conf.low, ymax = conf.high, group = group),
    fill = "grey75", alpha = 0.35, colour = NA
  ) +
  geom_line(color = "black", linewidth = 0.8) +
  geom_hline(
    data = tibble(
      panel = "B  Mean difference vs exclusively heterosexual, points"
    ),
    aes(yintercept = 0), colour = "grey40", linewidth = 0.4
  ) +
  facet_grid(panel ~ sex, scales = "free_y", switch = "y") +
  labs(x = "Age, y", y = NULL) +
  scale_linetype_manual(values = SO_LINETYPES, drop = FALSE) +
  theme_jama()
ggsave(file.path(OUT_DIR, "figures", "Figure1_cesd.pdf"), fig1, width = 7.5, height = 6)
ggsave(file.path(OUT_DIR, "figures", "Figure1_cesd.png"), fig1, width = 7.5, height = 6, dpi = 300)

# Figure 2: ideation gaps + pooled attempt differences
if (!is.null(jama_store$ideation) && nrow(jama_store$ideation$cmp_all) > 0L) {
  fig2a <- ggplot(
    jama_store$ideation$cmp_all |> mutate(sex = sex_lab(sex)),
    aes(age, estimate * 100, linetype = contrast_label)
  ) +
    geom_ribbon(aes(ymin = conf.low * 100, ymax = conf.high * 100, group = contrast_label),
                fill = "grey75", alpha = 0.35, colour = NA) +
    geom_line(color = "black", linewidth = 0.8) +
    geom_hline(yintercept = 0, colour = "grey40", linewidth = 0.4) +
    facet_wrap(~sex) +
    scale_linetype_manual(
      values = SO_LINETYPES[names(SO_LINETYPES) != "Exclusively heterosexual"],
      drop = FALSE
    ) +
    labs(
      x = "Age, y",
      y = "Difference in prevalence, percentage points"
    ) +
    theme_jama()
} else {
  fig2a <- ggplot() + theme_void()
}
if (nrow(att_pd) > 0L) {
  fig2b <- ggplot(
    att_pd,
    aes(
      x = contrast_label, y = estimate * 100,
      ymin = conf.low * 100, ymax = conf.high * 100
    )
  ) +
    geom_hline(yintercept = 0, colour = "grey40", linewidth = 0.4) +
    geom_pointrange(fatten = 1.5, linewidth = 0.6) +
    coord_flip() +
    labs(x = NULL, y = "Difference in prevalence, percentage points") +
    theme_jama()
} else {
  fig2b <- ggplot() + theme_void()
}
fig2 <- patchwork::wrap_plots(fig2a, fig2b, widths = c(2.2, 1)) +
  patchwork::plot_annotation(tag_levels = "A")
ggsave(file.path(OUT_DIR, "figures", "Figure2_suicidality.pdf"), fig2, width = 10, height = 4.5)
ggsave(file.path(OUT_DIR, "figures", "Figure2_suicidality.png"), fig2, width = 10, height = 4.5, dpi = 300)

# Figure 3: binge + drug gaps, 2 × 2
fig3_data <- bind_rows(
  if (!is.null(jama_store$binge)) {
    jama_store$binge$cmp_all |> mutate(outcome = "Heavy episodic drinking")
  } else {
    tibble()
  },
  if (!is.null(jama_store$drug)) {
    jama_store$drug$cmp_all |> mutate(outcome = "Illicit / nonmedical drug use")
  } else {
    tibble()
  }
)
if (nrow(fig3_data) > 0L) {
  fig3 <- ggplot(
    fig3_data |> mutate(sex = sex_lab(sex)),
    aes(age, estimate * 100, linetype = contrast_label)
  ) +
    geom_ribbon(aes(ymin = conf.low * 100, ymax = conf.high * 100, group = contrast_label),
                fill = "grey75", alpha = 0.35, colour = NA) +
    geom_line(color = "black", linewidth = 0.8) +
    geom_hline(yintercept = 0, colour = "grey40", linewidth = 0.4) +
    facet_grid(outcome ~ sex, scales = "free_y", switch = "y") +
    scale_linetype_manual(
      values = SO_LINETYPES[names(SO_LINETYPES) != "Exclusively heterosexual"],
      drop = FALSE
    ) +
    labs(
      x = "Age, y",
      y = "Difference in prevalence, percentage points"
    ) +
    theme_jama()
  ggsave(file.path(OUT_DIR, "figures", "Figure3_substance.pdf"), fig3, width = 8, height = 6)
  ggsave(file.path(OUT_DIR, "figures", "Figure3_substance.png"), fig3, width = 8, height = 6, dpi = 300)
}

# Table 2: numeric + JAMA-formatted display
table2_from_res <- function(res, outcome, unit = c("points", "percentage_points"), digits = 2) {
  unit <- match.arg(unit)
  mult <- if (identical(unit, "percentage_points")) 100 else 1
  if (is.null(res) || is.null(res$cmp_all) || nrow(res$cmp_all) == 0L) return(tibble())
  g20 <- res$cmp_all |>
    filter(age == 20) |>
    transmute(
      outcome, sex, contrast_label, unit,
      gap20 = estimate * mult, gap20_lo = conf.low * mult, gap20_hi = conf.high * mult
    )
  g45 <- res$cmp_all |>
    filter(age == 45) |>
    transmute(
      outcome, sex, contrast_label,
      gap45 = estimate * mult, gap45_lo = conf.low * mult, gap45_hi = conf.high * mult
    )
  ch <- res$cmp_change |>
    transmute(
      outcome, sex, contrast_label,
      change = gap45_minus_gap20 * mult,
      change_lo = conf.low * mult, change_hi = conf.high * mult
    )
  out <- g20 |>
    full_join(g45, by = c("outcome", "sex", "contrast_label")) |>
    full_join(ch, by = c("outcome", "sex", "contrast_label"))
  out |>
    mutate(
      gap20_jama = fmt_est_ci(gap20, gap20_lo, gap20_hi, digits = digits),
      gap45_jama = fmt_est_ci(gap45, gap45_lo, gap45_hi, digits = digits),
      change_jama = fmt_est_ci(change, change_lo, change_hi, digits = digits),
      sex = sex_lab(sex)
    )
}
table2 <- bind_rows(
  table2_from_res(
    list(cmp_all = cmp_all, cmp_change = cmp_change),
    "CES-D", unit = "points", digits = 2
  ),
  table2_from_res(jama_store$ideation, "Suicidal ideation", "percentage_points", 1),
  table2_from_res(jama_store$binge, "Heavy episodic drinking", "percentage_points", 1),
  table2_from_res(jama_store$drug, "Drug use", "percentage_points", 1)
)
write_csv(table2, file.path(OUT_DIR, "tables", "Table2_gaps_20_45_change.csv"))
# Manuscript-ready display columns only
table2_jama <- table2 |>
  transmute(
    Outcome = outcome,
    Sex = sex,
    `Sexual orientation` = contrast_label,
    `Gap at age 20 (95% CI)` = gap20_jama,
    `Gap at age 45 (95% CI)` = gap45_jama,
    `Change, 45 minus 20 (95% CI)` = change_jama,
    Unit = dplyr::recode(
      unit,
      points = "CES-D points",
      percentage_points = "Percentage points"
    )
  )
write_csv(table2_jama, file.path(OUT_DIR, "tables", "Table2_jama.csv"))

# Optional SMD supplement for CES-D (points / Wave IV SD)
if (is.finite(CESD_W4_SD) && CESD_W4_SD > 0) {
  table2_smd <- table2 |>
    filter(outcome == "CES-D") |>
    mutate(
      across(
        c(gap20, gap20_lo, gap20_hi, gap45, gap45_lo, gap45_hi, change, change_lo, change_hi),
        ~ .x / CESD_W4_SD
      ),
      unit = "SD units (Wave IV)",
      gap20_jama = fmt_est_ci(gap20, gap20_lo, gap20_hi, digits = 2),
      gap45_jama = fmt_est_ci(gap45, gap45_lo, gap45_hi, digits = 2),
      change_jama = fmt_est_ci(change, change_lo, change_hi, digits = 2)
    )
  write_csv(table2_smd, file.path(OUT_DIR, "tables", "eTable_cesd_gaps_smd.csv"))
  write_csv(
    tibble(
      CESD_W4_MU = CESD_W4_MU,
      CESD_W4_SD = CESD_W4_SD,
      note = "Primary Table 2 CES-D gaps are in harmonized sum points; SMD = points / CESD_W4_SD"
    ),
    file.path(OUT_DIR, "tables", "cesd_w4_standardization_constants.csv")
  )
}
message("Table 2 and Figures 1–3 written (JAMA points / percentage points)")

# Remaining notes: W6 partner counts are past-12mo only (not lifetime).

## 16. Multiple imputation for covariates --------------------------------------
# Plan: mice, separately by sex; include exposure, outcomes, covariates, weight,
# CLUSTER2 in the imputation model. Do NOT impute exposure (so_group) or biomarkers.
# Primary CES-D above is complete-case (survey listwise). MI is a sensitivity /
# co-primary missing-data analysis for covariate incompleteness.
#
# Prior bug: race_eth is always non-missing by construction, and mode_cov coded
# missing interview mode as a level ("missing_mode"), so mice often had nothing
# to impute → B ≡ 0 and MI matched complete case digit-for-digit. Fix: (1) report
# missingness; (2) treat "missing_mode" as NA and impute mode_cov at person-wave
# level in the MI sensitivity only; (3) force methods for incomplete covariates;
# (4) record nobs / covariate checksums per draw so B=0 is diagnosable.

extract_cesd_gaps_mi <- function(fit_m, fit_f) {
  # Pool both age-specific gaps and the change estimand under Rubin's rules
  bind_rows(
    if (!is.null(fit_f)) {
      bind_rows(lapply(contrast_so_main, function(g) {
        cesd_gap_contrasts(fit_f, g) |> mutate(sex = "female", analysis = "mi_draw")
      }))
    } else {
      tibble()
    },
    if (!is.null(fit_m)) {
      bind_rows(lapply(contrast_so_main, function(g) {
        cesd_gap_contrasts(fit_m, g) |> mutate(sex = "male", analysis = "mi_draw")
      }))
    } else {
      tibble()
    }
  )
}

mi_cov_checksum <- function(x) {
  # Lightweight stable fingerprint (no extra package dependency)
  s <- paste(as.character(x), collapse = "\37")
  n <- nchar(s)
  if (n > 20000) {
    s <- paste0(substr(s, 1, 10000), substr(s, n - 9999, n), "|", n)
  }
  r <- as.numeric(charToRaw(s))
  as.character(sum(r * seq_along(r)) %% 1e12)
}

run_covariate_mi <- function(stacked_full, m = MI_M) {
  message("Running covariate MI: m = ", m, " (manuscript default 20; PAPER1_SMOKE=1 → 3)")
  # Retention model must include BOTH retained and non-retained Wave I cases
  # (Sourcery high). Impute Wave I covariates on all GSWGT1>0 Wave I persons,
  # fit IPW each draw, then restrict analysis person-waves to retained adults
  # with a valid W4+ orientation.

  pers <- stacked_full |>
    filter(wave == 1L, !is.na(GSWGT1), GSWGT1 > 0, !is.na(sex), !is.na(CLUSTER2)) |>
    distinct(AID, .keep_all = TRUE) |>
    mutate(
      retained_adult = factor(
        as.character(as.integer(!is.na(has_adult_so) & as.integer(has_adult_so) == 1L)),
        levels = c("0", "1")
      ),
      mode_cov = as.character(mode_cov),
      mode_cov = if_else(mode_cov %in% c("missing_mode", "NA"), NA_character_, mode_cov),
      CLUSTER2_f = factor(CLUSTER2),
      log_wt = log(pmax(GSWGT1, 1e-6)),
      nativity_us = factor(nativity_us),
      race_eth = factor(race_eth),
      parent_ed_cat = factor(parent_ed_cat),
      family_structure = factor(family_structure),
      sex = factor(sex),
      cesd_w1 = cesd,
      # Align with complete-case IPW (audit #8): Wave I mental health predictors.
      # ssa_w1 is not imputed (exposure-adjacent); missing is its own level, as
      # in the complete-case retention model, so those persons still get a weight.
      sui_ideation_w1 = factor(sui_ideation_bin, levels = c(0, 1)),
      ssa_w1_f = forcats::fct_na_value_to_level(
        factor(ssa_w1, levels = c(0, 1)), "missing"
      )
    )
  stopifnot(dplyr::n_distinct(pers$retained_adult) == 2L)

  # Analysis person-waves after retention (orientation sample)
  dat_an_base <- stacked_full |>
    filter(
      as.integer(in_w1) == 1L,
      as.integer(has_adult_so) == 1L,
      !is.na(so_group),
      as.character(so_group) != "not_attracted",
      !is.na(age), !is.na(sex), !is.na(CLUSTER2),
      !is.na(GSWGT1), GSWGT1 > 0
    ) |>
    mutate(
      mode_cov = as.character(mode_cov),
      mode_cov = if_else(mode_cov %in% c("missing_mode", "NA"), NA_character_, mode_cov),
      mode_cov = factor(mode_cov),
      so_group = droplevels(factor(
        as.character(so_group),
        levels = c("het", "mostly_het", "sm", "discordant_het")
      ))
    )

  cov_person <- c("race_eth", "parent_ed_cat", "family_structure", "nativity_us")
  cov_wave <- c("mode_cov")
  miss_person <- pers |>
    summarise(across(all_of(cov_person), ~ sum(is.na(.x))))
  miss_wave <- dat_an_base |>
    summarise(across(all_of(cov_wave), ~ sum(is.na(.x))))
  miss_diag <- tibble(
    n_wave1_persons_for_ipw = nrow(pers),
    n_retained = sum(as.character(pers$retained_adult) == "1"),
    n_not_retained = sum(as.character(pers$retained_adult) == "0"),
    n_analysis_person_waves = nrow(dat_an_base),
    n_miss_race_eth = miss_person$race_eth,
    n_miss_parent_ed_cat = miss_person$parent_ed_cat,
    n_miss_family_structure = miss_person$family_structure,
    n_miss_nativity_us = miss_person$nativity_us,
    n_miss_cesd_w1 = sum(is.na(pers$cesd_w1)),
    n_miss_sui_ideation_w1 = sum(is.na(pers$sui_ideation_w1)),
    n_miss_mode_cov_waves = miss_wave$mode_cov
  )
  message(
    "MI IPW base Wave I persons=", miss_diag$n_wave1_persons_for_ipw,
    " (retained=", miss_diag$n_retained,
    ", not=", miss_diag$n_not_retained, ")",
    " | miss parent_ed=", miss_diag$n_miss_parent_ed_cat,
    " nativity=", miss_diag$n_miss_nativity_us,
    " | analysis PW=", miss_diag$n_analysis_person_waves
  )

  # Mode imputation among analysis person-waves (W5/VI)
  long_mode <- dat_an_base |>
    select(AID, sex, wave, age, so_group, mode_cov, cesd, GSWGT1, CLUSTER2) |>
    mutate(
      CLUSTER2_f = factor(CLUSTER2),
      log_wt = log(pmax(GSWGT1, 1e-6)),
      so_group = factor(so_group),
      sex = factor(sex)
    )

  imp_person_sex <- function(dsex, seed_i) {
    keep <- c(
      "AID", "retained_adult", "race_eth", "parent_ed_cat", "family_structure",
      "nativity_us", "CLUSTER2_f", "log_wt", "ssa_w1_f", "cesd_w1", "sui_ideation_w1"
    )
    d <- dsex[, keep, drop = FALSE]
    meth <- mice::make.method(d)
    meth[c("AID", "retained_adult", "CLUSTER2_f", "log_wt", "ssa_w1_f")] <- ""
    if (anyNA(d$race_eth)) meth["race_eth"] <- "polyreg"
    if (anyNA(d$parent_ed_cat)) meth["parent_ed_cat"] <- "polyreg"
    if (anyNA(d$family_structure)) meth["family_structure"] <- "polyreg"
    if (anyNA(d$nativity_us)) meth["nativity_us"] <- "logreg"
    if (anyNA(d$cesd_w1)) meth["cesd_w1"] <- "pmm"
    if (anyNA(d$sui_ideation_w1)) meth["sui_ideation_w1"] <- "logreg"
    pred <- mice::make.predictorMatrix(d)
    pred[, "AID"] <- 0
    pred["AID", ] <- 0
    mice::mice(
      d, m = m, method = meth, predictorMatrix = pred,
      seed = seed_i, printFlag = FALSE, maxit = 10
    )
  }

  imp_mode_sex <- function(dsex, seed_i) {
    if (!anyNA(dsex$mode_cov)) {
      return(NULL) # nothing to impute
    }
    keep <- c("AID", "wave", "so_group", "mode_cov", "cesd", "CLUSTER2_f", "log_wt", "age")
    d <- dsex[, keep, drop = FALSE]
    meth <- mice::make.method(d)
    meth[c("AID", "wave", "so_group", "CLUSTER2_f", "log_wt", "age", "cesd")] <- ""
    meth["mode_cov"] <- "polyreg"
    pred <- mice::make.predictorMatrix(d)
    pred[, "AID"] <- 0
    pred["AID", ] <- 0
    mice::mice(
      d, m = m, method = meth, predictorMatrix = pred,
      seed = seed_i, printFlag = FALSE, maxit = 5
    )
  }

  imp_pers <- list()
  imp_mode <- list()
  for (sx in c("male", "female")) {
    message("  MI (person-level) for sex = ", sx)
    seed_sx <- SEED + if (sx == "male") 0L else 1000L
    imp_pers[[sx]] <- imp_person_sex(pers |> filter(sex == sx), seed_sx)
    message("  MI (mode_cov) for sex = ", sx)
    imp_mode[[sx]] <- imp_mode_sex(long_mode |> filter(sex == sx), seed_sx + 17L)
  }

  gap_draws <- list()
  draw_meta <- list()
  for (i in seq_len(m)) {
    completed_p <- bind_rows(
      mice::complete(imp_pers$male, i),
      mice::complete(imp_pers$female, i)
    ) |>
      select(AID, race_eth, parent_ed_cat, family_structure, nativity_us, cesd_w1, sui_ideation_w1) |>
      mutate(
        nativity_us = as.integer(as.character(nativity_us)),
        parent_ed_cat = factor(parent_ed_cat, levels = levels(droplevels(pers$parent_ed_cat))),
        family_structure = factor(family_structure, levels = levels(droplevels(pers$family_structure))),
        race_eth = factor(race_eth, levels = levels(droplevels(pers$race_eth))),
        sui_ideation_w1 = factor(sui_ideation_w1, levels = c(0, 1))
      )

    if (!is.null(imp_mode$male) || !is.null(imp_mode$female)) {
      completed_m <- bind_rows(
        if (!is.null(imp_mode$male)) {
          mice::complete(imp_mode$male, i) |> select(AID, wave, mode_cov)
        } else {
          long_mode |> filter(sex == "male") |> select(AID, wave, mode_cov)
        },
        if (!is.null(imp_mode$female)) {
          mice::complete(imp_mode$female, i) |> select(AID, wave, mode_cov)
        } else {
          long_mode |> filter(sex == "female") |> select(AID, wave, mode_cov)
        }
      ) |>
        mutate(mode_cov = factor(mode_cov))
    } else {
      completed_m <- dat_an_base |> select(AID, wave, mode_cov)
    }

    # Retention IPW on retained + non-retained Wave I persons (each draw)
    pers_i <- pers |>
      select(AID, sex, ssa_w1_f, GSWGT1, retained_adult, CLUSTER2) |>
      left_join(completed_p, by = "AID") |>
      mutate(
        retained_adult_num = as.integer(as.character(retained_adult))
      )
    # Richer retention model (matches complete-case audit #8 predictors).
    # ssa_w1_f includes a missing level so glm()/predict() keep those persons.
    ret_fit_i <- tryCatch(
      fit_retention_glm(
        retained_adult_num ~ sex + race_eth + parent_ed_cat + family_structure +
          nativity_us + ssa_w1_f + sui_ideation_w1 + cesd_w1,
        data = pers_i |> filter(!is.na(GSWGT1), GSWGT1 > 0, !is.na(retained_adult_num)),
        weight = "GSWGT1"
      ),
      error = function(e) {
        warning("MI draw ", i, " retention glm failed: ", e$message); NULL
      }
    )
    if (is.null(ret_fit_i)) next
    # Guard: retention model must see both outcomes
    if (dplyr::n_distinct(stats::na.omit(pers_i$retained_adult_num)) < 2L) {
      warning("MI draw ", i, ": retention outcome has <2 levels; skip"); next
    }
    pers_i$p_ret <- pmin(pmax(as.numeric(predict(ret_fit_i, newdata = pers_i, type = "response")), 0.05), 0.95)
    pers_i$analysis_weight <- ifelse(
      pers_i$retained_adult_num == 1L,
      pers_i$GSWGT1 / pers_i$p_ret,
      NA_real_
    )

    dat_i <- dat_an_base |>
      select(-race_eth, -parent_ed_cat, -family_structure, -nativity_us, -mode_cov,
             -any_of(c("analysis_weight", "ret_ipw", "p_ret"))) |>
      left_join(completed_p, by = "AID") |>
      left_join(completed_m, by = c("AID", "wave")) |>
      left_join(pers_i |> select(AID, analysis_weight), by = "AID") |>
      filter(!is.na(analysis_weight), analysis_weight > 0)

    # Fixed spline basis (same knots as primary) across draws
    age_basis_i <- as.data.frame(
      splines::ns(dat_i$age, knots = age_knots, Boundary.knots = age_bounds)
    )
    names(age_basis_i) <- paste0("age_ns", seq_len(ncol(age_basis_i)))
    dat_i <- dat_i[, setdiff(names(dat_i), paste0("age_ns", 1:4)), drop = FALSE]
    dat_i <- bind_cols(dat_i, age_basis_i)
    dat_i$so_group <- droplevels(factor(
      as.character(dat_i$so_group),
      levels = c("het", "mostly_het", "sm", "discordant_het")
    ))

    fits_i <- tryCatch({
      des_i <- build_design(dat_i, "analysis_weight")
      fml <- cesd ~ (age_ns1 + age_ns2 + age_ns3 + age_ns4) * so_group +
        race_eth + parent_ed_cat + family_structure + nativity_us + mode_cov
      list(
        male = survey::svyglm(fml, design = subset(des_i, sex == "male")),
        female = survey::svyglm(fml, design = subset(des_i, sex == "female"))
      )
    }, error = function(e) {
      warning("MI draw ", i, " failed: ", e$message); NULL
    })
    if (is.null(fits_i)) next

    nobs_m <- tryCatch(stats::nobs(fits_i$male), error = function(e) NA_integer_)
    nobs_f <- tryCatch(stats::nobs(fits_i$female), error = function(e) NA_integer_)
    pers_miss <- pers$AID[
      is.na(pers$parent_ed_cat) | is.na(pers$family_structure) |
        is.na(pers$nativity_us) | is.na(pers$race_eth)
    ]
    n_persons_recovered <- sum(unique(dat_i$AID) %in% pers_miss)
    draw_meta[[i]] <- tibble(
      draw = i,
      nobs_male = nobs_m,
      nobs_female = nobs_f,
      n_persons = dplyr::n_distinct(dat_i$AID),
      n_persons_with_imputed_cov = n_persons_recovered,
      cov_checksum = mi_cov_checksum(c(
        as.character(completed_p$parent_ed_cat),
        as.character(completed_p$family_structure),
        as.character(completed_p$nativity_us),
        as.character(completed_m$mode_cov)
      ))
    )

    gaps_i <- extract_cesd_gaps_mi(fits_i$male, fits_i$female) |>
      mutate(draw = i)
    gap_draws[[i]] <- gaps_i
  }

  gap_draws <- bind_rows(gap_draws)
  draw_meta <- bind_rows(draw_meta)
  n_ok_draws <- dplyr::n_distinct(gap_draws$draw)
  if (n_ok_draws < 2L) {
    stop(
      "MI produced only ", n_ok_draws, " successful draw(s); need ≥2 to pool. ",
      "Fix imputation/model failures before exporting MI tables."
    )
  }
  n_unique_checksums <- dplyr::n_distinct(draw_meta$cov_checksum)
  message(
    "MI draw covariate checksums unique: ", n_unique_checksums, " / ", nrow(draw_meta),
    "; nobs male range ", paste(range(draw_meta$nobs_male, na.rm = TRUE), collapse = "-"),
    ", female ", paste(range(draw_meta$nobs_female, na.rm = TRUE), collapse = "-")
  )
  if (n_unique_checksums <= 1L &&
      (miss_diag$n_miss_parent_ed_cat + miss_diag$n_miss_nativity_us) > 0L) {
    warning(
      "MI draws are identical despite incomplete covariates — check mice methods / join."
    )
  }

  # Rubin's rules for each contrast term (gaps at ages + change)
  pooled <- gap_draws |>
    group_by(sex, contrast_label, term, age) |>
    summarise(
      m = dplyr::n(),
      qbar = mean(estimate, na.rm = TRUE),
      ubar = mean(std.error^2, na.rm = TRUE),
      b = stats::var(estimate, na.rm = TRUE),
      .groups = "drop"
    ) |>
    mutate(
      t = ubar + (1 + 1 / m) * b,
      se = sqrt(t),
      conf.low = qbar - 1.96 * se,
      conf.high = qbar + 1.96 * se,
      analysis = "mi_pooled",
      estimate = qbar
    )

  pooled_change <- pooled |>
    filter(term == "change_45_minus_20") |>
    transmute(
      sex, contrast_label, m,
      gap45_minus_gap20 = estimate,
      ubar, b, t, se, conf.low, conf.high, analysis
    )

  list(
    draws = gap_draws,
    pooled = pooled,
    pooled_change = pooled_change,
    miss_diag = miss_diag,
    draw_meta = draw_meta,
    imp_pers = imp_pers,
    imp_mode = imp_mode
  )
}

if (isTRUE(RUN_MI)) {
  # Wave I (retained+not) for IPW; analysis person-waves among retained adults
  mi_out <- tryCatch(run_covariate_mi(stacked, m = MI_M), error = function(e) {
    # Remove stale MI artifacts so a failed run cannot look complete
    unlink(list.files(file.path(OUT_DIR, "tables"), pattern = "^sens_mi_|^sens_complete_case_vs_mi", full.names = TRUE))
    stop("MI failed: ", conditionMessage(e))
  })
  if (!is.null(mi_out)) {
    write_csv(mi_out$miss_diag, file.path(OUT_DIR, "tables", "sens_mi_missingness_diagnostic.csv"))
    write_csv(mi_out$draw_meta, file.path(OUT_DIR, "tables", "sens_mi_draw_meta.csv"))
    write_csv(mi_out$draws, file.path(OUT_DIR, "tables", "sens_mi_cesd_gap_draws.csv"))
    write_csv(mi_out$pooled, file.path(OUT_DIR, "tables", "sens_mi_cesd_gaps_pooled_all_terms.csv"))
    write_csv(
      mi_out$pooled_change,
      file.path(OUT_DIR, "tables", "sens_mi_cesd_gap45_minus_gap20_pooled.csv")
    )
    cc_gap <- cmp_change |>
      mutate(analysis = "complete_case") |>
      select(analysis, sex, contrast_label, gap45_minus_gap20, se_change, conf.low, conf.high)
    write_csv(
      bind_rows(
        cc_gap,
        mi_out$pooled_change |>
          transmute(
            analysis, sex, contrast_label, gap45_minus_gap20,
            se_change = se, conf.low, conf.high
          )
      ),
      file.path(OUT_DIR, "tables", "sens_complete_case_vs_mi_cesd_gap.csv")
    )
  }
} else {
  message("Skipping MI (PAPER1_RUN_MI=0).")
}

## 17. Sensitivity analyses (Paper 1 plan) -------------------------------------

fit_cesd_design <- function(design_m, design_f) {
  fml <- cesd ~ (age_ns1 + age_ns2 + age_ns3 + age_ns4) * so_group +
    race_eth + parent_ed_cat + family_structure + nativity_us + mode_cov
  list(
    male = survey::svyglm(fml, design = design_m),
    female = survey::svyglm(fml, design = design_f)
  )
}

# R3/R4: sensitivity from a design subpopulation. Always rebase age splines on
# the FULL design frame, then subset() — do not rebuild svydesign from filtered
# rows alone (Sourcery: SEs need the full PSU structure).
export_sens_cesd <- function(tag, design_sub = NULL, dat_sub = NULL,
                             weight_var = "analysis_weight", title_extra = "",
                             full_design = des_all) {
  message("Sensitivity: ", tag)
  if (!is.null(design_sub)) {
    sub_keys <- design_sub$variables |>
      transmute(AID, wave, .sens_keep = 1L)
    full_dat <- full_design$variables
    # Align weight used for this sensitivity onto the full frame when needed
    if (!weight_var %in% names(full_dat) && weight_var %in% names(design_sub$variables)) {
      wmap <- design_sub$variables |>
        distinct(AID, wave, .keep_all = TRUE) |>
        select(AID, wave, !!weight_var)
      full_dat <- full_dat |>
        select(-any_of(weight_var)) |>
        left_join(wmap, by = c("AID", "wave"))
    }
    full_dat <- full_dat |>
      select(-any_of(".sens_keep")) |>
      left_join(sub_keys, by = c("AID", "wave"))
    dat_for_knots <- full_dat |> filter(.sens_keep == 1L)
  } else {
    full_dat <- dat_sub
    if (!".sens_keep" %in% names(full_dat)) full_dat$.sens_keep <- 1L
    full_dat$.sens_keep <- as.integer(full_dat$.sens_keep %in% 1L)
    dat_for_knots <- full_dat |> filter(.sens_keep == 1L)
  }
  age_ok_s <- dat_for_knots$age[is.finite(dat_for_knots$age)]
  if (length(age_ok_s) < 50L) {
    warning(tag, ": too few ages; skip"); return(invisible(NULL))
  }
  knots_s <- as.numeric(quantile(age_ok_s, probs = c(0.25, 0.5, 0.75)))
  bounds_s <- range(age_ok_s)
  basis_s <- as.data.frame(splines::ns(full_dat$age, knots = knots_s, Boundary.knots = bounds_s))
  names(basis_s) <- paste0("age_ns", seq_len(ncol(basis_s)))
  full_dat <- full_dat[, setdiff(names(full_dat), paste0("age_ns", 1:4)), drop = FALSE]
  full_dat <- bind_cols(full_dat, basis_s)
  full_dat$so_group <- droplevels(factor(
    as.character(full_dat$so_group),
    levels = c("het", "mostly_het", "sm", "discordant_het")
  ))
  full_dat$so_label <- label_so(full_dat$so_group)

  # Design weight column for build: use weight_var where positive else a placeholder
  if (!weight_var %in% names(full_dat)) {
    stop(tag, ": weight_var ", weight_var, " missing from design frame")
  }
  full_dat$.wt_ok <- !is.na(full_dat[[weight_var]]) & full_dat[[weight_var]] > 0
  full_dat$.des_w <- ifelse(full_dat$.wt_ok, full_dat[[weight_var]], 1)
  age_knots_old <- age_knots
  age_bounds_old <- age_bounds
  assign("age_knots", knots_s, envir = .GlobalEnv)
  assign("age_bounds", bounds_s, envir = .GlobalEnv)
  on.exit({
    assign("age_knots", age_knots_old, envir = .GlobalEnv)
    assign("age_bounds", age_bounds_old, envir = .GlobalEnv)
  }, add = TRUE)

  des_full <- survey::svydesign(
    ids = ~CLUSTER2, nest = TRUE, weights = ~.des_w, data = full_dat
  )
  des_s <- subset(des_full, .sens_keep == 1L & .wt_ok)
  fits <- fit_cesd_design(subset(des_s, sex == "male"), subset(des_s, sex == "female"))
  res <- run_age_trajectory(fits$male, fits$female, paste("CES-D sens", tag))
  export_outcome_results(
    paste0("sens_", tag, "_cesd"),
    res$preds, res$gaps, res$cmp_all, res$cmp_change, res$gap_change,
    paste0("CES-D sensitivity (", tag, ")", title_extra),
    "Predicted mean CES-D score, points",
    paste0("Orientation gap vs exclusively heterosexual (", tag, ")"),
    "Mean difference, points"
  )
  invisible(res)
}

if (isTRUE(RUN_SENSITIVITY)) {
  # (a) LMM: unweighted, model-based (R7). Public-use file has no school-level
  # weight, so a properly weighted multilevel model is not possible here.
  message("Sensitivity: LMM (unweighted, model-based; age scaled)...")
  lmm_age_mean <- mean(dat_an$age, na.rm = TRUE)
  lmm_age_sd <- stats::sd(dat_an$age, na.rm = TRUE)
  lmm_dat <- dat_an |>
    filter(
      !is.na(cesd), !is.na(age), !is.na(so_group), !is.na(CLUSTER2),
      !is.na(race_eth), !is.na(parent_ed_cat), !is.na(family_structure),
      !is.na(nativity_us), !is.na(mode_cov)
    ) |>
    mutate(
      CLUSTER2_f = factor(CLUSTER2),
      AID_f = factor(AID),
      age_c = (age - lmm_age_mean) / lmm_age_sd,
      so_group = droplevels(so_group),
      race_eth = droplevels(race_eth),
      parent_ed_cat = droplevels(parent_ed_cat),
      family_structure = droplevels(family_structure),
      mode_cov = droplevels(factor(mode_cov))
    )
  run_lmm_sex <- function(dsex, sex_lab) {
    ctrl <- lme4::lmerControl(
      optimizer = "bobyqa",
      optCtrl = list(maxfun = 3e5),
      check.conv.grad = lme4::.makeCC("warning", tol = 0.002, relTol = NULL)
    )
    # Scaled age in random slope; FE still use fixed spline basis
    fml_full <- cesd ~ (age_ns1 + age_ns2 + age_ns3 + age_ns4) * so_group +
      race_eth + parent_ed_cat + family_structure + nativity_us + mode_cov +
      (1 | CLUSTER2_f) + (1 + age_c | AID_f)
    fml_int <- cesd ~ (age_ns1 + age_ns2 + age_ns3 + age_ns4) * so_group +
      race_eth + parent_ed_cat + family_structure + nativity_us + mode_cov +
      (1 | CLUSTER2_f) + (1 | AID_f)
    fit <- tryCatch(
      lme4::lmer(fml_full, data = dsex, REML = TRUE, control = ctrl),
      error = function(e) {
        warning("Full LMM failed (", sex_lab, "): ", e$message, " — trying random intercept only")
        tryCatch(
          lme4::lmer(fml_int, data = dsex, REML = TRUE, control = ctrl),
          error = function(e2) {
            warning("LMM intercept-only also failed (", sex_lab, "): ", e2$message); NULL
          }
        )
      }
    )
    # If fitted but singular/near-unidentifiable, keep fit but note it
    if (!is.null(fit)) {
      conv <- fit@optinfo$conv$lme4$messages
      if (!is.null(conv) && length(conv)) {
        message("LMM (", sex_lab, ") convergence notes: ", paste(conv, collapse = "; "))
      }
    }
    fit
  }
  lmm_dat_m <- lmm_dat |> filter(sex == "male")
  lmm_dat_f <- lmm_dat |> filter(sex == "female")
  lmm_m <- run_lmm_sex(lmm_dat_m, "male")
  lmm_f <- run_lmm_sex(lmm_dat_f, "female")
  if (!is.null(lmm_m) || !is.null(lmm_f)) {
    # Population-level (re.form = NA) predictions / gaps with FE SEs via marginaleffects
    lmm_newdata <- function(fit, dsex) {
      d0 <- fit@frame
      so_use <- intersect(so_levels_main, levels(droplevels(d0$so_group)))
      age_lo <- floor(min(dsex$age, na.rm = TRUE))
      age_hi <- ceiling(max(dsex$age, na.rm = TRUE))
      ages_use <- ages[ages >= age_lo & ages <= age_hi]
      if (length(ages_use) < 2L) ages_use <- ages
      rp <- list(
        race_eth = most_common(d0$race_eth),
        parent_ed_cat = most_common(d0$parent_ed_cat),
        family_structure = most_common(d0$family_structure),
        mode_cov = most_common(d0$mode_cov)
      )
      nd <- tidyr::expand_grid(
        age = ages_use,
        so_group = factor(so_use, levels = levels(droplevels(d0$so_group))),
        race_eth = factor(rp$race_eth, levels = levels(droplevels(d0$race_eth))),
        parent_ed_cat = factor(rp$parent_ed_cat, levels = levels(droplevels(d0$parent_ed_cat))),
        family_structure = factor(rp$family_structure, levels = levels(droplevels(d0$family_structure))),
        nativity_us = 1L,
        mode_cov = factor(rp$mode_cov, levels = levels(droplevels(factor(d0$mode_cov)))),
        CLUSTER2_f = levels(d0$CLUSTER2_f)[1],
        AID_f = levels(d0$AID_f)[1]
      )
      nd <- bind_cols(nd, make_age_ns_grid(nd$age))
      nd$age_c <- (nd$age - lmm_age_mean) / lmm_age_sd
      nd
    }
    predict_lmm_curves <- function(fit, sex_lab, dsex) {
      if (is.null(fit)) return(tibble())
      nd <- lmm_newdata(fit, dsex)
      pr <- tryCatch(
        marginaleffects::predictions(fit, newdata = nd, re.form = NA, type = "response"),
        error = function(e) {
          warning("LMM predictions SE failed (", sex_lab, "): ", e$message)
          NULL
        }
      )
      if (is.null(pr)) {
        # Fallback: point predictions only — CIs unavailable (not zero-width)
        est <- as.numeric(predict(fit, newdata = nd, re.form = NA, allow.new.levels = TRUE))
        return(nd |>
          mutate(
            estimate = est, std.error = NA_real_,
            conf.low = NA_real_, conf.high = NA_real_,
            sex = sex_lab, so_label = label_so(so_group)
          ))
      }
      as_tibble(pr) |>
        mutate(sex = sex_lab, so_label = label_so(so_group))
    }
    lmm_gap_sex <- function(fit, sex_lab, dsex) {
      if (is.null(fit)) return(tibble())
      d0 <- fit@frame
      so_use <- intersect(contrast_so_main, levels(droplevels(d0$so_group)))
      age_lo <- floor(min(dsex$age, na.rm = TRUE))
      age_hi <- ceiling(max(dsex$age, na.rm = TRUE))
      ages_use <- ages[ages >= age_lo & ages <= age_hi]
      if (length(ages_use) < 2L) ages_use <- ages
      bind_rows(lapply(ages_use, function(a) {
        bind_rows(lapply(so_use, function(g) {
          nd <- lmm_newdata(fit, dsex) |>
            filter(age == a, as.character(so_group) %in% c("het", g))
          nd$so_group <- factor(as.character(nd$so_group), levels = c("het", g))
          nd <- nd[order(nd$so_group), , drop = FALSE]
          if (nrow(nd) != 2L) return(tibble())
          pr <- tryCatch(
            marginaleffects::predictions(fit, newdata = nd, re.form = NA, type = "response"),
            error = function(e) NULL
          )
          if (is.null(pr) || nrow(pr) != 2L) return(tibble())
          # Keep predictions object intact (no dplyr filter) so vcov is retained
          h <- tryCatch(
            marginaleffects::hypotheses(pr, hypothesis = "b2 - b1 = 0"),
            error = function(e) NULL
          )
          if (is.null(h)) return(tibble())
          as_tibble(h) |>
            mutate(
              sex = sex_lab,
              age = a,
              contrast_so = g,
              contrast_label = label_so(g)
            )
        }))
      }))
    }
    lmm_preds <- bind_rows(
      predict_lmm_curves(lmm_m, "male", lmm_dat_m),
      predict_lmm_curves(lmm_f, "female", lmm_dat_f)
    )
    write_csv(lmm_preds, file.path(OUT_DIR, "tables", "sens_lmm_cesd_predicted_means.csv"))
    lmm_gaps <- bind_rows(
      lmm_gap_sex(lmm_m, "male", lmm_dat_m),
      lmm_gap_sex(lmm_f, "female", lmm_dat_f)
    )
    if (nrow(lmm_gaps) > 0L) {
      lmm_gaps <- lmm_gaps |>
        transmute(
          sex, age, contrast_so, contrast_label,
          estimate, std.error, conf.low, conf.high
        )
    }
    write_csv(lmm_gaps, file.path(OUT_DIR, "tables", "sens_lmm_cesd_gaps_by_age.csv"))
    if (nrow(lmm_preds) > 0L) {
      plot_traj_linetype(
        lmm_preds, "estimate", "conf.low", "conf.high", "so_label",
        "CES-D LMM sensitivity (unweighted, model-based; random intercept/slope)",
        "Predicted mean CES-D score, points",
        file.path(OUT_DIR, "figures", "fig_sens_lmm_cesd_curves.pdf")
      )
    }
    if (nrow(lmm_gaps) > 0L) {
      plot_gap_linetype(
        lmm_gaps,
        "Orientation gap (LMM sensitivity; FE SEs, re.form = NA)",
        "Mean difference, points",
        file.path(OUT_DIR, "figures", "fig_sens_lmm_cesd_gaps.pdf")
      )
    }
  }

  # (c) GSW13456: subpopulation excludes Wave II (R4); weight not defined for W2
  stacked_gsw <- des_all$variables |>
    mutate(
      w_gsw_design = if_else(!is.na(w_gsw13456) & w_gsw13456 > 0, w_gsw13456, 1)
    )
  des_gsw_all <- survey::svydesign(
    ids = ~CLUSTER2, nest = TRUE, weights = ~w_gsw_design, data = stacked_gsw
  )
  des_gsw <- subset(
    des_gsw_all,
    analytic == 1L & wave != 2L & !is.na(w_gsw13456) & w_gsw13456 > 0
  )
  if (nrow(des_gsw$variables) > 100L) {
    export_sens_cesd(
      "gsw13456",
      design_sub = des_gsw,
      weight_var = "w_gsw13456",
      title_extra = "; GSW13456, Wave II dropped"
    )
  } else {
    warning("GSW13456 sensitivity: too few rows with non-missing weight")
  }

  # (d) Restrict Waves V–VI to web mode only (keep W1–W4) — subset of des
  des_web <- subset(des, wave %in% 1:4 | (wave %in% 5:6 & mode_cov == "web"))
  export_sens_cesd(
    "mode_web", design_sub = des_web, weight_var = "analysis_weight",
    title_extra = "; W5/VI web only"
  )

  # (e) Drop Wave I
  des_no_w1 <- subset(des, wave != 1L)
  export_sens_cesd(
    "drop_w1", design_sub = des_no_w1, weight_var = "analysis_weight",
    title_extra = "; excluding Wave I"
  )

  # (f) Time-varying SO identity (W3–VI; rebuild so_group from so_group_tv)
  message("Sensitivity: time-varying SO identity...")
  # AUDIT FIX 7b: keep the FULL design frame and flag the subpopulation, so
  # export_sens_cesd() builds svydesign on all PSUs and then subsets.
  stacked_tv <- des_all$variables |>
    mutate(
      .sens_keep = as.integer(
        analytic == 1L & !is.na(so_group_tv) &
          as.character(so_group_tv) != "not_attracted" & wave %in% 3:6
      ),
      so_group = droplevels(factor(
        as.character(so_group_tv),
        levels = c("het", "mostly_het", "sm", "discordant_het")
      )),
      so_label = label_so(so_group)
    )
  if (sum(stacked_tv$.sens_keep) > 100L) {
    export_sens_cesd(
      "so_tv", dat_sub = stacked_tv, weight_var = "analysis_weight",
      title_extra = "; time-varying identity at each wave"
    )
  } else {
    warning("Time-varying SO sensitivity: too few person-waves")
  }

  # (g) Wave IV lifetime drug checklist as sensitivity (audit #4)
  # Primary drug_bin uses past-30-day W4 items; this restores H4TO65B–E ever-used
  # on Wave IV rows only and re-runs the drug age-trajectory pipeline.
  message("Sensitivity: Wave IV lifetime drug checklist (drug_ever_w4)...")
  stacked_drug_ever <- des_all$variables |>
    mutate(
      # Wave IV uses the lifetime checklist only. Missing lifetime stays missing
      # (do not fall back to the past-30-day item).
      drug_bin = dplyr::case_when(
        wave == 4L & !is.na(drug_ever_w4) ~ as.integer(drug_ever_w4),
        wave == 4L ~ NA_integer_,
        TRUE ~ as.integer(drug_bin)
      ),
      # Placeholder weight so svydesign accepts the full PSU frame (NA weights fail)
      .des_w = dplyr::if_else(
        !is.na(analysis_weight) & analysis_weight > 0, analysis_weight, 1
      ),
      .sens_keep = as.integer(
        analytic == 1L & !is.na(drug_bin) & !is.na(analysis_weight) &
          analysis_weight > 0
      )
    )
  if (sum(stacked_drug_ever$.sens_keep, na.rm = TRUE) > 100L) {
    des_drug_ever_all <- survey::svydesign(
      ids = ~CLUSTER2, nest = TRUE, weights = ~.des_w,
      data = stacked_drug_ever
    )
    des_drug_ever <- subset(des_drug_ever_all, .sens_keep == 1L)
    des_drug_ever_m <- droplevels_design(subset(des_drug_ever, sex == "male"))
    des_drug_ever_f <- droplevels_design(subset(des_drug_ever, sex == "female"))
    fit_de_m <- tryCatch(
      fit_outcome_sex(des_drug_ever_m, "drug_bin", binary = TRUE),
      error = function(e) {
        warning("drug_ever_w4 male fit: ", e$message); NULL
      }
    )
    fit_de_f <- tryCatch(
      fit_outcome_sex(des_drug_ever_f, "drug_bin", binary = TRUE),
      error = function(e) {
        warning("drug_ever_w4 female fit: ", e$message); NULL
      }
    )
    if (!is.null(fit_de_m) && !is.null(fit_de_f)) {
      res_de <- run_age_trajectory(
        fit_de_m, fit_de_f, "drug_ever_w4", family_label = "quasipoisson"
      )
      export_outcome_results(
        "sens_drug_ever_w4",
        res_de$preds, res_de$gaps, res_de$cmp_all, res_de$cmp_change, res_de$gap_change,
        "Drug use sensitivity: W4 lifetime ever-used checklist",
        "Predicted prevalence",
        "Orientation gap vs exclusively heterosexual (W4 lifetime drug)",
        "Prevalence difference"
      )
    }
  } else {
    warning("drug_ever_w4 sensitivity: too few person-waves")
  }

  # (h) Person-averaged binary gaps (audit #9) for ideation / binge / drug
  # Primary binary_gap() averages over person-wave rows; this sensitivity uses
  # one row per AID so frequently observed persons are not over-weighted.
  message("Sensitivity: person-averaged binary gaps (audit #9)...")
  run_binary_person_sens <- function(outcome, prefix, title_stem) {
    ok_m <- !is.na(des_m$variables[[outcome]])
    ok_f <- !is.na(des_f$variables[[outcome]])
    if (sum(ok_m) < 50L || sum(ok_f) < 50L) {
      warning(outcome, " person-avg sens: too few rows; skipping")
      return(invisible(NULL))
    }
    fit_m_o <- fit_outcome_sex(droplevels_design(subset(des_m, ok_m)), outcome, TRUE)
    fit_f_o <- fit_outcome_sex(droplevels_design(subset(des_f, ok_f)), outcome, TRUE)
    cmp <- bind_rows(
      lapply(contrast_so_main, function(g) {
        bind_rows(
          tryCatch(
            binary_gap_person(fit_f_o, g) |> mutate(sex = "female"),
            error = function(e) {
              warning(outcome, " female person-gap (", g, "): ", e$message)
              tibble()
            }
          ),
          tryCatch(
            binary_gap_person(fit_m_o, g) |> mutate(sex = "male"),
            error = function(e) {
              warning(outcome, " male person-gap (", g, "): ", e$message)
              tibble()
            }
          )
        )
      })
    )
    if (nrow(cmp) == 0L) return(invisible(NULL))
    cmp <- cmp |>
      transmute(
        sex, age, contrast_so, contrast_label,
        estimate, std.error, conf.low, conf.high
      )
    write_csv(
      cmp,
      file.path(OUT_DIR, "tables", paste0("sens_personavg_", prefix, "_gaps_by_age.csv"))
    )
    plot_gap_linetype(
      cmp,
      paste0("Orientation gap (person-averaged; ", title_stem, ")"),
      "Prevalence difference",
      file.path(OUT_DIR, "figures", paste0("fig_sens_personavg_", prefix, "_gaps.pdf"))
    )
    invisible(cmp)
  }
  run_binary_person_sens("sui_ideation_bin", "sui_ideation", "suicidal ideation")
  run_binary_person_sens("binge_bin", "binge", "heavy episodic drinking")
  run_binary_person_sens("drug_bin", "drug", "illicit / nonmedical drug use")

} else {
  message("Skipping sensitivity suite (PAPER1_RUN_SENS=0).")
}

## 18. Session info ------------------------------------------------------------

writeLines(
  c(
    capture.output(sessionInfo()), "",
    paste("DATA_DIR =", DATA_DIR),
    paste("OUT_DIR =", OUT_DIR),
    paste("RUN_MI =", RUN_MI, "MI_M =", MI_M),
    paste("RUN_SENSITIVITY =", RUN_SENSITIVITY),
    "LMM sensitivity: unweighted, model-based (no school-level weight in public use)",
    "Design: des_all on Wave I–weighted stacked file; analytic via subset()",
    "Attempt coding: W1–IV none=0; W5–VI none=1; skip-aware via ideation"
  ),
  file.path(OUT_DIR, "session_info.txt")
)

message("Done. Outputs in: ", OUT_DIR)
