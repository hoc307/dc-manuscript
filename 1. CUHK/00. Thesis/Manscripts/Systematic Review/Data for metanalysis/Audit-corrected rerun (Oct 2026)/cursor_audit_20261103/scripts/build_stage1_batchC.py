#!/usr/bin/env python3
"""Independent Stage-1 PDF→data verification for batch C studies. READ-ONLY on sources."""
from __future__ import annotations

import csv
from collections import Counter
from pathlib import Path

BASE = Path(
    "/Users/doughcheung/Library/Mobile Documents/com~apple~CloudDocs/"
    "1. CUHK/00. Thesis/Manscripts/Systematic Review/"
    "Data for metanalysis/Audit-corrected rerun (Oct 2026)"
)
READY = BASE / "20261102_MA_analysis_ready_v2.csv"
OUT = BASE / "cursor_audit_20261103/stage1_batchC.csv"

PDF = {
    "10.1016/j.drugalcdep.2018.07.029": "Carrico_2018.txt",
    "10.1037/adb0000031": "Carrico_2015.txt",
    "10.1016/j.drugalcdep.2006.08.026": "Mausbach_2007-nihms20570.txt",
    "10.1080/09540121.2019.1595518": "Mimiaga_2019-AIDS_Care.txt",
    "10.1007/s10508-018-1326-0": "Mimiaga_2019.txt",
    "10.1001/jamanetworkopen.2022.31853": "Schnall_et_al_2022.txt",
}

V: dict[str, list[tuple]] = {}


def add(eid, field, data, source, loc, status, severity="", note=""):
    V.setdefault(str(eid), []).append(
        (field, data, source, loc, status, severity, note)
    )


# ---- Carrico 2018 ----
add(85, "n_int", "55", "55", "Carrico_2018.txt Table 3 ARTEMIS (n=55)", "match")
add(85, "mean_int", "4.16", "4.16", "Carrico_2018.txt Table 3 Baseline stimulant use", "match")
add(85, "sd_se_int", "0.24", "0.24 (SE)", "Carrico_2018.txt Table 3; sd_is_se=SE", "match")
add(85, "n_ctrl", "55", "55", "Carrico_2018.txt Table 3 Attention-Control (n=55)", "match")
add(85, "mean_ctrl", "4.09", "4.09", "Carrico_2018.txt Table 3 Baseline", "match")
add(85, "sd_se_ctrl", "0.24", "0.24 (SE)", "Carrico_2018.txt Table 3", "match")
add(85, "timepoint", "Baseline", "Baseline", "Carrico_2018.txt Table 3", "match")
add(85, "fu_weeks", "0", "0", "baseline", "match")
add(85, "sample_size", "110 (55 int / 55 ctrl)", "N=110; 55/55", "Carrico_2018.txt Abstract/Table 1", "match")
add(85, "direction", "n/a baseline", "baseline means comparable", "Table 3", "match")
add(85, "age", "43.2", "mean 43.2 (SD 8.9)", "Carrico_2018.txt Results/Table 1", "match")

add(86, "n_int", "55", "55 (model/ITT header)", "Carrico_2018.txt Table 3", "match")
add(86, "mean_int", "2.26", "2.26", "Carrico_2018.txt Table 3 3 Months ARTEMIS", "match")
add(86, "sd_se_int", "0.31", "0.31 (SE)", "Carrico_2018.txt Table 3", "match")
add(86, "n_ctrl", "55", "55", "Carrico_2018.txt Table 3", "match")
add(86, "mean_ctrl", "3.22", "3.22", "Carrico_2018.txt Table 3 3 Months Attention-Control", "match")
add(86, "sd_se_ctrl", "0.32", "0.32 (SE)", "Carrico_2018.txt Table 3", "match")
add(
    86,
    "reported_effect",
    "Cohen's d -0.46 (-0.86, -0.05)",
    "Text: Cohen's d=−.46 (p=.030); Table 3 absolute d=0.46 (0.05,0.86)",
    "Carrico_2018.txt Results + Table 3 footnote",
    "match",
    "",
    "CSV uses signed narrative d; CI is sign-flipped table absolute CI. Table footnote: d = absolute value.",
)
add(86, "timepoint", "3-month", "3 Months", "Table 3", "match")
add(86, "fu_weeks", "12", "3 months", "Table 3", "match")
add(86, "direction", "int lower stimulant use vs ctrl (benefit)", "2.26 vs 3.22; signed d negative", "Table 3 / Results", "match")
add(86, "sample_size", "110 (55 int / 55 ctrl)", "110 randomized 55/55", "Abstract", "match")

