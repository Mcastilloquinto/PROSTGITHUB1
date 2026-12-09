* Blocks: second pillar paid together with the first (blocks/second_tier.do), the contribution base above a
*         level (blocks/funded_dc.do) and the non-contributory pension (blocks/non_contributory.do)
*         [Marola, 6 Dec 2026]. Every expected value is worked out by hand in the comments.

*---------------------------------------------------------------------------------------------------
* A. Members of the second pillar in the base year   program: prost_second_tier_setup
*---------------------------------------------------------------------------------------------------
	global tier2_on 1
	* A1-A3: membership by first contribution from 2000. All the service of a member is inside the second pillar.
	global tier2_member_rule 1
	global tier2_member_year 2000
	ut_people 3 pension_class start_year yob los
	replace pension_class = 2
	replace yob = 1970
	replace start_year = 1995 in 1
	replace start_year = 2005 in 2
	replace start_year = 2000 in 3
	replace los = 240 in 1
	replace los = 120 in 2
	replace los = 60 in 3
	prost_second_tier_setup
	ut_check "A1 first contribution 1995: not a member"   tier2[1] 0
	ut_check "A1 no service in the second pillar"         los_tier2[1] 0
	ut_check "A2 first contribution 2005: member"         tier2[2] 1
	ut_check "A2 all the service inside: 120 months"      los_tier2[2] 120
	ut_check "A3 first contribution 2000: member"         tier2[3] 1
	ut_check "A1-A3 everybody in the first pillar"        pension_class[1]+pension_class[2]+pension_class[3] 3
	* A4-A5: membership by year of birth from 1970
	global tier2_member_rule 2
	global tier2_member_year 1970
	ut_people 2 pension_class start_year yob los
	replace pension_class = 1
	replace los = 100
	replace yob = 1965 in 1
	replace yob = 1975 in 2
	prost_second_tier_setup
	ut_check "A4 born 1965: not a member"                 tier2[1] 0
	ut_check "A5 born 1975: member"                       tier2[2] 1
	* A6: no membership rule: everybody
	global tier2_member_rule 0
	ut_people 1 pension_class start_year yob los
	replace los = 100
	prost_second_tier_setup
	ut_check "A6 no rule: member"                         tier2[1] 1
	* A7-A9: the base-year file says who is a member (second_tier) and the service inside (los_second_tier)
	*   A7 member, 200 months of service, 80 inside -> 80.  A8 not a member -> 0.  A9 member, 500 inside > 200 of service -> 200
	global tier2_member_rule 1
	global tier2_member_year 2000
	ut_people 3 pension_class start_year yob los second_tier los_second_tier
	replace start_year = 1990
	replace los = 200
	replace second_tier = 1
	replace second_tier = 0 in 2
	replace los_second_tier = 80
	replace los_second_tier = 500 in 3
	prost_second_tier_setup
	ut_check "A7 the column decides: member"              tier2[1] 1
	ut_check "A7 service inside from the column: 80"      los_tier2[1] 80
	ut_check "A8 the column decides: not a member"        tier2[2] 0
	ut_check "A8 no service inside"                       los_tier2[2] 0
	ut_check "A9 service inside capped at the service"    los_tier2[3] 200

*---------------------------------------------------------------------------------------------------
* B. New affiliates   program: prost_second_tier_entrants <year>
*    Rule: born from 2000. In 2030 a new affiliate aged 20 was born in 2010 (member); aged 45, in 1985 (not).
*    Service inside the second pillar starts at zero: the engine counts the service of a new affiliate from the months
*    worked in the first year (the 6 months it gives at entry are not kept).
*---------------------------------------------------------------------------------------------------
	global tier2_member_rule 2
	global tier2_member_year 2000
	ut_people 3 tier2 los_tier2 pension_class start_year age los
	replace pension_class = 1
	replace tier2 = 0 in 1
	replace los_tier2 = 50 in 1
	replace los = 300 in 1
	replace los = 6 in 2
	replace los = 6 in 3
	replace age = 60 in 1
	replace age = 20 in 2
	replace age = 45 in 3
	prost_second_tier_entrants 2030
	ut_check "B1 a person already in the data is not touched"  tier2[1] 0
	ut_check "B1 service inside kept"                           los_tier2[1] 50
	ut_check "B2 new, born 2010: member"                        tier2[2] 1
	ut_check "B2 new member: service inside starts at 0"        los_tier2[2] 0
	ut_check "B3 new, born 1985: not a member"                  tier2[3] 0
	ut_check "B3 not a member: no service inside"               los_tier2[3] 0

