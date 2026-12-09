"""Convert the old pair of files (wage growth; GDP) into one macro-assumptions file.

    python tools/make_macro_file.py <ISO3> <wage_growth.csv> <gdp.csv or -> <out.csv>

Input : wage growth file with columns year, wage_growth, cpi [, anchor] (percent a year);
        optional GDP file with columns year, gdp_lcu_billions.
Output: iso3, year, cpi, real_wage_growth, gdp_real_growth, gdp_lcu_billions, anchor, where
          real_wage_growth = 100 * ((1 + wage_growth/100) / (1 + cpi/100) - 1)
        so that the engine's compounding, (1 + cpi)(1 + real) - 1, gives the nominal wage growth of
        the old file back, and
          gdp_real_growth  = 100 * (GDP_t / GDP_{t-1} / (1 + cpi_t/100) - 1)
        for the years that have a GDP level and one the year before.
Note: with the old files the engine took real wage growth as wage_growth - cpi. The compounded
rate is slightly smaller, so rules indexed on real wage growth give slightly different results.
"""
import csv
import sys


def read(path):
    with open(path, encoding="utf-8-sig") as f:
        return list(csv.DictReader(f))


def main():
    iso, wg_path, gdp_path, out_path = sys.argv[1:5]
    gdp = {}
    if gdp_path != "-":
        for r in read(gdp_path):
            if (r.get("gdp_lcu_billions") or "").strip():
                gdp[int(float(r["year"]))] = float(r["gdp_lcu_billions"])
    rows = read(wg_path)
    with open(out_path, "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["iso3", "year", "cpi", "real_wage_growth", "gdp_real_growth", "gdp_lcu_billions", "anchor"])
        for r in rows:
            y, cpi, wg = int(float(r["year"])), float(r["cpi"]), float(r["wage_growth"])
            real = 100 * ((1 + wg / 100) / (1 + cpi / 100) - 1)
            g = ""
            if y in gdp and y - 1 in gdp:
                g = repr(100 * (gdp[y] / gdp[y - 1] / (1 + cpi / 100) - 1))
            w.writerow([iso, y, repr(cpi), repr(real), g, repr(gdp[y]) if y in gdp else "", (r.get("anchor") or "0").strip() or "0"])
    print(f"{out_path}: {len(rows)} years; GDP levels for {len(gdp)} years")


if __name__ == "__main__":
    main()
