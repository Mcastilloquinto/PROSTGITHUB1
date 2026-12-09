"""Test scenarios for the items of Marola's edits folded in on 23-24 Nov 2026 (Mexico at 0.1%).

    python tools/one_off/make_marola_tests.py

Writes scenarios/MEX/marola_tests/:
  MEX_m0_base   scenarios/MEX/baseline.yaml at 0.1% (reference: the current code, corrections 1, 2, 10 included)
  MEX_m1_cap    + data.cap_base_reference_wage (correction 6)
  MEX_m2_guar   + DC minimum pension paid when the account is exhausted, base-year DC stock paid by the state (G, G2)
  MEX_m3_mort   + run.mortality_at_start_of_year (option L)
  MEX_m4_claim  + retirement.claim_when_not_contributing (the rule at 75 discussed on 18 Nov)
"""
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "scenarios" / "MEX" / "marola_tests"
OUT.mkdir(parents=True, exist_ok=True)
base = yaml.safe_load((ROOT / "scenarios/MEX/baseline.yaml").read_text(encoding="utf-8"))
base["data"]["affiliates"] = "synthetic_affiliates_MEX_0p1pct_sample_annualized.dta"
base["data"]["pensioners"] = "synthetic_pensioners_MEX_0p1pct_sample.dta"
base["run"]["outputs"]["person_year_file"] = False
base["run"]["outputs"]["charts"] = False

rules = yaml.safe_load((ROOT / base["rules"]).read_text(encoding="utf-8"))
dc = next(s for s in rules["schemes"] if s["type"] == "funded_dc")
dc["minimum_pension"]["paid_when"] = "account_exhausted"
dc["minimum_pension"]["stock_paid_by_government"] = True
(OUT / "rules_MEX_guarantee.yaml").write_text(
    "# rules/MEX/rules.yaml with the guaranteed pension paid from the account until it is exhausted (option G) and the\n"
    "# base-year DC pensions paid by the state (G2); written by tools/one_off/make_marola_tests.py\n"
    + yaml.safe_dump(rules, allow_unicode=True, sort_keys=False, width=200), encoding="utf-8")


def write(name, note, change):
    sc = yaml.safe_load(yaml.safe_dump(base))
    sc["name"] = name
    change(sc)
    (OUT / f"{name}.yaml").write_text(f"# {note}\n# Written by tools/one_off/make_marola_tests.py (23 Nov 2026)\n"
                                      + yaml.safe_dump(sc, allow_unicode=True, sort_keys=False, width=200), encoding="utf-8")


write("MEX_m0_base", "Mexican baseline at 0.1% (reference for the Marola tests)", lambda s: None)
write("MEX_m1_cap", "Correction 6: base-year reference wage stopped at the contribution ceiling",
      lambda s: s["data"].__setitem__("cap_base_reference_wage", True))
write("MEX_m2_guar", "Options G and G2: guaranteed DC pension paid from the account until exhausted; base-year DC stock paid by the state",
      lambda s: s.__setitem__("rules", "scenarios/MEX/marola_tests/rules_MEX_guarantee.yaml"))
write("MEX_m3_mort", "Option L: mortality at the age at the start of the year, table of the year before",
      lambda s: s["run"].__setitem__("mortality_at_start_of_year", True))
write("MEX_m4_claim", "Retirement at 75: an eligible affiliate who did not contribute in the year claims at once",
      lambda s: s["retirement"].__setitem__("claim_when_not_contributing", True))


def table(s, claim=False):
    s["retirement"]["behaviour"] = "rate_table"
    s["retirement"]["rate_table"] = "Defaults/retirement/retirement_rates_MEX_pension_start_dates.csv"
    if claim:
        s["retirement"]["claim_when_not_contributing"] = True


write("MEX_m5_table", "Retirement comparison: B' rate table (Mexico\\Code\\00001) instead of the model", table)
write("MEX_m6_table_claim", "Retirement comparison: B' rate table + claim when not contributing", lambda s: table(s, True))
write("MEX_m8_groups", "Option C / split by sex: employment targets by sex and 5-year age group (tools/one_off/make_mex_group_targets.py)",
      lambda s: s["labour_market"].__setitem__("targets_by_group", "labor_market_targets_by_group_MEX.csv"))
write("MEX_m9_rerank", "Critique of 18 Nov: entrants' lifetime decile from the wage they drew",
      lambda s: s["wages"].__setitem__("rerank_entrants", True))
write("MEX_m10_gap", "Gender wage gap path (test): women's relative wage 10% closer by 2050",
      lambda s: s["wages"].__setitem__("female_wage_path", [{"year": 2050, "value": 1.10}]))
def panel(s):
    s["labour_market"]["job_entry_model"] = "Defaults/transitions/job_entry_model_MEX_10_PANEL.ster"
    s["labour_market"]["job_exit_model"] = "Defaults/transitions/job_exit_model_MEX_10_PANEL.ster"


write("MEX_m11_panel", "Critique of 18 Nov: entry and exit hazards fitted to the panel transitions (Mexico\\Code\\00005)", panel)
write("MEX_m12_c4", "M1 / correction 4: retirement model estimated with the engine's eligibility rule (Mexico\\Code\\00006-00007)",
      lambda s: s["retirement"].__setitem__("model", "Defaults/transitions/retirement_model_MEX_ANNUAL_DATA_VERY_LOW_AGE_ONLY_C4.ster"))
write("MEX_m7_never", "Retirement comparison: model + 10% of the eligible never claim (option F; sensitivity, no data source)",
      lambda s: s["retirement"].__setitem__("never_claim_share", 0.10))
print("written to", OUT)
