"""One-off (17 Nov 2026): make the rule choices that were fixed in the engine switchable.
Each replacement must match exactly once; the script cannot be applied twice. Audit trail only."""
import sys
from pathlib import Path

E = Path(__file__).resolve().parents[2] / "engine"


def patch(rel, pairs):
    p = E / rel
    raw = p.read_bytes().decode("utf-8")
    crlf = "\r\n" in raw
    s = raw.replace("\r\n", "\n")
    for old, new in pairs:
        if s.count(old) != 1:
            sys.exit(f"{rel}: expected exactly one match, found {s.count(old)}:\n{old[:90]}")
        s = s.replace(old, new)
    if crlf:
        s = s.replace("\n", "\r\n")
    p.write_bytes(s.encode("utf-8"))
    print("patched", rel)


# ---------------------------------------------------------------- growth of thresholds
patch("blocks/threshold_indexation.do", [
    ("capture program drop prost_threshold_indexation\n", """\
*---------------------------------------------------------------------------------------------------
* prost_grow <global macro> <rule>: one year of growth of a running threshold, by the rule the spec
* gives for it (after_last_step and similar keys): 0 = fixed, 1 = prices, 2 = wages,
* 3 = minimum-pension index of the DB scheme. Uses this year's rates.
*---------------------------------------------------------------------------------------------------
capture program drop prost_grow
program define prost_grow
	args name rule
	if `rule' == 0 exit
	if `rule' == 1 global `name' = ${`name'} * (1 + ${pindex_inflation} / 100)
	if `rule' == 2 global `name' = ${`name'} * (1 + ${wage_growth_user})
	if `rule' == 3 global `name' = ${`name'} * (1 + ${mpi_rate})
end

capture program drop prost_threshold_indexation
"""),
    ("""\
		// Minimum pension of NEW retirees: grows with the minimum-pension index, or with nominal wage growth if it is tied to a wage unit
		// (while the sheet has a row for the year, the value is reloaded from the sheet at the start of the next year)
		global db_minpen_base    	= ${db_minpen_base}    	* (1 + cond(${db_minpen_index_wage} == 1, ${wage_growth_user}, ${mpi_rate}))
		global db_minpen_refwage 	= ${db_minpen_refwage} 	* (1 + ${mpi_rate})
""", """\
		// Each running value grows by the rule its block of the spec gives (grow_*: see prost_grow above).
		// (while the table has a row for the year, the value is reloaded from the table at the start of the next year)
		// Minimum pension of NEW retirees, the wage its wage steps refer to, and its supplements
		prost_grow db_minpen_base     ${grow_db_minpen}
		prost_grow db_minpen_refwage  ${grow_db_minpen}
		prost_grow db_minpen_age_lvl  ${grow_db_minpen_supp}
		prost_grow db_minpen_yos_lvl  ${grow_db_minpen_supp}
		prost_grow db_minpen_wage_lvl ${grow_db_minpen_supp}
"""),
    ("""\
		global db_pension_max     	= ${db_pension_max} 		* (1 + ${mpi_rate})
		global db_covered_wage_max 	= ${db_covered_wage_max} * (1 + ${mpi_rate})
		global db_covered_wage_min 	= ${db_covered_wage_min} * (1 + ${mpi_rate})
		// Wage groups of the DB formula (used with the reference wage of the next year): move with wage growth after the last table year
		if ${index_thresholds} == 1 & `yr' >= ${db_accrual_max_year} global db_thr_scale = ${db_thr_scale} * (1 + ${wage_growth_user})
""", """\
		prost_grow db_pension_max      ${grow_db_maxpen}
		prost_grow db_covered_wage_max ${grow_db_covered}
		prost_grow db_covered_wage_min ${grow_db_covered}
		// Wage groups of the DB formula (used with the reference wage of the next year): move after the last table year
		if `yr' >= ${db_accrual_max_year} prost_grow db_thr_scale ${grow_db_bands}
"""),
    ("""\
		global dc_minpen_base          = ${dc_minpen_base}      * (1 + ${wage_growth_user})
		global dc_minpen_refwage       = ${dc_minpen_refwage}   * (1 + ${wage_growth_user})
""", """\
		prost_grow dc_minpen_base     ${grow_dc_minpen}
		prost_grow dc_minpen_refwage  ${grow_dc_minpen}
"""),
    ("""\
		global dc_minpen_age_lvl       = ${dc_minpen_age_lvl}   * (1 + ${wage_growth_user})
		global dc_minpen_yos_lvl       = ${dc_minpen_yos_lvl}   * (1 + ${wage_growth_user})
		global dc_minpen_wage_lvl      = ${dc_minpen_wage_lvl}  * (1 + ${wage_growth_user})
		global dc_pension_max     	  = ${dc_pension_max}      * (1 + ${wage_growth_user})
		global dc_covered_wage_max 	  = ${dc_covered_wage_max} * (1 + ${wage_growth_user})
		global dc_covered_wage_min 	  = ${dc_covered_wage_min} * (1 + ${wage_growth_user})
""", """\
		prost_grow dc_minpen_age_lvl   ${grow_dc_minpen_supp}
		prost_grow dc_minpen_yos_lvl   ${grow_dc_minpen_supp}
		prost_grow dc_minpen_wage_lvl  ${grow_dc_minpen_supp}
		prost_grow dc_pension_max      ${grow_dc_maxpen}
		prost_grow dc_covered_wage_max ${grow_dc_covered}
		prost_grow dc_covered_wage_min ${grow_dc_covered}
"""),
    ("		// Index pension benefit amounts (by assumed wage growth) \n", "		// Index pension benefit amounts (rule of each block; a funded scheme has no minimum-pension index)\n"),
])
patch("blocks/funded_dc.do", [
    ("""\
		if ${index_thresholds} == 1 {
			if `yr' > ${dc_employer_max_year} global dc_thr_scale_er  = ${dc_thr_scale_er}  * (1 + ${wage_growth_user})
			if `yr' > ${dc_employee_max_year} global dc_thr_scale_ee  = ${dc_thr_scale_ee}  * (1 + ${wage_growth_user})
			if `yr' > ${dc_gov_max_year}      global dc_thr_scale_gov = ${dc_thr_scale_gov} * (1 + ${wage_growth_user})
		}
""", """\
		// (contributions.tiers_after_last_step: fixed, prices or wages - see prost_grow)
		if `yr' > ${dc_employer_max_year} prost_grow dc_thr_scale_er  ${grow_dc_tiers}
		if `yr' > ${dc_employee_max_year} prost_grow dc_thr_scale_ee  ${grow_dc_tiers}
		if `yr' > ${dc_gov_max_year}      prost_grow dc_thr_scale_gov ${grow_dc_tiers}
"""),
])

