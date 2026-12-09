*===================================================================================================
* PROSTv2 engine module: blocks/non_contributory.do                           [Marola, 6 Dec 2026]
* Purpose : Non-contributory pension (pillar zero): a scheme of type basic in the rules. One amount a
*           month for the people of the age, with the switch basic.paid_to:
*             1 everyone       universal: everybody of the age, pensioners included
*             2 no_pension     only people who receive no contributory pension; anyone with a pension
*                              of any amount gets nothing
*             3 pension_below  paid in full to people whose pension is below an amount; nothing at or
*                              above it
*           Number of pensions of the year (basic.coverage = population):
*             1  population of the age
*             2  population of the age less the people of the age with a contributory pension
*             3  population of the age less the people of the age with a pension at or above the amount
*           The population is the population file of the run, so people who never contributed are
*           counted. People with a contributory pension are the records of the pension stock alive in
*           the year, of every type (old age, disability, survivors), with a pension above zero.
* Switches: nc_on, nc_paid_to, nc_age_male, nc_age_female, grow_nc, nc_pay_periods; table nc_pension.csv (amount and
*           threshold by year). The compiler writes them only when the rules have a basic scheme: with
*           none every program below exits at its first line.
* Outputs : Financing.csv columns nc_population, nc_with_pension, nc_n, nc_amount, nc_spend (and
*           nc_spend_pct_gdp). The spending is not part of the scheme's spending or balance.
* Programs (where run_model.do calls them):
*   prost_load_non_contributory        after the rule tables are loaded
*   prost_non_contributory_amount      affiliate loop, after prost_threshold_indexation
*   prost_non_contributory             pension loop, before prost_pensioner_inyear
*   prost_non_contributory_financing   inside prost_financing
*   prost_non_contributory_gdp         inside prost_financing, after GDP is merged
* Not in this version: no records of the non-contributory pension by person (so it is not in the
*           Pensioner files or in the results by decile); a person with two contributory pensions is
*           counted twice among the people with a pension; coverage = members; gradual reduction.
*===================================================================================================

*---------------------------------------------------------------------------------------------------
* Amount and threshold by year, and the population of the age by year
*---------------------------------------------------------------------------------------------------
capture program drop prost_load_non_contributory
program define prost_load_non_contributory
	if "${nc_on}" != "1" exit
	preserve
		import delimited using "${paramdir}/nc_pension.csv", clear asdouble varnames(1) case(preserve) encoding("utf-8")
		// An empty threshold column (paid_to everyone or no_pension) can be read as text
		capture confirm numeric variable nc_threshold
		if _rc destring nc_threshold, replace force
		// Whole numbers are read as integers: keep full precision once they are amounts in currency
		recast double nc_amount nc_threshold
		// Every amount to local currency a month, with the unit given for it
		prost_to_currency ${db_wageunits_db} nc_amount nc_threshold
		quietly summarize year, meanonly
		global nc_max_year = r(max)
		global nc_min_year = r(min)
		quietly levelsof year, local(yrs)
		foreach y of local yrs {
			foreach v in nc_amount nc_threshold {
				quietly summarize `v' if year == `y', meanonly
				global `v'_tbl_`y' = r(mean)
			}
		}
		// Population of the age, by year (the population file of the run, already extended to the last year)
		use ${population_database}, clear
		capture confirm variable variable
		if _rc == 0 keep if variable == "population"		// as load/labour_market.do
		keep if (gender == 1 & age >= ${nc_age_male}) | (gender == 2 & age >= ${nc_age_female})
		collapse (sum) pop, by(year)
		quietly levelsof year, local(yrs)
		foreach y of local yrs {
			quietly summarize pop if year == `y', meanonly
			global nc_pop_`y' = r(sum)
		}
	restore
	noisily display as text "Non-contributory pension (${nc_label}): switch paid_to = ${nc_paid_to} (1 everyone, 2 no pension, 3 pension below an amount)"
end

