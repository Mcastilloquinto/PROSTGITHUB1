"""ONE-OFF (16 Nov 2026): wrote rules/MEX/rules.yaml from the frozen Mexican workbooks.

Kept for the audit trail only. rules/MEX/rules.yaml is now the source of truth and is
edited by hand; do not rerun this script (it would overwrite the file).
"""
import sys
from decimal import Decimal
from fractions import Fraction
from pathlib import Path

import openpyxl
import yaml

ROOT = Path(__file__).resolve().parents[2]
INP = ROOT.parent / "Mozambique" / "Input"


def sheet(wb, name):
    rows = [r for r in wb[name].iter_rows(values_only=True) if any(c is not None for c in r)]
    hdr = [h for h in rows[0]]
    return [{h: v for h, v in zip(hdr, r) if h is not None} for r in rows[1:]]


def frac(p):            # percent -> fraction, exact in decimal
    return float(Decimal(repr(float(p))) / 100)


def dur(years):         # years -> {weeks: n} when it is a whole number of weeks
    for w in range(1, 5000):
        if float(Fraction(w, 52)) == years:
            return {"weeks": w}
    return years


def tv(pairs):          # [(year, value)] -> scalar if constant, else steps at each change
    out, last = [], object()
    for y, v in pairs:
        if v != last:
            out.append({"from": y, "value": v})
            last = v
    return out[0]["value"] if len(out) == 1 else out