# ---------------------------------------------------------------- late retirement
patch("blocks/accrual.do", [
    ("""\
		replace db_replacement_rate = max(db_replacement_rate, 0)									// No credit for retiring after the normal age
""", """\
		replace db_replacement_rate = max(db_replacement_rate, 0)
		// Retirement after the normal age (adjustments.late): no credit (0), or a linear increment for each year late (1)
		if ${db_late_method} == 1 replace db_replacement_rate = db_replacement_rate * (1 + ${db_late_increment} * min(db_years_late, ${db_late_max_years}))
"""),
])
patch("blocks/expected_benefit_next_year.do", [
    ("""\
		replace db_replacement_rate_next = max(db_replacement_rate_next, 0)
""", """\
		replace db_replacement_rate_next = max(db_replacement_rate_next, 0)
		if ${db_late_method} == 1 replace db_replacement_rate_next = db_replacement_rate_next * (1 + ${db_late_increment} * min(db_years_late_next, ${db_late_max_years}))
"""),
])

# ---------------------------------------------------------------- survivors
patch("blocks/survivors_of_active_members.do", [
    ("& !missing(reference_wage, db_standard_rate) & (los / 12) >= db_min_service_req\n",
     "& !missing(reference_wage, db_standard_rate) & (${surv_active_min_service} == 0 | (los / 12) >= db_min_service_req)	// survivors.active_member_condition\n"),
    ("					prost_survivors, year(`yr') start(`yr') claim(", """\
					// survivors.starts.after_active_member_death: paid from the year of death (0) or from the year after (1)
					local lag = ${surv_start_active}
					prost_survivors, year(`=`yr' + `lag'') start(`=`yr' + `lag'') claim("""),
    ("tempyears(${db_surv_spouse_temp_years}) ageshift(0)", "tempyears(${db_surv_spouse_temp_years}) ageshift(`lag')"),
])
patch("sim/retirees_to_pensioners.do", [
    ("""\
			if ${has_surv_act_`yr'} == 1 {
				append using ${surv_act`yr'}
""", """\
			// (paid from the year after the death: the records made last year join this year's new pensions)
			local ys = `yr' - ${surv_start_active}
			if "${has_surv_act_`ys'}" == "1" {
				append using ${surv_act`ys'}
"""),
    ("			generate gov_minpen_subsidy = db_gov_pension + dc_gov_pension\n", """\
			// minimum_pension.top_up_paid_by: only a top-up paid by the government is a subsidy (1 = government, 0 = scheme)
			generate gov_minpen_subsidy = db_gov_pension * ${db_topup_gov} + dc_gov_pension * ${dc_topup_gov}
"""),
])
patch("pens/mortality_and_survivors.do", [
    ("					prost_survivors, year(`=`yr' + 1') start(`=`yr' + 1') claim(", """\
					// survivors.starts.after_pensioner_death: paid from the year after the death (1) or from the year of death (0)
					local lag = ${surv_start_pensioner}
					prost_survivors, year(`=`yr' + `lag'') start(`=`yr' + `lag'') claim("""),
    ("tempyears(${db_surv_spouse_temp_years}) ageshift(1)", "tempyears(${db_surv_spouse_temp_years}) ageshift(`lag')"),
    ("""\
			if `has_surv_pen' == 1 global surv_pen_pending "${surv_pen`yr'}"
""", """\
			if `has_surv_pen' == 1 & ${surv_start_pensioner} == 1 global surv_pen_pending "${surv_pen`yr'}"
			if `has_surv_pen' == 1 & ${surv_start_pensioner} == 0 {
				// Paid from the year of death: the survivor records join the stock now (they are not exposed to death this year)
				local n_before = _N
				append using ${surv_pen`yr'}
				replace pension_age_award     = age             if missing(pension_benefit_award) & status != 99
				replace pension_benefit_award = pension_benefit if missing(pension_benefit_award) & status != 99
				summarize pensioner_id, meanonly
				replace pensioner_id = r(max) + (_n - `n_before') if missing(pensioner_id)
				replace died_flag = 0 if missing(died_flag)
			}
"""),
])

# ---------------------------------------------------------------- DC payout as a lump sum
patch("blocks/top_up_and_lump_sum.do", [
    ("""\
		replace gets_lumpsum = (dc_pension_elig != 1 & db_pension_elig != 1 & pension_lumpsum > 0 & !missing(pension_lumpsum))
""", """\
		replace gets_lumpsum = (dc_pension_elig != 1 & db_pension_elig != 1 & pension_lumpsum > 0 & !missing(pension_lumpsum))
		// funded_dc.payout.type: 1 = annuity (the account buys a pension, computed in prost_funded_dc);
		// 3 = lump_sum (the whole account is paid out at retirement and there is no pension)
		if ${dc_payout} == 3 {
			replace pension_lumpsum    = iacc if pension_class == 2 & status == 2
			replace dc_pension_benefit = 0    if pension_class == 2 & status == 2
			replace dc_gov_pension     = 0    if pension_class == 2 & status == 2
			replace minimum_pension    = 0    if pension_class == 2 & status == 2
			replace gets_lumpsum       = 1    if pension_class == 2 & status == 2 & pension_lumpsum > 0 & !missing(pension_lumpsum)
		}
"""),
])
print("done")
