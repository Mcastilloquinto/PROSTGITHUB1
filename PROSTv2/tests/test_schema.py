"""Schema-validation tests.

    python tests/test_schema.py            exit code 0 = all pass

1. Every rule spec and scenario of the project must validate and compile.
2. A list of deliberately broken specs must be REJECTED, each with a message that names the
   problem. A broken spec that is accepted is a test failure: it means a wrong rule file could
   reach the engine. The broken files are written to build/schema_tests/.
"""
import copy
import subprocess
import sys
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]
TOOL = str(ROOT / "tools" / "prost_rules.py")
WORK = ROOT / "build" / "schema_tests"
WORK.mkdir(parents=True, exist_ok=True)

VALID_RULES = ["rules/MOZ/rules.yaml", "rules/MEX/rules.yaml", "rules/ALB/rules.yaml", "tests/golden/rules_MOZ_golden.yaml", "tests/golden/rules_MEX_golden.yaml"]
# tests/unit/ALB_rules_check.yaml compiles the Albanian rules with stand-in data files (scenarios/ALB/baseline.yaml uses the real Albanian inputs)
VALID_SCENARIOS = ["scenarios/MOZ/baseline.yaml", "scenarios/MEX/baseline.yaml", "tests/golden/MOZ_golden.yaml", "tests/golden/MEX_golden01.yaml",
                   "tests/unit/ALB_rules_check.yaml", "scenarios/ALB/baseline.yaml",
                   "scenarios/MEX/retirement_tests/MEX_ret_A_curve.yaml", "scenarios/MEX/retirement_tests/MEX_ret_B_table.yaml",
                   "scenarios/MEX/retirement_tests/MEX_ret_C_inactive.yaml", "scenarios/ALB/an19_tests/ALB_an19a.yaml"]


def run(cmd, path):
    r = subprocess.run([sys.executable, TOOL, cmd, str(path)], capture_output=True, text=True)
    return r.returncode, (r.stdout + r.stderr)


def load(rel):
    return yaml.safe_load((ROOT / rel).read_text(encoding="utf-8"))


def scheme(spec, kind):
    return next(s for s in spec["schemes"] if s["type"] == kind)


# (name, base file, command, mutation, text that must appear in the message - lower case)
def m_no_source(s): del scheme(s, "earnings_related_db")["eligibility"]["source"]
def m_bad_type(s): scheme(s, "earnings_related_db")["type"] = "final_salary"
def m_rate_text(s): scheme(s, "earnings_related_db")["contributions"]["employee"]["rate"] = "seven percent"
def m_unknown_key(s): scheme(s, "earnings_related_db")["eligibility"]["retirement_age"] = 60
def m_bad_enum(s): scheme(s, "earnings_related_db")["adjustments"]["late"]["method"] = "generous"
def m_no_schemes(s): s["schemes"] = []
def m_bad_growth(s): scheme(s, "earnings_related_db")["accrual"]["bands_after_last_step"] = "gdp"
def m_unknown_unit(s): scheme(s, "earnings_related_db")["minimum_pension"]["amount"] = {"amount": 1, "unit": "XYZ"}
def m_no_min_service(s): del scheme(s, "earnings_related_db")["eligibility"]["min_service"]
def m_bad_class(s): scheme(s, "earnings_related_db")["survivors"]["classes"][0]["class"] = "sibling"
def m_old_survivors(s): scheme(s, "earnings_related_db")["survivors"]["single_survivor_share"] = 0.5
def m_bad_coeff(s): scheme(s, "earnings_related_db")["accrual"]["bands_after_last_step"] = {"coefficients": {"gdp": 1}}


RULE_MUTATIONS = [
    ("a block without a source", "rules/MOZ/rules.yaml", m_no_source, "source"),
    ("an unknown scheme type", "rules/MOZ/rules.yaml", m_bad_type, "final_salary"),
    ("a rate written as text", "rules/MOZ/rules.yaml", m_rate_text, "rate"),
    ("a key that is not in the block library", "rules/MOZ/rules.yaml", m_unknown_key, "retirement_age"),
    ("an unknown method for late retirement", "rules/MOZ/rules.yaml", m_bad_enum, "generous"),
    ("no scheme at all", "rules/MOZ/rules.yaml", m_no_schemes, "schemes"),
    ("an unknown growth rule", "rules/MOZ/rules.yaml", m_bad_growth, "gdp"),
    ("an amount in a unit that is not defined", "rules/MEX/rules.yaml", m_unknown_unit, "xyz"),
    ("eligibility without a minimum service", "rules/MOZ/rules.yaml", m_no_min_service, "min_service"),
    ("a survivor class that does not exist", "rules/MOZ/rules.yaml", m_bad_class, "sibling"),
    ("the old form of the survivors block", "rules/MOZ/rules.yaml", m_old_survivors, "single_survivor_share"),
    ("a growth coefficient on an unknown series", "rules/MOZ/rules.yaml", m_bad_coeff, "gdp"),
]