*---------------------------------------------------------------------------------------------------
* C. Service inside the second pillar   program: prost_second_tier_service
*---------------------------------------------------------------------------------------------------
	ut_people 3 tier2 los_tier2 dens
	replace tier2 = 1
	replace tier2 = 0 in 3
	replace los_tier2 = 100
	replace los_tier2 = 0 in 3
	replace dens = 12 in 1
	replace dens = 0 in 2
	replace dens = 12 in 3
	prost_second_tier_service
	ut_check "C1 member, 12 months worked: 112"           los_tier2[1] 112
	ut_check "C2 member, no months worked: 100"           los_tier2[2] 100
	ut_check "C3 not a member: 0"                         los_tier2[3] 0

*---------------------------------------------------------------------------------------------------
* D. Contribution base of the second pillar   program: prost_funded_dc <year>
*    Rules for 2030 (those of test_funded_dc): employer 5% up to a wage of 10,000 and 8% above, plus a flat 2%;
*    employee 1%; government 0.5% plus 10 a month worked for wages up to 8,000. Ceiling 50,000.
*    The base starts at 5,000: it is the part of the wage between 5,000 and 50,000. Only members contribute.
*---------------------------------------------------------------------------------------------------
	global dc_covered_wage_max 50000
	global dc_covered_wage_min 0
	foreach p in employer employee gov {
		global dc_`p'_max_year 2030
	}
	global grow_dc_tiers    2
	global dc_thr_scale_er  1
	global dc_thr_scale_ee  1
	global dc_thr_scale_gov 1
	global dc_employer_nbrackets_2030 2
	global dc_employer_thresh_1_2030  10000
	global dc_employer_rate_1_2030    5
	global dc_employer_thresh_2_2030  1e15
	global dc_employer_rate_2_2030    8
	global dc_ssc_er 2
	global dc_employee_nbrackets_2030 1
	global dc_employee_thresh_1_2030  1e15
	global dc_employee_rate_1_2030    0
	global dc_ssc_ee 1
	global dc_gov_nbrackets_2030 1
	global dc_gov_thresh_1_2030  8000
	global dc_gov_subsidy_1_2030 10
	global dc_ssc_gov 0.5
	global dc_performance_max_year 2030
	global dc_return_gross_2030    0.05
	global dc_fees_mer_2030        0.005
	global dc_fees_flat_2030       0
	global dc_annuity_rate_2030    0.03
	global dc_annuity_indexed_2030 0
	global dc_return_is_real       0
	global pindex_inflation        4
	global dc_min_service_req      20
	global dc_retage_male          65
	global dc_retage_female        65
	global dc_retage_early_male    60
	global dc_retage_early_female  60
	global dc_early_minpen_mult    0
	global dc_early_minpen_ref_age ""
	global dc_minpen_base          0
	foreach k in age age_max age_step age_pct age_lvl yos yos_max yos_step yos_pct yos_lvl wage wage_max wage_step wage_pct wage_lvl {
		global dc_minpen_`k' 0
	}
	global dc_pension_max .
	global dc_maxpen_age_scale 0
	global dc_maxpen_age_threshold 0
	global dc_maxpen_yos_scale 0
	global dc_maxpen_yos_threshold 0
	global dc_base_above_on 1
	global dc_covered_wage_above 5000

	ut_people 4 id year dens wage status pension_class age gender los yos reference_wage life_expectancy iacc tier2 ///
		dc_covered_wage employer_ssc_rate dc_employer_ssc gov_subsidy government_ssc_rate dc_government_ssc employee_ssc_rate dc_employee_ssc ///
		dc_total_contrib dc_annuity_factor dc_annuity_factor_next dc_annuity dc_pension_elig_mincont dc_pension_elig_minpen ///
		dc_pension_elig_early dc_pension_elig_age dc_pension_elig dc_pension_minpen dc_pension_maxpen dc_pension_benefit dc_gov_pension minimum_pension
	replace id = _n
	replace year = 2030
	replace status = 1
	replace pension_class = 1
	replace gender = 1
	replace dens = 12
	replace iacc = 0
	replace age = 40
	replace los = 120
	replace yos = 10
	replace life_expectancy = 20
	replace tier2 = 1
	* D1: member, wage 6,000 -> base 1,000
	*   employer (5% + 2%) x 1000 x 12 = 840 ; employee 1% x 1000 x 12 = 120 ; government 10 x 12 + 0.5% x 1000 x 12 = 180 ; total 1140
	replace wage = 6000 in 1
	* D2: NOT a member, wage 6,000 -> no base, no contributions, no state subsidy
	replace wage = 6000 in 2
	replace tier2 = 0 in 2
	* D3: member, wage 4,000 (below the level) -> base 0 ; only the flat state subsidy 10 x 12 = 120
	replace wage = 4000 in 3
	* D4: member, wage 60,000 (above the ceiling) -> base 50,000 - 5,000 = 45,000
	*   employer (8% + 2%) x 45000 x 12 = 54000 ; employee 1% x 45000 x 12 = 5400 ; government 0.5% x 45000 x 12 = 2700 ; total 62100
	replace wage = 60000 in 4
	prost_funded_dc 2030
	sort id
	ut_check "D1 base = wage above 5,000: 1000"          dc_covered_wage[1] 1000
	ut_check "D1 employer 840"                           dc_employer_ssc[1] 840
	ut_check "D1 employee 120"                           dc_employee_ssc[1] 120
	ut_check "D1 government 180"                         dc_government_ssc[1] 180
	ut_check "D1 total 1140"                             dc_total_contrib[1] 1140
	ut_check "D2 not a member: base 0"                   dc_covered_wage[2] 0
	ut_check "D2 not a member: no contributions"         dc_total_contrib[2] 0
	ut_check "D3 wage below the level: base 0"           dc_covered_wage[3] 0
	ut_check "D3 only the flat subsidy 120"              dc_total_contrib[3] 120
	ut_check "D4 base 45,000"                            dc_covered_wage[4] 45000
	ut_check "D4 employer 54000"                         dc_employer_ssc[4] 54000
	ut_check "D4 total 62100"                            dc_total_contrib[4] 62100
	* D5: the two switches off -> the base is the wage up to the ceiling, for everybody (as before)
	global dc_base_above_on ""
	global tier2_on ""
	replace iacc = 0
	prost_funded_dc 2030
	sort id
	ut_check "D5 switches off: base of D1 = 6000"        dc_covered_wage[1] 6000
	ut_check "D5 switches off: D2 contributes 6240"      dc_total_contrib[2] 6240
	ut_check "D5 switches off: base of D4 = 50000"       dc_covered_wage[4] 50000
	global tier2_on 1
	* D6: above = first_tier_ceiling (switch 2): the base starts at the ceiling of the first pillar of the year (5,000 here),
	*     so the results are those of D1 to D4; the amount of the other way (dc_covered_wage_above) is not read
	global dc_base_above_on 2
	global db_covered_wage_max 5000
	global dc_covered_wage_above 999999
	replace iacc = 0
	prost_funded_dc 2030
	sort id
	ut_check "D6 base from the first pillar's ceiling: 1000" dc_covered_wage[1] 1000
	ut_check "D6 total 1140"                             dc_total_contrib[1] 1140
	ut_check "D6 not a member: base 0"                   dc_covered_wage[2] 0
	ut_check "D6 wage below the ceiling: base 0"         dc_covered_wage[3] 0
	ut_check "D6 base 45,000"                            dc_covered_wage[4] 45000
	* first pillar base + second pillar base = wage up to the second pillar's ceiling: 5,000 + 1,000 = 6,000 ; 5,000 + 45,000 = 50,000
	ut_check "D6 the two bases add up to the wage: 6000"   min(wage[1],${db_covered_wage_max})+dc_covered_wage[1] 6000
	ut_check "D6 the two bases add up to the ceiling: 50000" min(wage[4],${db_covered_wage_max})+dc_covered_wage[4] 50000
	global dc_base_above_on ""

