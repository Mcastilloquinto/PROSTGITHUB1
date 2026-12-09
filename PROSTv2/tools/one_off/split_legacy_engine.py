"""ONE-OFF (16 Nov 2026): cut the frozen engine into the module files of engine/.

The code of every module is copied verbatim from
legacy/1 - PROSTv2 - Build projection database - MOZ.do (line ranges below), so the
order of every statement, sort and random draw is unchanged. Only these lines differ:
  - the header parameter block (legacy 259-401) is replaced by engine/load/load_scenario.do;
  - `import excel` of the two workbooks becomes `import delimited` of the compiled tables;
  - three hard-wired sub-folders become paths taken from the scenario.
The modules are `include`d by run_model.do, so they share its local macros exactly as
the single script did.

Kept for the audit trail. The files in engine/ are now the source of truth: do not rerun
this script (it refuses to overwrite).
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "legacy" / "1 - PROSTv2 - Build projection database - MOZ.do"
ENG = ROOT / "engine"

# (first legacy line, module path or None = handled in run_model.do, purpose, reads, writes)
M = [
    (1,    None, "", "", ""),
    (101,  "programs/mata_functions.do", "Mata: anchor_search (employment-rate multiplier) and assign_brackets (wage-band lookup).", "-", "Mata functions"),
    (183,  None, "", "", ""),
    (190,  "programs/prost_survivors.do", "Program prost_survivors: deceased members -> survivor-pension records (block: survivors).", "dataset of deceased (gender age weight base_pension); options", "survivor records in memory"),
    (259,  None, "", "", ""),
    (402,  "load/presample_check.do", "Load the base-year affiliates; detect pre-sampled data and the implied sample size.", "indir, baseyear_data, samplesize", "tempfile baseyear_database; presampled, samplesize"),
    (428,  "load/population.do", "Population projection, extended past its last year; totals by year.", "population_data, working_age_min/max, endyear", "tempfiles population_database, population_db_gender, population_db_total; population_max_year"),
    (528,  "load/new_affiliate_pool.do", "Pool of potential new affiliates for every year (random).", "affiliation_data, population, samplesize", "tempfiles affiliates<year>"),
    (597,  "load/wage_growth.do", "Wage growth and CPI; price index of the run.", "wage_grow_data", "tempfile wage_growth_database; wage_growth_max_year; pidx_<year>"),
    (620,  "load/pensioners.do", "Base-year pensions in payment.", "pensioners_data", "tempfile pensioners_database"),
    (631,  "load/mortality_life_expectancy.do", "Mortality rates and life expectancy.", "mortality_data, life_expect_data", "tempfiles mortality_database, life_expect_database; *_max_year"),
    (687,  "load/labour_market.do", "Labour-market assumptions (open market) or workforce path (closed workforce).", "labor_market_mode, lm_assumptions or workforce_data", "tempfile labor_market_assumptions_data; turnover_<yr>, emp_rate_target_<yr>, wf_*_<yr>"),
    (759,  "load/models_and_tables.do", "Hazard models, retirement model or rate table, job categories.", "labor_market_mode, retirement_rule, job_cat_mode, compiled db_job_categories", "stored estimates; tempfiles retire_rates_db, jc_shares; rr_*, jc_*"),
    (846,  "load/lifecycle_model.do", "Life-cycle wage model.", "lifecycle_model", "stored estimates lifecycle_stored"),
    (854,  "load/indexation_series.do", "Inflation, real wage growth and anchor series used by every indexation rule.", "wage_grow_data", "tempfile indexation_database; indexation_max_year"),
    (876,  "load/reporting_setup.do", "Empty reporting tempfiles and lists.", "-", "tempfiles inyear_*; file lists"),
    (935,  "load/rules_dc.do", "Funded DC rules: compiled tables -> year-indexed parameters.", "build/params/<scenario>/dc_*.csv", "dc_<param>_<year>, dc_<group>_<param>_<band>_<year>, dc_*_max_year"),
    (1273, "load/rules_db.do", "DB rules (policy, accrual, minimum, maximum, indexation, survivors): compiled tables -> year-indexed parameters.", "build/params/<scenario>/db_*.csv; survivor estimates", "db_<param>_<year>, db_<param>_<band>_<year>, db_*_max_year; financing postfiles"),
    (1553, "setup/baseyear_affiliates.do", "Base-year affiliates: sampling, starting values, placeholders, wage statistics.", "baseyear_database, labour-market and wage inputs", "affiliate dataset in memory; cdf_<w>_<d>; tempfiles wage_stats, entrant_stats"),
    (2038, None, "", "", ""),
    (2058, "blocks/year_params_dc.do", "DC parameters in force this year (carry-forward; running indexed thresholds).", "dc_*_<year>", "dc_* of the year"),
    (2134, "blocks/year_params_db.do", "DB parameters in force this year; wage-band accrual parameters assigned to each person.", "db_*_<year>", "db_* of the year; db_accrual_rate db_standard_rate db_min_service_req db_accrual_max db_early_penalty db_late_bonus"),
    (2258, "sim/new_affiliates.do", "New affiliates of the year (all entrants, or hires up to the workforce target); scheme membership.", "affiliates<year>, wf_*, dc_year_start", "new rows; id, pension_class, density_decile"),
    (2383, "sim/roll_forward.do", "Move every continuing affiliate to this year; keep last year's values.", "-", "*_last variables; row order (new affiliates first)"),
    (2440, "sim/age_and_eligibility_gaps.do", "Age + 1; distance to retirement age and to minimum service; life expectancy.", "retirement ages, min service, early_with_service", "age_gap los_gap pension_gap retirement_age group life_expectancy"),
    (2559, "sim/mortality.do", "Deaths of affiliates (random).", "mortality_database", "status = 99"),
    (2586, "sim/labour_market_and_wages.do", "Months worked (closed workforce or hazard models with employment anchor), service, wages.", "labour-market mode and models, wage tables, wage growth, life-cycle model", "dens los loa spell_length wage wage_ref average_wage"),
    (2968, "blocks/survivors_of_active_members.do", "Block survivors: pensions for the survivors of active members who die with the minimum service.", "db_surv_*, deceased affiliates", "tempfile surv_act<year>; death-grant post"),
    (3030, "blocks/disability.do", "Block disability: placeholder (not modelled).", "-", "-"),
    (3053, "sim/annual_reference_values.do", "Valorisation of past wages, covered wages (block contribution_base), labour-market aggregates.", "revalorisation coefficients, covered-wage floor and ceiling", "db_covered_wage dc_covered_wage avg_*_covered_wage; aggregates"),
    (3228, "blocks/funded_dc.do", "Blocks contributions and funded_dc: contributions by wage band, account, annuity, DC eligibility, guaranteed minimum.", "dc_* of the year, life_expectancy", "iacc dc_annuity dc_pension_elig dc_pension_minpen dc_pension_maxpen dc_pension_benefit dc_gov_pension"),
    (3477, "blocks/reference_wage.do", "Block reference_wage: earnings base of the DB pension (four methods).", "db_ref_wage_type, db_ref_wage_n, avg_db_covered_wage", "reference_wage, wage_hist*"),
    (3532, "blocks/eligibility_db.do", "Block eligibility (DB): service, age, early retirement with long service.", "db_retage_*, db_min_service_req, db_early_service_years", "db_pension_elig*"),
    (3555, "blocks/accrual.do", "Blocks accrual and adjustments: replacement rate, cap, early-retirement reduction.", "db_standard_rate db_late_bonus db_accrual_max db_early_penalty, reform parameters", "db_years_early db_years_late db_replacement_rate"),
    (3582, "blocks/minimum_pension_db.do", "Block minimum_pension (DB): base amount and supplements by age, service, wage.", "db_minpen_*", "db_pension_minpen"),
    (3625, "blocks/maximum_pension_db.do", "Block maximum_pension (DB).", "db_pension_max, db_maxpen_*", "db_pension_maxpen"),
    (3633, "blocks/benefit_db.do", "DB pension = reference wage x replacement rate, within the minimum and maximum.", "reference_wage db_replacement_rate db_pension_elig", "db_pension_benefit_base db_pension_benefit"),
    (3644, "blocks/expected_benefit_next_year.do", "DB pension expected if the member works one more year (used by the retirement decision).", "same as the DB blocks", "*_next variables"),
    (3706, "blocks/threshold_indexation.do", "Block indexation: yearly growth of the running minimum pension, maximum pension, ceilings and wage bands.", "mpi coefficients, wage growth, index_thresholds", "running db_* and dc_* thresholds for next year"),
    (3755, "sim/retirement.do", "Retirement: pension wealth, behaviour (when eligible / model / rate table), job-category ages, anchor, mandatory age.", "retirement_rule, models and tables, too_old_to_retire, retire_no_hope", "status = 2, retire_prob"),
    (3956, "blocks/option_right.do", "Block links (option right): DB members who qualify in the DC scheme take the higher pension.", "dc_option_right", "pension_class_switch, pension_class"),
    (3993, "blocks/top_up_and_lump_sum.do", "Government top-up to the minimum pension; block lump_sum for members without pension rights.", "db_pension_minpen, db_lumpsum_flag, db_lumpsum_interest", "db_gov_pension minimum_pension retire_year pension_lumpsum gets_lumpsum"),
    (4022, "report/affiliate_inyear.do", "Yearly affiliate aggregates (totals and 15 roll-ups) and the contribution side of the financing report.", "affiliate dataset", "reporting tempfiles; post fin_aff"),
    (4270, "sim/retirees_to_pensioners.do", "New retirees become pension records; optional person-year copy; leavers dropped.", "extended_output, drop_zero_pensions, output_charts", "tempfile pensioners<year>, affiliate_sim<year>"),
    (4405, None, "", "", ""),
    (4406, "report/affiliate_export.do", "Combine yearly reporting; save the final-year affiliates; histograms; person-year export.", "reporting lists, extended_output", "Affiliates .dta, EXTENDED-OUTPUT .dta"),
    (4504, "setup/baseyear_pensioners.do", "Base-year pensions: age, status, diagnostics variables.", "pensioners_database", "pensioner dataset in memory"),
    (4606, None, "", "", ""),
    (4611, "pens/year_params.do", "Indexation coefficients, payments a year and survivor rules in force this year.", "db_*_<year>", "db_alpha*, db_pay_periods, db_surv_*"),
    (4629, "pens/append_new_pensions.do", "Add this year's new pensions and last year's pending survivor pensions.", "pensioners<year>, surv_pen_pending", "pensioner_id, pension_benefit_award"),
    (4659, "pens/mortality_and_survivors.do", "Deaths of pensioners (random); block survivors for deceased old-age pensioners.", "mortality_database, db_surv_*", "died_flag; tempfile surv_pen<year>; death-grant post"),
    (4721, "blocks/indexation_in_payment.do", "Block indexation: yearly increase of pensions in payment and of the top-up.", "db_alpha*, indexation series, index_in_start_year", "pension_benefit db_pension_benefit dc_pension_benefit gov_minpen_subsidy"),
    (4772, "report/pensioner_inyear.do", "Yearly pensioner aggregates (two cubes of roll-ups), spending side of the financing report, chart data.", "pensioner dataset", "reporting tempfiles; post fin_pen"),
    (5042, "pens/update_stock.do", "Age + 1; deaths and ended survivor pensions leave the stock.", "-", "status, pension_end_*"),
    (5081, None, "", "", ""),
    (5082, "report/financing.do", "Financing report: contributions, spending, administration, balance, share of GDP.", "postfiles, db rates, gdp_fin_data", "Financing.csv"),
    (5139, "report/exports.do", "Pension-level file and the four yearly reporting tables.", "reporting tempfiles", "Pensioners .csv/.dta; Inyear-*.csv"),
    (5330, "report/charts.do", "Chart data and call of the charts script.", "output_charts, chart_*", "Charts/<scenario>/"),
    (5373, "report/timing.do", "Timing profile.", "timers", "Timing-Profile.txt"),
]
END = 5440

EDITS = {   # module -> list of (regex, replacement, expected count)
    "load/rules_dc.do": [(r'import excel using "`dc_parameters_data\'", sheet\("(\w+)"\) firstrow clear',
                          r'import delimited using "`paramdir\'/dc_\1.csv", clear asdouble varnames(1) case(preserve) encoding("utf-8")', 10)],
    "load/rules_db.do": [(r'import excel using "`db_parameters_data\'", sheet\("(\w+)"\) firstrow clear',
                          r'import delimited using "`paramdir\'/db_\1.csv", clear asdouble varnames(1) case(preserve) encoding("utf-8")', 7)],
    "load/models_and_tables.do": [
        (r'cd "`indir\'\\Defaults\\retirement"', r'cd "`indir\'"', 1),
        (r'import excel using "`indir\'\\\\`db_parameters_data\'", sheet\("job_categories"\) firstrow clear',
         r'import delimited using "`paramdir\'/db_job_categories.csv", clear asdouble varnames(1) case(preserve) encoding("utf-8")', 1),
        (r'import delimited using "`indir\'\\Defaults\\careers\\\\`job_cat_data\'", clear', r'import delimited using "`indir\'/`job_cat_data\'", clear', 1),
    ],
}


def main():
    if ENG.exists() and any(ENG.rglob("*.do")) and "--force" not in sys.argv:
        sys.exit("engine/ already has modules; this one-off script will not overwrite them (use --force)")
    lines = SRC.read_bytes().decode("latin-1").split("\n")
    lines = [l.rstrip("\r") for l in lines]
    assert len(lines) >= END, len(lines)
    order = []
    for i, (start, path, purpose, reads, writes) in enumerate(M):
        stop = (M[i + 1][0] - 1) if i + 1 < len(M) else END
        if path is None:
            continue
        body = "\n".join(lines[start - 1:stop])
        for pat, rep, n in EDITS.get(path, []):
            body, k = re.subn(pat, rep, body)
            assert k == n, (path, pat, k)
        code = [l for l in body.split("\n") if not l.strip().startswith(("//", "*"))]
        bal = sum(l.count("{") - l.count("}") for l in code)
        assert bal == 0 or path.startswith("programs/"), (path, bal)
        head = ("*" + "=" * 99 + "\n"
                f"* PROSTv2 engine module: {path}\n"
                f"* Purpose : {purpose}\n"
                f"* Inputs  : {reads}\n"
                f"* Outputs : {writes}\n"
                f"* Origin  : legacy engine lines {start}-{stop}, copied verbatim on 16 Nov 2026"
                + (" (table reads changed to the compiled rule tables)" if path in EDITS else "") + ".\n"
                "* Included by run_model.do: shares its local macros. Parameters come only from the compiled\n"
                "* rule spec and scenario (build/params/<scenario>/); do not write rule values here.\n"
                "*" + "=" * 99 + "\n")
        out = ENG / path
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_bytes((head + body + "\n").replace("\n", "\r\n").encode("latin-1"))
        order.append((path, start, stop))
    for p, a, b in order:
        print(f"{p:45s} {a:5d}-{b:5d}  ({b - a + 1} lines)")


if __name__ == "__main__":
    main()
