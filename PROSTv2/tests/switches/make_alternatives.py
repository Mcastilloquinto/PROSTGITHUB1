"""Smoke test of the rule switches: write alternative specs that flip every switch away from the
value of the golden baselines, on short runs (not a regression test: there is no golden for
these; the check is that they compile, run, and move the results in the expected direction).

    python tests/switches/make_alternatives.py        -> build/alt/*.yaml
    powershell -File tools/run_scenario.ps1 build/alt/MOZ_alt.yaml     (and MOZ_ref, MEX_alt, MEX_ref)

*_ref is the same short run with the rules of the golden, for comparison. The specs start from
the frozen rules and scenarios of the goldens (tests/golden), so they read the frozen inputs.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
G = ROOT / "tests" / "golden"
OUT = ROOT / "build" / "alt"
OUT.mkdir(parents=True, exist_ok=True)


def swap(text, pairs, what):
    for old, new in pairs:
        if text.count(old) != 1:
            sys.exit(f"{what}: expected exactly one match for: {old!r} (found {text.count(old)})")
        text = text.replace(old, new)
    return text


def scenario(text, name, rules, horizon, what):
    text, a = re.subn(r"(?m)^name:\s*\S+", f"name: {name}", text)
    text, b = re.subn(r"(?m)^(\s*horizon:\s*)\d+", rf"\g<1>{horizon}", text)
    c = 1
    if rules:
        text, c = re.subn(r"(?m)^rules:.*$", f"rules: {rules}", text)
    if (a, b, c) != (1, 1, 1):
        sys.exit(f"{what}: name / horizon / rules line not found exactly once")
    return text


# ---------------------------------------------------------------- Mozambique (DB only), 8 years
alt = swap((G / "rules_MOZ_golden.yaml").read_text(encoding="utf-8"), [
    ("      late: {method: none}", "      late: {method: linear, increment_per_year: 0.04, max_years: 5}"),
    ("      bands_after_last_step: wages", "      bands_after_last_step: prices"),
    ("      active_member_condition: scheme_min_service", "      active_member_condition: none"),
    ("        after_pensioner_death: year_after_death", "        after_pensioner_death: year_of_death"),
    ("        after_active_member_death: year_of_death", "        after_active_member_death: year_after_death"),
], "MOZ rules")
(OUT / "rules_MOZ_alt.yaml").write_text(alt, encoding="utf-8")
scen = (G / "MOZ_golden.yaml").read_text(encoding="utf-8")
(OUT / "MOZ_ref.yaml").write_text(scenario(scen, "MOZ_ref", None, 8, "MOZ ref"), encoding="utf-8")
(OUT / "MOZ_alt.yaml").write_text(scenario(scen, "MOZ_alt", "build/alt/rules_MOZ_alt.yaml", 8, "MOZ alt"), encoding="utf-8")

# ---------------------------------------------------------------- Mexico (DB + DC), 0.1%, 6 years
alt = swap((G / "rules_MEX_golden.yaml").read_text(encoding="utf-8"), [
    ("    payout: {type: annuity, indexed: true, term: life_expectancy}", "    payout: {type: lump_sum}"),
    ("    tiers_after_last_step: wages", "    tiers_after_last_step: prices"),
    ("    after_last_step: minimum_pension_index\n    source: lss_1973", "    after_last_step: fixed\n    source: lss_1973"),
    ("    after_last_step: wages\n    top_up_paid_by: government\n    source: lss_1973",
     "    after_last_step: prices\n    top_up_paid_by: scheme\n    source: lss_1973"),
    ("    supplements_after_last_step: wages", "    supplements_after_last_step: fixed"),
], "MEX rules")
(OUT / "rules_MEX_alt.yaml").write_text(alt, encoding="utf-8")
scen = (G / "MEX_golden01.yaml").read_text(encoding="utf-8")
(OUT / "MEX_ref.yaml").write_text(scenario(scen, "MEX_ref", None, 6, "MEX ref"), encoding="utf-8")
(OUT / "MEX_alt.yaml").write_text(scenario(scen, "MEX_alt", "build/alt/rules_MEX_alt.yaml", 6, "MEX alt"), encoding="utf-8")
print("written to", OUT)
