#!/usr/bin/env python3
"""Stage 4 helper: compare key R output numbers to manuscript/supplement plain text.

Reads docx_text copies (never the original .docx). Writes audit_log_stage4_auto.csv.
"""
from __future__ import annotations

import csv
import re
from collections import Counter
from pathlib import Path

BASE = Path(
    "/Users/doughcheung/Library/Mobile Documents/com~apple~CloudDocs/"
    "1. CUHK/00. Thesis/Manscripts/Systematic Review/"
    "Data for metanalysis/Audit-corrected rerun (Oct 2026)"
)
OUT = BASE / "cursor_audit_20261103"


def load(name):
    with open(BASE / "R_outputs_v2" / name, encoding="utf-8-sig") as f:
        return list(csv.DictReader(f))


def approx_in_text(text: str, val) -> bool:
    try:
        v = float(val)
    except (TypeError, ValueError):
        return str(val) in text if val else False
    forms = {f"{v:.2f}", f"{v:.3f}", f"{abs(v):.2f}", f"{v:.1f}"}
    forms |= {f.replace("-", "−") for f in list(forms)}
    return any(f in text for f in forms)


def main():
    ms = (OUT / "docx_text/MS_Nov02c_clean.txt").read_text(errors="ignore")
    sup = (OUT / "docx_text/Supplement_Nov02c_clean.txt").read_text(errors="ignore")
    both = ms + "\n" + sup
    pool = load("01_pooled_results_summary.csv")
    asets = load("00_analysis_sets_per_comparison.csv")
    eff = load("00_effect_rows_computed.csv")
    audit = []

    def add(item, field, data_val, ms_val, status, severity="", note=""):
        audit.append(
            dict(
                stage="4_R_MS",
                study_or_item=item,
                effect_id="",
                field=field,
                value_in_data_or_ms=str(ms_val),
                value_in_source=str(data_val),
                source_locator="R_outputs_v2 + docx_text",
                status=status,
                severity=severity,
                note=note,
            )
        )

    arms = len({r["study_arm_key"] for r in eff})
    add("counts", "effects", len(eff), 87, "match" if len(eff) == 87 else "mismatch", "critical" if len(eff) != 87 else "")
    add("counts", "analysis_sets", len(asets), 78, "match" if len(asets) == 78 else "mismatch")
    add("counts", "study_arms", arms, 20, "match" if arms == 20 else "mismatch")

    for r in pool:
        for fld in ("g", "ci_lower", "ci_upper", "p_value", "I2_pct", "k", "tau2", "PI_lower", "PI_upper"):
            ok = approx_in_text(both, r[fld])
            add(r["model"], fld, r[fld], "found" if ok else "not found", "match" if ok else "unverifiable")

    missing = 0
    for r in asets:
        g2 = f"{float(r['yi']):.2f}"
        if g2 not in both and g2.replace("-", "−") not in both:
            missing += 1
    add("Table1_g", "analysis_set_g_2dp", len(asets), f"missing={missing}", "match" if missing == 0 else "mismatch")

    cols = [
        "stage",
        "study_or_item",
        "effect_id",
        "field",
        "value_in_data_or_ms",
        "value_in_source",
        "source_locator",
        "status",
        "severity",
        "note",
    ]
    with open(OUT / "audit_log_stage4_auto.csv", "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=cols)
        w.writeheader()
        w.writerows(audit)
    print(Counter(a["status"] for a in audit))
    print("Wrote", OUT / "audit_log_stage4_auto.csv")


if __name__ == "__main__":
    main()
