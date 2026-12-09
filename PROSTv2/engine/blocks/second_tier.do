*===================================================================================================
* PROSTv2 engine module: blocks/second_tier.do                                [Marola, 6 Dec 2026]
* Purpose : Multi-pillar systems. A second pillar (the funded scheme) whose pension is paid together
*           with the pension of the first pillar (the DB scheme): rule  links: - {type: second_tier}.
*           Everybody is in the first pillar (pension_class = 1), which keeps deciding ages, minimum
*           service, retirement and the reference wage. Members of the second pillar (tier2 = 1) also
*           contribute to an account and receive its pension on top.
*           Two ways to split the contributions (links.split):
*             by_wage_band  the second pillar takes its rates on the part of the wage between a level
*                           and its ceiling (contribution_base.above of the funded scheme);
*                           above: first_tier_ceiling = the level is the ceiling of the first pillar of the year
*                           (dc_base_above_on = 2), so the two bases meet exactly; an amount = dc_base_above_on 1;
*             by_rate       both pillars take their rates on the same wage; the first-pillar pension of
*                           a member is  pension x [1 - (1 - factor) x service in the second pillar / service].
*           Also here, because it uses the same variables: funded_dc.payout.below_minimum = lump_sum
*           (a pension from the account below the minimum pension is paid as one sum), also for a
*           funded scheme that stands alone.
* Switches: tier2_on, tier2_split, tier2_factor, tier2_carve_out, tier2_min_on_total, tier2_member_rule,
*           tier2_member_year, dc_base_above_on, dc_below_min, dc_below_min_mult. The compiler writes them
*           only when the rules use them: with none of them every program below exits at its first line
*           and the run is the same as before.
* Programs (where run_model.do calls them):
*   prost_load_second_tier        after the rule tables are loaded
*   prost_second_tier_setup       after the base-year affiliates are set up
*   prost_second_tier_year        start of the year, after prost_year_params_dc
*   prost_second_tier_entrants    after prost_new_affiliates
*   prost_second_tier_service     after prost_labour_market_and_wages
*   prost_second_tier_db          after prost_benefit_db; and with the word next after prost_expected_benefit_next_year
*   prost_second_tier_index       after prost_threshold_indexation
*   prost_second_tier_pay         after prost_top_up_and_lump_sum
*   prost_second_tier_wage_bill   inside prost_affiliate_inyear (contribution wage bill of the first pillar)
*   prost_second_tier_report      pension loop, before prost_pensioner_inyear
*   prost_second_tier_financing   inside prost_financing, after revenue and spending are computed
* Not in this version: survivors of the second pillar (the account at death); the retirement model does
*           not see the account of a member; a person who chose the second pillar during the career
*           needs the columns second_tier and los_second_tier in the base-year file.
*===================================================================================================

*---------------------------------------------------------------------------------------------------
* The wage level where the base of the funded scheme starts, by year (contribution_base.above)
*---------------------------------------------------------------------------------------------------
capture program drop prost_load_second_tier
program define prost_load_second_tier
	if "${dc_base_above_on}" != "1" exit
	preserve
		use ${dc_contributions_db}, clear
		capture confirm variable covered_wage_above
		if _rc {
			display as error "dc_contributions.csv has no column covered_wage_above: compile the scenario again"
			exit 459
		}
		// wage_unit_value is already in local currency a month (load/rules_dc.do)
		generate double above_covered = wage_unit_value * covered_wage_above
		quietly levelsof year, local(yrs)
		foreach y of local yrs {
			quietly summarize above_covered if year == `y', meanonly
			global dc_above_covered_`y' = r(mean)
		}
	restore
end

