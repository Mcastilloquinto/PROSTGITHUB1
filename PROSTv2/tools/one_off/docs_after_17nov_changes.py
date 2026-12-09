"""One-off (17 Nov 2026): CLAUDE.md, methodology and adding_a_country after the result-changing fixes."""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def edit(path, pairs):
    p = ROOT / path
    s = p.read_text(encoding="utf-8")
    for old, new in pairs:
        if s.count(old) != 1:
            sys.exit(f"{path}: expected one match, found {s.count(old)}: {old[:80]!r}")
        s = s.replace(old, new)
    p.write_text(s, encoding="utf-8", newline="")
    print("updated", path)


edit("CLAUDE.md", [
    ('python tests\\golden\\compare_runs.py tests\\golden\\MOZ MOZ_golden build\\stage\\<tag>\\runs MOZ_golden --ignore-cols "dc_*,avg_dc_covered_wage"\n',
     'python tests\\golden\\compare_runs.py tests\\golden\\MOZ MOZ_golden build\\stage\\<tag>\\runs MOZ_golden\n'),
    ("""`tests\\test_compiled_vs_workbook.py`. Exit code 0 of `compare_runs.py` means identical. The
Mexico 1% golden (`tests\\golden\\MEX_golden.yaml`, about 70 minutes) is the long check that ties
the engine to the legacy script; run it after structural changes to the engine.""",
     """`tests\\test_compiled_vs_workbook.py`. Exit code 0 of `compare_runs.py` means identical.

A golden changes only through `python tests\\golden\\update_golden.py ... --reason "..."`, and only
when the user has approved a change of results; every update is logged in
`tests\\golden\\GOLDEN_LOG.md`. `tests\\golden\\MEX` (Mexico 1%) and
`tests\\golden\\archive\\MOZ_legacy_equivalent` are the runs that were identical to the legacy
script; they are archives, not tests (the results were changed on purpose on 17 Nov 2026)."""),
    ("- Suspected errors B2–B9 are recorded and not fixed.", "- A country with no funded DC scheme has no DC tables and skips the DC programs (`has_dc`); `prost_no_dc`\n  keeps the ordering of rows that the later random draws depend on.\n- Open items: `docs/open_questions.md`, Part 1."),
])
edit("docs/methodology.md", [
    ("| Macro assumptions | `wage_growth`, `indexation_series` | Inflation, wage growth, anchor, GDP. One file (`macro.macro_file`): nominal wage growth = (1 + cpi)(1 + real wage growth) − 1, real wage growth is the input. Two files (`macro.wage_growth_file`, `gdp_file`): nominal wage growth is the input, real wage growth = wage growth − cpi. |",
     "| Macro assumptions | `wage_growth`, `indexation_series` | One file (`macro.macro_file`): inflation, real wage growth, real GDP growth, GDP, anchor. Nominal wage growth = (1 + cpi)(1 + real wage growth) − 1 is computed. GDP levels are checked against the growth rates and missing years are filled; the run saves what it used. |"),
    ("- The wage decile at retirement is computed within each year's retirees and unweighted (B6).\n- A new affiliate can receive the id of someone who left the year before (B2).\n- `start_year` of base-year affiliates is 0 (B5).\n",
     "- The wage decile at retirement is computed within each year's retirees (weighted).\n"),
    ("- Full list: section B and C of `docs/open_questions.md`;", "- Full list: Part 1 of `docs/open_questions.md`;"),
])
print("done")