# ---- Carrico 2015 ----
add(87, "n_int", "12", "N=12", "Carrico_2015.txt Table 3 Baseline RAP", "match")
add(87, "mean_int", "5.3", "5.3", "Table 3 Meth use BL", "match")
add(87, "sd_se_int", "4.0", "4.0 (SD)", "Table 3", "match")
add(87, "n_ctrl", "11", "N=11", "Table 3 Baseline Attention-control", "match")
add(87, "mean_ctrl", "7.6", "7.6", "Table 3", "match")
add(87, "sd_se_ctrl", "8.4", "8.4", "Table 3", "match")
add(87, "timepoint", "Baseline", "Baseline", "Table 3", "match")
add(87, "fu_weeks", "0", "0", "baseline", "match")
add(87, "sample_size", "23 (12 int / 11 ctrl)", "N=23; 12/11", "Table 3 title / Methods", "match")
add(87, "age", "45.5", "M=45.5, SD=7.6", "Carrico_2015.txt Results", "match")

add(88, "n_int", "12", "N=12", "Table 3 1-Month RAP", "match")
add(88, "mean_int", "2.9", "2.9", "Table 3", "match")
add(88, "sd_se_int", "4.6", "4.6", "Table 3", "match")
add(88, "n_ctrl", "10", "N=10", "Table 3 1-Month Attention-control header", "match")
add(88, "mean_ctrl", "9.1", "9.1", "Table 3", "match")
add(88, "sd_se_ctrl", "10.8", "10.8", "Table 3", "match")
add(
    88,
    "reported_effect",
    "Cohen's d -0.75 (RAP baseline to 1-month change, B=-2.42, p<.05)",
    "B=−2.42, p<.05; Cohen's d=−0.75 (within RAP)",
    "Results text",
    "match",
    "",
    "Within-group RAP change (not between-group d); correctly labeled.",
)
add(88, "timepoint", "1-Month", "1-Month", "Table 3", "match")
add(88, "fu_weeks", "4", "1 month", "Table 3 / Methods", "match")
add(88, "direction", "int meth days lower vs ctrl at 1m", "2.9 vs 9.1", "Table 3", "match")

add(89, "n_int", "12", "12", "Table 3 3-Month", "match")
add(89, "mean_int", "5.3", "5.3", "Table 3", "match")
add(89, "sd_se_int", "10.2", "10.2", "Table 3", "match")
add(89, "n_ctrl", "10", "10", "Table 3 3-Month Attention-control", "match")
add(89, "mean_ctrl", "7.4", "7.4", "Table 3", "match")
add(89, "sd_se_ctrl", "9.7", "9.7", "Table 3", "match")
add(89, "timepoint", "3-Month", "3-Month", "Table 3", "match")
add(89, "fu_weeks", "12", "3 months", "Table 3", "match")
add(89, "direction", "int slightly lower (NS)", "5.3 vs 7.4; text NS at 3m", "Results", "match")

add(90, "n_int", "12", "12", "Table 3", "match")
add(90, "mean_int", "2.0", "2.0", "Table 3 Total partners BL", "match")
add(90, "sd_se_int", "2.7", "2.7", "Table 3", "match")
add(90, "n_ctrl", "11", "11", "Table 3", "match")
add(90, "mean_ctrl", "1.2", "1.2", "Table 3", "match")
add(90, "sd_se_ctrl", "2.9", "2.9", "Table 3", "match")
add(90, "timepoint", "Baseline", "Baseline", "Table 3", "match")
add(90, "fu_weeks", "0", "0", "baseline", "match")

add(91, "n_int", "12", "12", "Table 3 3-Month", "match")
add(91, "mean_int", "0.5", "0.5", "Table 3", "match")
add(91, "sd_se_int", "1.2", "1.2", "Table 3", "match")
add(91, "n_ctrl", "10", "10", "Table 3", "match")
add(91, "mean_ctrl", "0.5", "0.5", "Table 3", "match")
add(91, "sd_se_ctrl", "1.6", "1.6", "Table 3", "match")
add(91, "timepoint", "3-Month", "3-Month", "Table 3", "match")
add(91, "fu_weeks", "12", "3 months", "Table 3", "match")
add(91, "direction", "means equal 0.5/0.5", "Table 3", "Table 3", "match")

add(92, "n_int", "12", "12", "Table 3", "match")
add(92, "mean_int", "1.8", "1.8", "Table 3 Partners on meth BL", "match")
add(92, "sd_se_int", "2.6", "2.6", "Table 3", "match")
add(92, "n_ctrl", "11", "11", "Table 3", "match")
add(92, "mean_ctrl", "1.2", "1.2", "Table 3", "match")
add(92, "sd_se_ctrl", "2.9", "2.9", "Table 3", "match")
add(92, "timepoint", "Baseline", "Baseline", "Table 3", "match")
add(92, "fu_weeks", "0", "0", "baseline", "match")

