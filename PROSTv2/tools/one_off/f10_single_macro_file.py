"""One-off (17 Nov 2026): F10 - the single macro-assumptions file is the only form (user decision).
Removes the two-file form (wage_growth_file, gdp_file, real_gdp_growth_after_last_year) from the
engine, the compiler and the schema. Results change where a rule uses real wage growth (Mexico):
real wage growth is now the compounded rate, not wage growth - cpi. Audit trail only."""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def edit(path, fn):
    p = ROOT / path
    raw = p.read_bytes().decode("utf-8")
    crlf = "\r\n" in raw
    s = fn(raw.replace("\r\n", "\n"))
    if crlf:
        s = s.replace("\n", "\r\n")
    p.write_bytes(s.encode("utf-8"))
    print("patched", path)


def between(s, start, end, new, what):
    if s.count(start) != 1:
        sys.exit(f"{what}: start marker found {s.count(start)} times: {start!r}")
    a = s.find(start)
    b = s.find(end, a)
    if b < 0:
        sys.exit(f"{what}: end marker not found: {end!r}")
    return s[:a] + new + s[b + len(end):]


def one(s, old, new, what):
    if s.count(old) != 1:
        sys.exit(f"{what}: expected one match, found {s.count(old)}: {old!r}")
    return s.replace(old, new)


def wage_growth(s):
    s = between(s, '	if "${macro_data}" == "" {\n', "	else {\n", "", "wage_growth.do")
    s = one(s, "	}\n	rename year year_merge\n", "	rename year year_merge\n", "wage_growth.do")
    return one(s, "* Inputs  : macro_data (one file of macro assumptions) or, if it is empty, wage_grow_data\n",
               "* Inputs  : macro_data (the file of macro assumptions)\n", "wage_growth.do")


def indexation(s):
    s = between(s, '	if "${macro_data}" == "" {\n', "	else {\n", "", "indexation_series.do")
    s = one(s, """		// Macro file: real wage growth is the input rate (nominal wage growth compounds cpi and real growth)
		use ${macro_database}, clear
		rename year year_merge
		generate double pindex_inflation = cpi
		generate double pindex_realwage  = real_wage_growth
	}
""", """	// Real wage growth is the input rate of the macro file (nominal wage growth compounds cpi and real growth)
	use ${macro_database}, clear
	rename year year_merge
	generate double pindex_inflation = cpi
	generate double pindex_realwage  = real_wage_growth
""", "indexation_series.do")
    s = one(s, "all drawn from the wage growth input file (`wage_grow_data'),", "all drawn from the macro assumptions (macro_data),", "indexation_series.do")
    s = one(s, "pindex_realwage = wage_growth - cpi;", "pindex_realwage = real_wage_growth;", "indexation_series.do")
    return one(s, "* Inputs  : wage_grow_data\n", "* Inputs  : macro_database (built by prost_wage_growth)\n", "indexation_series.do")


def financing(s):
    return between(s, "		// GDP: of the macro file when", "		else if `gdp_src' == 2 {\n", """		// GDP of the macro assumptions, when the scenario asks for GDP shares (gdp_shares)
		if ${gdp_shares} == 1 {
""", "financing.do")


def charts(s):
    return between(s, "	// GDP and cpi of the charts:", '	do "${chart_script}"', """	// GDP and cpi of the charts: the macro assumptions as used by the run
	local chart_macro "${outdir}/1_PROSTv2-${simname}-Macro-assumptions.csv"
	local chart_gdpfile = cond(${gdp_shares} == 1, "`chart_macro'", "")
	do "${chart_script}\"""", "charts.do")


def compiler(s):
    s = one(s, """("wage_grow_data", mac.get("wage_growth_file") or "", "str"),
        ("macro_data", mac.get("macro_file") or "", "str"),""", """("macro_data", mac["macro_file"], "str"),""", "engine_tables.py")
    s = one(s, """        ("gdp_fin_data", mac.get("gdp_file") or "", "str"), ("gdp_data", mac.get("gdp_file") or "", "str"),\n""", "", "engine_tables.py")
    return one(s, """        ("chart_gdp_real_growth", pct(mac.get("real_gdp_growth_after_last_year", 0.02)), "num"),\n""", "", "engine_tables.py")


def schema(s):
    return between(s, '      "type": "object", "additionalProperties": false,\n      "description": "Either macro_file', '        "real_gdp_growth_after_last_year": { "type": "number" }\n',
                   """      "type": "object", "additionalProperties": false, "required": ["macro_file"],
      "description": "One file of macro assumptions: year, cpi, real_wage_growth, gdp_real_growth, gdp_lcu_billions, anchor (percent a year; GDP in billions at current prices). Nominal wage growth = (1 + cpi)(1 + real_wage_growth) - 1 is computed by the engine. tools/make_macro_file.py converts an old wage-growth file and GDP file.",
      "properties": {
        "macro_file": { "$ref": "#/$defs/file" },
        "gdp_shares": { "type": "boolean", "description": "Report financing and charts as shares of the GDP of the macro file (default true)" }
""", "scenario.schema.json")


edit("engine/load/wage_growth.do", wage_growth)
edit("engine/load/indexation_series.do", indexation)
edit("engine/report/financing.do", financing)
edit("engine/report/charts.do", charts)
edit("tools/engine_tables.py", compiler)
edit("schema/scenario.schema.json", schema)
print("done")