def main():
    db = openpyxl.load_workbook(INP / "db_parameters_MEX.xlsx", data_only=True)
    dc = openpyxl.load_workbook(INP / "dc_parameters_MEX.xlsx", data_only=True)
    wu = sheet(dc, "wage_units")
    # The two workbooks disagree on UMA 2025 (DB 112.37, DC 113.14) and 2026 (DB 116.31, DC 117.31).
    # The DB sheets only use UMA of 2024, so the DC series is taken for the single reference table
    # (no effect on results; recorded in docs/open_questions.md).
    diff = {(r["year"], r["wage_unit_symbol"]) for r, q in zip(wu, sheet(db, "wage_units")) if r["wage_unit_value"] != q["wage_unit_value"]}
    assert diff == {(2025, "UMA"), (2026, "UMA")}, diff
    ref = {}
    for r in wu:
        u = ref.setdefault(r["wage_unit_symbol"], {"label": r["wage_unit_name"], "period": r["wage_unit_freq"], "values": [],
                                                   "source": "TODO: source of the series (values after the last observed year are projections)"})
        u["values"].append({"from": r["year"], "value": r["wage_unit_value"]})
    ref["MEX"]["label"] = "Mexican peso per day (unit of the daily amounts in the law)"

    pol = sheet(db, "policy")[0]
    acc = sheet(db, "accrual")
    mp = sheet(db, "min_pension")
    ix = sheet(db, "indexation")[0]
    assert len({r["minpen_base"] for r in mp}) == 1 and len({r["minpen_base_unit"] for r in mp}) == 1
    assert len({r["min_service_req"] for r in acc}) == 1 and len({r["early_penalty"] for r in acc}) == 1
    money = lambda a, u: {"amount": a, "unit": u}
    imss_db = {
        "id": "imss_db", "label": "DB system", "type": "earnings_related_db", "source": "lss_1973",
        "membership": {"first_contribution_before": 1997},
        "contribution_base": {
            "floor": [{"from": pol["year"], "value": money(pol["covered_wage_floor"], pol["covered_wage_unit_symbol"])}],
            "ceiling": [{"from": pol["year"], "value": money(pol["covered_wage_ceiling"], pol["covered_wage_unit_symbol"])}],
            "after_last_step": "minimum_pension_index", "source": "lss_1973"},
        "contributions": {"employee": {"rate": frac(pol["contribution_rate_ee"])}, "employer": {"rate": frac(pol["contribution_rate_er"])},
                          "source": "TODO: the DB contribution rates are zero in the workbook (contributions are modelled in the DC scheme)"},
        "eligibility": {"normal_age": pol["retage_male"] if pol["retage_male"] == pol["retage_female"] else {"male": pol["retage_male"], "female": pol["retage_female"]},
                        "early_age": pol["retage_early_male"], "min_service": dur(acc[0]["min_service_req"]),
                        "mandatory_age": pol["too_old_to_retire"], "source": "lss_1973"},
        "reference_wage": {"method": "moving_average", "years": 5,
                           "valorization": {"prices": ix["revalor_inflation_coeff"], "real_wages": ix["revalor_realwage_coeff"], "anchor": ix["revalor_anchor_coeff"]},
                           "source": "TODO: Ley 73 uses the average of the last 250 weeks; the engine uses a 5-year moving average"},
        "accrual": {"form": "base_plus_increment",
                    "schedule": [{"from": acc[0]["year"], "bands": [
                        {"up_to": money(r["ref_wage_upper"], r["ref_wage_unit_symbol"]), "base_rate": r["standard_rate"],
                         "increment_per_year": r["late_bonus"], "max_rate": r["accrual_max"]} for r in acc]}],
                    "bands_after_last_step": "wages", "source": "lss_1973"},
        "adjustments": {"early": {"method": "linear", "reduction_per_year": acc[0]["early_penalty"]}, "late": {"method": "none"}, "source": "lss_1973"},
        "minimum_pension": {"amount": money(mp[0]["minpen_base"], mp[0]["minpen_base_unit"]),
                            "after_last_step": "wages" if mp[0]["minpen_index_wage"] == 1 else "minimum_pension_index",
                            "top_up_paid_by": "government", "source": "lss_1973"},
        "indexation": {"in_payment": {"prices": ix["alpha1"], "real_wages": ix["alpha2"], "anchor": ix["alpha3"]},
                       "first_indexation": "year_after_award",
                       "minimum_pension_index": {"prices": ix["mpi_inflation_coeff"], "real_wages": ix["mpi_realwage_coeff"], "anchor": ix["mpi_anchor_coeff"]},
                       "source": "lss_1973"},
        "lump_sum": {"enabled": bool(pol["lumpsum_flag"]), "source": "lss_1973"},
        "survivors": {"enabled": False, "source": "TODO: survivor pensions are not modelled for Mexico"},
        "disability": {"enabled": False},
    }

    dpol, dmp = sheet(dc, "policy"), sheet(dc, "min_pension")[0]
    con, perf = sheet(dc, "contributions"), sheet(dc, "performance")[0]
    emp, sub = sheet(dc, "employer"), sheet(dc, "government_subsidy")
    assert len({(r["covered_wage_floor"], r["covered_wage_ceiling"], r["wage_unit_symbol"]) for r in con}) == 1
    tiers = []
    for y in sorted({r["year"] for r in emp}):
        tiers.append({"from": y, "bands": [{"up_to": money(r["wage_upper"], r["wage_unit_symbol"]), "rate": frac(r["employer_rate"])}
                                           for r in emp if r["year"] == y]})
    subs = [{"from": y, "bands": [{"up_to": money(r["wage_upper"], r["wage_unit_symbol"]), "amount": money(r["subsidy_lcu"], "MEX")}
                                  for r in sub if r["year"] == y]} for y in sorted({r["year"] for r in sub})]
    assert all(r["frequency"] == "daily" for r in sub)
    imss_dc = {
        "id": "imss_dc", "label": "DC system", "type": "funded_dc", "source": "lss_1997",
        "membership": {"first_contribution_from": 1997},
        "contribution_base": {"floor": money(con[0]["covered_wage_floor"], con[0]["wage_unit_symbol"]),
                              "ceiling": money(con[0]["covered_wage_ceiling"], con[0]["wage_unit_symbol"]),
                              "after_last_step": "wages", "source": "lss_1997"},
        "contributions": {
            "employee": {"rate": tv([(r["year"], frac(r["employee_rate"])) for r in con])},
            "employer": {"rate": tv([(r["year"], frac(r["employer_rate"])) for r in con]), "tiers": tiers},
            "self_employed": {"rate": tv([(r["year"], frac(r["selfemployed_rate"])) for r in con])},
            "government": {"rate": tv([(r["year"], frac(r["government_rate"])) for r in con]), "flat_subsidy": subs},
            "tiers_after_last_step": "wages", "source": "reform_2020"},
        "eligibility": {"normal_age": dpol[0]["retage_male"], "early_age": dpol[0]["retage_early_male"],
                        "min_service": tv([(r["year"], dur(r["min_service_req"])) for r in dpol]),
                        "min_annuity_multiple_of_minimum": 0, "source": "reform_2020"},
        "funded_dc": {"fees": {"asset_fee": perf["dc_fees_mer"]},
                      "payout": {"type": "annuity", "annuity_discount_rate": perf["dc_annuity_rate"], "indexed": bool(perf["dc_annuity_indexed"]), "term": "life_expectancy"},
                      "source": "TODO: source of the fee and the annuity discount rate"},
        "minimum_pension": {
            "amount": money(dmp["minpen_base"], "MXN"), "after_last_step": "wages",
            "by_age": {"from": dmp["minpen_age"], "to": dmp["minpen_age_max"], "steps_per_year": dmp["minpen_age_step"],
                       "add_amount": money(dmp["minpen_age_lvl"], "MXN"), "add_share": dmp["minpen_age_pct"]},
            "by_service": {"from": dmp["minpen_yos"], "to": dmp["minpen_yos_max"], "steps_per_year": dmp["minpen_yos_step"],
                           "add_amount": money(dmp["minpen_yos_lvl"], "MXN"), "add_share": dmp["minpen_yos_pct"]},
            "by_wage": {"reference": money(dmp["minpen_refwage"], "MXN"), "from_multiple": dmp["minpen_adj1"], "to_multiple": dmp["minpen_adj2"],
                        "steps_per_multiple": dmp["minpen_wage_step"], "add_amount": money(dmp["minpen_wage_lvl"], "MXN"), "add_share": dmp["minpen_wage_pct"]},
            "top_up_paid_by": "government", "source": "reform_2020"},
        "disability": {"enabled": False},
    }
    assert all(r["retage_male"] == 65 and r["retage_female"] == 65 and r["retage_early_male"] == 60 and r["retage_early_female"] == 60 for r in dpol)

    spec = {
        "spec_version": "1.0", "country": "MEX", "name": "Mexico - IMSS old-age pensions (Ley 73 DB and Ley 97 individual accounts)", "currency": "MXN",
        "sources": {
            "lss_1973": {"citation": "Ley del Seguro Social 1973 (Ley 73), as summarised in the legend of db_parameters_MEX.xlsx (IMSS / ISSA 2023). TODO: articles"},
            "lss_1997": {"citation": "Ley del Seguro Social 1997 (Ley 97). TODO: articles"},
            "reform_2020": {"citation": "2020 reform of the Ley del Seguro Social (contribution rates, weeks of contribution, guaranteed pension). TODO: articles"},
        },
        "reference_amounts": ref,
        "schemes": [imss_db, imss_dc],
        "links": [{"type": "option_right", "from": "imss_db", "to": "imss_dc", "rule": "higher_of",
                   "source": "TODO: transition rule (Ley 97, transitory articles): workers who contributed before 1 July 1997 choose the higher pension"}],
    }
    head = ("# Mexico - IMSS old-age pensions.\n"
            "# Values are those of db_parameters_MEX.xlsx and dc_parameters_MEX.xlsx as frozen on 16 Nov 2026\n"
            "# (first written by tools/one_off/make_mex_spec_from_workbook.py; edit this file by hand from now on).\n"
            "# Conventions: rates are fractions; ages and service in years (or weeks); money per month unless the\n"
            "# reference amount is daily (SM, UMA and MEX are daily amounts).\n\n")
    out = ROOT / "rules" / "MEX" / "rules.yaml"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(head + yaml.safe_dump(spec, sort_keys=False, allow_unicode=True, width=150, default_flow_style=None), encoding="utf-8")
    print("written", out)


if __name__ == "__main__":
    if "--force" not in sys.argv and (ROOT / "rules" / "MEX" / "rules.yaml").exists():
        sys.exit("rules/MEX/rules.yaml exists; this one-off script will not overwrite it (use --force)")
    main()