add(93, "n_int", "12", "12", "Table 3", "match")
add(93, "mean_int", "0.2", "0.2*", "Table 3 3-Month Partners on meth", "match")
add(93, "sd_se_int", "0.6", "0.6", "Table 3", "match")
add(93, "n_ctrl", "10", "10", "Table 3", "match")
add(93, "mean_ctrl", "0.0", "0.0", "Table 3", "match")
add(93, "sd_se_ctrl", "0.0", "0.0", "Table 3", "match")
add(
    93,
    "reported_effect",
    "p<.05 for RAP baseline-to-3-month decrease (B=-1.67, p<.05); mean higher than attention-control per text",
    "B=−1.67, p<.05; mean higher than attention-control",
    "Results text",
    "match",
)
add(93, "timepoint", "3-Month", "3-Month", "Table 3", "match")
add(93, "fu_weeks", "12", "3 months", "Table 3", "match")
add(
    93,
    "direction",
    "within-RAP decrease but int mean > ctrl at 3m",
    "0.2 vs 0.0; text notes mean higher than control",
    "Results + Table 3",
    "match",
    "",
    "Between-group direction does not favor int at 3m despite within-group decrease — correctly noted.",
)
add(93, "sample_size", "23 (12 int / 11 ctrl)", "23; 12/11", "Methods/Table 3", "match")

# ---- Mausbach 2007 ----
add(94, "n_int", "170", "170 EDGE", "Mausbach Table 2 / Methods", "match")
add(94, "mean_int", "3.25", "3.25", "Table 2 unprotected sex Baseline EDGE", "match")
add(94, "sd_se_int", "0.11", "0.11 (SE)", "Table 2", "match")
add(94, "n_ctrl", "171", "171 D&E", "Table 2 / Methods", "match")
add(94, "mean_ctrl", "3.25", "3.25", "Table 2 Baseline D&E", "match")
add(94, "sd_se_ctrl", "0.11", "0.11", "Table 2", "match")
add(
    94,
    "sample_size",
    "341 (170 int / 171 ctrl)",
    "340 enrolled; 170+171 randomized",
    "Methods: Of the 340 enrolled, 170 EDGE / 171 D&E",
    "known_decision",
    "",
    "Known decision: 340 enrolled but 170+171 randomized → sample_size 341 OK.",
)
add(94, "timepoint", "Baseline", "Baseline", "Table 2", "match")
add(94, "fu_weeks", "0", "0", "baseline", "match")
add(94, "age", "37", "mean age of 37 years", "Methods/Table 1", "match")
add(94, "duration_hours", "8 sessions x 90 min = 12 h", "5 weekly + 3 booster × 90 min", "§2.3.2", "match")
add(94, "intervention_weeks", "14.0", "~5 weekly + boosters every 3 wk ≈ 14 wk", "Methods schedule", "match")

add(95, "mean_int", "2.88", "2.88", "Table 2 4-mo EDGE", "match")
add(95, "sd_se_int", "0.1", "0.10 (SE)", "Table 2", "match", "", "CSV 0.1 == paper 0.10")
add(95, "mean_ctrl", "2.74", "2.74", "Table 2 4-mo D&E", "match")
add(95, "sd_se_ctrl", "0.1", "0.10", "Table 2", "match")
add(95, "n_int", "170", "170 (model estimated means)", "Table 2 header", "match")
add(95, "n_ctrl", "171", "171", "Table 2", "match")
add(95, "timepoint", "4-month", "4-month", "Table 2", "match")
add(95, "fu_weeks", "16", "4 months ≈ 16 weeks", "Table 2", "match")
add(95, "sample_size", "341 (170 int / 171 ctrl)", "170+171", "Methods", "known_decision")

add(96, "mean_int", "2.64", "2.64", "Table 2 8-mo EDGE", "match")
add(96, "sd_se_int", "0.1", "0.10", "Table 2", "match")
add(96, "mean_ctrl", "2.52", "2.52", "Table 2 8-mo D&E", "match")
add(96, "sd_se_ctrl", "0.11", "0.11", "Table 2", "match")
add(96, "n_int", "170", "170", "Table 2", "match")
add(96, "n_ctrl", "171", "171", "Table 2", "match")
add(96, "timepoint", "8-month", "8-month", "Table 2", "match")
add(96, "fu_weeks", "32", "8 months", "Table 2", "match")
add(96, "sample_size", "341 (170 int / 171 ctrl)", "170+171", "Methods", "known_decision")

add(97, "mean_int", "2.52", "2.52", "Table 2 12-mo EDGE", "match")
add(97, "sd_se_int", "0.11", "0.11", "Table 2", "match")
add(97, "mean_ctrl", "2.59", "2.59", "Table 2 12-mo D&E", "match")
add(97, "sd_se_ctrl", "0.11", "0.11", "Table 2", "match")
add(97, "n_int", "170", "170", "Table 2", "match")
add(97, "n_ctrl", "171", "171", "Table 2", "match")
add(
    97,
    "reported_effect",
    "time-squared x group interaction t=-2.17, p=.03",
    "t=−2.17, df=760.48, p=.030",
    "Results unprotected sex",
    "match",
)
add(97, "timepoint", "12-month", "12-month", "Table 2", "match")
add(97, "fu_weeks", "48", "12 months", "Table 2", "match")
add(97, "direction", "EDGE continues decline vs D&E slight rise by 12m", "Table 2 + text", "Results", "match")
add(97, "sample_size", "341 (170 int / 171 ctrl)", "170+171", "Methods", "known_decision")

