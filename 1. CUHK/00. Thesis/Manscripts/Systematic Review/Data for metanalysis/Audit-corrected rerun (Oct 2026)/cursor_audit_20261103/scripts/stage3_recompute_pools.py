#!/usr/bin/env python3
"""Stage 3: reproduce six primary REML + HKSJ pools from 00_effect_rows_computed.csv.

Uses numpy only. REML via profile likelihood on tau2; HKSJ CI as in meta::metagen.
"""
from __future__ import annotations

import csv
import math
from collections import defaultdict
from pathlib import Path

import numpy as np
from scipy import stats

BASE = Path(
    "/Users/doughcheung/Library/Mobile Documents/com~apple~CloudDocs/"
    "1. CUHK/00. Thesis/Manscripts/Systematic Review/"
    "Data for metanalysis/Audit-corrected rerun (Oct 2026)"
)
EFF = BASE / "R_outputs_v2/00_effect_rows_computed.csv"
POOL = BASE / "R_outputs_v2/01_pooled_results_summary.csv"
OUT = BASE / "cursor_audit_20261103"


def make_frames(rows):
    """Efficacy=min fu, durability=max fu per study_arm_key x outcome; average yi/vi."""
    by = defaultdict(list)
    for r in rows:
        by[(r["study_arm_key"], r["outcome_domain"])].append(r)

    frames = {"efficacy": {}, "durability": {}}
    for key, lst in by.items():
        fus = [float(x["fu_weeks"]) for x in lst]
        for which, fun in (("efficacy", min), ("durability", max)):
            target = fun(fus)
            sel = [x for x in lst if float(x["fu_weeks"]) == target]
            yi = float(np.mean([float(x["yi"]) for x in sel]))
            vi = float(np.mean([float(x["vi"]) for x in sel]))
            frames[which][key] = {
                "study_arm_key": key[0],
                "outcome_domain": key[1],
                "study_arm_label": sel[0]["study_arm_label"],
                "fu_weeks": target,
                "yi": yi,
                "vi": vi,
                "n_measures": len(sel),
            }
    return frames


def reml_tau2(yi, vi, tol=1e-10, maxit=200):
    """REML estimator of tau2 for random-effects meta-analysis (univariate)."""
    yi = np.asarray(yi, float)
    vi = np.asarray(vi, float)
    k = len(yi)
    if k < 2:
        return 0.0

    def reml_obj(tau2):
        w = 1.0 / (vi + tau2)
        sw = w.sum()
        mu = (w * yi).sum() / sw
        # REML score / profile
        return float(
            0.5 * np.log(sw)
            - 0.5 * np.sum(np.log(w))
            + 0.5 * np.sum(w * (yi - mu) ** 2)
        )

    # bracket and golden-section / grid + refine
    # use scipy minimize_scalar if available
    from scipy.optimize import minimize_scalar

    res = minimize_scalar(reml_obj, bounds=(0.0, 10.0), method="bounded", options={"xatol": tol})
    tau2 = max(0.0, float(res.x))
    return tau2


def hksj_meta(yi, vi):
    """Random-effects REML + Hartung-Knapp-Sidik-Jonkman CI / p; prediction interval."""
    yi = np.asarray(yi, float)
    vi = np.asarray(vi, float)
    k = len(yi)
    tau2 = reml_tau2(yi, vi)
    w = 1.0 / (vi + tau2)
    sw = w.sum()
    mu = float((w * yi).sum() / sw)
    # Q and I2
    w_fe = 1.0 / vi
    mu_fe = float((w_fe * yi).sum() / w_fe.sum())
    Q = float((w_fe * (yi - mu_fe) ** 2).sum())
    df = k - 1
    C = float(w_fe.sum() - (w_fe**2).sum() / w_fe.sum())
    I2 = max(0.0, (Q - df) / Q) * 100.0 if Q > 0 else 0.0
    # HKSJ variance
    q_hk = float((w * (yi - mu) ** 2).sum() / df) if df > 0 else 0.0
    se_hk = math.sqrt(q_hk / sw) if sw > 0 else float("nan")
    tcrit = stats.t.ppf(0.975, df) if df > 0 else float("nan")
    ci_lo = mu - tcrit * se_hk
    ci_hi = mu + tcrit * se_hk
    # two-sided p from t
    if se_hk > 0 and df > 0:
        tstat = mu / se_hk
        p = float(2 * stats.t.sf(abs(tstat), df))
    else:
        p = float("nan")
    # prediction interval (meta package style with t_{k-2} when k>2)
    if k > 2:
        t_pi = stats.t.ppf(0.975, k - 2)
        se_pi = math.sqrt(se_hk**2 + tau2)
        pi_lo, pi_hi = mu - t_pi * se_pi, mu + t_pi * se_pi
    else:
        pi_lo = pi_hi = float("nan")
    return {
        "k": k,
        "g": mu,
        "ci_lower": ci_lo,
        "ci_upper": ci_hi,
        "p_value": p,
        "tau2": tau2,
        "I2_pct": I2,
        "PI_lower": pi_lo,
        "PI_upper": pi_hi,
        "Q": Q,
    }