*---------------------------------------------------------------------------------------------------
* E. First-pillar pension of the members   program: prost_second_tier_db (after prost_benefit_db)
*---------------------------------------------------------------------------------------------------
	global db_minpen_before_early 0
	global dc_below_min ""
	* E1-E4: split by_rate, factor 0.6, minimum on the first pillar alone
	*   E1 member, 240 months of service, 120 inside: 1000 x [1 - 0.4 x 0.5] = 800 ; minimum 500 -> 800
	*   E2 member, all the service inside: 1000 x 0.6 = 600 ; minimum 700 -> 700
	*   E3 not a member: 1000, not touched
	*   E4 member, not eligible: 0
	global tier2_factor 0.6
	global tier2_min_on_total 0
	ut_people 4 tier2 los los_tier2 db_pension_benefit_base db_pension_maxpen db_pension_minpen db_pension_elig db_pension_benefit ///
		iacc dc_annuity_factor dc_annuity db_years_early db_early_penalty
	replace tier2 = 1
	replace tier2 = 0 in 3
	replace los = 240
	replace los_tier2 = 120 in 1
	replace los_tier2 = 240 in 2
	replace los_tier2 = 0 in 3
	replace los_tier2 = 240 in 4
	replace db_pension_benefit_base = 1000
	replace db_pension_minpen = 500
	replace db_pension_minpen = 700 in 2
	replace db_pension_elig = 1
	replace db_pension_elig = 0 in 4
	replace db_pension_benefit = 1000
	replace iacc = 0
	replace dc_annuity_factor = 10
	replace dc_annuity = 0
	replace db_years_early = 0
	replace db_early_penalty = 0
	prost_second_tier_db
	ut_check "E1 half the service inside: 800"            db_pension_benefit[1] 800
	ut_check "E1 pension before minimum and maximum 800"  db_pension_benefit_base[1] 800
	ut_check "E2 all the service inside: 600, minimum 700" db_pension_benefit[2] 700
	ut_check "E3 not a member: 1000"                      db_pension_benefit[3] 1000
	ut_check "E4 member not eligible: 0"                  db_pension_benefit[4] 0
	* E5-E7: factor 1, minimum 1000 on the two pensions together
	*   E5 first pillar 600, account pension 300: top-up 1000 - 600 - 300 = 100 -> 700
	*   E6 first pillar 600, account pension 500: no top-up -> 600
	*   E7 first pillar 600, maximum 550: capped 550, account pension 300: top-up 150 -> 700
	global tier2_factor 1
	global tier2_min_on_total 1
	ut_people 3 tier2 los los_tier2 db_pension_benefit_base db_pension_maxpen db_pension_minpen db_pension_elig db_pension_benefit ///
		iacc dc_annuity_factor dc_annuity db_years_early db_early_penalty
	replace tier2 = 1
	replace los = 240
	replace los_tier2 = 240
	replace db_pension_benefit_base = 600
	replace db_pension_maxpen = 550 in 3
	replace db_pension_minpen = 1000
	replace db_pension_elig = 1
	replace iacc = 50000
	replace dc_annuity_factor = 10
	replace dc_annuity = 300
	replace dc_annuity = 500 in 2
	replace db_years_early = 0
	replace db_early_penalty = 0
	prost_second_tier_db
	ut_check "E5 minimum on the total: 600 + top-up 100"  db_pension_benefit[1] 700
	ut_check "E6 the two pensions reach the minimum: 600" db_pension_benefit[2] 600
	ut_check "E7 capped at 550, top-up 150"               db_pension_benefit[3] 700
	* E8: the same people; a pension from the account below the minimum is paid as one sum (below_minimum = lump_sum),
	*     so it does not count toward the minimum: E5 first pillar 600 + top-up 400 = 1000
	global dc_below_min 2
	global dc_below_min_mult 1
	prost_second_tier_db
	ut_check "E8 small account paid as one sum: 1000"     db_pension_benefit[1] 1000
	global dc_below_min ""
	* E9-E11: the pension expected with one more year of work (prost_second_tier_db next), factor 0.6, minimum on the
	*     first pillar alone. One more year, inside the second pillar: share = (inside + 12) / (service + 12)
	*   E9  member, 240 months, 120 inside: 1000 x [1 - 0.4 x 132/252] = 790.476190 ; minimum 500 -> 790.476190
	*   E10 member, all inside: 1000 x 0.6 = 600 ; minimum 700 -> 700
	*   E11 not a member: 1000, not touched ; this year's pension of E9 is not touched either
	global tier2_factor 0.6
	global tier2_min_on_total 0
	ut_people 3 tier2 los los_tier2 db_pension_benefit_base_next db_pension_maxpen db_pension_minpen db_pension_elig_next db_pension_benefit_next ///
		iacc dc_annuity_factor dc_annuity db_years_early_next db_early_penalty db_pension_benefit
	replace tier2 = 1
	replace tier2 = 0 in 3
	replace los = 240
	replace los_tier2 = 120 in 1
	replace los_tier2 = 240 in 2
	replace los_tier2 = 0 in 3
	replace db_pension_benefit_base_next = 1000
	replace db_pension_minpen = 500
	replace db_pension_minpen = 700 in 2
	replace db_pension_elig_next = 1
	replace db_pension_benefit_next = 1000
	replace db_pension_benefit = 555
	replace iacc = 0
	replace dc_annuity_factor = 10
	replace dc_annuity = 0
	replace db_years_early_next = 0
	replace db_early_penalty = 0
	prost_second_tier_db next
	ut_check "E9 next year, half the service inside: 790.476190" db_pension_benefit_next[1] 1000*(1-0.4*132/252)
	ut_check "E10 next year, all inside: minimum 700"            db_pension_benefit_next[2] 700
	ut_check "E11 next year, not a member: 1000"                 db_pension_benefit_next[3] 1000
	ut_check "E11 this year's pension is not touched"            db_pension_benefit[1] 555