# ---- Mimiaga 2019-2 BA ----
add(98, "n_int", "21", "21", "Table 3 Baseline / randomized", "match")
add(98, "mean_int", "5.6", "5.6", "Table 2 days crystal meth BL Intervention", "match")
add(98, "sd_se_int", "6.7", "6.7 (SD)", "Table 2", "match")
add(98, "n_ctrl", "20", "20", "Table 3 Baseline", "match")
add(98, "mean_ctrl", "5.9", "5.9", "Table 2", "match")
add(98, "sd_se_ctrl", "7.0", "7.0", "Table 2", "match")
add(98, "sample_size", "41 (21 int / 20 ctrl)", "41 randomized 21/20", "Abstract/Table 3", "match")
add(98, "timepoint", "Baseline", "Baseline", "Table 2", "match")
add(98, "fu_weeks", "0", "0", "baseline", "match")
add(
    98,
    "doi_pdf_map",
    "10.1080/09540121.2019.1595518",
    "Mimiaga_2019-AIDS_Care.txt",
    "pdf_study_map.json",
    "match",
    "",
    "Mimiaga 2019-2 (BA) correctly mapped to AIDS Care PDF by DOI.",
)
add(98, "age", "39.8", "39.8 (11.6)", "Table 1 / text", "match")

add(99, "n_int", "19", "19", "Table 3 3-month Intervention", "match")
add(99, "mean_int", "3.1", "3.1", "Table 2 3-month", "match")
add(99, "sd_se_int", "5.6", "5.6", "Table 2", "match")
add(99, "n_ctrl", "17", "17", "Table 3 3-month Control", "match")
add(99, "mean_ctrl", "4.5", "4.5", "Table 2", "match")
add(99, "sd_se_ctrl", "6.5", "6.5", "Table 2", "match")
add(99, "timepoint", "3-month", "3-month assessment", "Table 2/3", "match")
add(99, "fu_weeks", "12", "3 months", "Table 2", "match")

add(100, "n_int", "21", "21", "Table 3 6-month Intervention", "match")
add(100, "mean_int", "2.0", "2.0", "Table 2 6-month", "match")
add(100, "sd_se_int", "4.1", "4.1", "Table 2", "match")
add(100, "n_ctrl", "19", "19", "Table 3 6-month Control", "match")
add(100, "mean_ctrl", "2.3", "2.3", "Table 2", "match")
add(100, "sd_se_ctrl", "3.9", "3.9", "Table 2", "match")
add(100, "timepoint", "6-month", "6-month assessment", "Table 2/3", "match")
add(100, "fu_weeks", "24", "6 months", "Table 2", "match")

add(101, "mean_int", "24.7", "24.7", "Table 1 longest non-use BL Int", "match")
add(101, "sd_se_int", "20.0", "20.0", "Table 1", "match")
add(101, "mean_ctrl", "22.1", "22.1", "Table 1", "match")
add(101, "sd_se_ctrl", "17.8", "17.8", "Table 1", "match")
add(101, "n_int", "21", "21", "Table 1 N=21", "match")
add(101, "n_ctrl", "20", "20", "Table 1 N=20", "match")
add(101, "timepoint", "Baseline", "Baseline", "Table 1", "match")
add(101, "fu_weeks", "0", "0", "baseline", "match")

