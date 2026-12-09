"""W-check (wage plan, user request of 19 Nov 2026): does an entrant at the median of their age stay at the median?

Run: scenarios/MEX/wage_tests/MEX_wcheck.yaml (the Mexican working baseline at 0.1%, person-year output, 45 years).
    python tools/one_off/wage_check_median_entrant.py
For the affiliates who joined in 2025-2026 aged 20-21 in lifetime deciles 5-6 (the middle of their age and sex), the
median of their own wage / the average wage of the year, by age, in the years they contribute; against
  (a) the base-year cross-section: median wage of contributors of that age and sex / average wage (the critique's
      measure: about 0.48 at 20 and 0.61 at 55 for Mexico), and
  (b) the projected cross-section in 2060: median wage of contributors of that age and sex / average wage.
Writes build/tests/wage_check_median_entrant.md.
"""
from pathlib import Path

import numpy as np
import pandas as pd

ROOT = Path(__file__).resolve().parents[2]
F = ROOT.parent / "Mexico" / "Outputs" / "wcheck" / "1_PROSTv2-MEX_wcheck-EXTENDED-OUTPUT.dta"
cols = ["id", "year", "age", "gender", "wage", "dens", "wage_decile_life", "new_affiliate_flag", "weight", "status"]
d = pd.read_stata(F, columns=cols, convert_categoricals=False)
d = d[(d.status != 99)]
work = d[(d.dens > 0) & d.wage.notna() & (d.wage > 0)].copy()
avg = work.groupby("year").apply(lambda g: np.average(g.wage, weights=g.weight))
work["rel"] = work.wage / work.year.map(avg)

ent = d[d.new_affiliate_flag.isin([2025, 2026]) & (d.year == d.new_affiliate_flag) & d.age.between(20, 21) & d.wage_decile_life.isin([5, 6])]
ids = set(ent.id)
path = work[work.id.isin(ids)]
base_year = int(d.year.min())
rows = []
for sex in (1, 2):
    for age in (20, 25, 30, 35, 40, 45, 50, 55):
        p = path[(path.gender == sex) & (path.age == age)]
        b = work[(work.year == base_year) & (work.gender == sex) & (work.age == age)]
        x = work[(work.year == 2060) & (work.gender == sex) & (work.age == age)]
        rows.append({"sex": sex, "age": age, "entrants followed (rows)": len(p),
                     "entrants' median wage / average": round(float(p.rel.median()), 3) if len(p) else np.nan,
                     f"base year {base_year}: median / average": round(float(b.rel.median()), 3) if len(b) else np.nan,
                     "2060: median / average": round(float(x.rel.median()), 3) if len(x) else np.nan})
t = pd.DataFrame(rows)
L = ["# W-check: the median entrant's own wage path (Mexico 0.1%, working baseline)", "",
     f"Entrants of 2025-2026 aged 20-21 in lifetime deciles 5-6: {len(ids)} persons in the sample.", "",
     "| Sex | Age | Rows | Entrants' median wage / average | Base-year median / average | 2060 median / average |",
     "|---|---:|---:|---:|---:|---:|"]
for _, r in t.iterrows():
    ent_col = "entrants' median wage / average"
    L.append(f"| {'men' if r.sex == 1 else 'women'} | {r.age} | {r['entrants followed (rows)']} | {r[ent_col]} | "
             f"{r[f'base year {base_year}: median / average']} | {r['2060: median / average']} |")
out = ROOT / "build" / "tests" / "wage_check_median_entrant.md"
out.write_text("\n".join(L) + "\n", encoding="utf-8")
print("\n".join(L))
