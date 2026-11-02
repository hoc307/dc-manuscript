#!/usr/bin/env python3
"""Stage 2: recompute Hedges' g (yi, vi) from analysis-ready CSV; compare to R outputs.

Formulas mirror chemsex_MA_long_audit_corrected.R (metafor escalc SMD / OR + Chinn).
Does not call R. Read-only on inputs; writes comparison CSV under cursor_audit_*.
"""
from __future__ import annotations

import csv
import math
import re
from pathlib import Path

BASE = Path(
    "/Users/doughcheung/Library/Mobile Documents/com~apple~CloudDocs/"
    "1. CUHK/00. Thesis/Manscripts/Systematic Review/"
    "Data for metanalysis/Audit-corrected rerun (Oct 2026)"
)
READY = BASE / "20261102_MA_analysis_ready_v2.csv"
R_EFF = BASE / "R_outputs_v2/00_effect_rows_computed.csv"
OUT = BASE / "cursor_audit_20261103"


def hedges_J(df: float) -> float:
    return 1.0 - 3.0 / (4.0 * df - 1.0)


def smd_hedges(m1, sd1, n1, m2, sd2, n2):
    """metafor::escalc(measure='SMD') with Hedges' J.

    Variance follows metafor: vi = 1/n1 + 1/n2 + yi^2 / (2*(n1+n2)),
    where yi is already J-corrected (not J^2 * (1/n + d^2/...)).
    """
    n1, n2 = float(n1), float(n2)
    df = n1 + n2 - 2.0
    sp = math.sqrt(((n1 - 1) * sd1**2 + (n2 - 1) * sd2**2) / df)
    d = (m1 - m2) / sp
    J = hedges_J(df)
    yi = J * d
    vi = 1.0 / n1 + 1.0 / n2 + (yi**2) / (2.0 * (n1 + n2))
    return yi, vi


def or_to_smd(ai, n1, ci, n2):
    """escalc OR (add 0.5 only if a cell is 0) then Chinn + Hedges J."""
    bi = n1 - ai
    di = n2 - ci
    add = 0.5 if min(ai, bi, ci, di) == 0 else 0.0
    ai, bi, ci, di = ai + add, bi + add, ci + add, di + add
    yi_or = math.log((ai / bi) / (ci / di))
    vi_or = 1.0 / ai + 1.0 / bi + 1.0 / ci + 1.0 / di
    df = n1 + n2 - 2.0
    J = hedges_J(df)
    yi = yi_or * math.sqrt(3.0) / math.pi * J
    vi = vi_or * (3.0 / math.pi**2) * J**2
    return yi, vi


RATIO_RE = re.compile(
    r"(?:IRR|RR|OR)\s+([\d.]+)\s*\(?(?:95%\s*CI\s*)?([\d.]+)\s*[-\u2013]\s*([\d.]+)\)?",
    re.I,
)


def parse_ratio(txt: str):
    if not txt:
        return None
    m = RATIO_RE.search(txt)
    if not m:
        return None
    return float(m.group(1)), float(m.group(2)), float(m.group(3))


def fnum(x):
    if x is None or str(x).strip() == "":
        return None
    try:
        return float(x)
    except ValueError:
        return None


def is_se(flag: str) -> bool:
    return bool(flag) and ("SE" in flag.upper())


# Exclusion IDs from R script (explicit) — baselines handled by fu_weeks>0
EXCLUDE_IDS = {
    "20", "23", "25", "26", "27", "48", "49", "51", "52",
    # plus others from exclude_ids table — load from R exclusion file if present
}
RATIO_FALLBACK = {"24", "28", "50", "53"}
HIGHER_IS_BETTER = {"102", "103"} | {str(i) for i in range(151, 159)}


def load_exclude_ids():
    path = BASE / "R_outputs_v2/00_effect_level_exclusions.csv"
    ids = set(EXCLUDE_IDS)
    if path.exists():
        with open(path, encoding="utf-8-sig") as f:
            for r in csv.DictReader(f):
                ids.add(str(r["effect_id"]))
    return ids