T4 = [
    (102, "40.6", "1.5", "38.5", "1.5", "β 0.05 (95% CI -0.05, 0.16), χ2=1.01, p=0.315", "3-month", "21", "20"),
    (103, "50.1", "1.5", "39.0", "1.4", "β 0.25 (95% CI 0.16, 0.34), χ2=27.58, p<0.0001", "6-month", "21", "19"),
    (105, "3.2", "0.4", "4.5", "0.5", "β -0.36 (95% CI -0.69, -0.02), χ2=4.43, p=0.035", "3-month", "21", "20"),
    (106, "1.1", "0.2", "2.8", "0.4", "β -0.95 (95% CI -1.44, -0.46), χ2=15.62, p<0.0001", "6-month", "21", "19"),
    (108, "2.7", "0.4", "3.6", "0.5", "β -0.31 (95% CI -0.68, 0.06), χ2=2.65, p=0.104", "3-month", "21", "20"),
    (109, "1.0", "0.2", "2.5", "0.4", "β -0.87 (95% CI -1.38, -0.36), χ2=12.00, p=0.0005", "6-month", "21", "19"),
]
for eid, mi, si, mc, sc, beta, tp, ni, nc in T4:
    add(eid, "mean_int", mi, mi, f"Table 4 {tp}", "match")
    add(
        eid,
        "sd_se_int",
        si,
        f"{si} (model SE)",
        "Table 4; sd_is_se=SE",
        "known_decision",
        "",
        "Known decision: model-based SEs from Poisson regression.",
    )
    add(eid, "mean_ctrl", mc, mc, f"Table 4 {tp}", "match")
    add(eid, "sd_se_ctrl", sc, f"{sc} (model SE)", "Table 4", "known_decision")
    add(eid, "reported_effect", beta, beta, "Table 4", "match")
    add(eid, "timepoint", tp, tp, "Table 4 Acute Post / Post labels", "match")
    add(eid, "fu_weeks", "12" if tp.startswith("3") else "24", tp, "Table 4", "match")
    add(
        eid,
        "n_int",
        ni,
        ni,
        "Table 4 title n=41; per-arm NR",
        "note",
        "",
        "Per-arm analytic n not stated in Table 4.",
    )
    if nc == "19":
        add(
            eid,
            "n_ctrl",
            "19",
            "Table 4 model means for n=41; companion 3-mo Table 4 rows use n_ctrl=20 (randomized). 19 = Table 3 6-mo completers only.",
            "Table 4 vs Table 3",
            "mismatch",
            "medium",
            "FIX: set n_ctrl=20 (randomized) for all Table 4 model-based rows for ITT consistency with 3-month convention. Means/SEs themselves match Table 4.",
        )
    else:
        add(eid, "n_ctrl", nc, "randomized 20", "Table 4 / randomized N", "note")

add(104, "mean_int", "5.0", "5.0", "Table 1 CAS serodiscordant BL", "match")
add(104, "sd_se_int", "7.7", "7.7", "Table 1", "match")
add(104, "mean_ctrl", "9.0", "9.0", "Table 1", "match")
add(104, "sd_se_ctrl", "11.2", "11.2", "Table 1", "match")
add(104, "n_int", "21", "21", "Table 1", "match")
add(104, "n_ctrl", "20", "20", "Table 1", "match")
add(104, "timepoint", "Baseline", "Baseline", "Table 1", "match")
add(104, "fu_weeks", "0", "0", "baseline", "match")

add(107, "mean_int", "4.5", "4.5", "Table 1 CAS while high BL", "match")
add(107, "sd_se_int", "7.3", "7.3", "Table 1", "match")
add(107, "mean_ctrl", "8.0", "8.0", "Table 1", "match")
add(107, "sd_se_ctrl", "11.0", "11.0", "Table 1", "match")
add(107, "n_int", "21", "21", "Table 1", "match")
add(107, "n_ctrl", "20", "20", "Table 1", "match")
add(107, "timepoint", "Baseline", "Baseline", "Table 1", "match")
add(107, "fu_weeks", "0", "0", "baseline", "match")

add(105, "direction", "β negative = fewer CAS in int", "β=-0.36", "Table 4", "match")
add(106, "direction", "β negative = fewer CAS in int", "β=-0.95", "Table 4", "match")
add(103, "direction", "β positive = longer abstinence in int", "β=0.25", "Table 4", "match")
add(109, "direction", "β negative = fewer CAS-while-meth in int", "β=-0.87", "Table 4", "match")

# ---- Mimiaga 2019-1 group ----
add(110, "event_int", "5", "5 (63%)", "Table 3 Used alcohol/drugs BL Intervention", "match")
add(110, "n_total_int", "8", "8", "Table 3", "match")
add(110, "event_ctrl", "4", "4 (67%)", "Table 3 Control", "match")
add(110, "n_total_ctrl", "6", "6", "Table 3", "match")
add(110, "n_int", "8", "8", "Table 3/4", "match")
add(110, "n_ctrl", "6", "6", "Table 3/4", "match")
add(110, "sample_size", "14 (8 int / 6 ctrl)", "N=14; 8/6", "Table 1/4", "match")
add(110, "timepoint", "Baseline", "Baseline", "Table 3", "match")
add(110, "fu_weeks", "0", "0", "baseline", "match")
add(
    110,
    "doi_pdf_map",
    "10.1007/s10508-018-1326-0",
    "Mimiaga_2019.txt (Archives)",
    "pdf_study_map.json",
    "match",
    "",
    "Mimiaga 2019-1 (group) correctly mapped to Archives PDF by DOI.",
)
add(110, "age", "37.36", "37.36 (6.91) total", "Table 1", "match")

add(111, "event_int", "3", "3 (38%)", "Table 3 Post-intervention", "match")
add(111, "n_total_int", "8", "8", "Table 3", "match")
add(111, "event_ctrl", "4", "4 (67%)", "Table 3", "match")
add(111, "n_total_ctrl", "6", "6", "Table 3", "match")
add(111, "n_int", "8", "8", "Table 3", "match")
add(111, "n_ctrl", "6", "6", "Table 3", "match")
add(111, "reported_effect", "χ2=0.22, p=.64, Cramer's V=0.13", "χ2=0.22, p=.64, Cramer's V=0.13", "Table 3", "match")
add(111, "timepoint", "3-month", "Post-intervention (=3-month FU per Methods)", "Table 3 / Methods", "match")
add(111, "fu_weeks", "12", "3 months", "Methods", "match")
add(111, "direction", "int event rate lower 38% vs 67%", "Table 3", "Table 3", "match")

