"""Family settings of the Mexican survivor block, from table V.8 of the IMSS valuation.

    python tools/calibrate_survivor_settings_MEX.py "<path to va-siv-2022.pdf>"

Source: IMSS, "Valuacion Actuarial del Seguro de Invalidez y Vida al 31 de diciembre de 2022",
table V.8 "Numero de componentes familiares por cada persona asegurada o pensionada fallecida".
The table gives, for a deceased man and for a deceased woman, the expected number of family
members by type (widow(er), orphan, parent), sex and three-year age band of the family member.
The column totals are the expected number of each type per death.

The engine describes a family with a few numbers (docs/methodology.md, section 9):
  claim_rate            probability that a death leaves a spouse or children
  multi_survivor_share  share of those families that are a spouse WITH children
  children_per_family   children in such a family
  orphan_only_share     share that are children without a surviving parent
  parents_only_rate     probability that a death leaves dependent parents only
  student_share         share of the children paid to the student age
They are derived here as follows (the assumptions are marked):
  spouses per death  W = widows + widowers                      -> claim_rate = W           [orphan_only_share = 0: ASSUMED,
                                                                                             the table does not say which orphans have no parent]
  orphans per death  O                                          -> multi_survivor_share = O / (claim_rate x children_per_family)
  children_per_family = 2                                         [ASSUMED]
  parents per death  A                                          -> parents_only_rate = A / parents_per_family, parents_per_family = 1 [ASSUMED]
  student_share = orphans per year of age at 18-23 / orphans per year of age at 6-14
  Men and women are combined with the numbers of insured men and women (Cuadro 2 of the valuation),
  because the engine's settings are not by sex of the deceased.
Writes docs/mexico_survivor_calibration.md and prints the scenario lines.
"""
import re
import sys
from pathlib import Path

import fitz

ROOT = Path(__file__).resolve().parents[1]
INSURED = {"men": 12867661, "women": 8326863}      # Cuadro 2, total insured at 31 Dec 2022
COLS = ["widow_f", "widow_m", "orphan_m", "orphan_f", "parent_m", "parent_f"]


def read_table(pdf):
    doc = fitz.open(pdf)
    page = next(p for p in doc if "V.8" in p.get_text() and "fallecida" in p.get_text() and "Componente" in p.get_text())
    text = page.get_text()
    rows = {}
    tokens = text.split()
    i = 0
    while i < len(tokens):
        if re.fullmatch(r"\d+-\d+", tokens[i]):
            vals, j = [], i + 1
            while j < len(tokens) and len(vals) < 12 and re.fullmatch(r"\d\.\d+", tokens[j]):
                vals.append(float(tokens[j]))
                j += 1
            if len(vals) == 12:
                rows[tokens[i]] = vals
            i = j
        else:
            i += 1
    return rows