def s_no_macro(sc, rules): del sc["macro"]["macro_file"]
def s_old_macro(sc, rules): sc["macro"] = {"wage_growth_file": "wage_growth_MOZ.csv"}
def s_bad_scheme(sc, rules): sc["finance"]["no_such_scheme"] = {"valuation_discount_rate": 0.03}
def s_bad_mode(sc, rules): sc["labour_market"]["mode"] = "semi_open"
def s_no_horizon(sc, rules): del sc["run"]["horizon"]
def s_missing_file(sc, rules): sc["data"]["mortality"] = "Defaults/mortality/no_such_file.csv"
def s_prog_withdrawal(sc, rules): scheme(rules, "funded_dc")["funded_dc"]["payout"]["type"] = "programmed_withdrawal"
def s_actuarial(sc, rules): scheme(rules, "earnings_related_db")["adjustments"]["early"] = {"method": "actuarial"}
def s_no_annuity_rate(sc, rules): del sc["finance"][scheme(rules, "funded_dc")["id"]]["annuity_discount_rate"]
def s_mpi_in_dc(sc, rules): scheme(rules, "funded_dc")["minimum_pension"]["after_last_step"] = "minimum_pension_index"
def s_spouse_no_share(sc, rules): scheme(rules, "earnings_related_db")["survivors"]["classes"][0].pop("share")
def s_parent_no_share(sc, rules): scheme(rules, "earnings_related_db")["survivors"]["classes"].append({"class": "parent"})
def s_routes_and_old(sc, rules): scheme(rules, "earnings_related_db")["eligibility"]["early_age"] = 60
def s_route_group(sc, rules): scheme(rules, "earnings_related_db")["eligibility"]["early_routes"][1]["applies_to"]["group"] = 9
def s_route_above_normal(sc, rules): scheme(rules, "earnings_related_db")["eligibility"]["early_routes"][1]["from_age"] = {"age": 66}
def s_flat_no_service(sc, rules): del scheme(rules, "earnings_related_db")["accrual"]["flat_component"]["full_after"]
def s_ceiling_no_floor(sc, rules): del scheme(rules, "earnings_related_db")["contribution_base"]["floor"]
def s_minimum_applied(sc, rules): scheme(rules, "earnings_related_db")["minimum_pension"]["applied"] = "first"
def s_max_elig_differs(sc, rules): sc["retirement"]["max_eligibility_age"] = 70
def s_dc_survivors_on(sc, rules): scheme(rules, "funded_dc")["survivors"].pop("financing")
def s_dc_disability_on(sc, rules): scheme(rules, "funded_dc")["disability"] = {"enabled": True}
def s_dis_no_incidence(sc, rules): del sc["disability_behaviour"]
def s_steps_no_table(sc, rules): sc["wages"]["growth_method"] = "lifetime_decile_steps"; sc["wages"].pop("step_table", None)
def s_dis_convert(sc, rules): scheme(rules, "earnings_related_db")["disability"]["at_normal_age"] = "convert_to_old_age"


SCENARIO_MUTATIONS = [
    ("a scenario without a macro file", "tests/golden/MOZ_golden.yaml", s_no_macro, "macro"),
    ("the old two-file macro form", "tests/golden/MOZ_golden.yaml", s_old_macro, "macro"),
    ("finance for a scheme that does not exist", "tests/golden/MOZ_golden.yaml", s_bad_scheme, "no_such_scheme"),
    ("an unknown labour-market mode", "tests/golden/MOZ_golden.yaml", s_bad_mode, "semi_open"),
    ("a run without a horizon", "tests/golden/MOZ_golden.yaml", s_no_horizon, "horizon"),
    ("an input file that does not exist", "tests/golden/MOZ_golden.yaml", s_missing_file, "no_such_file"),
    ("programmed withdrawal (no engine block yet)", "tests/golden/MEX_golden01.yaml", s_prog_withdrawal, "programmed_withdrawal"),
    ("an actuarial early reduction (no engine block yet)", "tests/golden/MEX_golden01.yaml", s_actuarial, "actuarial"),
    ("an annuity payout without a discount rate", "tests/golden/MEX_golden01.yaml", s_no_annuity_rate, "annuity_discount_rate"),
    ("a minimum-pension index in a funded scheme", "tests/golden/MEX_golden01.yaml", s_mpi_in_dc, "minimum-pension index"),
    ("a spouse class without a share", "tests/golden/MOZ_golden.yaml", s_spouse_no_share, "spouse"),
    ("a parent class without a share", "tests/golden/MOZ_golden.yaml", s_parent_no_share, "parent"),
    ("early routes together with the older early_age", "tests/unit/ALB_rules_check.yaml", s_routes_and_old, "not both"),
    ("a route for a group that is not defined", "tests/unit/ALB_rules_check.yaml", s_route_group, "eligibility.groups"),
    ("an early route above the normal age", "tests/unit/ALB_rules_check.yaml", s_route_above_normal, "above the normal age"),
    ("a pro-rata flat component without full_after", "tests/unit/ALB_rules_check.yaml", s_flat_no_service, "full_after"),
    ("a ceiling that follows the floor, without a floor", "tests/unit/ALB_rules_check.yaml", s_ceiling_no_floor, "same_amount_as_floor"),
    ("an unknown order for the minimum pension", "tests/unit/ALB_rules_check.yaml", s_minimum_applied, "applied"),
    ("a last claiming age that differs from the mandatory age (C3)", "tests/golden/MOZ_golden.yaml", s_max_elig_differs, "max_eligibility_age"),
    ("survivors of DC members without their financing method", "scenarios/MEX/baseline.yaml", s_dc_survivors_on, "financing.method"),
    ("disability of DC members switched on before the engine has it", "scenarios/MEX/baseline.yaml", s_dc_disability_on, "not in the engine yet"),
    ("disability on without an incidence file", "tests/unit/ALB_rules_check.yaml", s_dis_no_incidence, "incidence_file"),
    ("a disability pension that switches at the normal age", "tests/unit/ALB_rules_check.yaml", s_dis_convert, "convert_to_old_age"),
    ("wage steps by lifetime decile without a step table", "tests/golden/MOZ_golden.yaml", s_steps_no_table, "step_table"),
]


