"""H1 (user decision of 19 Nov 2026): the Mexican employment target moves from the base-file rate to 0.453 over five
years. Run h1ramp (scenarios/MEX/survivor_tests/MEX_h1_ramp.yaml) against mexsurv3 (the same baseline without the
ramp), both 0.1%. Writes build/tests/h1_ramp.md.
    python tools/one_off/h1_ramp_report.py
"""
import re
from pathlib import Path

import pandas as pd

ROOT = Path(__file__).resolve().parents[2]
W = ROOT.parent / "Mexico" / "Outputs"
RUNS = {"no ramp (mexsurv3)": (W / "mexsurv3", "MEX_surv2_on", ROOT / "build/stage/mexsurv3/work/MEX_surv2_on/run.log"),
        "ramp over 5 years (h1ramp)": (W / "h1ramp", "MEX_h1_ramp", ROOT / "build/stage/h1ramp/work/MEX_h1_ramp/run.log")}
YEARS = (2025, 2026, 2027, 2028, 2029, 2030, 2040, 2050)


def stats(folder, name, log):
    out = {}
    txt = log.read_text(encoding="utf-8", errors="replace")
    ach = re.findall(r"Year-average employment rate: target=\s*([\d.]+)%\s+achieved=\s*([\d.]+)%", txt)
    for y, (tg, ac) in zip(range(2025, 2025 + len(ach)), ach):
        out[("target %", y)] = float(tg)
        out[("achieved %", y)] = float(ac)
    cov = re.findall(r"Survivors `?\d*`?.*?(\d{4}): deaths of DB members =\s*([\d,]+) \| contributing this year =\s*([\d,]+) \| within the conservation of rights =\s*([\d,]+)", txt)
    for y, dead, con, keep in cov:
        out[("Ley 73 deaths covered", int(y))] = int(keep.replace(",", ""))
    parts = []
    for ch in pd.read_csv(folder / f"1_PROSTv2-{name}-Inyear-Affiliate-Reporting-Breakdowns.csv", usecols=["year", "age", "gender", "wage_decile", "dens", "num_affiliates", "num_contributors"],
                          chunksize=2_000_000, low_memory=False, dtype=str):
        ch = ch[(ch.wage_decile == "Total") & (ch.dens == "Total") & (ch.gender == "Total") & (ch.age != "Total")]
        parts.append(ch)
    a = pd.concat(parts)
    for c in ("year", "age", "num_affiliates", "num_contributors"):
        a[c] = pd.to_numeric(a[c], errors="coerce")
    for y in YEARS:
        x = a[(a.year == y) & (a.age >= 60)]
        out[("share contributing, 60+ %", y)] = 100 * x.num_contributors.sum() / x.num_affiliates.sum()
    f = pd.read_csv(folder / f"1_PROSTv2-{name}-Financing.csv").set_index("year")
    for y in YEARS:
        out[("contributors (m)", y)] = f.at[y, "contributors"] / 1e6
        out[("spending / wage bill %", y)] = 100 * f.at[y, "spending"] / f.at[y, "wage_bill"]
        out[("survivor pensions (m)", y)] = f.at[y, "n_survivor"] / 1e6
    return out


res = {k: stats(*v) for k, v in RUNS.items()}
items = ["target %", "achieved %", "share contributing, 60+ %", "contributors (m)", "survivor pensions (m)", "spending / wage bill %"]
L = ["# H1: employment target ramped over five years (Mexico 0.1%)", ""]
for it in items:
    L += [f"## {it}", "", "| Run | " + " | ".join(str(y) for y in YEARS) + " |", "|---|" + "---:|" * len(YEARS)]
    for k, r in res.items():
        L.append(f"| {k} | " + " | ".join(f"{r.get((it, y), float('nan')):.2f}" for y in YEARS) + " |")
    L.append("")
out = ROOT / "build" / "tests" / "h1_ramp.md"
out.write_text("\n".join(L) + "\n", encoding="utf-8")
print("\n".join(L))