add(112, "mean_int", "3.25", "3.25", "Table 4 AUDIT BL Int", "match")
add(112, "sd_se_int", "4.31", "4.31", "Table 4", "match")
add(112, "mean_ctrl", "4.33", "4.33", "Table 4", "match")
add(112, "sd_se_ctrl", "2.67", "2.67", "Table 4", "match")
add(112, "n_int", "8", "8", "Table 4", "match")
add(112, "n_ctrl", "6", "6", "Table 4", "match")
add(112, "timepoint", "Baseline", "Time 0", "Table 4", "match")
add(112, "fu_weeks", "0", "0", "baseline", "match")

add(113, "mean_int", "4.17", "4.17", "Table 4 AUDIT Time1 Int", "match")
add(113, "sd_se_int", "2.92", "2.92", "Table 4", "match")
add(113, "mean_ctrl", "3.0", "3.00", "Table 4", "match", "", "CSV 3.0 == paper 3.00")
add(113, "sd_se_ctrl", "3.46", "3.46", "Table 4", "match")
add(113, "n_int", "8", "8", "Table 4", "match")
add(113, "n_ctrl", "6", "6", "Table 4", "match")
add(
    113,
    "reported_effect",
    "mean change int -0.25 (95% CL -1.19, 0.69), ctrl -0.17 (2.54, 2.21); t=0.07, p=.94, Cohen's d=0.03",
    "Table 4: −0.25 (−1.19, 0.69); ctrl −0.17 (2.54, 2.21); t=0.07; d=0.03",
    "Table 4 AUDIT",
    "match",
    "",
    "Faithful to PDF; ctrl CI lower bound likely paper typo (missing minus → −2.54). Body text d=0.13 vs Table d=0.03 — CSV uses Table.",
)
add(113, "timepoint", "3-month", "Time 1 post-intervention", "Table 4", "match")
add(113, "fu_weeks", "12", "3 months", "Table 4", "match")
add(113, "direction", "change d≈0 (negligible)", "Table 4", "Table 4", "match")

add(114, "mean_int", "4.25", "4.25", "Table 4 # acts UAS BL", "match")
add(114, "sd_se_int", "8.58", "8.58", "Table 4", "match")
add(114, "mean_ctrl", "1.17", "1.17", "Table 4", "match")
add(114, "sd_se_ctrl", "1.27", "1.27", "Table 4", "match")
add(114, "n_int", "8", "8", "Table 4", "match")
add(114, "n_ctrl", "6", "6", "Table 4", "match")
add(114, "timepoint", "Baseline", "Time 0", "Table 4", "match")
add(114, "fu_weeks", "0", "0", "baseline", "match")

add(115, "mean_int", "0.63", "0.63", "Table 4 Time1", "match")
add(115, "sd_se_int", "1.15", "1.15", "Table 4", "match")
add(115, "mean_ctrl", "0.33", "0.33", "Table 4", "match")
add(115, "sd_se_ctrl", "0.78", "0.78", "Table 4", "match")
add(115, "n_int", "8", "8", "Table 4", "match")
add(115, "n_ctrl", "6", "6", "Table 4", "match")
add(
    115,
    "reported_effect",
    "mean change int -3.62 (95% CL -7.72, 0.47), ctrl -0.83 (-1.43, -0.24); t=1.44, p=.17, Cohen's d=0.56",
    "Table 4 matches; body text CMC≈−0.84",
    "Table 4",
    "match",
    "",
    "CSV uses table values (preferred).",
)
add(115, "timepoint", "3-month", "Time 1", "Table 4", "match")
add(115, "fu_weeks", "12", "3 months", "Table 4", "match")
add(115, "direction", "greater reduction in int", "Δ −3.62 vs −0.83", "Table 4", "match")

add(116, "mean_int", "2.69", "2.69", "Table 4 partners BL", "match")
add(116, "sd_se_int", "1.46", "1.46", "Table 4", "match")
add(116, "mean_ctrl", "2.17", "2.17", "Table 4", "match")
add(116, "sd_se_ctrl", "0.83", "0.83", "Table 4", "match")
add(116, "n_int", "8", "8", "Table 4", "match")
add(116, "n_ctrl", "6", "6", "Table 4", "match")
add(116, "timepoint", "Baseline", "Time 0", "Table 4", "match")
add(116, "fu_weeks", "0", "0", "baseline", "match")

