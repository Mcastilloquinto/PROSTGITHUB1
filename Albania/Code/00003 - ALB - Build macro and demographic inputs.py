"""WORLD BANK PROSTv2 PENSION ANALYSIS

Title:   Macro-economic and demographic inputs for Albania (step C12 of the Albanian plan)
Country: Albania          Base year: 2022          Date: November 2026

Sources (user decisions of 18 Nov 2026): the default files of Generic/Input/Defaults wherever they
cover the series; the PROST 15 baseline of 1 March 2025 for what the defaults do not hold and for
the population, mortality and life expectancy (census 2023 base, in place of the default UN series);
years beyond are extrapolated.

  Series                 2019-2021            2022-2023            2024 onwards
  population             -                    PROST 15 (census)    PROST 15 to 2080; then extrapolated
                                                                    to 2101 (see below)
  mortality              -                    PROST 15 (input workbook, sheet MortalityRates, to 2100)
  life expectancy        -                    PROST 15 (Full_LE_M/F) to 2080; then extrapolated (below)
  inflation              wage_growth/cpi      PROST 15             PROST 15 to 2080; then held (AN10)
  real GDP growth, GDP   gdp (IMF WEO)        gdp                  gdp to 2031; then PROST 15 growth
                                                                    to 2080; then the 2080 growth held
  real wage growth       SII average wage     PROST 15             PROST 15 to 2080; then held
                         and inflation                             (decision AN7: to be revisited)

  Life expectancy 2081-2100: the 2080 value of each age and sex times the ratio of the life expectancy
  computed from the PROST 15 mortality rates of the year to the one computed from the rates of 2080.
  Population 2081-2101: the PROST 15 projection ends in 2080. For each age and sex, the 2080 value is
  multiplied by the ratio of the default (UN) projection of the year to its value of 2080, so the
  later years follow the UN change by age from the census-based level.
  Mortality and life expectancy are those of PROST 15 too (user decision AN18), so the population and
  the deaths of the model rest on the same assumptions.
  Nominal GDP after 2031: previous year x (1 + real growth) x (1 + inflation).

What is written (layouts of the Mozambican files, which the engine reads)
  Inputs/Defaults/population/population_ALB.csv            thousands, age 0-100, sex, 2022-2101
  Inputs/Defaults/mortality/mortality_ALB.csv              probability of dying, 2022-2100
  Inputs/Defaults/life-expectancy/life_expectancy_ALB.csv  years, 2022-2100
  Inputs/macro_assumptions_ALB.csv                         percent a year; GDP in ALL billion, 2019-2100
  Outputs/ALB_macro_demographic_checks.csv                 totals and comparisons with PROST 15

Nothing here is a pension rule. Fertility and migration are not written: the engine reads the
population projection, in which they are already included.

A workbook that is open in Excel is read with shared access.
"""
import csv
import glob
import io
import os

import openpyxl
import pandas as pd

ROOT = r"C:\Users\Duncan\OneDrive\World Bank\Albania"
DEFAULTS = r"C:\Users\Duncan\OneDrive\World Bank\Generic\Input\Defaults"
PROST_DIR = os.path.join(ROOT, "Docs", "PROST_baseline_2022")
DATA_DIR = os.path.join(ROOT, "Data", "2022")
IN_DIR = os.path.join(ROOT, "Inputs")
OUT_DIR = os.path.join(ROOT, "Outputs")

ISO3, COUNTRY = "ALB", "Albania"
BASE_YEAR = 2022
HISTORY_YEARS = [2019, 2020, 2021]          # macro years before the base year
LAST_MACRO_YEAR = 2100
PROST_LAST_YEAR = 2080                      # last year of the PROST 15 baseline
AGES = list(range(0, 101))
SEXES = ["male", "female"]

checks = []


def check(item, value, note=""):
    checks.append([item, value, note])