*---------------------------------------------------------------------------------------------------
* Affiliate loop, after prost_threshold_indexation: the amount of the year. From the table while it has
* a row for the year; after that last year's amount grown by basic.after_last_step, like every other amount.
*---------------------------------------------------------------------------------------------------
capture program drop prost_non_contributory_amount
program define prost_non_contributory_amount
	args yr
	if "${nc_on}" != "1" exit
	if `yr' <= ${nc_max_year} | `yr' == ${startyear} {
		local y = max(min(`yr', ${nc_max_year}), ${nc_min_year})
		global nc_amount    = ${nc_amount_tbl_`y'}
		global nc_threshold = ${nc_threshold_tbl_`y'}
	}
	global nc_amount_y_`yr'    = ${nc_amount}
	global nc_threshold_y_`yr' = ${nc_threshold}
	// The value for next year (kept only after the last year of the table)
	prost_grow nc_amount ${grow_nc}
	if "${nc_threshold}" != "." & "${nc_threshold}" != "" prost_grow nc_threshold ${grow_nc}
end

*---------------------------------------------------------------------------------------------------
* Pension loop, before prost_pensioner_inyear: number of pensions and spending of the year
*---------------------------------------------------------------------------------------------------
capture program drop prost_non_contributory
program define prost_non_contributory
	args yr
	if "${nc_on}" != "1" exit
	if "${nc_pop_`yr'}" == "" {
		display as error "Non-contributory pension: the population file has no year `yr'"
		exit 459
	}
	quietly {
		tempvar inage w
		// People of the age with a contributory pension in payment this year
		generate byte `inage' = status != 99 & !missing(pension_benefit) & pension_benefit > 0 & ///
			((gender == 1 & age >= ${nc_age_male}) | (gender == 2 & age >= ${nc_age_female}))
		generate double `w' = weight if `inage' == 1
		summarize `w', meanonly
		local n_pens = r(sum)
		// ... and those with a pension at or above the amount (paid_to = pension_below)
		local n_high = 0
		if ${nc_paid_to} == 3 {
			replace `w' = .
			replace `w' = weight if `inage' == 1 & pension_benefit >= ${nc_threshold_y_`yr'}
			summarize `w', meanonly
			local n_high = r(sum)
		}
		local pop = ${nc_pop_`yr'}
		local n = `pop'
		if ${nc_paid_to} == 2 local n = max(`pop' - `n_pens', 0)
		if ${nc_paid_to} == 3 local n = max(`pop' - `n_high', 0)
		global nc_npens_`yr' = `n_pens'
		global nc_n_`yr'     = `n'
		global nc_spend_`yr' = `n' * ${nc_amount_y_`yr'} * ${nc_pay_periods}		// payments a year: payment.periods_per_year of the basic scheme (12 when not given)
	}
end

*---------------------------------------------------------------------------------------------------
* Financing.csv: the columns of the non-contributory pension (called inside prost_financing)
*---------------------------------------------------------------------------------------------------
capture program drop prost_non_contributory_financing
program define prost_non_contributory_financing
	if "${nc_on}" != "1" exit
	quietly {
		foreach v in nc_population nc_with_pension nc_n nc_amount nc_spend {
			generate double `v' = .
		}
		levelsof year, local(yrs)
		foreach y of local yrs {
			if "${nc_n_`y'}" != "" {
				replace nc_population   = ${nc_pop_`y'}      if year == `y'
				replace nc_with_pension = ${nc_npens_`y'}    if year == `y'
				replace nc_n            = ${nc_n_`y'}        if year == `y'
				replace nc_amount       = ${nc_amount_y_`y'} if year == `y'
				replace nc_spend        = ${nc_spend_`y'}    if year == `y'
			}
		}
	}
end

capture program drop prost_non_contributory_gdp
program define prost_non_contributory_gdp
	if "${nc_on}" != "1" exit
	quietly generate double nc_spend_pct_gdp = 100 * nc_spend / (gdp_lcu_billions * 1e9)
end