def main():
    rows = read_table(sys.argv[1])
    if len(rows) < 30:
        sys.exit(f"table V.8 not read completely ({len(rows)} age bands)")
    tot = {}
    for sex, off in (("men", 0), ("women", 6)):
        tot[sex] = {c: sum(v[off + k] for v in rows.values()) for k, c in enumerate(COLS)}

    def per_year(sex, lo, hi, cols):
        off = 0 if sex == "men" else 6
        s, years = 0.0, 0
        for band, v in rows.items():
            a, b = map(int, band.split("-"))
            if a >= lo and b <= hi:
                s += sum(v[off + COLS.index(c)] for c in cols)
                years += b - a + 1
        return s / years

    def mean_age(sex, cols):
        off = 0 if sex == "men" else 6
        num = den = 0.0
        for band, v in rows.items():
            a, b = map(int, band.split("-"))
            w = sum(v[off + COLS.index(c)] for c in cols)
            num += w * (a + b) / 2
            den += w
        return num / den if den else float("nan")

    res = {}
    for sex in ("men", "women"):
        t = tot[sex]
        res[sex] = dict(W=t["widow_f"] + t["widow_m"], O=t["orphan_m"] + t["orphan_f"], A=t["parent_m"] + t["parent_f"],
                        age_spouse=mean_age(sex, ["widow_f", "widow_m"]), age_parent=mean_age(sex, ["parent_m", "parent_f"]),
                        stud=per_year(sex, 18, 23, ["orphan_m", "orphan_f"]) / per_year(sex, 6, 14, ["orphan_m", "orphan_f"]))
    wm = INSURED["men"] / (INSURED["men"] + INSURED["women"])
    mix = {k: wm * res["men"][k] + (1 - wm) * res["women"][k] for k in res["men"]}
    nchild, nparent = 2, 1
    claim = mix["W"]
    multi = min(mix["O"] / (claim * nchild), 1)
    out = dict(claim_rate=round(claim, 4), multi_survivor_share=round(multi, 4), children_per_family=nchild, orphan_only_share=0,
               parents_only_rate=round(mix["A"] / nparent, 4), parents_per_family=nparent, student_share=round(mix["stud"], 2))
    # Deaths at 50 or older (user decision of 17 Nov 2026): no children under 16; parents are those aged 72 and over
    # in the table (a parent is taken to be at least 22 years older than the deceased)
    p72 = {sex: sum(v[off + 4] + v[off + 5] for b, v in rows.items() if int(b.split("-")[0]) >= 72) for sex, off in (("men", 0), ("women", 6))}
    older = round(wm * p72["men"] + (1 - wm) * p72["women"], 4)
    md = ["# Mexico: family settings of the survivor block", "",
          "Built by `tools/calibrate_survivor_settings_MEX.py` from table V.8 of the IMSS valuation of the Invalidity and Life",
          "Insurance at 31 December 2022 (`va-siv-2022.pdf`, page 56 of the document). Method and assumptions: see the script.", "",
          "| Per death of | spouses | orphans | parents | mean age of spouse | mean age of parent | students / children |", "|---|---|---|---|---|---|---|"]
    for sex in ("men", "women"):
        r = res[sex]
        md.append(f"| an insured {sex[:-2]}an | {r['W']:.4f} | {r['O']:.4f} | {r['A']:.4f} | {r['age_spouse']:.1f} | {r['age_parent']:.1f} | {r['stud']:.2f} |")
    md.append(f"| combined ({wm:.1%} men) | {mix['W']:.4f} | {mix['O']:.4f} | {mix['A']:.4f} | {mix['age_spouse']:.1f} | {mix['age_parent']:.1f} | {mix['stud']:.2f} |")
    md += ["", "Settings for `survivor_behaviour` of the Mexican scenario:", "", "```yaml"] + [f"  {k}: {v}" for k, v in out.items()] + ["```", "",
           "Deaths in service at 50 or older (`older_deaths`, decision of 17 Nov 2026): a spouse with the same probability, no",
           f"children under 16, and parents aged 72 and over only: {p72['men']:.4f} per deceased man, {p72['women']:.4f} per deceased woman,",
           f"{older} combined.", "",
           "```yaml", f"  older_deaths: {{from_age: 50, multi_survivor_share: 0, orphan_only_share: 0, parents_only_rate: {older}}}", "```", "",
           "Deaths of old-age pensioners (`pensioner_deaths`): not from this table. A spouse only, with probability 0.43 = DB",
           "widow(er) pensions that end in a year (about 53,900 of 1.11 million, by the mortality table) per death of a DB old-age",
           "pensioner (about 126,100), from the base-year stocks in the client's aggregated data",
           "(`MEX\\1 Input from client - aggregated data.xlsx`, sheet RAW); see `tools/one_off/survivors_pensioner_claim_rate.py`.", "",
           "Assumed, not from the table: two children in a family with children; one parent in a parents-only family; no",
           "children without a surviving parent (the table does not separate them); the age gap between the deceased and the",
           "spouse (the table has no age of the deceased)."]
    (ROOT / "docs" / "mexico_survivor_calibration.md").write_text("\n".join(md) + "\n", encoding="utf-8")
    print("\n".join(md[6:]))


if __name__ == "__main__":
    main()