*---------------------------------------------------------------------------------------------------
* Base year: who is a member of the second pillar, and the service inside it so far
*---------------------------------------------------------------------------------------------------
capture program drop prost_second_tier_setup
program define prost_second_tier_setup
	if "${tier2_on}" != "1" exit
	quietly {
		// Members: the column second_tier of the base-year file (0/1) if it has one; otherwise the membership rule
		// of the funded scheme (0 = everybody, 1 = first contribution from a year, 2 = born from a year)
		capture confirm variable second_tier
		if !_rc {
			generate byte tier2 = (second_tier == 1)
		}
		else {
			generate byte tier2 = 1
			if ${tier2_member_rule} == 1 replace tier2 = (start_year >= ${tier2_member_year})
			if ${tier2_member_rule} == 2 replace tier2 = (yob >= ${tier2_member_year})
		}
		// Everybody is in the first pillar
		replace pension_class = 1
		// Months of service inside the second pillar: the column los_second_tier of the base-year file if it has one;
		// otherwise all the service of a member (with the membership rules a member is one from the first contribution)
		capture confirm variable los_second_tier
		if !_rc generate double los_tier2 = cond(tier2 == 1, min(max(los_second_tier, 0), los), 0)
		else    generate double los_tier2 = cond(tier2 == 1, los, 0)
		replace los_tier2 = 0 if missing(los_tier2)
		// An account of a person who is not a member receives no contributions from now on
		count if tier2 == 1
		local n_in = r(N)
		count
		noisily display as text "Second pillar: " `n_in' " of " r(N) " base-year affiliates are members"
	}
end

*---------------------------------------------------------------------------------------------------
* Start of the year: the wage level where the base of the funded scheme starts
*---------------------------------------------------------------------------------------------------
capture program drop prost_second_tier_year
program define prost_second_tier_year
	args yr
	if "${dc_base_above_on}" != "1" exit
	// From the compiled table while it has a row for the year; after that the running value, grown at the end of
	// each year like the ceiling (prost_second_tier_index)
	if `yr' <= ${dc_contributions_max_year} | `yr' == ${startyear} {
		local y = min(`yr', ${dc_contributions_max_year})
		global dc_covered_wage_above = ${dc_above_covered_`y'}
	}
end

*---------------------------------------------------------------------------------------------------
* New affiliates of the year
*---------------------------------------------------------------------------------------------------
capture program drop prost_second_tier_entrants
program define prost_second_tier_entrants
	args yr
	if "${tier2_on}" != "1" exit
	quietly {
		// The rows added this year have no value yet
		if ${tier2_member_rule} == 0 replace tier2 = 1 if missing(tier2)
		if ${tier2_member_rule} == 1 replace tier2 = (start_year >= ${tier2_member_year}) if missing(tier2)
		if ${tier2_member_rule} == 2 replace tier2 = ((`yr' - age) >= ${tier2_member_year}) if missing(tier2)
		// Service inside the second pillar starts at zero for a new affiliate. The engine does not keep the 6 months it gives
		// at entry: service after the first year is the months worked in it (los = los_last + dens, with los_last = 0 for a
		// new affiliate; sim/roll_forward.do and sim/labour_market_and_wages.do). Checked on the run TST_below of 6 Dec 2026:
		// with the 6 months counted here, service inside was 6 months above service for every new affiliate.
		replace los_tier2 = 0 if missing(los_tier2)
		replace pension_class = 1 if pension_class != 1
	}
end

*---------------------------------------------------------------------------------------------------
* Service inside the second pillar: the months contributed this year
*---------------------------------------------------------------------------------------------------
capture program drop prost_second_tier_service
program define prost_second_tier_service
	if "${tier2_on}" != "1" exit
	quietly replace los_tier2 = los_tier2 + dens if tier2 == 1 & !missing(dens)
end

*---------------------------------------------------------------------------------------------------
* First-pillar pension of the members.
*   prost_second_tier_db        after prost_benefit_db: the pension of this year
*   prost_second_tier_db next   after prost_expected_benefit_next_year: the pension expected with one more year of
*                               work (the _next variables), by the same rule, so that the retirement model compares
*                               like with like. One more year of service, inside the second pillar; the pension from
*                               the account is the one of this year; the early reduction of the minimum uses
*                               db_early_penalty (a special early route with its own reduction is not followed).
*---------------------------------------------------------------------------------------------------
capture program drop prost_second_tier_db
program define prost_second_tier_db
	args next
	if "${tier2_on}" != "1" exit
	local s ""
	local add 0
	if "`next'" == "next" {
		local s "_next"
		local add 12
	}
	quietly {
		// by_rate: service inside the second pillar earns the factor, service before it the full rate
		if ${tier2_factor} < 1 {
			tempvar share
			generate double `share' = cond(los + `add' > 0, min(max((los_tier2 + `add') / (los + `add'), 0), 1), 0) if tier2 == 1
			replace db_pension_benefit_base`s' = db_pension_benefit_base`s' * (1 - (1 - ${tier2_factor}) * `share') if tier2 == 1 & !missing(db_pension_benefit_base`s')
		}
		// The minimum of the first pillar, as in prost_benefit_db
		local minpen "db_pension_minpen"
		if "${db_minpen_before_early}" == "1" local minpen "(db_pension_minpen * max(1 - db_years_early`s' * db_early_penalty, 0))"
		tempvar capped acct
		generate double `capped' = min(db_pension_benefit_base`s', db_pension_maxpen) if tier2 == 1
		// Pension the account buys this year (zero when it would be paid as one sum)
		generate double `acct' = cond(iacc > 0 & dc_annuity_factor > 0 & !missing(dc_annuity), dc_annuity, 0) if tier2 == 1
		if "${dc_below_min}" == "2" replace `acct' = 0 if tier2 == 1 & `acct' < ${dc_below_min_mult} * db_pension_minpen & !missing(db_pension_minpen)
		// minimum_on: total = the top-up is the minimum less the two pensions together; first_tier = less the first pillar's
		if ${tier2_min_on_total} == 1 replace db_pension_benefit`s' = (`capped' + max(`minpen' - `capped' - `acct', 0)) * db_pension_elig`s' if tier2 == 1
		else                          replace db_pension_benefit`s' = max(`capped', `minpen') * db_pension_elig`s' if tier2 == 1
		replace db_pension_benefit`s' = 0 if tier2 == 1 & db_pension_elig`s' != 1
	}
end

*---------------------------------------------------------------------------------------------------
* End of the year: the wage level where the base starts grows like the ceiling of the funded scheme
*---------------------------------------------------------------------------------------------------
capture program drop prost_second_tier_index
program define prost_second_tier_index
	args yr
	if "${dc_base_above_on}" != "1" exit
	prost_grow dc_covered_wage_above ${grow_dc_covered}
end

*---------------------------------------------------------------------------------------------------
* Members who leave this year (status 2): the pension from the account, the top-up and the lump sums
* (after prost_top_up_and_lump_sum). Also the lump sum below the minimum of a funded scheme that stands alone.
*---------------------------------------------------------------------------------------------------
capture program drop prost_second_tier_pay
program define prost_second_tier_pay
	args yr
	if "${tier2_on}" != "1" & "${dc_below_min}" != "2" exit
	quietly {
		if "${tier2_on}" == "1" {
			local minpen "db_pension_minpen"
			if "${db_minpen_before_early}" == "1" local minpen "(db_pension_minpen * max(1 - db_years_early * db_early_penalty, 0))"
			tempvar acct small capped
			generate double `acct' = cond(iacc > 0 & dc_annuity_factor > 0 & !missing(dc_annuity), dc_annuity, 0) if tier2 == 1 & status == 2
			// payout.below_minimum = lump_sum: a pension from the account below the minimum pension is paid as one sum
			generate byte `small' = 0
			if "${dc_below_min}" == "2" replace `small' = 1 if tier2 == 1 & status == 2 & db_pension_elig == 1 & iacc > 0 & `acct' < ${dc_below_min_mult} * db_pension_minpen & !missing(db_pension_minpen)
			// With a first-pillar pension: the account pays a pension on top, unless it is small
			replace dc_pension_benefit = `acct' if tier2 == 1 & status == 2 & db_pension_elig == 1 & `small' == 0
			replace dc_pension_benefit = 0      if tier2 == 1 & status == 2 & (db_pension_elig != 1 | `small' == 1)
			replace pension_lumpsum = cond(missing(pension_lumpsum), 0, pension_lumpsum) + iacc if tier2 == 1 & status == 2 & `small' == 1
			// Without a first-pillar pension: the account is paid as one sum. prost_top_up_and_lump_sum already pays it,
			// except when the first pillar pays a lump sum of its own (it then replaced the account): add the account
			if "${db_lumpsum_flag}" == "1" {
				replace pension_lumpsum = cond(missing(pension_lumpsum), 0, pension_lumpsum) + iacc if tier2 == 1 & status == 2 & db_pension_elig != 1 & iacc > 0 & !missing(iacc)
				replace gets_lumpsum = 1 if tier2 == 1 & status == 2 & db_pension_elig != 1 & pension_lumpsum > 0 & !missing(pension_lumpsum)
			}
			// Top-up of the minimum on the two pensions together
			if ${tier2_min_on_total} == 1 {
				generate double `capped' = min(db_pension_benefit_base, db_pension_maxpen) if tier2 == 1 & status == 2
				replace db_gov_pension  = max(`minpen' - `capped' - dc_pension_benefit, 0) if tier2 == 1 & status == 2 & db_pension_elig == 1
				replace minimum_pension = (db_gov_pension > 0) if tier2 == 1 & status == 2 & db_pension_elig == 1
			}
		}
		// A funded scheme that stands alone: its own minimum pension is the threshold
		if "${tier2_on}" != "1" & "${dc_below_min}" == "2" {
			tempvar small2
			generate byte `small2' = pension_class == 2 & status == 2 & dc_pension_elig == 1 & iacc > 0 & dc_annuity < ${dc_below_min_mult} * dc_pension_minpen & !missing(dc_annuity, dc_pension_minpen)
			replace pension_lumpsum    = iacc if `small2' == 1
			replace dc_pension_benefit = 0    if `small2' == 1
			replace dc_gov_pension     = 0    if `small2' == 1
			replace minimum_pension    = 0    if `small2' == 1
			replace gets_lumpsum       = 1    if `small2' == 1
		}
	}
end

*---------------------------------------------------------------------------------------------------
* Contribution wage bill of the first pillar: the wage inside the floor and the ceiling of the first pillar
* (without a second pillar the engine takes the whole wage, as before)
*---------------------------------------------------------------------------------------------------
capture program drop prost_second_tier_wage_bill
program define prost_second_tier_wage_bill
	args cwb cm
	if "${tier2_on}" != "1" exit
	quietly replace `cwb' = weight * db_covered_wage * `cm' * ${db_pay_periods} / 12 if `cm' > 0 & !missing(`cm') & !missing(db_covered_wage)
end

*---------------------------------------------------------------------------------------------------
* Pension loop: old-age pensions paid from accounts this year (the second-pillar part of the pensions)
*---------------------------------------------------------------------------------------------------
capture program drop prost_second_tier_report
program define prost_second_tier_report
	args yr
	if "${tier2_on}" != "1" exit
	quietly {
		tempvar a
		generate double `a' = weight * dc_pension_benefit * ${db_pay_periods} if status != 99 & !missing(pension_benefit) & pension_type == 1 & !missing(dc_pension_benefit)
		summarize `a', meanonly
		global t2_sdc_`yr' = r(sum)
	}
end

*---------------------------------------------------------------------------------------------------
* Financing.csv: the first pillar apart from the accounts. Called inside prost_financing with the report in memory.
*   spend_oldage_accounts      old-age pensions paid from accounts (the second-pillar part)
*   spend_oldage_first_pillar  old-age pensions paid by the first pillar (spend_oldage less the above)
*   revenue_carve_out          contributions to the accounts taken out of the first pillar's revenue (carve_out; 0 with add_on)
*   revenue and spending become those of the first pillar; the dc_ contribution columns are those of the members.
*---------------------------------------------------------------------------------------------------
capture program drop prost_second_tier_financing
program define prost_second_tier_financing
	if "${tier2_on}" != "1" exit
	quietly {
		generate double spend_oldage_accounts = 0
		levelsof year, local(yrs)
		foreach y of local yrs {
			if "${t2_sdc_`y'}" != "" replace spend_oldage_accounts = ${t2_sdc_`y'} if year == `y'
		}
		generate double spend_oldage_first_pillar = spend_oldage - spend_oldage_accounts
		generate double revenue_carve_out = 0
		if ${tier2_carve_out} == 1 replace revenue_carve_out = dc_contrib_employee + dc_contrib_employer
		replace revenue  = revenue - revenue_carve_out
		replace spending = spend_oldage_first_pillar + spend_survivor + spend_other + spend_death_grant
	}
end