def study_arm_key(r):
    """Match R study_arm_key construction (n_int arm sizes for Reback 2019)."""
    mk = r["mod_key"]
    if mk == "Reback 2019 (TS2)":
        ni = fnum(r.get("n_int"))
        if ni in (94.0, 75.0, 86.0):
            return "Reback 2019 (TS2)__PHE"
        if ni in (99.0, 83.0, 85.0):
            return "Reback 2019 (TS2)__Auto"
        return "Reback 2019 (TS2)__other"
    return mk


def recompute_row(r, exclude_ids):
    eid = str(r["effect_id"])
    fu = fnum(r["fu_weeks"])
    if fu is None or fu <= 0:
        return None, "baseline_or_missing_fu"
    if eid in exclude_ids and eid not in RATIO_FALLBACK:
        # exclusion file includes baselines and true exclusions
        reason_check = True
        # still allow if it's only in exclusion for other reasons handled below
        pass

    n_int = fnum(r["n_int"])
    n_ctrl = fnum(r["n_ctrl"])
    mean_int = fnum(r["mean_int"])
    mean_ctrl = fnum(r["mean_ctrl"])
    sd_int = fnum(r["sd_se_int"])
    sd_ctrl = fnum(r["sd_se_ctrl"])
    event_int = fnum(r["event_int"])
    n_total_int = fnum(r["n_total_int"])
    event_ctrl = fnum(r["event_ctrl"])
    n_total_ctrl = fnum(r["n_total_ctrl"])
    et = (r.get("effect_type") or "").strip()
    se_flag = is_se(r.get("sd_is_se") or "")

    sak = study_arm_key(r)
    # Parsons imputation
    if n_int is None and "Parsons 2018" in sak:
        n_int = 105.0
    if n_ctrl is None and "Parsons 2018" in sak:
        n_ctrl = 105.0
    # Reback 2019 shared control halved
    if sak in ("Reback 2019 (TS2)__PHE", "Reback 2019 (TS2)__Auto") and n_ctrl is not None:
        n_ctrl = n_ctrl / 2.0

    yi = vi = None
    pathway = None

    if et == "continuous" and eid not in RATIO_FALLBACK:
        if None not in (mean_int, sd_int, n_int, mean_ctrl, sd_ctrl, n_ctrl):
            s1 = sd_int * math.sqrt(n_int) if se_flag else sd_int
            s2 = sd_ctrl * math.sqrt(n_ctrl) if se_flag else sd_ctrl
            yi, vi = smd_hedges(mean_int, s1, n_int, mean_ctrl, s2, n_ctrl)
            pathway = "means_SD"
    elif et == "binary":
        if None not in (event_int, n_total_int, event_ctrl, n_total_ctrl):
            yi, vi = or_to_smd(event_int, n_total_int, event_ctrl, n_total_ctrl)
            pathway = "events_OR->SMD"
    if yi is None and (eid in RATIO_FALLBACK or et == "effect_only"):
        if eid in {"134", "135", "136"}:
            return None, "excluded_reback_cai"
        parsed = parse_ratio(r.get("reported_effect") or "")
        if parsed:
            est, lo, hi = parsed
            if lo > 0 and hi > 0:
                n_tot = sum(
                    x or 0.0
                    for x in (n_int, n_ctrl, n_total_int, n_total_ctrl)
                )
                df_r = max(n_tot - 2.0, 4.0)
                se_log = (math.log(hi) - math.log(lo)) / (2.0 * 1.96)
                J = hedges_J(df_r)
                yi = math.log(est) * math.sqrt(3.0) / math.pi * J
                vi = (se_log**2) * (3.0 / math.pi**2) * J**2
                pathway = "ratio_text->SMD"

    if yi is None or vi is None or vi <= 0:
        return None, "uncomputable"

    if eid in HIGHER_IS_BETTER:
        yi = -yi

    return {
        "effect_id": eid,
        "yi": yi,
        "vi": vi,
        "es_pathway": pathway,
        "study_arm_key_approx": sak,
    }, None