def open_workbook(path):
    """Load a workbook; if another program holds it open, read it with shared access."""
    try:
        with open(path, "rb") as f:
            data = f.read()
    except PermissionError:
        import win32con
        import win32file
        handle = win32file.CreateFile(
            path, win32con.GENERIC_READ,
            win32con.FILE_SHARE_READ | win32con.FILE_SHARE_WRITE | win32con.FILE_SHARE_DELETE,
            None, win32con.OPEN_EXISTING, 0, None)
        try:
            size = win32file.GetFileSize(handle)
            _, data = win32file.ReadFile(handle, size)
        finally:
            handle.Close()
    return openpyxl.load_workbook(io.BytesIO(data), data_only=True)


def num(value):
    if value is None or (isinstance(value, str) and value.strip() in ("", "-")):
        return None
    return float(value)


def find_row(ws, label, column=1):
    for r in range(1, ws.max_row + 1):
        v = ws.cell(r, column).value
        if isinstance(v, str) and v.strip() == label:
            return r
    raise ValueError(f"'{label}' not found in sheet {ws.title}")


def year_columns(ws, header_row, first_col, last_col):
    cols = {}
    for c in range(first_col, last_col + 1):
        v = ws.cell(header_row, c).value
        if v is not None and str(v).strip().isdigit():
            cols.setdefault(int(str(v).strip()), c)
    return cols


def wide_table(path):
    """Read a default file (age, sex, y<year> columns) as {sex: DataFrame indexed by age, columns = years}."""
    d = pd.read_csv(path)
    d["sex"] = d["sex"].str.lower()
    ycols = [c for c in d.columns if c.startswith("y") and c[1:].isdigit()]
    out = {}
    for s in SEXES:
        t = d[d.sex == s].set_index("age")[ycols]
        t.columns = [int(c[1:]) for c in ycols]
        t = t.reindex(AGES)
        if t.isna().any().any():
            raise ValueError(f"{path}: empty cells for {s}")
        out[s] = t
    return out


def life_expectancy_from_rates(q):
    """Period life expectancy at each age from probabilities of dying (half a year lived in the year of death;
    people alive at 100 live 1 / q(100) x 0.5 more years at least, here half a year)."""
    ex = {}
    for a in AGES:
        alive, lived = 1.0, 0.0
        for b in range(a, 101):
            qb = min(max(q[b], 0.0), 1.0) if b < 100 else 1.0
            lived += alive * (1 - qb) + alive * qb * 0.5
            alive *= 1 - qb
        ex[a] = lived
    return ex


def write_csv(path, head, rows):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(head)
        w.writerows(rows)


