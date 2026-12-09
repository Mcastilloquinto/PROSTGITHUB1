*===================================================================================================
* PROSTv2 engine module: sim/retirement.do
* Purpose : Retirement: pension wealth, behaviour (when eligible / model / rate table), job-category ages, anchor, mandatory age.
* Inputs  : retirement_rule, models and tables, too_old_to_retire, retire_no_hope, retire_if_inactive
* Outputs : status = 2, retire_prob
* Origin  : legacy engine lines 3755-3955, copied verbatim on 16 Nov 2026.
* Program : prost_retirement <year>. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
*===================================================================================================
capture program drop prost_retirement
program define prost_retirement
	args yr
		************************************************************************
		************************************************************************
		timer off 15
		timer on 16
		//	Stage 11 - Retirement decision
		//	Note: People retire if they have enough contributions to retire and are eligible
		//	If there is a benefit to working longer, they will work longer
		// Limitation: the decision does not weigh the net present value of the pension against life expectancy
				
		
		// Step 1: Annuity factor at current age
		// PV of $1/year for remaining life expectancy
		// Correction 1 (Marola, 5 Nov 2026; folded in 23 Nov 2026): the spread i - g keeps its sign. With
		// max(i - g, annuity_min_spread) the factor came out negative when indexation exceeds the discount rate
		// (Mexico: 5-6% against 3%). When i = g (within annuity_min_spread) the factor is its limit T / (1 + i).
		local r_db_adj = ${db_discount_rate} - ${mpi_rate}
		if abs(`r_db_adj') >= ${annuity_min_spread} {
			replace db_annuity_factor 		= (1 - ((1 + ${mpi_rate}) / (1 + ${db_discount_rate}))^(life_expectancy)) 		/ `r_db_adj'
			replace db_annuity_factor_next  = (1 - ((1 + ${mpi_rate}) / (1 + ${db_discount_rate}))^(life_expectancy - 1))	/ `r_db_adj'
		}
		else {
			replace db_annuity_factor 		= life_expectancy / (1 + ${db_discount_rate})
			replace db_annuity_factor_next  = (life_expectancy - 1) / (1 + ${db_discount_rate})
		}

		
		// Step 2: Pension wealth TODAY
		// Generate indicator of pension wealth
		replace pension_wealth = iacc   if pension_class == 2
		replace pension_wealth = db_pension_benefit * db_annuity_factor if pension_class == 1


		// Step 3: Pension wealth ONE YEAR FROM NOW
		// DC: balance grows + one year of contributions (scaled by density)
		replace pension_wealth_next = ( iacc * (1 + ${dc_net_return}) + contribution_density * dc_contributions) if pension_class == 2
		// DB: one more year of accrual, but annuity factor falls (older at retirement)
		replace pension_wealth_next = db_pension_benefit_next * db_annuity_factor_next if pension_class == 1


		// Step 4: Accrual and implicit tax rate
		// Annual pension benefit if retiring now
		replace benefit_now = (iacc / dc_annuity_factor) * dc_pension_elig	if pension_class == 2	// DC pension plan
		replace benefit_now = (db_pension_benefit)       * db_pension_elig 	if pension_class == 1	// DB pension plan
		// Pension wealth Accrual = gain in pension wealth - foregone pension payment
		replace pension_accrual     = pension_wealth_next - pension_wealth - benefit_now
		// Implicit tax rate (Gruber-Wise: normalised by annual earnings)
		replace implicit_tax = -pension_accrual / (reference_wage * ${db_pay_periods}) 	// MOZ: pay_periods payments a year (12 in the master copy)


		// Step 5: Apply Tax-threshold rule
		// Apply Tax-threshold rule
		// Calibrate tau_star so that median simulated retirement age
		// matches median observed retirement age from your pensioner file
		replace  pension_elig = dc_pension_elig if pension_class == 2
		replace  pension_elig = db_pension_elig if pension_class == 1

		// Flag: Working longer is an implicit tax on earnings (potential) and so it is better to retire
		replace retire_on_tax = ( implicit_tax > 0 & !missing(implicit_tax) & retirement_age == 1 & status == 1 & pension_elig == 1 )

		// Retirement model option: affiliates (DB and DC) who are eligible retire with the model's annual probability,
		// instead of by the implicit-tax rule. Note: the model was estimated on DB retirees
		if ${retirement_rule} == 2 {

			// The model uses the variables age, gender, age_at_earliest, age_at_normal and a binomial denominator `eligible'
			// Clamp age to the range the model was estimated on (restored afterwards) and protect any existing `eligible' variable
			capture confirm variable eligible
			local had_eligible = (_rc == 0)
			if `had_eligible' rename eligible eligible_saved
			generate double eligible = 1
			generate double age_saved = age
			replace age = min(max(age, ${retmodel_min_age}), ${retmodel_max_age})
			generate byte age_at_earliest = (age_saved == ${db_retage_early_male})   if gender == 1 & pension_class == 1
			replace  age_at_earliest      = (age_saved == ${db_retage_early_female}) if gender == 2 & pension_class == 1
			replace  age_at_earliest      = (age_saved == ${dc_retage_early_male})   if gender == 1 & pension_class == 2
			replace  age_at_earliest      = (age_saved == ${dc_retage_early_female}) if gender == 2 & pension_class == 2
			generate byte age_at_normal   = (age_saved >= ${db_retage_male})   if gender == 1 & pension_class == 1
			replace  age_at_normal        = (age_saved >= ${db_retage_female}) if gender == 2 & pension_class == 1
			replace  age_at_normal        = (age_saved >= ${dc_retage_male})   if gender == 1 & pension_class == 2
			replace  age_at_normal        = (age_saved >= ${dc_retage_female}) if gender == 2 & pension_class == 2

			// Predicted annual probability of retiring (cloglog link)
			estimates restore retirement_stored
			tempvar xb_retire
			predict double `xb_retire', xb
			replace retire_prob = 1 - exp(-exp(`xb_retire')) if inlist(pension_class, 1, 2)

			// Put the variables back as they were
			replace age = age_saved
			drop age_saved eligible age_at_earliest age_at_normal
			if `had_eligible' rename eligible_saved eligible

			// Eligible affiliates (same conditions as the original rule) retire with probability retire_prob
			replace retire_on_tax = ( runiform() < retire_prob & !missing(retire_prob) & retirement_age == 1 & status == 1 & pension_elig == 1 ) if inlist(pension_class, 1, 2)
		}

		// MOZ: retirement age by job category (law of April 2026; sheet job_categories). Each affiliate has a job category
		// (job_cat: from the affiliate input, or drawn from the step 10 shares by sex x wage decile for new
		// affiliates) and the retirement age of the category, retage_max (65, or 70 for strategic careers). From
		// from_year, retage_max replaces the normal retirement age of the policy sheet for that affiliate.
		if ${job_cat_mode} == 1 {
			// New affiliates: job category drawn from the shares of their sex and wage decile (wage_decile_ref, drawn
			// uniformly for new affiliates), from step 10 (Ministry file, by sex x pay decile; age is not used)
			quietly count if missing(job_cat) & status != 99 & !missing(gender, wage_decile_ref)
			if r(N) > 0 {
				join ${jc_pvars}, from(${jc_shares}) by(gender wage_decile_ref) keep(1 3) nogenerate
				tempvar u_jc cum_jc
				generate double `u_jc'   = runiform() if missing(job_cat)
				generate double `cum_jc' = 0
				generate byte   jc_draw  = missing(job_cat) & status != 99 & !missing(gender, wage_decile_ref, jc_p1)
				forvalues k = 1/${n_job_cat} {
					quietly replace `cum_jc' = `cum_jc' + jc_p`k' if jc_draw == 1
					quietly replace job_cat  = `k' if jc_draw == 1 & missing(job_cat) & `u_jc' < `cum_jc'
				}
				quietly replace job_cat = ${n_job_cat} if jc_draw == 1 & missing(job_cat)
				drop ${jc_pvars} `u_jc' `cum_jc' jc_draw
			}
			capture drop retage_max
			generate byte retage_max = .
			forvalues k = 1/${n_job_cat} {
				quietly replace retage_max = ${jc_retage_max_`k'} if job_cat == `k'
			}
		}
		// Retirement age of each affiliate this year: the normal age of the policy sheet, or retage_max when it is higher
		capture drop retage_own
		if "${db_fractional_ages}" == "1" {
			// Ages in months: the age itself; years from it are counted with the date of birth within the year
			generate double retage_own = ${db_retage_male} if gender == 1
		}
		else generate byte retage_own = ${db_retage_male}   if gender == 1
		replace       retage_own = ${db_retage_female} if gender == 2
		local jc_active = 0
		if ${job_cat_mode} == 1 {
			if `yr' >= ${jc_from_year} {
				local jc_active = 1
				quietly replace retage_own = retage_max if retage_max > retage_own & !missing(retage_max)
			}
		}

		// MOZ: retirement rule 3 - annual retirement rate from the table (year x sex x years from the retirement age of the
		// affiliate, retage_own), applied ONLY to affiliates eligible for a pension (pension_elig, retirement_age). Before
		// the first key of the table: no retirement; after the last: the last rate. Everyone still working at
		// too_old_to_retire leaves (below).
		if ${retirement_rule} == 3 {
			capture drop year_merge
			capture drop age_merge_rr
			capture drop retirement_rate
			generate int year_merge   = min(max(`yr', ${rr_min_year}), ${rr_max_year})
			if ${rr_by_retage} & "${db_fractional_ages}" == "1" generate int age_merge_rr = floor(age + age_frac - retage_own)
			else if ${rr_by_retage} generate int age_merge_rr = age - retage_own
			else generate int age_merge_rr = age
			replace age_merge_rr = min(age_merge_rr, ${rr_max_key})
			join retirement_rate, from(${retire_rates_db}) by(gender year_merge age_merge_rr) keep(1 3) nogenerate
			replace retire_prob = retirement_rate
			replace retire_on_tax = ( runiform() < retire_prob & !missing(retire_prob) & retirement_age == 1 & status == 1 & pension_elig == 1 ) if inlist(pension_class, 1, 2)
			drop year_merge age_merge_rr retirement_rate
		}

		// MOZ: affiliates whose retirement age is above the normal age (strategic careers, retirement age 70) do not
		// retire on age before it: before retage_own they retire only with early_service_years (35) of service, at the
		// table rates counted from retage_own; at retage_own they retire if eligible for a pension.
		if `jc_active' == 1 {
			generate byte jc_late = (retage_max > ${db_retage_male} & gender == 1 | retage_max > ${db_retage_female} & gender == 2) & !missing(retage_max) & status == 1 & inlist(pension_class, 1, 2)
			if !missing(${db_early_service_years}) quietly replace retire_on_tax = 0 if jc_late == 1 & age < retage_own & (los / 12) < ${db_early_service_years}
			else quietly replace retire_on_tax = 0 if jc_late == 1 & age < retage_own
			quietly replace retire_on_tax = 1 if jc_late == 1 & age >= retage_own & pension_elig == 1 & retirement_age == 1
			quietly summarize weight if jc_late == 1 & retire_on_tax != 1 & ((gender == 1 & age >= ${db_retage_male}) | (gender == 2 & age >= ${db_retage_female})), meanonly
			noisily display as text "Retirement age 70 (`yr'): strategic-career affiliates working at or above the normal retirement age = " %10.0fc r(sum)
			drop jc_late
		}
		drop retage_own

		// Apply the retirmeent rule (if not dead)
		// Retirement anchor: the number of new retirees is a share of the retirement-eligible affiliates.
		// The rule above decides WHO (propensity = model probability under rule 2, equal under rule 1)
		if ${retirement_anchor} == 1 {
			tempvar elig_anchor prop_anchor key_anchor
			generate byte `elig_anchor' = (pension_elig == 1 & retirement_age == 1 & status == 1 & age < ${too_old_to_retire})
			quietly summarize weight if `elig_anchor' == 1, meanonly
			if r(N) > 0 {
				generate double `prop_anchor' = 1
				if ${retirement_rule} == 2 replace `prop_anchor' = max(retire_prob, ${prob_floor}) if !missing(retire_prob)
				// Weighted draw without replacement: the lowest values of -ln(u) / propensity retire first
				generate double `key_anchor' = -ln(runiform()) / `prop_anchor' if `elig_anchor' == 1
				local pct_anchor = 100 * min(${retirement_share}, 1)
				replace retire_on_tax = 0 if `elig_anchor' != 1
				if `pct_anchor' >= 100 {
					replace retire_on_tax = 1 if `elig_anchor' == 1
				}
				else if `pct_anchor' > 0 {
					quietly _pctile `key_anchor' [aweight = weight] if `elig_anchor' == 1, percentiles(`pct_anchor')
					replace retire_on_tax = (`key_anchor' <= r(r1)) if `elig_anchor' == 1
				}
				else replace retire_on_tax = 0 if `elig_anchor' == 1

				// Report: eligible affiliates, retirees and the share (weighted)
				quietly summarize weight if `elig_anchor' == 1, meanonly
				local anchor_elig = r(sum)
				quietly summarize weight if `elig_anchor' == 1 & retire_on_tax == 1, meanonly
				noisily display as text "Retirement anchor `yr': eligible affiliates = " %12.0fc `anchor_elig' " | new retirees = " %12.0fc r(sum) " | share = " %6.4f r(sum) / `anchor_elig' " | target share = " %6.4f ${retirement_share}
			}
			drop `elig_anchor' `prop_anchor'
			capture drop `key_anchor'
		}

		// retirement.claim_when_not_contributing: an affiliate who can draw a pension and did not contribute this
		// year (dens = 0, months worked in the year) claims it now, whatever the rule above decided
		if "${retire_if_inactive}" == "1" replace retire_on_tax = 1 if pension_elig == 1 & retirement_age == 1 & status == 1 & dens == 0

		// retirement.never_claim_share (option F of Marola, 11 Nov 2026; folded in 24 Nov 2026): the eligible are split
		// ONCE, when first seen eligible, between those who will claim and those who never do (never_claim, kept for
		// life). In the first projection year the people already eligible are drawn with never_claim_share_base (they
		// have not claimed so far), afterwards the newly eligible with never_claim_share. Those who never claim do not
		// retire with a pension; at the oldest age they leave without one, under the rules of the people without
		// eligibility (lump sum where the rules give one), and the option right does not apply to them.
		if "${never_claim_share}" != "" {
			capture confirm variable never_claim
			if _rc generate byte never_claim = .
			local nc_share ${never_claim_share}
			if `yr' == ${startyear} & "${never_claim_share_base}" != "" local nc_share ${never_claim_share_base}
			replace never_claim = (runiform() < `nc_share') if missing(never_claim) & pension_elig == 1 & retirement_age == 1 & status == 1
			replace retire_on_tax = 0 if never_claim == 1
		}

		replace status = 2 if retire_on_tax == 1 & status != 99

		// People who are too old to retire, then take pseudo retirement (and maybe get a lumpsum)
		// [Marola, 8 Dec 2026] CHANGE: with retirement.claim_without_service.after_oldest_age: keep (cws_keep), the
		// members who are not eligible for a pension (pension_elig != 1) stay affiliated past the oldest age: they keep
		// their balance and claim it later (prost_claim_without_service, at the rate of the last age of its file).
		// Eligible members still leave at the oldest age. Original line (kept when the option is off):
		//	replace status = 2 if age >= ${too_old_to_retire} & status != 99	// (people who died this year stay dead)
		if "${cws_keep}" == "1" replace status = 2 if age >= ${too_old_to_retire} & status != 99 & !(status == 1 & pension_elig != 1)
		else replace status = 2 if age >= ${too_old_to_retire} & status != 99	// (people who died this year stay dead)
		if "${never_claim_share}" != "" {
			replace db_pension_elig = 0 if never_claim == 1 & status == 2
			replace dc_pension_elig = 0 if never_claim == 1 & status == 2
			replace pension_elig    = 0 if never_claim == 1 & status == 2
		}
		
		// People who have no hope of retiring by the too-old-age retire now as well
		// [Marola, 8 Dec 2026] CHANGE: not applied with retirement.claim_without_service (the claims below replace it, so
		// nobody leaves with the balance before the earliest age of claim). Original line:
		//	if ${retire_no_hope} == 1 replace status = 2 if los_gap > ((${too_old_to_retire} - age) * 12) & status != 99	// MOZ: switch
		if ${retire_no_hope} == 1 & "${cws_on}" != "1" replace status = 2 if los_gap > ((${too_old_to_retire} - age) * 12) & status != 99	// MOZ: switch
		// [Marola, 8 Dec 2026] NEW: retirement.claim_without_service (nothing when off)
		prost_claim_without_service `yr'
		// [Marola, 8 Dec 2026] NEW: retirement.claim_without_service.unclaimed_from_age (blocks/unclaimed_accounts.do): members
		// not eligible for a pension who have reached that age and did not contribute in the year leave the affiliates
		// (nothing when off)
		prost_unclaimed_flag `yr'
end

*---------------------------------------------------------------------------------------------------
* [Marola, 8 Dec 2026] NEW: prost_claim_without_service <year> (scenario key retirement.claim_without_service)
* Members who are not eligible for a pension (pension_elig != 1: they lack the service) and have reached the earliest
* age of claim of their scheme (retirement_age == 1: DB normal age or an open early route; DC early age) ask for the
* pension, are refused and leave (status 2) with their balance: the lump sum of blocks/top_up_and_lump_sum.do. Yearly
* probability by sex and age:
*   rates_file  (cws_mode 1): columns gender, age, rate;
*   counts_file (cws_mode 2): columns gender, age, count = claims refused in a year of data. In the first projection
*               year the rate of each cell is count / members at risk (weighted), at most 1, and it is kept for later
*               years; the rates are written to <outdir>\1_PROSTv2-<scenario>-Base-claim-without-service-rates.csv.
* At risk: alive affiliates (status 1) not eligible, at the age of claim, with no contribution in the year when cws_who
* is 1. Ages not in the file: no claim. Random draws only for the members at risk, and only when the option is on.
* Mexico: pensions refused in 2021 (SHCP file of 2021 requests; Mexico/Code 00016).
* [Marola, 8 Dec 2026] NEW: after_oldest_age: keep (setting cws_keep). Members not eligible stay affiliated past the
* oldest age (prost_retirement), take no part in the labour market (sim/labour_market_and_wages.do) and claim here,
* above the last age of the file, at the rate of that age (by sex, up to age 120). Default exit: unchanged.
*---------------------------------------------------------------------------------------------------
capture program drop prost_claim_without_service
program define prost_claim_without_service
	args yr
	if "${cws_on}" != "1" exit
	quietly {
		tempvar risk u
		generate byte `risk' = status == 1 & pension_elig != 1 & retirement_age == 1
		if "${cws_who}" == "1" replace `risk' = 0 if dens > 0 & !missing(dens)
		// Rates of the file, or calibrated from the counts in the first year the program runs
		if "${cws_db}" == "" {
			preserve
				cd "${indir}"
				import delimited using "${cws_data}", clear asdouble varnames(1) case(preserve)
				if "${cws_mode}" == "2" {
					keep gender age count
					isid gender age
					prost_tempfile cws_counts
					save ${cws_counts}, replace
				}
				else {
					keep gender age rate
					rename rate cws_rate
					isid gender age
					prost_tempfile cws_db
					save ${cws_db}, replace
				}
			restore
			if "${cws_mode}" == "2" {
				preserve
					keep if `risk'
					if _N == 0 {
						noisily display as error "claim_without_service: nobody at risk in `yr', the rates cannot be calibrated"
						exit 459
					}
					gcollapse (sum) at_risk = weight, by(gender age)
					merge 1:1 gender age using ${cws_counts}, keep(1 2 3)
					summarize count if _merge == 2, meanonly
					local unmatched = r(sum)
					drop if _merge == 2
					// [Marola, 8 Dec 2026] NEW: with cws_keep, cells above the last age of the counts file are not
					// calibrated (rate 0 for want of a count): they take the rate of that age below, and are not written
					if "${cws_keep}" == "1" {
						tempvar lastc
						bysort gender: egen `lastc' = max(cond(_merge == 3, age, .))
						drop if age > `lastc' & !missing(`lastc')
						drop `lastc'
					}
					drop _merge
					replace count = 0 if missing(count)
					generate double cws_rate = min(count / at_risk, 1)
					summarize count, meanonly
					local n_cnt = r(sum)
					summarize at_risk, meanonly
					local n_risk = r(sum)
					sort gender age
					export delimited gender age count at_risk cws_rate using "${outdir}\1_PROSTv2-${simname}-Base-claim-without-service-rates.csv", replace
					keep gender age cws_rate
					prost_tempfile cws_db
					save ${cws_db}, replace
				restore
				noisily display as text "Claims without the service, rates set in `yr' from the counts (${cws_data}): counts in cells with members at risk " ///
					%10.0fc `n_cnt' " (in cells without: " %8.0fc `unmatched' ") | at risk " %12.0fc `n_risk'
			}
			// [Marola, 8 Dec 2026] NEW: with after_oldest_age: keep (cws_keep), the ages above the last age of the file
			// (counts or rates) take, by sex, the rate of the oldest age of the file that has one, up to age 120. Rows of
			// cells above that age set in the calibration (members at risk, no count: rate 0) are replaced.
			if "${cws_keep}" == "1" {
				preserve
					if "${cws_mode}" == "2" use gender age using ${cws_counts}, clear
					else use gender age using ${cws_db}, clear
					bysort gender (age): keep if _n == _N
					rename age last_age
					tempfile cws_last cws_in
					save `cws_last'
					use ${cws_db}, clear
					merge m:1 gender using `cws_last', keep(1 3) nogenerate
					drop if age > last_age & !missing(last_age)
					save `cws_in'
					bysort gender (age): keep if _n == _N
					generate int _n_add = 120 - last_age
					keep if _n_add > 0 & !missing(_n_add)
					expand _n_add
					bysort gender: replace age = last_age + _n
					keep gender age cws_rate
					append using `cws_in'
					keep gender age cws_rate
					isid gender age
					save ${cws_db}, replace
				restore
				noisily display as text "Claims without the service: members past the oldest age stay affiliated; ages above the last age of ${cws_data} use the rate of that age"
			}
		}
		capture drop cws_rate
		join cws_rate, from(${cws_db}) by(gender age) keep(1 3) nogenerate
		replace `risk' = 0 if missing(cws_rate)
		generate double `u' = runiform() if `risk'
		replace status = 2 if `risk' & `u' < cws_rate
		summarize weight if `risk', meanonly
		local n_r = r(sum)
		summarize weight if `risk' & status == 2, meanonly
		local n_c = r(sum)
		drop cws_rate `risk' `u'
	}
	noisily display as text "Claims without the service `yr' (retirement.claim_without_service): at risk " %12.0fc `n_r' " | leave with the balance " %10.0fc `n_c'
end
