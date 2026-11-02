#!/usr/bin/env python3
"""Stage 1 helpers: load pooled rows + PDF text; search for numeric evidence.

Does not auto-judge matches for complex tables — used interactively / by the
audit driver. Writes nothing by itself when imported.
"""
from __future__ import annotations

import csv
import re
from pathlib import Path

BASE = Path(
    "/Users/doughcheung/Library/Mobile Documents/com~apple~CloudDocs/"
    "1. CUHK/00. Thesis/Manscripts/Systematic Review/"
    "Data for metanalysis/Audit-corrected rerun (Oct 2026)"
)
PDF_DIR = BASE / "cursor_audit_20261103/pdf_text"
READY = BASE / "20261102_MA_analysis_ready_v2.csv"

PDF_BY_DOI = {
    "10.2196/42902": "choi_et_al_2023.txt",
    "10.1002/capr.12728": "Banbury_et_al_2023.txt",
    "10.1001/archgenpsychiatry.2011.124": "Colfax_2011.txt",
    "10.1111/add.13950": "Coffin_2017.txt",
    "10.1001/jamapsychiatry.2019.3655": "Coffin_2019.txt",
    "10.1097/QAI.0000000000000922": "Santos_2016.txt",
    "10.1016/j.drugalcdep.2014.02.015": "Santos_2014-nihms742264.txt",
    "10.1186/1471-2458-10-774": "Menza_2010_-_Contingency_management_and_MSM.txt",
    "10.1016/j.jsat.2007.11.004": "Shoptaw_2008_18329226_.txt",
    "10.1007/s10461-018-2086-5": "Parsons_2018.txt",
    "10.1016/j.drugalcdep.2018.07.029": "Carrico_2018.txt",
    "10.1037/adb0000031": "Carrico_2015.txt",
    "10.1016/j.drugalcdep.2006.08.026": "Mausbach_2007-nihms20570.txt",
    "10.1080/09540121.2019.1595518": "Mimiaga_2019-AIDS_Care.txt",
    "10.1007/s10508-018-1326-0": "Mimiaga_2019.txt",
    "10.1001/jamanetworkopen.2022.31853": "Schnall_et_al_2022.txt",
    "10.1007/s10461-018-2225-z": "Rebak_et_al_2019.txt",
    "10.1007/s10461-021-03384-9": "Starks_et_al_2022.txt",
    "10.1016/j.jsat.2010.06.007": "Reback_2010-nihms218162.txt",
    "10.1016/j.addbeh.2011.11.029": "Reback_2014.txt",
}


def load_rows(pooled_only=True):
    with open(READY, encoding="utf-8-sig") as f:
        rows = list(csv.DictReader(f))
    if pooled_only:
        rows = [r for r in rows if r["in_meta_analysis"].startswith("Yes")]
    return rows


def pdf_text(doi: str) -> tuple[str, str]:
    name = PDF_BY_DOI.get(doi)
    if not name:
        return "", "UNMATCHED"
    path = PDF_DIR / name
    if not path.exists():
        return "", name
    return path.read_text(errors="ignore"), name


def form_variants(val: str):
    """Generate search forms for a numeric CSV field."""
    if val is None or str(val).strip() == "":
        return []
    s = str(val).strip()
    out = {s}
    try:
        f = float(s)
        if f == int(f):
            out.add(str(int(f)))
            out.add(f"{int(f)}.0")
        else:
            # trim trailing zeros
            out.add(("%f" % f).rstrip("0").rstrip("."))
            out.add(str(f))
    except ValueError:
        pass
    return list(out)


def find_near(text: str, needles, window=80, max_hits=5):
    """Return (page_approx, snippet) hits where any needle appears."""
    # approximate pages by form-feed if present, else by 60-line chunks
    pages = text.split("\f") if "\f" in text else None
    hits = []
    if pages:
        for pi, page in enumerate(pages, 1):
            for n in needles:
                if not n:
                    continue
                for m in re.finditer(re.escape(n), page):
                    a = max(0, m.start() - window)
                    b = min(len(page), m.end() + window)
                    hits.append((pi, page[a:b].replace("\n", " | ")))
                    if len(hits) >= max_hits:
                        return hits
    else:
        lines = text.splitlines()
        chunk = 55
        for i in range(0, len(lines), chunk):
            page = "\n".join(lines[i : i + chunk])
            pi = i // chunk + 1
            for n in needles:
                if not n:
                    continue
                if n in page:
                    idx = page.index(n)
                    a = max(0, idx - window)
                    b = min(len(page), idx + len(n) + window)
                    hits.append((pi, page[a:b].replace("\n", " | ")))
                    if len(hits) >= max_hits:
                        return hits
    return hits


def dump_study(study_label: str):
    rows = [r for r in load_rows() if r["study_label"] == study_label]
    if not rows:
        # try mod_key
        rows = [r for r in load_rows(False) if study_label in r["study_label"] or study_label in r["mod_key"]]
    print(f"=== {study_label}: {len(rows)} rows ===")
    for r in rows:
        print(
            f"id={r['effect_id']} mod={r['mod_key']} tp={r['timepoint']} fu={r['fu_weeks']} "
            f"type={r['effect_type']} n={r['n_int']}/{r['n_ctrl']} "
            f"m={r['mean_int']}/{r['mean_ctrl']} sd={r['sd_se_int']}/{r['sd_se_ctrl']} se={r['sd_is_se']!r} "
            f"ev={r['event_int']}/{r['n_total_int']} vs {r['event_ctrl']}/{r['n_total_ctrl']} "
            f"rep={(r['reported_effect'] or '')[:60]!r} meas={(r['measure'] or '')[:40]!r}"
        )


if __name__ == "__main__":
    import sys

    dump_study(sys.argv[1] if len(sys.argv) > 1 else "Choi 2023")