def main():
    with open(EFF, encoding="utf-8-sig") as f:
        rows = list(csv.DictReader(f))
    frames = make_frames(rows)

    models = [
        ("Substance", "efficacy", "Substance/chemsex use - efficacy (earliest follow-up)"),
        ("Substance", "durability", "Substance/chemsex use - durability (longest follow-up)"),
        ("CAS", "efficacy", "Condomless anal sex (CAS) - efficacy (earliest follow-up)"),
        ("CAS", "durability", "Condomless anal sex (CAS) - durability (longest follow-up)"),
        ("Partners", "efficacy", "Number of sexual partners - efficacy (earliest follow-up)"),
        ("Partners", "durability", "Number of sexual partners - durability (longest follow-up)"),
    ]

    results = []
    for outcome, frame, label in models:
        items = [v for (sak, oc), v in frames[frame].items() if oc == outcome]
        yi = [x["yi"] for x in items]
        vi = [x["vi"] for x in items]
        m = hksj_meta(yi, vi)
        m["model"] = label
        m["outcome"] = outcome
        m["frame"] = "Efficacy" if frame == "efficacy" else "Durability"
        results.append(m)
        print(label, {k: round(m[k], 4) if isinstance(m[k], float) else m[k] for k in ("k", "g", "ci_lower", "ci_upper", "p_value", "tau2", "I2_pct")})

    with open(POOL, encoding="utf-8-sig") as f:
        r_pool = list(csv.DictReader(f))

    cmp = []
    for m, rr in zip(results, r_pool):
        for field in ("k", "g", "ci_lower", "ci_upper", "p_value", "tau2", "I2_pct", "PI_lower", "PI_upper"):
            pv = m[field]
            rv = float(rr[field]) if rr[field] not in ("", "NA", "NaN") else float("nan")
            if field == "k":
                status = "match" if int(pv) == int(rv) else "mismatch"
                sev = "critical" if status != "match" else ""
            else:
                # tolerances: g/CI 0.01 rounding; p same reported precision
                if math.isnan(pv) and math.isnan(rv):
                    status = "match"
                elif field == "p_value":
                    # compare at 3 sig figs like R signif(,3)
                    status = "match" if abs(pv - rv) / max(abs(rv), 1e-12) < 0.05 or abs(pv - rv) < 0.001 else "mismatch"
                elif field in ("g", "ci_lower", "ci_upper", "PI_lower", "PI_upper"):
                    status = "match" if abs(pv - rv) <= 0.015 else ("rounding" if abs(pv - rv) <= 0.03 else "mismatch")
                elif field == "tau2":
                    status = "match" if abs(pv - rv) <= 0.01 else "mismatch"
                elif field == "I2_pct":
                    status = "match" if abs(pv - rv) <= 1.0 else "mismatch"
                else:
                    status = "match"
                sev = "critical" if status == "mismatch" else ""
            cmp.append(
                {
                    "model": m["model"],
                    "field": field,
                    "python": pv,
                    "R": rv,
                    "status": status,
                    "severity": sev,
                }
            )

    outp = OUT / "stage3_pool_comparison.csv"
    with open(outp, "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=["model", "field", "python", "R", "status", "severity"])
        w.writeheader()
        for row in cmp:
            w.writerow({k: (f"{v:.6g}" if isinstance(v, float) else v) for k, v in row.items()})
    print("Wrote", outp)
    print("mismatches:", sum(1 for r in cmp if r["status"] == "mismatch"))


if __name__ == "__main__":
    main()