def main():
    fails, n = [], 0

    def check(ok, label, detail=""):
        nonlocal n
        n += 1
        print(("  PASS  " if ok else "  FAIL  ") + label + ("" if ok else f"\n        {detail}"))
        if not ok:
            fails.append(label)

    print("Valid files must be accepted")
    for rel in VALID_RULES:
        rc, out = run("validate", ROOT / rel)
        check(rc == 0, f"validate {rel}", out.strip()[-400:])
    for rel in VALID_SCENARIOS:
        rc, out = run("compile", ROOT / rel)
        check(rc == 0, f"compile {rel}", out.strip()[-400:])

    print("Broken rule specs must be rejected")
    for i, (label, base, mut, needle) in enumerate(RULE_MUTATIONS, 1):
        spec = copy.deepcopy(load(base))
        mut(spec)
        p = WORK / f"bad_rules_{i}.yaml"
        p.write_text(yaml.safe_dump(spec, sort_keys=False, allow_unicode=True), encoding="utf-8")
        rc, out = run("validate", p)
        check(rc != 0 and needle in out.lower(), f"rejects {label}", f"exit {rc}; message: {out.strip()[-300:]}")

    print("Broken scenarios (or rules the engine cannot run) must be rejected")
    for i, (label, base, mut, needle) in enumerate(SCENARIO_MUTATIONS, 1):
        sc = copy.deepcopy(load(base))
        rules = copy.deepcopy(load(sc["rules"]))
        mut(sc, rules)
        rp = WORK / f"bad_scenario_{i}_rules.yaml"
        rp.write_text(yaml.safe_dump(rules, sort_keys=False, allow_unicode=True), encoding="utf-8")
        sc["rules"] = rp.relative_to(ROOT).as_posix()
        sc["name"] = f"schema_test_{i}"
        p = WORK / f"bad_scenario_{i}.yaml"
        p.write_text(yaml.safe_dump(sc, sort_keys=False, allow_unicode=True), encoding="utf-8")
        rc, out = run("compile", p)
        check(rc != 0 and needle in out.lower(), f"rejects {label}", f"exit {rc}; message: {out.strip()[-300:]}")

    print("A schedule with a gap compiles to a row for every year (24 Nov 2026)")
    sc = copy.deepcopy(load("tests/golden/MEX_golden01.yaml"))
    rules = copy.deepcopy(load(sc["rules"]))
    scheme(rules, "earnings_related_db")["eligibility"]["normal_age"] = [{"from": 2024, "value": 65}, {"from": 2030, "value": 66}]
    rp = WORK / "gap_rules.yaml"
    rp.write_text(yaml.safe_dump(rules, sort_keys=False, allow_unicode=True), encoding="utf-8")
    sc["rules"], sc["name"] = rp.relative_to(ROOT).as_posix(), "schema_test_gap"
    p = WORK / "gap_scenario.yaml"
    p.write_text(yaml.safe_dump(sc, sort_keys=False, allow_unicode=True), encoding="utf-8")
    rc, out = run("compile", p)
    pol = ROOT / "build" / "params" / "schema_test_gap" / "db_policy.csv"
    got = [l.split(",")[:2] for l in pol.read_text(encoding="utf-8").splitlines()[1:]] if rc == 0 and pol.exists() else []
    want = [[str(y), "65" if y < 2030 else "66"] for y in range(2024, 2031)]
    check(got == want, "normal age 65 from 2024 and 66 from 2030: rows 2024-2030 with 65 until 2029", f"exit {rc}; rows {got}")

    print(f"\nSCHEMA TESTS: {n} checks, {len(fails)} failed")
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