def main():
    # ------------------------------------------------------------------ population (thousands)
    # PROST 15 (census 2023 base) to 2080; afterwards the 2080 value moved by the default (UN) projection
    un = wide_table(os.path.join(DEFAULTS, "population", f"population_{ISO3}.csv"))
    wb_out = open_workbook(glob.glob(os.path.join(PROST_DIR, "Output_Prost15*.xlsx"))[0])
    pop = {}
    for s, sheet in (("male", "PP_M"), ("female", "PP_F")):
        ws = wb_out[sheet]
        ycols = year_columns(ws, 5, 2, ws.max_column)
        if min(ycols) != BASE_YEAR or max(ycols) != PROST_LAST_YEAR:
            raise ValueError(f"{sheet}: years {min(ycols)}-{max(ycols)}, expected {BASE_YEAR}-{PROST_LAST_YEAR}")
        if [ws.cell(6 + a, 1).value for a in AGES] != AGES:
            raise ValueError(f"{sheet}: ages 0-100 expected in rows 6-106")
        t = pd.DataFrame({y: [num(ws.cell(6 + a, c).value) for a in AGES] for y, c in sorted(ycols.items())}, index=AGES)
        if t.isna().any().any():
            raise ValueError(f"{sheet}: empty cells")
        for y in range(PROST_LAST_YEAR + 1, max(un[s].columns) + 1):
            base = un[s][PROST_LAST_YEAR]
            ratio = (un[s][y] / base).where(base > 0, 1.0)
            t[y] = t[PROST_LAST_YEAR] * ratio
        pop[s] = t
    pop_years = list(pop["male"].columns)
    write_csv(os.path.join(IN_DIR, "Defaults", "population", f"population_{ISO3}.csv"),
              ["iso3", "location", "variable", "age", "sex"] + [f"y{y}" for y in pop_years],
              [[ISO3, COUNTRY, "population", a, s] + [repr(float(pop[s].at[a, y])) for y in pop_years]
               for s in SEXES for a in AGES])
    check("Population file: years", f"{pop_years[0]}-{pop_years[-1]}", f"PROST 15 (census 2023 base) to {PROST_LAST_YEAR}, then moved by the default (UN) projection")

    def total(y, lo=0, hi=100):
        return sum(float(pop[s].loc[lo:hi, y].sum()) for s in SEXES)

    for y in (2022, 2024, 2050, 2080, 2100):
        check(f"Population {y} (thousand)", round(total(y), 1), "PROST 15 census base")
        check(f"Population 65+ per 100 aged 15-64, {y}", round(100 * total(y, 65, 100) / total(y, 15, 64), 1), "")

    # ------------------------------------------------------------------ mortality (probability of dying): PROST 15
    wb_in = open_workbook(glob.glob(os.path.join(PROST_DIR, "I_Prost15*.xlsx"))[0])
    mr = wb_in["MortalityRates"]
    head = [mr.cell(1, c).value for c in range(1, mr.max_column + 1)]
    if [mr.cell(2 + a, 2).value for a in AGES] != AGES:
        raise ValueError("MortalityRates: ages 0-100 expected in rows 2-102")
    qx = {}
    for s, tag in (("male", "qxm"), ("female", "qxf")):
        cols = {int(h[3:]): c + 1 for c, h in enumerate(head) if isinstance(h, str) and h.startswith(tag) and h[3:].isdigit()}
        qx[s] = pd.DataFrame({y: [num(mr.cell(2 + a, c).value) for a in AGES] for y, c in sorted(cols.items())}, index=AGES)
        if qx[s].isna().any().any():
            raise ValueError(f"MortalityRates {tag}: empty cells")
    q_years = list(qx["male"].columns)
    if q_years[0] != BASE_YEAR:
        raise ValueError(f"MortalityRates starts in {q_years[0]}, expected {BASE_YEAR}")
    bad = sum(int(((qx[s] < 0) | (qx[s] > 1)).sum().sum()) for s in SEXES)
    check("Mortality file: years", f"{q_years[0]}-{q_years[-1]}", "PROST 15, sheet MortalityRates")
    check("Mortality rates outside 0-1", bad, "expected 0")
    write_csv(os.path.join(IN_DIR, "Defaults", "mortality", f"mortality_{ISO3}.csv"),
              ["iso3", "location", "variable", "age", "sex"] + [f"y{y}" for y in q_years],
              [[ISO3, COUNTRY, "mortality", a, s] + [repr(float(qx[s].at[a, y])) for y in q_years]
               for s in SEXES for a in AGES])
    un_q = wide_table(os.path.join(DEFAULTS, "mortality", f"mortality_{ISO3}.csv"))

    # ------------------------------------------------------------------ life expectancy (years): PROST 15
    le = {}
    for s, sheet in (("male", "Full_LE_M"), ("female", "Full_LE_F")):
        ws = wb_out[sheet]
        ycols = year_columns(ws, 5, 2, ws.max_column)
        if [ws.cell(6 + a, 1).value for a in AGES] != AGES:
            raise ValueError(f"{sheet}: ages 0-100 expected in rows 6-106")
        t = pd.DataFrame({y: [num(ws.cell(6 + a, c).value) for a in AGES] for y, c in sorted(ycols.items())}, index=AGES)
        if t.isna().any().any():
            raise ValueError(f"{sheet}: empty cells")
        ref = life_expectancy_from_rates(qx[s][PROST_LAST_YEAR])
        gap = max(abs(ref[a] - float(t.at[a, PROST_LAST_YEAR])) for a in range(0, 91))
        check(f"Life expectancy {PROST_LAST_YEAR}, {s}: largest gap between PROST 15 and its mortality rates, "
              "ages 0-90 (years)", round(gap, 2), "the ratio method keeps the PROST 15 level")
        for y in range(PROST_LAST_YEAR + 1, q_years[-1] + 1):
            cur = life_expectancy_from_rates(qx[s][y])
            t[y] = [float(t.at[a, PROST_LAST_YEAR]) * cur[a] / ref[a] for a in AGES]
        le[s] = t
    le_years = list(le["male"].columns)
    write_csv(os.path.join(IN_DIR, "Defaults", "life-expectancy", f"life_expectancy_{ISO3}.csv"),
              ["iso3", "country", "age", "gender", "sex"] + [f"y{y}" for y in le_years] + ["variant", "variable"],
              [[ISO3, COUNTRY, a, g, s.capitalize()] + [repr(round(float(le[s].at[a, y]), 6)) for y in le_years]
               + ["Medium", "life expectancy"] for a in AGES for g, s in ((1, "male"), (2, "female"))])
    un_le = wide_table(os.path.join(DEFAULTS, "life-expectancy", f"life_expectancy_{ISO3}.csv"))
    for s in SEXES:
        for a in (0, 65):
            check(f"Life expectancy at {a}, {s}, 2022 / 2050 / 2080 / 2100",
                  " / ".join(f"{float(le[s].at[a, y]):.1f}" for y in (2022, 2050, 2080, 2100)),
                  "default (UN) 2050 / 2080 / 2100: " + " / ".join(f"{float(un_le[s].at[a, y]):.1f}" for y in (2050, 2080, 2100)))
        check(f"Probability of dying at 70, {s}, 2050: PROST 15 / default (UN)",
              f"{float(qx[s].at[70, 2050]):.4f} / {float(un_q[s].at[70, 2050]):.4f}", "")

    # ------------------------------------------------------------------ PROST 15: wage growth, GDP growth, comparisons
    g = wb_in["General"]
    hdr = find_row(g, "Macroeconomic History and Trends")
    mcols = year_columns(g, hdr, 3, g.max_column)
    r_gdp = find_row(g, "Option 1: Real GDP Growth")
    r_wage = find_row(g, "Productivity Growth of Minimum Wage Worker")
    r_cpi = find_row(g, "Inflation Rate")
    prost_wage = {y: 100 * num(g.cell(r_wage, c).value) for y, c in mcols.items()}
    prost_gdp = {y: 100 * num(g.cell(r_gdp, c).value) for y, c in mcols.items()}
    prost_cpi = {y: 100 * num(g.cell(r_cpi, c).value) for y, c in mcols.items()}
    if max(prost_wage) != PROST_LAST_YEAR:
        raise ValueError("PROST 15 macro series do not end in the expected year")

    for y in (2024, 2050, 2080, 2100):
        un_total = sum(float(un[s][y].sum()) for s in SEXES)
        check(f"Population {y}: default (UN) projection against the file (thousand)",
              f"{un_total:.0f} / {total(y):.0f}", f"UN is {100 * (un_total / total(y) - 1):+.0f}%")

    # ------------------------------------------------------------------ macro assumptions
    cpi_file = pd.read_csv(os.path.join(DEFAULTS, "wage_growth", f"cpi_{ISO3}.csv"))
    cpi = {int(r.year): float(r.wage_growth) for r in cpi_file.itertuples() if pd.notna(r.wage_growth)}
    default_cpi = dict(cpi)
    # Inflation from the base year: PROST 15 to 2080, then its 2080 value held (user decision AN10);
    # the years before the base year keep the default (observed) series
    for y in range(BASE_YEAR, LAST_MACRO_YEAR + 1):
        cpi[y] = prost_cpi[min(y, PROST_LAST_YEAR)]
    gdp_file = pd.read_csv(os.path.join(DEFAULTS, "gdp", f"gdp_{ISO3}.csv"))
    weo_gdp = {int(r.year): float(r.gdp_lcu_billions) for r in gdp_file.itertuples() if pd.notna(r.gdp_lcu_billions)}
    weo_growth = {int(r.year): float(r.gdp_real_growth) for r in gdp_file.itertuples() if pd.notna(r.gdp_real_growth)}
    last_weo = max(weo_gdp)

    act = open_workbook(os.path.join(DATA_DIR, "Aggregate Data_active participants_22.05.2023.xlsx"))["Cont_total"]
    wage_cols = {int(act.cell(4, c).value): c for c in range(13, 18)}          # block "average wage", 2018-2022
    r_tot = find_row(act, "Total of contributors", 2) + 2                      # the SII line of the block
    if act.cell(r_tot, 12).value != "SII":
        raise ValueError("SII average wage line not found in Cont_total")
    sii_wage = {y: num(act.cell(r_tot, c).value) for y, c in wage_cols.items()}

    rows, level = [], None
    for y in HISTORY_YEARS + list(range(BASE_YEAR, LAST_MACRO_YEAR + 1)):
        if y not in cpi:
            raise ValueError(f"no inflation for {y}")
        if y < BASE_YEAR:
            real_wage = 100 * ((sii_wage[y] / sii_wage[y - 1]) / (1 + cpi[y] / 100) - 1)
        else:
            real_wage = prost_wage[min(y, PROST_LAST_YEAR)]
        if y <= last_weo:
            growth, level = weo_growth[y], weo_gdp[y]
        else:
            growth = prost_gdp[min(y, PROST_LAST_YEAR)]
            level = level * (1 + growth / 100) * (1 + cpi[y] / 100)
        rows.append([ISO3, y, repr(round(cpi[y], 6)), repr(round(real_wage, 6)), repr(round(growth, 6)),
                     repr(round(level, 6)), 0])
    write_csv(os.path.join(IN_DIR, f"macro_assumptions_{ISO3}.csv"),
              ["iso3", "year", "cpi", "real_wage_growth", "gdp_real_growth", "gdp_lcu_billions", "anchor"], rows)
    by_year = {r[1]: r for r in rows}
    check("Macro file: years", f"{rows[0][1]}-{rows[-1][1]}",
          f"GDP: IMF WEO to {last_weo}; wage growth: PROST 15 to {PROST_LAST_YEAR}")
    for y in (2019, 2021, 2022, 2023, 2024, 2030, 2040, 2080, 2100):
        r = by_year[y]
        check(f"Macro {y}: inflation / real wage growth / real GDP growth (%)",
              f"{float(r[2]):.2f} / {float(r[3]):.2f} / {float(r[4]):.2f}",
              f"PROST 15: {prost_cpi[y]:.2f} / {prost_wage[y]:.2f} / {prost_gdp[y]:.2f}" if y in prost_cpi else "")
    for y in (2022, 2023, 2030, 2080):
        check(f"Inflation {y}: PROST 15 (used) / default", f"{cpi[y]:.2f} / {default_cpi[y]:.2f}", "")
    for y in (2022, 2031, 2080, 2100):
        check(f"GDP {y} (ALL billion, current prices)", round(float(by_year[y][5])), "")
    check("2022 actual: nominal growth of the SII average contributory wage (%)",
          round(100 * (sii_wage[2022] / sii_wage[2021] - 1), 1),
          f"file: {(1 + cpi[2022] / 100) * (1 + prost_wage[2022] / 100) * 100 - 100:.1f}; only growth after the base year is used")

    # ------------------------------------------------------------------ migration: check only
    mig = open_workbook(os.path.join(DATA_DIR, "Migracioni.xlsx")).worksheets[0]
    instat = {int(mig.cell(r, 2).value): num(mig.cell(r, 5).value) for r in range(8, 13)}
    check("Net migration 2018-2022, INSTAT, yearly average", round(sum(instat.values()) / len(instat)), "")
    check("Population change 2022 to 2023 in the file (thousand)", round(total(2023) - total(2022), 1),
          "INSTAT net migration 2022: -32.5")

    write_csv(os.path.join(OUT_DIR, "ALB_macro_demographic_checks.csv"), ["item", "value", "note"], checks)
    for c in checks:
        print(f"{c[0][:98]:<98} {c[1]!s:>28}  {c[2]}")


if __name__ == "__main__":
    main()