*---------------------------------------------------------------------------------------------------
* F. Members who leave   program: prost_second_tier_pay <year> (after prost_top_up_and_lump_sum)
*---------------------------------------------------------------------------------------------------
	global tier2_min_on_total 1
	global db_lumpsum_flag 0
	local fvars "tier2 status pension_class db_pension_elig dc_pension_elig iacc dc_annuity_factor dc_annuity dc_pension_benefit pension_lumpsum gets_lumpsum db_pension_benefit_base db_pension_maxpen db_pension_minpen dc_pension_minpen db_gov_pension dc_gov_pension minimum_pension db_years_early db_early_penalty"
	* F1 member leaving with a first-pillar pension: account pension 300 on top; first pillar 600, minimum 1000 -> top-up 100
	* F2 member still working: nothing.  F3 not a member, leaving: nothing.
	* F4 member leaving without a first-pillar pension, account 50,000 (already paid as a lump sum by the block before): no pension
	ut_people 4 `fvars'
	replace tier2 = 1
	replace tier2 = 0 in 3
	replace status = 2
	replace status = 1 in 2
	replace pension_class = 1
	replace db_pension_elig = 1
	replace db_pension_elig = 0 in 4
	replace dc_pension_elig = 0
	replace iacc = 36000
	replace iacc = 50000 in 4
	replace dc_annuity_factor = 10
	replace dc_annuity = 300
	replace dc_pension_benefit = 0
	replace pension_lumpsum = 0
	replace pension_lumpsum = 50000 in 4
	replace gets_lumpsum = 0
	replace gets_lumpsum = 1 in 4
	replace db_pension_benefit_base = 600
	replace db_pension_minpen = 1000
	replace db_gov_pension = 400
	replace dc_gov_pension = 0
	replace minimum_pension = 1
	replace db_years_early = 0
	replace db_early_penalty = 0
	prost_second_tier_pay 2030
	ut_check "F1 pension from the account 300"            dc_pension_benefit[1] 300
	ut_check "F1 top-up on the total 100"                 db_gov_pension[1] 100
	ut_check "F1 flagged as minimum pension"              minimum_pension[1] 1
	ut_check "F1 no lump sum"                             pension_lumpsum[1] 0
	ut_check "F2 still working: no pension from the account" dc_pension_benefit[2] 0
	ut_check "F3 not a member: no pension from the account"  dc_pension_benefit[3] 0
	ut_check "F3 not a member: top-up not touched"        db_gov_pension[3] 400
	ut_check "F4 no first-pillar pension: no account pension" dc_pension_benefit[4] 0
	ut_check "F4 account as lump sum 50000"               pension_lumpsum[4] 50000
	* F5: the first pillar pays a lump sum of its own (8,000, which replaced the account): the account is added -> 58,000
	global db_lumpsum_flag 1
	replace pension_lumpsum = 8000 in 4
	prost_second_tier_pay 2030
	ut_check "F5 first-pillar lump sum plus the account"  pension_lumpsum[4] 58000
	ut_check "F5 gets a lump sum"                         gets_lumpsum[4] 1
	global db_lumpsum_flag 0
	* F6: below_minimum = lump_sum. F1's account pension 300 is below the minimum 1000: the account 36,000 is paid as one sum,
	*     no pension from the account, top-up of the first pillar 1000 - 600 = 400
	global dc_below_min 2
	global dc_below_min_mult 1
	replace pension_lumpsum = 0 in 1
	prost_second_tier_pay 2030
	ut_check "F6 small account: no pension from it"       dc_pension_benefit[1] 0
	ut_check "F6 small account paid as one sum 36000"     pension_lumpsum[1] 36000
	ut_check "F6 top-up 400"                              db_gov_pension[1] 400
	* F7-F8: a funded scheme that stands alone (no second pillar), below_minimum = lump_sum, minimum 1000
	*   F7 annuity 400 < 1000: account 80,000 as one sum, no pension, no top-up.  F8 annuity 1200: keeps the pension
	global tier2_on ""
	ut_people 2 `fvars'
	replace status = 2
	replace pension_class = 2
	replace dc_pension_elig = 1
	replace db_pension_elig = 0
	replace iacc = 80000
	replace dc_annuity_factor = 10
	replace dc_annuity = 400 in 1
	replace dc_annuity = 1200 in 2
	replace dc_pension_minpen = 1000
	replace dc_pension_benefit = 1000 in 1
	replace dc_pension_benefit = 1200 in 2
	replace dc_gov_pension = 600 in 1
	replace dc_gov_pension = 0 in 2
	replace minimum_pension = 1 in 1
	replace minimum_pension = 0 in 2
	replace pension_lumpsum = 0
	replace gets_lumpsum = 0
	prost_second_tier_pay 2030
	ut_check "F7 stand-alone, small: lump sum 80000"      pension_lumpsum[1] 80000
	ut_check "F7 no pension"                              dc_pension_benefit[1] 0
	ut_check "F7 no top-up"                               dc_gov_pension[1] 0
	ut_check "F7 flagged as lump sum"                     gets_lumpsum[1] 1
	ut_check "F8 annuity above the minimum: pension kept" dc_pension_benefit[2] 1200
	ut_check "F8 no lump sum"                             gets_lumpsum[2] 0
	global dc_below_min ""

