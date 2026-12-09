"""Migration test: the engine tables compiled from the YAML specs must carry exactly the
values of the Excel workbooks the legacy engine read (frozen 16 Nov 2026).

    python tests/test_compiled_vs_workbook.py

Every numeric cell of every workbook sheet the legacy engine read is looked up in the
compiled table (same year and bracket; if the compiled table has no row for that year,
the last earlier row, which is what the engine's carry-forward uses) and must be equal
as a double. Differences that are deliberate are listed in EXPECTED with the reason; any
other difference fails the test. Exit code 0 = pass.
"""
import csv
import sys
from pathlib import Path

import openpyxl

ROOT = Path(__file__).resolve().parents[1]
INP = ROOT.parent / "Mozambique" / "Inputs"
SHEETS = {
    "db": ["policy", "accrual", "min_pension", "max_pension", "indexation", "survivor", "job_categories", "wage_units"],
    "dc": ["policy", "min_pension", "max_pension", "contributions", "employer", "employee", "self_employed", "government_subsidy", "performance", "wage_units"],
}
# The Phase-1 golden scenarios, archived on 19 Nov 2026 when the goldens were re-based on the working baselines
RUNS = {"MOZ": "MOZ_migration", "MEX": "MEX_migration"}
SCENARIOS = {"MOZ_migration": "tests/golden/archive/phase1/MOZ_migration.yaml", "MEX_migration": "tests/golden/archive/phase1/MEX_migration.yaml"}


def compile_goldens():
    """The test compiles the golden scenarios itself, so it does not depend on what is left in build/."""
    import subprocess
    for name, scen in SCENARIOS.items():
        r = subprocess.run([sys.executable, str(ROOT / "tools" / "prost_rules.py"), "compile", str(ROOT / scen)], capture_output=True, text=True)
        if r.returncode != 0:
            sys.exit(f"{scen} does not compile:\n{r.stdout[-600:]}{r.stderr[-600:]}")
# The workbook the specs were migrated from, where the file in Mozambique/Inputs has changed since.
# db_parameters_MOZ.xlsx was edited on 16 Nov 2026 after the migration (retirement age 65 from 2024,
# job categories from 2025); the copy below is the frozen one (SHA-256 in tests/golden/MANIFEST.md).
FROZEN = {("db", "MOZ"): "db_parameters_MOZ_before_20261116.xlsx"}

# (country, table, column) -> reason. "*" matches any column.
EXPECTED = {
    ("MOZ", "dc_*", "*"): "Mozambique has no DC plan: the spec has no DC scheme and no DC table is compiled (the legacy run read the Mexican DC workbook with zero rates)",
    ("MOZ", "db_policy", "covered_wage_ceiling"): "no ceiling: blank instead of 999,999 minimum wages",
    ("MOZ", "db_accrual", "ref_wage_upper"): "top wage band: 1e15 instead of 999,999 minimum wages",
    ("*", "db_accrual", "accrual_rate"): "reported-only column (not used by the formula): recomputed as base rate / minimum service, which can differ in the 16th digit; the engine stores it in single precision",
    ("MOZ", "db_wage_units", "*"): "the unit table is rebuilt (currency row added)",
    ("MEX", "db_wage_units", "wage_unit_value"): "UMA 2025 and 2026 differ between the two legacy workbooks; the DB sheets only use UMA of 2024",
    ("*", "db_max_pension", "maxpen_age_threshold"): "no maximum pension: threshold written as 0 (scale is 0, cap is blank)",
    ("*", "db_max_pension", "maxpen_yos_threshold"): "no maximum pension: threshold written as 0 (scale is 0, cap is blank)",
    ("*", "dc_max_pension", "maxpen_age_threshold"): "no maximum pension: threshold written as 0 (scale is 0, cap is blank)",
    ("*", "dc_max_pension", "maxpen_yos_threshold"): "no maximum pension: threshold written as 0 (scale is 0, cap is blank)",
    ("MEX", "dc_employee", "*"): "no employee wage bands in the spec: default single band with rate 0 (the workbook also has one band with rate 0)",
    ("MEX", "dc_self_employed", "*"): "no self-employed wage bands in the spec: default single band with rate 0",
    ("MEX", "dc_performance", "year"): "single row dated at the base year instead of 2020 (carried forward either way)",
}


