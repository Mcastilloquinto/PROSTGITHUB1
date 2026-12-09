"""One-off (17 Nov 2026): A3 - a country with no funded DC scheme compiles no DC tables and the
engine skips the DC stages (user decision). Also: the last literal age-group width.
Each replacement must match exactly once. Audit trail only."""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def patch(path, pairs):
    p = ROOT / path
    raw = p.read_bytes().decode("utf-8")
    crlf = "\r\n" in raw
    s = raw.replace("\r\n", "\n")
    for old, new in pairs:
        if s.count(old) != 1:
            sys.exit(f"{path}: expected exactly one match, found {s.count(old)}:\n{old[:100]}")
        s = s.replace(old, new)
    if crlf:
        s = s.replace("\n", "\r\n")
    p.write_bytes(s.encode("utf-8"))
    print("patched", path)


patch("run_model.do", [
    ("blocks/year_params_dc blocks/year_params_db ", "blocks/year_params_dc blocks/no_dc blocks/year_params_db "),
    ("	prost_rules_dc\n", "	// A country with no funded DC scheme (has_dc = 0) has no DC tables and skips the DC stages\n	if ${has_dc} == 1 prost_rules_dc\n"),
    ("		prost_year_params_dc              `yr'\n",
     "		if ${has_dc} == 1 prost_year_params_dc `yr'\n		if ${has_dc} == 0 prost_no_dc\n"),
    ("		prost_funded_dc                   `yr'\n", "		if ${has_dc} == 1 prost_funded_dc `yr'\n"),
])
patch("engine/blocks/threshold_indexation.do", [
    ("		// Update related pension amounts\n		prost_grow dc_minpen_base     ${grow_dc_minpen}\n",
     "		// Update related pension amounts (only when there is a funded DC scheme)\n		if ${has_dc} == 1 {\n		prost_grow dc_minpen_base     ${grow_dc_minpen}\n"),
    ("		prost_grow dc_covered_wage_min ${grow_dc_covered}\n", "		prost_grow dc_covered_wage_min ${grow_dc_covered}\n		}\n"),
])
patch("engine/sim/age_and_eligibility_gaps.do", [
    ("		replace age_grp = floor(age / 5) * 5	// 5-year grouping", "		replace age_grp = floor(age / ${age_group_width}) * ${age_group_width}	// Age grouping"),
])
patch("tools/engine_tables.py", [
    ("""    T.update(dc_tables(dc, fin.get(dc["id"], {}) if dc else {}, units, base_year))
    ucols = ["year", "wage_unit_name", "wage_unit_symbol", "wage_unit_value", "wage_unit_freq"]
    T["db_wage_units"] = (ucols, units.rows())
    T["dc_wage_units"] = (ucols, units.rows())
    out_dir.mkdir(parents=True, exist_ok=True)
""", """    # A country with no funded DC scheme has no DC tables at all: the engine skips the DC stages (has_dc = 0)
    if dc is not None:
        T.update(dc_tables(dc, fin.get(dc["id"], {}), units, base_year))
    ucols = ["year", "wage_unit_name", "wage_unit_symbol", "wage_unit_value", "wage_unit_freq"]
    T["db_wage_units"] = (ucols, units.rows())
    if dc is not None:
        T["dc_wage_units"] = (ucols, units.rows())
    out_dir.mkdir(parents=True, exist_ok=True)
    for stale in out_dir.glob("dc_*.csv"):
        stale.unlink()
"""),
    ("""    if dc is None:
        # No funded scheme: the neutral DC values move as they always did (they are not used by any result)
        g_dc = dict(covered=2, minpen=2, supp=2, maxpen=2, tiers=2, topup=1, payout=1)
""", """    if dc is None:
        # No funded scheme: the DC stages are skipped; these switches are never read
        g_dc = dict(covered=0, minpen=0, supp=0, maxpen=0, tiers=0, topup=1, payout=1)
"""),
    ("""    switches = [
""", """    switches = [
        ("has_dc", int(dc is not None), "num"),
"""),
])
patch("tests/test_compiled_vs_workbook.py", [
    ("""    p = ROOT / "build" / "params" / run / f"{table}.csv"
    with open(p, encoding="utf-8") as f:""", """    p = ROOT / "build" / "params" / run / f"{table}.csv"
    if not p.exists():          # a country with no funded DC scheme has no DC tables
        return []
    with open(p, encoding="utf-8") as f:"""),
    ('the spec has no DC scheme and the compiler writes neutral DC tables', 'the spec has no DC scheme and no DC table is compiled'),
])
print("done")