def main():
    exclude_ids = load_exclude_ids()
    # Remove ratio fallbacks from hard exclude so we can compute them
    for rid in RATIO_FALLBACK:
        exclude_ids.discard(rid)

    with open(READY, encoding="utf-8-sig") as f:
        rows = list(csv.DictReader(f))

    # Also skip rows that R excluded for non-baseline reasons when not computable
    with open(BASE / "R_outputs_v2/00_effect_level_exclusions.csv", encoding="utf-8-sig") as f:
        excl_reasons = {r["effect_id"]: r["reason"] for r in csv.DictReader(f)}

    computed = []
    for r in rows:
        eid = str(r["effect_id"])
        if eid in excl_reasons and eid not in RATIO_FALLBACK:
            # still try ratio fallbacks; skip true exclusions
            if "Baseline" in excl_reasons[eid] or "fu_weeks" in excl_reasons[eid]:
                continue
            if eid not in RATIO_FALLBACK:
                # skip explicit exclusions unless we can still compute (shouldn't)
                continue
        out, err = recompute_row(r, exclude_ids)
        if out:
            computed.append(out)

    with open(R_EFF, encoding="utf-8-sig") as f:
        r_eff = {str(r["effect_id"]): r for r in csv.DictReader(f)}

    cmp_rows = []
    flags = []
    for c in computed:
        eid = c["effect_id"]
        rr = r_eff.get(eid)
        if not rr:
            status = "missing_in_R"
            dy = dv = None
        else:
            ry, rv = float(rr["yi"]), float(rr["vi"])
            dy, dv = abs(c["yi"] - ry), abs(c["vi"] - rv)
            sign_ok = (c["yi"] * ry) >= 0 or abs(c["yi"]) < 1e-9
            if dy > 0.005 or dv > 0.0005 or not sign_ok:
                status = "mismatch"
                flags.append((eid, dy, dv, c["yi"], ry, c["vi"], rv, c["es_pathway"], rr["es_pathway"]))
            elif dy > 1e-6 or dv > 1e-8:
                status = "rounding"
            else:
                status = "match"
        cmp_rows.append(
            {
                "effect_id": eid,
                "pathway_py": c["es_pathway"],
                "pathway_R": rr["es_pathway"] if rr else "",
                "yi_py": f"{c['yi']:.10f}",
                "yi_R": rr["yi"] if rr else "",
                "vi_py": f"{c['vi']:.10f}",
                "vi_R": rr["vi"] if rr else "",
                "abs_dyi": "" if dy is None else f"{dy:.10f}",
                "abs_dvi": "" if dv is None else f"{dv:.10f}",
                "status": status,
            }
        )

    # R rows we failed to recompute
    computed_ids = {c["effect_id"] for c in computed}
    for eid, rr in r_eff.items():
        if eid not in computed_ids:
            flags.append((eid, None, None, None, float(rr["yi"]), None, float(rr["vi"]), None, rr["es_pathway"]))
            cmp_rows.append(
                {
                    "effect_id": eid,
                    "pathway_py": "",
                    "pathway_R": rr["es_pathway"],
                    "yi_py": "",
                    "yi_R": rr["yi"],
                    "vi_py": "",
                    "vi_R": rr["vi"],
                    "abs_dyi": "",
                    "abs_dvi": "",
                    "status": "missing_in_python",
                }
            )

    out_path = OUT / "stage2_effect_comparison.csv"
    with open(out_path, "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(
            f,
            fieldnames=[
                "effect_id",
                "pathway_py",
                "pathway_R",
                "yi_py",
                "yi_R",
                "vi_py",
                "vi_R",
                "abs_dyi",
                "abs_dvi",
                "status",
            ],
        )
        w.writeheader()
        w.writerows(sorted(cmp_rows, key=lambda x: int(x["effect_id"])))

    n_match = sum(1 for r in cmp_rows if r["status"] == "match")
    n_round = sum(1 for r in cmp_rows if r["status"] == "rounding")
    n_mis = sum(1 for r in cmp_rows if r["status"] == "mismatch")
    n_miss = sum(1 for r in cmp_rows if r["status"].startswith("missing"))
    print(f"Wrote {out_path}")
    print(f"rows={len(cmp_rows)} match={n_match} rounding={n_round} mismatch={n_mis} missing={n_miss}")
    for fl in flags[:30]:
        print("FLAG", fl)


if __name__ == "__main__":
    main()