def expected(country, table, col):
    for (c, t, k), why in EXPECTED.items():
        if c in ("*", country) and (t == table or (t.endswith("*") and table.startswith(t[:-1]))) and k in ("*", col):
            return why
    return None


def num(x):
    if x is None or x == "" or x == ".":
        return None
    try:
        return float(x)
    except (TypeError, ValueError):
        return x


def legacy_rows(book, sheet):
    wb = openpyxl.load_workbook(book, data_only=True, read_only=True)
    if sheet not in wb.sheetnames:
        return None
    rows = [r for r in wb[sheet].iter_rows(values_only=True) if any(c is not None for c in r)]
    hdr, seen = [], set()
    for h in rows[0]:
        hdr.append(h if h not in seen else None)      # a repeated header is ignored (the engine never read it)
        seen.add(h)
    return [{h: v for h, v in zip(hdr, r) if h is not None} for r in rows[1:]]


def compiled_rows(run, table):
    p = ROOT / "build" / "params" / run / f"{table}.csv"
    if not p.exists():          # a country with no funded DC scheme has no DC tables
        return []
    with open(p, encoding="utf-8") as f:
        return list(csv.DictReader(f))


def key_of(r):
    return tuple(num(r.get(k)) for k in ("bracket", "job_cat", "wage_unit_symbol") if k in r)


def main():
    compile_goldens()
    fails, notes = [], {}
    checked = 0
    for country, run in RUNS.items():
        for kind, sheets in SHEETS.items():
            for sheet in sheets:
                leg = legacy_rows(INP / FROZEN.get((kind, country), f"{kind}_parameters_{country}.xlsx"), sheet)
                if leg is None:
                    continue
                table = f"{kind}_{sheet}"
                comp = compiled_rows(run, table)
                for lr in leg:
                    year = num(lr.get("year"))
                    cands = [c for c in comp if key_of(c) == key_of(lr) and ("year" not in c or year is None or num(c["year"]) <= year)]
                    cr = max(cands, key=lambda c: num(c.get("year")) or 0) if cands else None
                    if cr is None:      # legacy row dated before the first compiled row: the engine uses the first row
                        same = [c for c in comp if key_of(c) == key_of(lr)]
                        cr = min(same, key=lambda c: num(c.get("year")) or 0) if same else None
                    for col, v in lr.items():
                        if col in ("wage_unit_name", "job_cat_label", "observed") or col.endswith("_unit") or col.endswith("_symbol") or col in ("frequency", "fees_frequency", "wage_unit_freq"):
                            continue
                        why = expected(country, table, col)
                        if cr is None or col not in cr:
                            if why:
                                notes[(country, table, why)] = notes.get((country, table, why), 0) + 1
                            else:
                                fails.append(f"{country} {table} year={year} {col}: no compiled value (legacy {v!r})")
                            continue
                        a, b = num(v), num(cr[col])
                        if col == "year":
                            b = a if b is not None and b <= a else b
                        checked += 1
                        if a != b:
                            if why:
                                notes[(country, table, why)] = notes.get((country, table, why), 0) + 1
                            else:
                                fails.append(f"{country} {table} year={year} key={key_of(lr)} {col}: workbook {a!r} != compiled {b!r}")
    print(f"cells compared: {checked}")
    print(f"deliberate differences: {sum(notes.values())} cells in {len(notes)} groups")
    for (c, t, why), n in sorted(notes.items()):
        print(f"  {c} {t}: {n} cells - {why}")
    if fails:
        print(f"FAIL: {len(fails)} unexpected differences")
        for x in fails[:40]:
            print("  " + x)
        return 1
    print("PASS: every other value is identical")
    return 0


if __name__ == "__main__":
    sys.exit(main())