add(117, "mean_int", "1.88", "1.88", "Table 4 Time1", "match")
add(117, "sd_se_int", "1.34", "1.34", "Table 4", "match")
add(117, "mean_ctrl", "2.58", "2.58", "Table 4", "match")
add(117, "sd_se_ctrl", "2.7", "2.70", "Table 4", "match", "", "CSV 2.7 == 2.70")
add(117, "n_int", "8", "8", "Table 4", "match")
add(117, "n_ctrl", "6", "6", "Table 4", "match")
add(
    117,
    "reported_effect",
    "mean change int -0.81 (95% CL -1.15, -0.48), ctrl 0.42 (-1.34, 2.18); t=1.51, p=.16, Cohen's d=0.59",
    "Table 4 matches; body text CMC=0.41 ≈ table 0.42",
    "Table 4",
    "match",
)
add(117, "timepoint", "3-month", "Time 1", "Table 4", "match")
add(117, "fu_weeks", "12", "3 months", "Table 4", "match")
add(117, "direction", "int decrease vs ctrl increase", "Table 4", "Table 4", "match")

# ---- Schnall 2022 ----
add(118, "n_int", "382", "382", "Fig 1 / Abstract randomized intervention", "match")
add(118, "mean_int", "1.42", "1.42", "Table 3 Baseline Intervention", "match")
add(118, "sd_se_int", "0.23", "0.23 (SE)", "Table 3", "match")
add(118, "n_ctrl", "381", "381", "Fig 1 delayed intervention", "match")
add(118, "mean_ctrl", "1.07", "1.07", "Table 3", "match")
add(118, "sd_se_ctrl", "0.15", "0.15", "Table 3", "match")
add(
    118,
    "sample_size",
    "763 (382 int / 381 ctrl)",
    "763; 382/381",
    "Abstract; Fig 1; changelog",
    "match",
    "",
    "Changelog sample_size 382/381 VERIFIED. Prior 320/339 were 3-mo completers.",
)
add(118, "timepoint", "Baseline", "Baseline", "Table 3", "match")
add(118, "fu_weeks", "0", "0", "baseline", "match")
add(118, "age", "16.2", "16.2 (1.4)", "Abstract/Table 1", "match")
add(118, "number_session", "21.0", "21 modules/activities", "Abstract/Methods", "match")
add(
    118,
    "outcomes_assessed",
    "CAS, Substance use",
    "Paper also reports No. of sex partners (Partners domain = effects 125-127)",
    "Table 2",
    "mismatch",
    "low",
    "FIX (optional): append ', Sexual partners' to outcomes_assessed.",
)

add(119, "n_int", "320", "320 Participated in 3-mo FU", "Fig 1", "match")
add(119, "mean_int", "0.88", "0.88", "Table 3 3-mo Intervention", "match")
add(119, "sd_se_int", "0.16", "0.16", "Table 3", "match")
add(119, "n_ctrl", "339", "339", "Fig 1", "match")
add(119, "mean_ctrl", "1.1", "1.10", "Table 3", "match", "", "CSV 1.1 == paper 1.10")
add(119, "sd_se_ctrl", "0.17", "0.17", "Table 3", "match")
add(119, "reported_effect", "IRR 0.56 (95% CI 0.32-0.99)", "×3-mo Condomless sex acts 0.56 (0.32-0.99)", "Table 2", "match")
add(119, "direction", "IRR<1 favors int (fewer CAS)", "Table 2/3", "Table 2/3", "match")
add(119, "timepoint", "3-month", "3-mo", "Table 3", "match")
add(119, "fu_weeks", "12", "3 months", "Fig 1/Table 2", "match")
add(119, "sample_size", "763 (382 int / 381 ctrl)", "382/381 randomized", "changelog + Fig 1", "match")

add(120, "n_int", "304", "304", "Fig 1 6-mo", "match")
add(120, "mean_int", "0.94", "0.94", "Table 3", "match")
add(120, "sd_se_int", "0.17", "0.17", "Table 3", "match")
add(120, "n_ctrl", "332", "332", "Fig 1", "match")
add(120, "mean_ctrl", "1.11", "1.11", "Table 3", "match")
add(120, "sd_se_ctrl", "0.17", "0.17", "Table 3", "match")
add(120, "reported_effect", "IRR 0.61 (95% CI 0.34-1.08)", "×6-mo CAS 0.61 (0.34-1.08)", "Table 2", "match")
add(120, "timepoint", "6-month", "6-mo", "Table 3", "match")
add(120, "fu_weeks", "24", "6 months", "Fig 1", "match")
add(120, "sample_size", "763 (382 int / 381 ctrl)", "382/381", "changelog", "match")