*---------------------------------------------------------------------------------------------------
* G. Non-contributory pension   programs: prost_non_contributory_amount <year>, prost_non_contributory <year>
*---------------------------------------------------------------------------------------------------
	global nc_on 1
	* G1: amount of the year. Table: 100 in 2025, 110 in 2026; then it grows with prices (4% a year).
	*     2025: 100 ; 2026: 110 ; 2027: 110 x 1.04 = 114.4 ; 2028: 114.4 x 1.04 = 118.976
	global startyear 2025
	global nc_min_year 2025
	global nc_max_year 2026
	global nc_amount_tbl_2025 100
	global nc_amount_tbl_2026 110
	global nc_threshold_tbl_2025 .
	global nc_threshold_tbl_2026 .
	global grow_nc 1
	global pindex_inflation 4
	forvalues y = 2025/2028 {
		prost_non_contributory_amount `y'
	}
	ut_check "G1 amount 2025 from the table: 100"         ${nc_amount_y_2025} 100
	ut_check "G1 amount 2026 from the table: 110"         ${nc_amount_y_2026} 110
	ut_check "G1 amount 2027 with prices: 114.4"          ${nc_amount_y_2027} 114.4
	ut_check "G1 amount 2028 with prices: 118.976"        ${nc_amount_y_2028} 118.976
	* G2-G4: number and spending in 2030. Ages: men 65, women 60. Population of the age 1,000. Amount 200 a month, 12 payments.
	*   Pension stock (each record stands for 100 people):
	*     man 70 with a pension of 800 ; woman 62 with 300 ; man 64 with 900 (below the age) ; man 80, died this year ;
	*     woman 75, lump sum only (no pension) ; man 66 with a pension of 0
	*   People of the age with a pension: 200 (the first two)
	global nc_age_male 65
	global nc_age_female 60
	global nc_pop_2030 1000
	global nc_amount_y_2030 200
	global nc_threshold_y_2030 500
	global nc_pay_periods 12
	ut_people 6 status pension_benefit gender age weight
	replace weight = 100
	replace status = 1
	replace status = 99 in 4
	replace gender = 1
	replace gender = 2 in 2
	replace gender = 2 in 5
	replace age = 70 in 1
	replace age = 62 in 2
	replace age = 64 in 3
	replace age = 80 in 4
	replace age = 75 in 5
	replace age = 66 in 6
	replace pension_benefit = 800 in 1
	replace pension_benefit = 300 in 2
	replace pension_benefit = 900 in 3
	replace pension_benefit = 700 in 4
	replace pension_benefit = 0 in 6
	* G2 switch 2 (no_pension): 1000 - 200 = 800 pensions ; spending 800 x 200 x 12 = 1,920,000
	global nc_paid_to 2
	prost_non_contributory 2030
	ut_check "G2 people of the age with a pension: 200"   ${nc_npens_2030} 200
	ut_check "G2 no_pension: 800 pensions"                ${nc_n_2030} 800
	ut_check "G2 no_pension: spending 1,920,000"          ${nc_spend_2030} 1920000
	* G3 switch 1 (everyone): 1000 pensions ; spending 2,400,000
	global nc_paid_to 1
	prost_non_contributory 2030
	ut_check "G3 everyone: 1000 pensions"                 ${nc_n_2030} 1000
	ut_check "G3 everyone: spending 2,400,000"            ${nc_spend_2030} 2400000
	* G4 switch 3 (pension below 500): only the man with 800 is at or above -> 1000 - 100 = 900 ; spending 2,160,000
	global nc_paid_to 3
	prost_non_contributory 2030
	ut_check "G4 pension below 500: 900 pensions"         ${nc_n_2030} 900
	ut_check "G4 pension below 500: spending 2,160,000"   ${nc_spend_2030} 2160000

*---------------------------------------------------------------------------------------------------
* H. Financing columns   programs: prost_second_tier_financing, prost_non_contributory_financing
*    2030: old-age spending 1000 of which 300 from accounts ; survivors 100 ; revenue 2000 ; contributions to the
*    accounts 150 (employee) + 250 (employer), carve-out -> revenue 1600 ; first-pillar spending 700 + 100 = 800
*---------------------------------------------------------------------------------------------------
	global tier2_on 1
	global tier2_carve_out 1
	global t2_sdc_2030 300
	ut_people 1 year spend_oldage spend_survivor spend_other spend_death_grant revenue spending dc_contrib_employee dc_contrib_employer
	replace year = 2030
	replace spend_oldage = 1000
	replace spend_survivor = 100
	replace spend_other = 0
	replace spend_death_grant = 0
	replace revenue = 2000
	replace spending = 1100
	replace dc_contrib_employee = 150
	replace dc_contrib_employer = 250
	prost_second_tier_financing
	ut_check "H1 pensions paid from accounts 300"         spend_oldage_accounts[1] 300
	ut_check "H1 first-pillar old-age spending 700"       spend_oldage_first_pillar[1] 700
	ut_check "H1 carve-out 400"                           revenue_carve_out[1] 400
	ut_check "H1 first-pillar revenue 1600"               revenue[1] 1600
	ut_check "H1 first-pillar spending 800"               spending[1] 800
	prost_non_contributory_financing
	ut_check "H2 non-contributory: number in the report"  nc_n[1] 900
	ut_check "H2 non-contributory: spending in the report" nc_spend[1] 2160000
	ut_check "H2 non-contributory: population of the age" nc_population[1] 1000

*---------------------------------------------------------------------------------------------------
* I. Contribution wage bill of the first pillar   program: prost_second_tier_wage_bill <wage bill> <months>
*    With a second pillar the first pillar takes its rates on the wage inside its own floor and ceiling.
*    Weight 2, 12 payments a year. Before the call the wage bill is the one of the engine (the whole wage).
*    I1 wage 8000, first-pillar ceiling 5000, 12 months: 2 x 5000 x 12 x 12 / 12 = 120000 (engine: 192000)
*    I2 wage 3000 (below the ceiling), 6 months: 2 x 3000 x 6 x 12 / 12 = 36000
*    I3 no months that pay contributions: not touched (missing)
*    I4 switch off: the whole wage of I1, 192000
*---------------------------------------------------------------------------------------------------
	global tier2_on 1
	global db_pay_periods 12
	ut_people 3 weight wage db_covered_wage cm cwb
	replace weight = 2
	replace wage = 8000 in 1
	replace wage = 3000 in 2
	replace wage = 4000 in 3
	replace db_covered_wage = 5000 in 1
	replace db_covered_wage = 3000 in 2
	replace cm = 12 in 1
	replace cm = 6 in 2
	replace cm = 0 in 3
	replace cwb = weight * wage * cm * ${db_pay_periods} / 12 if cm > 0 & !missing(wage)
	prost_second_tier_wage_bill cwb cm
	ut_check "I1 wage above the first-pillar ceiling: 120000" cwb[1] 120000
	ut_check "I2 wage below the ceiling: 36000"               cwb[2] 36000
	ut_check "I3 no months: not touched"                      cwb[3] .
	global tier2_on ""
	replace cwb = weight * wage * cm * ${db_pay_periods} / 12 if cm > 0 & !missing(wage)
	prost_second_tier_wage_bill cwb cm
	ut_check "I4 switch off: the whole wage 192000"           cwb[1] 192000

	* Leave the switches off for any test that follows
	foreach g in tier2_on tier2_member_rule tier2_member_year tier2_factor tier2_min_on_total tier2_carve_out dc_base_above_on dc_below_min nc_on {
		global `g' ""
	}
