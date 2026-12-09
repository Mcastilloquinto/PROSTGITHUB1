*===================================================================================================
* PROSTv2 engine: constants.do
* Purpose : The one place for numbers that belong to the engine itself (numerical safeguards,
*           unit conversions, reporting grain). They are NOT pension rules and NOT assumptions:
*           rules live in rules/<ISO3>/rules.yaml, assumptions in scenarios/<ISO3>/<name>.yaml.
* Rule    : no engine module may contain one of these numbers as a literal; it must use the name.
*           Changing a value here changes the results of every country: rerun the regression test
*           and expect it to fail unless the golden baseline is deliberately updated.
* Values are written as text (not computed) and alone on their line: a comment after the value
* would put blanks into the macro. Each use then sees exactly the number of the literal it replaced.
*===================================================================================================

//	Unit conversion
	// A daily wage unit (e.g. the Mexican UMA) x 30.4 = monthly value. TODO: source (open question C4)
	global days_per_month 30.4

//	Numerical safeguards
	// Lowest monthly job-entry / job-exit hazard, employment-rate target and retirement propensity
	global prob_floor 0.0001
	// Highest monthly hazard and employment-rate target
	global prob_ceiling 0.9999
	// log(contribution density) is taken of max(density, this)
	global density_log_floor 0.001
	// Smallest (discount rate - growth rate) used in an annuity factor
	global annuity_min_spread 0.001
	// Redraws of the first-year months worked of a new affiliate who drew zero months
	global max_retries 20
	// Months given to a new affiliate still at zero after the redraws
	global new_aff_min_months 1
	// Tolerance of a service test in years (service in months / 12 against a period in years)
	global dis_eps 1e-9
	// Family cap of survivor pensions when the rules give none: 9 (900% of the deceased's pension) = no cap (C12, user 19 Nov 2026)
	global surv_no_cap 9

//	Search for the employment-rate multiplier (Mata anchor_search)
	// log(multiplier) is searched in [-range, +range]
	global anchor_log_range 10
	// Most iterations of the root finder
	global anchor_max_iter 100
	// Convergence tolerance
	global anchor_tol 1e-12

//	Reporting grain
	// Width of the age groups, in years
	global age_group_width 5
	// Histograms use at most this many observations
	global hist_max_obs 500000

*---------------------------------------------------------------------------------------------------
* Codes. These are written as literals in the modules because the input data, the output files and
* the charts script all share them; they cannot be changed in one place.
*   status        : 1 = alive and affiliated, 2 = retired, 3 = disabled, 4 = widowed, 99 = dead
*   gender        : 1 = male, 2 = female
*   pension_type  : 1 = old age, 2 = disability, 3 = survivor        pension_class : 1 = DB, 2 = DC
*   totals        : 99 (gender, wage decile, months worked) and 999 (age, pension class and type)
*                   mark the "all" rows of the reporting tables
* Structure of the annual model, also literal: 12 months a year; ten wage and density deciles;
* people retire at the end of the year; a birth and a death month are drawn but not used.
*---------------------------------------------------------------------------------------------------