add(121, "n_int", "306", "306", "Fig 1 9-mo", "match")
add(121, "mean_int", "1.39", "1.39", "Table 3", "match")
add(121, "sd_se_int", "0.24", "0.24", "Table 3", "match")
add(121, "n_ctrl", "318", "318", "Fig 1", "match")
add(121, "mean_ctrl", "1.22", "1.22", "Table 3", "match")
add(121, "sd_se_ctrl", "0.2", "0.20", "Table 3", "match", "", "CSV 0.2 == 0.20")
add(
    121,
    "reported_effect",
    "IRR 0.83 (95% CI 0.47-1.47)",
    "×9-mo CAS 0.83 (0.47-1.47)",
    "Table 2",
    "match",
    "",
    "Correctly NOT 1.51 (Sex acts using substances column).",
)
add(121, "timepoint", "9-month", "9-mo", "Table 3", "match")
add(121, "fu_weeks", "36", "9 months", "Fig 1", "match")
add(121, "sample_size", "763 (382 int / 381 ctrl)", "382/381", "changelog", "match")

for eid, irr, tp, ni, nc, fu in [
    (122, "IRR 0.91 (95% CI 0.41-1.99)", "3-month", "320", "339", "12"),
    (123, "IRR 0.64 (95% CI 0.28-1.46)", "6-month", "304", "332", "24"),
    (124, "IRR 1.51 (95% CI 0.71-3.22)", "9-month", "306", "318", "36"),
]:
    add(eid, "reported_effect", irr, irr + " [Sex acts using substances]", "Table 2 Intervention×time", "match")
    add(eid, "n_int", ni, ni, "Fig 1", "match")
    add(eid, "n_ctrl", nc, nc, "Fig 1", "match")
    add(eid, "mean_int", "", "NR in Table 3 (CAS only)", "Table 3", "match", "", "effect_only correctly empty means")
    add(eid, "timepoint", tp, tp, "Table 2", "match")
    add(eid, "fu_weeks", fu, fu, "Fig 1", "match")
    add(eid, "sample_size", "763 (382 int / 381 ctrl)", "382/381", "changelog", "match")

for eid, irr, tp, ni, nc, fu in [
    (125, "IRR 1.16 (95% CI 0.74-1.81)", "3-month", "320", "339", "12"),
    (126, "IRR 0.99 (95% CI 0.63-1.54)", "6-month", "304", "332", "24"),
    (127, "IRR 1.20 (95% CI 0.76-1.87)", "9-month", "306", "318", "36"),
]:
    add(eid, "reported_effect", irr, irr + " [No. of sex partners]", "Table 2 Intervention×time", "match")
    add(eid, "n_int", ni, ni, "Fig 1", "match")
    add(eid, "n_ctrl", nc, nc, "Fig 1", "match")
    add(eid, "mean_int", "", "NR in main tables", "Table 2/3", "match", "", "effect_only correctly empty means")
    add(eid, "timepoint", tp, tp, "Table 2", "match")
    add(eid, "fu_weeks", fu, fu, "Fig 1", "match")
    add(eid, "sample_size", "763 (382 int / 381 ctrl)", "382/381", "changelog", "match")

for eid in (85, 87, 94, 98, 110, 118):
    add(
        eid,
        "nih/rob",
        "(coded)",
        "NIH/RoB2 labels not extractable as outcome data from PDF",
        "study PDF",
        "unverifiable",
        "",
        "RoB/NIH quality are auditor coding, not Stage-1 PDF numerics.",
    )


def main():
    with READY.open(encoding="utf-8-sig", newline="") as f:
        rows = {r["effect_id"]: r for r in csv.DictReader(f)}

    fields = [
        "stage",
        "study_or_item",
        "effect_id",
        "mod_key",
        "doi",
        "pdf_file",
        "field",
        "value_in_data",
        "value_in_source",
        "source_locator",
        "status",
        "severity",
        "note",
    ]
    out_rows = []
    for eid in [str(i) for i in range(85, 128)]:
        r = rows[eid]
        pdf = PDF[r["doi"]]
        for field, data, source, loc, status, sev, note in V.get(eid, []):
            out_rows.append(
                {
                    "stage": "1_PDF_data",
                    "study_or_item": r["mod_key"] if "Mimiaga" in r["mod_key"] else r["study_label"],
                    "effect_id": eid,
                    "mod_key": r["mod_key"],
                    "doi": r["doi"],
                    "pdf_file": pdf,
                    "field": field,
                    "value_in_data": data,
                    "value_in_source": source,
                    "source_locator": loc,
                    "status": status,
                    "severity": sev,
                    "note": note,
                }
            )

    with OUT.open("w", encoding="utf-8", newline="") as f:
        w = csv.DictWriter(f, fieldnames=fields)
        w.writeheader()
        w.writerows(out_rows)

    c = Counter(r["status"] for r in out_rows)
    print(f"Wrote {OUT}")
    print(f"Field-check rows: {len(out_rows)}")
    print(f"Effects: {len({r['effect_id'] for r in out_rows})}")
    print(f"Status: {dict(c)}")
    print("MISMATCHES:")
    for r in out_rows:
        if r["status"] == "mismatch":
            print(f"  eid={r['effect_id']} [{r['severity']}] {r['field']}: {r['note'][:160]}")


if __name__ == "__main__":
    main()
