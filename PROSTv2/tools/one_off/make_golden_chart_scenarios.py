"""Copies of the golden scenarios with the charts switched on (user request of 24 Nov 2026).

    python tools/one_off/make_golden_chart_scenarios.py

Writes scenarios/golden_charts/<name>_charts.yaml. Only the scenario name and outputs.charts change: same frozen
rules, inputs and seed as the goldens (the chart output draws no random numbers, CHANGELOG 16 Nov), so the run
results must equal the goldens. The goldens themselves are not touched.
"""
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "scenarios" / "golden_charts"
OUT.mkdir(parents=True, exist_ok=True)
for g in ("MOZ_golden", "MEX_golden01", "ALB_golden"):
    sc = yaml.safe_load((ROOT / "tests" / "golden" / f"{g}.yaml").read_text(encoding="utf-8"))
    sc["name"] = f"{g}_charts"
    sc["run"]["outputs"]["charts"] = True
    (OUT / f"{g}_charts.yaml").write_text(
        f"# tests/golden/{g}.yaml with the charts switched on; written by tools/one_off/make_golden_chart_scenarios.py\n"
        + yaml.safe_dump(sc, allow_unicode=True, sort_keys=False, width=200), encoding="utf-8")
    print("written", OUT / f"{g}_charts.yaml")
