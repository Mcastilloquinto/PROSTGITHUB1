/*******************************************************************************
Title: 			PROST v2 - Output charts
Author: 		Duncan MacDonald
Description:	Builds the standard charts of a projection run, and writes the data behind
				every chart to Excel. It is called at the end of the projection script when
				the toggle  output_charts = 1  is set (any of the "1 - PROSTv2 - Build projection
				database" scripts, for any country), but it can also be run on its own on the
				files of an earlier run:

					do "1b - PROSTv2 - Output charts.do" "<outdir>" "<simname>" "<chartdir>" ///
						"<gdp csv or empty>" "<label DB system>" "<label DC system>" "<years>" ///
						"<real GDP growth, percent>" "<wage growth csv with the column cpi>" ///
						"<currency name>" "<payments a year>" "<population csv>" "<retirement ages>"

				outdir    : folder with the projection outputs (the Inyear-...-Totals.csv files)
				simname   : name of the simulation
				chartdir  : folder where the chart data of the run (chart_stock.dta, chart_newret.dta,
				            saved by the projection) are, and where the graphs and Excel files go
				gdp csv   : optional file with columns  year, gdp  (nominal GDP in local currency, per year),
				            or gdp_lcu_billions (IMF WEO layout, or the MOZ gdp_assumptions file).
				            Without it the two GDP charts are skipped.
				labels    : names of the DB and the DC system in the charts (default DB system and DC system)
				years     : years of the age-distribution charts (default: first, middle and last year)
				real GDP growth : annual real growth (percent, default 2) used for the years after the last year of the GDP file
				wage growth csv : the wage growth input file of the model, with the assumed inflation by year (column cpi, percent; the last year is carried forward)
				            Beyond the last year of the GDP file, nominal GDP grows by (1 + real growth) x (1 + inflation) - 1 each year.
				currency  : name of the currency in the axis titles (default "local currency"; e.g. "pesos", "MZN")
				payments a year : number of monthly pension payments in a year (default 12; Mozambique 13)
				population csv  : the population input file of the model (UN WPP layout: variable, age, sex, y2024 ... y2100,
				            in thousands). Without it the population charts (22, 23, 24, 39) are skipped.
				retirement ages : normal retirement age, either one number (e.g. "65") or year:age pairs (e.g. "2024:60 2026:65").
				            The population charts use one fixed age group for all years: the last (long-run) age given (default 65).
				The financing charts (30, 31) use the Financing report of the run (1_PROSTv2-<simname>-Financing.csv,
				written by the Mozambique engine) when it exists.

				Each chart is saved as NN_name.png and NN_name.gph, with the data used to draw it in
				NN_name.xlsx.

				Charts:
				 01  Affiliates, active affiliates and pensioners
				 02  Active affiliates as a share of the working-age population
				 03  Old-age pensions in payment by system
				 04  Old-age pensions in payment by age, gender and system, in selected years
				 05  Average old-age pension in payment by system
				 06  Age distribution of new retirees by system, all and at the minimum pension
				 07  Share of new retirees at the minimum pension, by wage decile
				 08  Share of new retirees at the minimum pension, by age and gender
				 09  Total pension payments by system and year
				 10  Old-age pension expenditure by component, share of GDP (only with more than one component)
				 11  Government top-up per recipient by wage quintile and gender
				 12  Share receiving a top-up and average size, by wage decile at retirement
				 13  Share retiring with a lump sum, by wage decile and year
				 14  Retirement outcomes by wage decile: lump sum, replacement rate, income adequacy, lifetime pension
				 15  Total old-age pension spending, share of GDP
				 16  Average replacement rate by year, and by pension class
				Old-age and survivor pensions (when the run has more than one pension type):
				 17  Pensions in payment by type
				 18  Pension spending by type (share of GDP, and nominal in the Excel file)
				 19  Average pension in payment by type (nominal, and as a share of the average wage of contributors)
				 20  Pensions in payment by age and type in selected years
				Charts of the actuarial report layout (Report 2025):
				 21  Theoretical distribution of new affiliates (entrants) by age and gender
				 22  Population growth rates (total and working age)
				 23  Dependency ratios (old-age dependency, support ratio, total dependency)
				 24  Projected population by age group (0-14, 15 to retirement age, retirement age and over)
				 25  Length of service by age and gender (contributors; new retirees at retirement)
				 26  Average base salary of contributors by age and gender
				 27  Average old-age pension by age and gender
				 28  Average survivor pension by age and gender
				 29  Contributors and beneficiaries, and the ratio of beneficiaries to contributors
				 30  Surplus/deficit of the pension fund, share of GDP
				 31  Total government cost (employer contributions and Treasury transfer), share of GDP
				Charts that use the individual records of the microsimulation:
				 32  New old-age pensions by year and hiring cohort
				 33  Distribution of the replacement rate of new old-age pensions (percentiles, and the share at 100%)
				 34  Expected lifetime pension against lifetime contributions, by hiring cohort and gender
				 35  How members leave the active population, by hiring cohort and gender
				 36  How long survivor pensions last, by age of the survivor when the pension starts
				 37  Old-age pension spending by wage decile at retirement, in selected years
				 38  Pensions in payment in the base year against pensions awarded in the projection
				 39  Pensions in payment as a share of the population of the country (all pensions; old-age pensions per person of retirement age)

Works for any country:
	- The systems drawn are the pension classes found in the data (DB only, DC only, or both). With one
	  system the charts have one series and no system legend.
	- Counts are drawn in millions or thousands, whichever fits the size of the scheme.
	- Charts of features the run does not have are skipped with a message: minimum pension (06 part, 07, 08),
	  government top-ups (10 part, 11, 12) and lump sums (13, 14 part).
	- Annual amounts are the monthly amounts times the number of payments a year.

Notes:
	- Pensioners of the base year have no top-up, wage decile or lump-sum information, so the charts that
	  use these variables (07, 08, 11-14, and the top-up part of 10) describe the pensioners who retire in the projection.
	- Weights are applied everywhere: counts are numbers of people, money is in current local currency.
*******************************************************************************/

args outdir simname chartdir gdpfile lab_db lab_dc distyears realg indexfile curr payper popfile retspec   // indexfile = wage growth csv (column cpi)

if "`realg'"  == "" local realg  = 2
if "`lab_db'" == "" local lab_db = "DB system"
if "`lab_dc'" == "" local lab_dc = "DC system"
if "`curr'"   == "" local curr   = "local currency"
if "`payper'" == "" local payper = 12

//	Palette of the presentation
local navy   = "31 53 87"
local steel  = "108 141 176"
local lsteel = "170 187 214"
local maroon = "123 58 75"
local rose   = "190 146 160"
local grey   = "156 160 168"

global cx_dir = "`chartdir'"
global cx_xlsx_failed ""
capture mkdir "`chartdir'"

//	Common graph options
local gcommon = `"graphregion(color(white) margin(small)) plotregion(color(white) lcolor(white)) yscale(range(0))"'
local ycommon = `"ylabel(#6, angle(0) grid glcolor(gs14) labsize(small)) xlabel(, labsize(small) nogrid)"'

capture program drop cx_labels
program define cx_labels
	label define cx_sys 1 "$cx_lab_db" 2 "$cx_lab_dc", replace
	label define cx_gen 1 "Men" 2 "Women", replace
end

capture program drop cx_save
program define cx_save
	args name
	graph export "$cx_dir/`name'.png", width(1800) replace
	graph save   "$cx_dir/`name'.gph", replace
end

capture program drop cx_xlsx
program define cx_xlsx
	args name sheet
	//	a workbook that is open in Excel cannot be written: warn and carry on with the charts
	capture export excel using "$cx_dir/`name'.xlsx", sheet("`sheet'", replace) firstrow(variables)
	if _rc {
		display as error "Could not write `name'.xlsx (r(" _rc "); is it open in Excel?). The chart is still drawn; close the file and run the charts again to update it."
		global cx_xlsx_failed "$cx_xlsx_failed `name'"
	}
end

//	One line (or bar) per system present in the run: returns s(plots) and s(leg)
//	stub = variable stem (stub1 = DB, stub2 = DC), type = line / bar, xvar = x variable, extra = more options per plot
capture program drop cx_series
program define cx_series, sclass
	args stub type xvar extra
	local plots ""
	local order ""
	local k = 0
	foreach c of global cx_classes {
		local ++k
		if "`type'" == "bar" local col = `"color("${cx_col`c'}")"'
		else                 local col = `"lcolor("${cx_col`c'}") lwidth(medthick)"'
		local plots `"`plots' (`type' `stub'`c' `xvar'`c', `col' `extra')"'
		local order `"`order' `k' "${cx_lab`c'}""'
	}
	if `k' > 1 sreturn local leg `"legend(order(`order') rows(1) position(6) size(small))"'
	else       sreturn local leg "legend(off)"
	sreturn local plots `"`plots'"'
end

//	Unit of a count: millions when the largest value is 2 million or more, otherwise thousands
capture program drop cx_unit
program define cx_unit
	args maxval
	if `maxval' >= 2e6 {
		global cx_div = 1e6
		global cx_unit "millions"
		global cx_Unit "Millions"
	}
	else {
		global cx_div = 1e3
		global cx_unit "thousands"
		global cx_Unit "Thousands"
	}
end

********************************************************************************
//	LOAD THE DATA
tempfile stock newret aff gdp

use "`chartdir'/chart_stock.dta", clear
quietly summarize year
local y0 = r(min)
local y1 = r(max)
quietly count if sub_n > 0 & !missing(sub_n)
local has_sub = (r(N) > 0)
quietly levelsof pension_class if pension_type == 1, local(cls_s)
save `stock'

use "`chartdir'/chart_newret.dta", clear
quietly count if minimum_pension == 1
local has_min = (r(N) > 0)
quietly count if gets_lumpsum == 1
local has_lump = (r(N) > 0)
quietly levelsof pension_class, local(cls_n)
save `newret'

import delimited "`outdir'/1_PROSTv2-`simname'-Inyear-Affiliate-Reporting-Totals.csv", clear
//	the totals file has one row a year (Total rows of the breakdown variables, when present)
foreach v in age gender wage_decile dens {
	capture confirm string variable `v'
	if _rc == 0 keep if `v' == "Total"
}
capture confirm variable wage
if _rc generate wage = .
keep year num_affiliates num_contributors population_total working_age_total wage
rename wage avg_wage
save `aff'

//	Affiliates by single age and gender (contributors' service, wages and new affiliates)
tempfile affbk
local has_affbk = 0
capture import delimited "`outdir'/1_PROSTv2-`simname'-Inyear-Affiliate-Reporting-Breakdowns.csv", clear stringcols(_all)
if _rc == 0 {
	capture {
		keep if wage_decile == "Total" & dens == "Total" & inlist(gender, "Male", "Female") & age != "Total"
		generate g = cond(gender == "Male", 1, 2)
		drop gender
		rename g gender
		foreach v in year age num_contributors num_new_affiliates los wage {
			destring `v', replace force
		}
		keep year age gender num_contributors num_new_affiliates los wage
		save `affbk'
	}
	if _rc == 0 local has_affbk = 1
}
if `has_affbk' == 0 display as error "No affiliate breakdown file by age and gender: charts 21, 25 (contributors) and 26 are skipped"

//	Financing report of the run (Mozambique engine)
tempfile fin
local has_fin = 0
capture import delimited "`outdir'/1_PROSTv2-`simname'-Financing.csv", clear
if _rc == 0 {
	capture confirm variable balance_pct_gdp contrib_employer_pct_gdp treasury_transfer_pct_gdp
	if _rc == 0 {
		save `fin'
		local has_fin = 1
	}
}
if `has_fin' == 0 display as text "No Financing report for this run: charts 30 and 31 are skipped"

//	Pension types in payment
use `stock', clear
quietly levelsof pension_type, local(types)
local ntypes : word count `types'
local tlab1 = "Old-age"
local tlab2 = "Disability"
local tlab3 = "Survivor"
local tcol1 = "`navy'"
local tcol2 = "`steel'"
local tcol3 = "`rose'"
local has_newret_los = 0
use `newret', clear
capture confirm numeric variable los
if _rc == 0 {
	quietly count if !missing(los)
	if r(N) > 0 local has_newret_los = 1
}

//	Population of the country by age group: 0-14, 15 to the normal retirement age - 1, and the normal retirement age and over
//	(thousands, as in the UN file). One fixed age for all years: the long-run normal retirement age, the last one in retspec
//	(one number, or year:age pairs). A changing age would make the groups jump in the year it changes.
tempfile pop
local has_pop = 0
local country_name = "the country"
if "`retspec'" == "" local retspec = "65"
local ra_fixed = 65
local ra_from = ""
foreach p of local retspec {
	if strpos("`p'", ":") {
		local ra_from  = substr("`p'", 1, strpos("`p'", ":") - 1)
		local ra_fixed = real(substr("`p'", strpos("`p'", ":") + 1, .))
	}
	else local ra_fixed = real("`p'")
}
//	first year of the long-run age (for the notes)
local ra_since = ""
foreach p of local retspec {
	if strpos("`p'", ":") & "`ra_since'" == "" {
		if real(substr("`p'", strpos("`p'", ":") + 1, .)) == `ra_fixed' local ra_since = substr("`p'", 1, strpos("`p'", ":") - 1)
	}
}
local ra_note = "`ra_fixed' = normal retirement age" + cond("`ra_since'" != "", " from `ra_since'", "")
local ra_m1 = `ra_fixed' - 1
if "`popfile'" != "" {
	capture import delimited "`popfile'", clear
	if _rc == 0 {
		capture {
			keep if variable == "population"
			capture confirm string variable location
			if _rc == 0 local country_name = location[1]
			drop iso3 location variable
			reshape long y, i(age sex) j(year)
			rename y pop
			generate double p_child = pop * (age <= 14)
			generate double p_work  = pop * (age >= 15 & age < `ra_fixed')
			generate double p_old   = pop * (age >= `ra_fixed')
			collapse (sum) pop p_child p_work p_old, by(year)
			save `pop'
		}
		if _rc == 0 local has_pop = 1
	}
}
if `has_pop' == 0 display as text "No population file: charts 22, 23 and 24 are skipped"

//	Systems present in the run (pension classes of old-age pensions in payment or of new retirees)
local classes : list cls_s | cls_n
local classes : list sort classes
local ncls : word count `classes'
global cx_classes "`classes'"
global cx_col1 "`steel'"
global cx_col2 "`navy'"
if `ncls' == 1 global cx_col`classes' "`navy'"
global cx_lab1 "`lab_db'"
global cx_lab2 "`lab_dc'"
local bysys = cond(`ncls' > 1, ", by system", "")
local bysys2 = cond(`ncls' > 1, " and system", "")
display as text "Systems in the run: `classes' (1 = `lab_db', 2 = `lab_dc'); minimum pension: `has_min'; government top-ups: `has_sub'; lump sums: `has_lump'; payments a year: `payper'"

local has_gdp = 0
if "`gdpfile'" != "" {
	capture import delimited "`gdpfile'", clear
	if _rc == 0 {
		//	IMF WEO file of Input/Defaults/gdp (gdp_lcu_billions: current prices, billions of local currency) or a file with the columns year and gdp (local currency)
		capture confirm variable gdp_lcu_billions
		if _rc == 0 generate double gdp = gdp_lcu_billions * 1e9
		capture confirm variable year gdp
		if _rc == 0 {
			keep year gdp
			drop if missing(gdp)
			//	Years after the last year of the file: nominal GDP grows by (1 + real growth) x (1 + inflation) - 1 a year,
			//	with the real growth assumption realg (percent) and the inflation assumption of the model (cpi of the wage growth input file, by year)
			quietly summarize year
			local gy1 = r(max)
			if `gy1' < `y1' {
				tempfile infl
				preserve
					clear
					capture import delimited "`indexfile'", clear
					if _rc == 0 {
						keep year cpi
						rename cpi pindex_inflation
						save `infl'
						local has_infl = 1
					}
					else local has_infl = 0
				restore
				quietly summarize gdp if year == `gy1'
				local g_last = r(mean)
				local n0 = _N
				quietly set obs `=`n0' + `y1' - `gy1''
				quietly replace year = `gy1' + (_n - `n0') if _n > `n0'
				generate double inflation_pct = 0
				if `has_infl' == 1 {
					merge 1:1 year using `infl', keep(1 3) nogenerate
					sort year
					//	years after the last year of the wage growth file use its last value
					quietly summarize year if !missing(pindex_inflation)
					local iy1 = r(max)
					quietly summarize pindex_inflation if year == `iy1'
					quietly replace pindex_inflation = r(mean) if missing(pindex_inflation) & year > `iy1'
					quietly replace inflation_pct = pindex_inflation if !missing(pindex_inflation)
					drop pindex_inflation
				}
				else display as error "Wage growth file `indexfile' not found: GDP after `gy1' grows with the real growth assumption only (inflation = 0)"
				sort year
				forvalues i = `=`n0' + 1'/`=_N' {
					quietly replace gdp = gdp[`i' - 1] * (1 + `realg' / 100) * (1 + inflation_pct[`i'] / 100) in `i'
				}
				drop inflation_pct
				display as text "GDP after `gy1' extended with real growth of `realg'% a year plus the inflation assumption (`y1' value: " %14.0fc gdp[_N] ")"
			}
			save `gdp'
			local has_gdp = 1
		}
	}
	if `has_gdp' == 0 display as error "GDP file `gdpfile' not found or without the columns year and gdp: the GDP charts (10, 15) are skipped"
}
else display as error "No GDP file given: the GDP charts (10, 15) are skipped"

//	Years of the age-distribution charts
if "`distyears'" == "" {
	local ymid = round((`y0' + `y1') / 2)
	local distyears = "`y0' `ymid' `y1'"
	local distyears : list uniq distyears
}

//	Names of the systems
global cx_lab_db = "`lab_db'"
global cx_lab_dc = "`lab_dc'"


********************************************************************************
//	01, 02  AFFILIATES, ACTIVE AFFILIATES AND PENSIONERS; COVERAGE
use `stock', clear
collapse (sum) pensioners=n, by(year)
tempfile pt
save `pt'
use `aff', clear
merge 1:1 year using `pt', nogenerate keep(1 3)
quietly summarize num_affiliates
cx_unit `r(max)'
generate affiliates_${cx_unit}        = num_affiliates / ${cx_div}
generate active_affiliates_${cx_unit} = num_contributors / ${cx_div}
generate pensioners_${cx_unit}        = pensioners / ${cx_div}
generate active_pct_working_age     = 100 * num_contributors / working_age_total
keep year affiliates_${cx_unit} active_affiliates_${cx_unit} pensioners_${cx_unit} active_pct_working_age
sort year
cx_xlsx 01_affiliates_and_pensioners data
twoway 	(line affiliates_${cx_unit} year, lcolor("`navy'") lwidth(medthick))					///
		(line active_affiliates_${cx_unit} year, lcolor("`maroon'") lwidth(medthick) lpattern(dash))	///
		(line pensioners_${cx_unit} year, lcolor("`steel'") lwidth(medthick)),				///
		title("Affiliates, active affiliates and pensioners, `y0'-`y1'", size(medlarge) color("`navy'"))	///
		ytitle("${cx_Unit}") xtitle("Year") `ycommon' `gcommon'							///
		legend(order(1 "Affiliates" 2 "Active affiliates (contributing)" 3 "Pensioners") rows(1) position(6) size(small))
cx_save 01_affiliates_and_pensioners
twoway 	(line active_pct_working_age year, lcolor("`maroon'") lwidth(medthick) lpattern(dash)),	///
		title("Active affiliates, share of the working-age population, `y0'-`y1'", size(medlarge) color("`navy'"))	///
		ytitle("Percent of working-age population") xtitle("Year") `ycommon' `gcommon' legend(off)
cx_save 02_active_affiliate_coverage


********************************************************************************
//	03, 04  OLD-AGE PENSIONS IN PAYMENT BY SYSTEM
use `stock', clear
keep if pension_type == 1
collapse (sum) pensions_in_payment=n_pay, by(year pension_class)
fillin year pension_class
replace pensions_in_payment = 0 if missing(pensions_in_payment)
drop _fillin
quietly summarize pensions_in_payment
cx_unit `r(max)'
generate pensions_${cx_unit} = pensions_in_payment / ${cx_div}
cx_labels
label values pension_class cx_sys
decode pension_class, generate(system)
cx_xlsx 03_oldage_pensions_by_system data
drop system
reshape wide pensions_in_payment pensions_${cx_unit}, i(year) j(pension_class)
foreach c of local classes {
	capture confirm variable pensions_${cx_unit}`c'
	if _rc generate pensions_${cx_unit}`c' = 0
	generate year`c' = year
}
cx_series pensions_${cx_unit} line year
twoway `s(plots)',		///
		title("Old-age pensions in payment`bysys', `y0'-`y1'", size(medlarge) color("`navy'"))	///
		ytitle("${cx_Unit} of pensions in payment") xtitle("Year") `ycommon' `gcommon'	///
		`s(leg)'
cx_save 03_oldage_pensions_by_system

//	Distribution by age and gender in selected years
local allyears_data = ""
tempfile dist_all
local first = 1
foreach y of local distyears {
	use `stock', clear
	keep if pension_type == 1 & year == `y'
	collapse (sum) pensions=n_pay, by(pension_class gender age)
	replace pensions = pensions / 1000
	generate year = `y'
	if `first' == 1 {
		save `dist_all', replace
		local first = 0
	}
	else {
		append using `dist_all'
		save `dist_all', replace
	}
}
use `dist_all', clear
cx_labels
label values pension_class cx_sys
label values gender cx_gen
decode pension_class, generate(system)
decode gender, generate(gender_name)
rename pensions pensions_thousands
cx_xlsx 04_oldage_pensions_by_age data
rename pensions_thousands pensions
//	bars side by side when there are two systems
local bw = cond(`ncls' > 1, 0.4, 0.8)
foreach y of local distyears {
	preserve
		keep if year == `y'
		keep year gender age pension_class pensions
		reshape wide pensions, i(year gender age) j(pension_class)
		local k = 0
		foreach c of local classes {
			capture confirm variable pensions`c'
			if _rc generate pensions`c' = 0
			generate age`c' = age + cond(`ncls' > 1, cond(`k' == 0, -0.2, 0.2), 0)
			local ++k
		}
		foreach g in 1 2 {
			local gname = cond(`g' == 1, "Men", "Women")
			cx_series pensions bar age "barwidth(`bw')"
			local plots = subinstr(`"`s(plots)'"', ",", " if gender == `g',", .)
			twoway `plots',	///
					title("`gname'", size(medsmall) color("`navy'") position(11)) ytitle("Thousands") xtitle("Age in `y'") `ycommon' `gcommon'	///
					`s(leg)' name(cx_g`g', replace) nodraw
		}
		graph combine cx_g1 cx_g2, cols(2) ycommon graphregion(color(white))	///
			title("All old-age retirees in payment, by age`bysys2' (`y')", size(medlarge) color("`navy'"))
		cx_save 04_oldage_pensions_by_age_`y'
	restore
}


********************************************************************************
//	05  AVERAGE OLD-AGE PENSION IN PAYMENT BY SYSTEM
use `stock', clear
keep if pension_type == 1
collapse (sum) benefit_sum=ben_sum n_pay, by(year pension_class)
generate avg_pension_thousands = benefit_sum / n_pay / 1000
keep year pension_class avg_pension_thousands
cx_labels
label values pension_class cx_sys
decode pension_class, generate(system)
cx_xlsx 05_avg_oldage_pension_by_system data
drop system
reshape wide avg_pension_thousands, i(year) j(pension_class)
foreach c of local classes {
	capture confirm variable avg_pension_thousands`c'
	if _rc generate avg_pension_thousands`c' = .
	generate year`c' = year
}
cx_series avg_pension_thousands line year
twoway `s(plots)',		///
		title("Average old-age pension in payment`bysys', `y0'-`y1'", size(medlarge) color("`navy'"))	///
		ytitle("Thousands of `curr' per month (nominal)") xtitle("Year") `ycommon' `gcommon'	///
		`s(leg)'
cx_save 05_avg_oldage_pension_by_system


********************************************************************************
//	06  AGE DISTRIBUTION OF NEW RETIREES, ALL AND AT THE MINIMUM PENSION
use `newret', clear
keep if gets_lumpsum != 1 & !missing(pension_benefit)
generate w_all = weight
generate w_min = weight * (minimum_pension == 1)
collapse (sum) w_all w_min, by(year pension_class age_retired)
generate retirees_thousands = w_all / 1000
generate at_minimum_thousands = w_min / 1000
generate above_floor_thousands = retirees_thousands - at_minimum_thousands
cx_labels
label values pension_class cx_sys
decode pension_class, generate(system)
keep year system pension_class age_retired retirees_thousands at_minimum_thousands above_floor_thousands
if `has_min' == 0 drop at_minimum_thousands above_floor_thousands
cx_xlsx 06_new_retirees_by_age data
tempfile nr_age
save `nr_age'
foreach y of local distyears {
	use `nr_age', clear
	keep if year == `y'
	local panels ""
	foreach c of local classes {
		local lab = cond(`ncls' > 1, "${cx_lab`c'}", "")
		local panels "`panels' cx_c`c'"
		quietly count if pension_class == `c'
		if r(N) > 0 & `has_min' == 1 {
			twoway 	(bar retirees_thousands age_retired if pension_class == `c', color("`lsteel'") barwidth(0.8))	///
					(bar at_minimum_thousands age_retired if pension_class == `c', color("`navy'") barwidth(0.8)),	///
					title("`lab'", size(medsmall) color("`navy'") position(11)) ytitle("Thousands") xtitle("Age at retirement") `ycommon' `gcommon'	///
					legend(order(2 "At the minimum" 1 "All new retirees") rows(1) position(6) size(small)) name(cx_c`c', replace) nodraw
		}
		else if r(N) > 0 {
			twoway 	(bar retirees_thousands age_retired if pension_class == `c', color("`navy'") barwidth(0.8)),	///
					title("`lab'", size(medsmall) color("`navy'") position(11)) ytitle("Thousands") xtitle("Age at retirement") `ycommon' `gcommon'	///
					legend(off) name(cx_c`c', replace) nodraw
		}
		else {
			twoway scatteri 0 0, title("`lab' (no new retirees)", size(medsmall) color("`navy'") position(11)) `gcommon' name(cx_c`c', replace) nodraw
		}
	}
	local ttl = cond(`has_min' == 1, "New old-age retirees by age`bysys2', `y': all, and those at the minimum", "New old-age retirees by age`bysys2', `y'")
	graph combine `panels', cols(`ncls') graphregion(color(white))	///
		title("`ttl'", size(medlarge) color("`navy'"))
	cx_save 06_new_retirees_by_age_`y'
}


********************************************************************************
//	07, 08  SHARE OF NEW RETIREES AT THE MINIMUM PENSION
if `has_min' == 0 display as text "No new retiree is at the minimum pension: charts 07 and 08 are skipped"
else {
	//	07  By wage decile at retirement (all projection years, and by year in the Excel file)
	use `newret', clear
	keep if gets_lumpsum != 1 & !missing(pension_benefit) & !missing(wage_decile_ret)
	generate w_all = weight
	generate w_min = weight * (minimum_pension == 1)
	preserve
		collapse (sum) w_all w_min, by(year pension_class wage_decile_ret)
		generate share_at_minimum_pct = 100 * w_min / w_all
		cx_labels
		label values pension_class cx_sys
		decode pension_class, generate(system)
		rename (w_all w_min) (new_retirees at_minimum)
		cx_xlsx 07_min_pension_share_by_decile_and_year data
	restore
	collapse (sum) w_all w_min, by(pension_class wage_decile_ret)
	generate share_at_minimum_pct = 100 * w_min / w_all
	cx_labels
	label values pension_class cx_sys
	decode pension_class, generate(system)
	rename (w_all w_min) (new_retirees at_minimum)
	cx_xlsx 07_min_pension_share_by_decile data
	drop system
	reshape wide share_at_minimum_pct new_retirees at_minimum, i(wage_decile_ret) j(pension_class)
	local k = 0
	foreach c of local classes {
		capture confirm variable share_at_minimum_pct`c'
		if _rc generate share_at_minimum_pct`c' = .
		generate dec`c' = wage_decile_ret + cond(`ncls' > 1, cond(`k' == 0, -0.2, 0.2), 0)
		local ++k
	}
	local bw = cond(`ncls' > 1, 0.4, 0.65)
	cx_series share_at_minimum_pct bar dec "barwidth(`bw')"
	twoway 	`s(plots)',	///
			title("Share of new retirees at the minimum pension, by wage decile at retirement, `y0'-`y1'", size(medlarge) color("`navy'"))	///
			ytitle("Percent of new retirees") xtitle("Wage decile at retirement") xlabel(1(1)10, labsize(small) nogrid)	///
			ylabel(0(20)100, angle(0) grid glcolor(gs14) labsize(small)) `gcommon'	///
			`s(leg)'
	cx_save 07_min_pension_share_by_decile

	//	08  By age at retirement and gender
	use `newret', clear
	keep if gets_lumpsum != 1 & !missing(pension_benefit) & inrange(age_retired, 55, 75)
	generate w_all = weight
	generate w_min = weight * (minimum_pension == 1)
	collapse (sum) w_all w_min, by(pension_class gender age_retired)
	generate share_at_minimum_pct = 100 * w_min / w_all
	cx_labels
	label values pension_class cx_sys
	label values gender cx_gen
	decode pension_class, generate(system)
	decode gender, generate(gender_name)
	rename (w_all w_min) (new_retirees at_minimum)
	cx_xlsx 08_min_pension_share_by_age_gender data
	local panels ""
	foreach c of local classes {
		local lab = cond(`ncls' > 1, "${cx_lab`c'}", "")
		local panels "`panels' cx_c`c'"
		twoway 	(line share_at_minimum_pct age_retired if pension_class == `c' & gender == 1, lcolor("`navy'") lwidth(medthick))	///
				(line share_at_minimum_pct age_retired if pension_class == `c' & gender == 2, lcolor("`maroon'") lwidth(medthick) lpattern(dash)),	///
				title("`lab'", size(medsmall) color("`navy'") position(11)) ytitle("Percent of new retirees") xtitle("Age at retirement")	///
				ylabel(0(20)100, angle(0) grid glcolor(gs14) labsize(small)) xlabel(, labsize(small) nogrid) `gcommon'	///
				legend(order(1 "Men" 2 "Women") rows(1) position(6) size(small)) name(cx_c`c', replace) nodraw
	}
	graph combine `panels', cols(`ncls') ycommon graphregion(color(white))	///
		title("Share of new retirees at the minimum pension, by age and gender, `y0'-`y1'", size(medlarge) color("`navy'"))
	cx_save 08_min_pension_share_by_age_gender
}


********************************************************************************
//	09  TOTAL PENSION PAYMENTS BY SYSTEM AND YEAR (all pension types, annual, nominal)
use `stock', clear
collapse (sum) monthly_payments=ben_sum, by(year pension_class)
fillin year pension_class
replace monthly_payments = 0 if missing(monthly_payments)
drop _fillin
generate payments_billions = `payper' * monthly_payments / 1e9
cx_labels
label values pension_class cx_sys
decode pension_class, generate(system)
keep year pension_class system payments_billions
cx_xlsx 09_total_pension_payments_by_system data
drop system
quietly levelsof pension_class, local(cls6)
reshape wide payments_billions, i(year) j(pension_class)
//	stacked areas: the last system on top
local cum = "0"
local areas ""
local order ""
local k = 0
local n6 : word count `cls6'
foreach c of local cls6 {
	local ++k
	local cum = "`cum' + payments_billions`c'"
	generate cum`c' = `cum'
	local col = cond(`n6' > 1 & `c' == 1, "`steel'", "`navy'")
	local areas `"(area cum`c' year, color("`col'") lcolor("`col'")) `areas'"'
	local order `"`=`n6' - `k' + 1' "${cx_lab`c'}" `order'"'
}
local leg = cond(`n6' > 1, `"legend(order(`order') rows(1) position(6) size(small))"', "legend(off)")
twoway 	`areas',	///
		title("Total pension payments`bysys', `y0'-`y1'", size(medlarge) color("`navy'"))	///
		ytitle("Billions of `curr' per year (nominal)") xtitle("Year") `ycommon' `gcommon'	///
		`leg'
cx_save 09_total_pension_payments_by_system


********************************************************************************
//	10  OLD-AGE PENSION EXPENDITURE BY COMPONENT, SHARE OF GDP     and
//	15  TOTAL OLD-AGE PENSION SPENDING, SHARE OF GDP
if `has_gdp' == 1 {
	use `stock', clear
	keep if pension_type == 1
	collapse (sum) ben_sum sub_sum, by(year pension_class)
	reshape wide ben_sum sub_sum, i(year) j(pension_class)
	foreach v in ben_sum1 ben_sum2 sub_sum1 sub_sum2 {
		capture confirm variable `v'
		if _rc generate `v' = 0
		replace `v' = 0 if missing(`v')
	}
	merge 1:1 year using `gdp', nogenerate keep(1 3)
	generate pensions_db_net_pct_gdp  = 100 * `payper' * (ben_sum1 - sub_sum1) / gdp
	generate annuities_dc_net_pct_gdp = 100 * `payper' * (ben_sum2 - sub_sum2) / gdp
	generate topups_pct_gdp           = 100 * `payper' * (sub_sum1 + sub_sum2) / gdp
	generate total_oldage_pct_gdp     = pensions_db_net_pct_gdp + annuities_dc_net_pct_gdp + topups_pct_gdp
	rename (pensions_db_net_pct_gdp annuities_dc_net_pct_gdp) (db_net_of_topups_pct_gdp dc_net_of_topups_pct_gdp)
	keep year gdp db_net_of_topups_pct_gdp dc_net_of_topups_pct_gdp topups_pct_gdp total_oldage_pct_gdp
	if `: word count `classes'' + `has_sub' > 1 cx_xlsx 10_oldage_expenditure_by_component_gdp data
	//	components drawn: each system present, and the top-ups when there are any
	local net = cond(`has_sub' == 1, " (net of top-ups)", "")
	generate comp1 = db_net_of_topups_pct_gdp
	generate comp2 = dc_net_of_topups_pct_gdp
	generate comp3 = topups_pct_gdp
	local comps = "`classes'"
	if `has_sub' == 1 local comps = "`comps' 3"
	local ncomp : word count `comps'
	local cname1 = "`lab_db' pensions`net'"
	local cname2 = "`lab_dc' annuities`net'"
	local cname3 = "Government top-ups"
	local ccol1 = "`steel'"
	local ccol2 = "`navy'"
	local ccol3 = "`maroon'"
	if `ncomp' == 1 local ccol`comps' = "`navy'"
	local cum = "0"
	local areas ""
	local order ""
	local k = 0
	foreach c of local comps {
		local ++k
		local cum = "`cum' + comp`c'"
		generate cum`c' = `cum'
		local areas `"(area cum`c' year, color("`ccol`c''") lcolor("`ccol`c''")) `areas'"'
		local order `"`=`ncomp' - `k' + 1' "`cname`c''" `order'"'
	}
	//	Only when there is more than one component (otherwise chart 15 shows the same line)
	if `ncomp' > 1 {
		twoway 	`areas',	///
				title("Old-age pension expenditure by component, share of GDP, `y0'-`y1'", size(medlarge) color("`navy'"))	///
				ytitle("Percent of GDP") xtitle("Year") `ycommon' `gcommon'	///
				legend(order(`order') rows(1) position(6) size(small))
		cx_save 10_oldage_expenditure_by_component_gdp
	}
	else display as text "Old-age expenditure has one component only (one system, no top-ups): chart 10 is skipped (chart 15 shows the total)"

	preserve
		keep year total_oldage_pct_gdp
		cx_xlsx 15_oldage_spending_gdp data
	restore
	twoway 	(line total_oldage_pct_gdp year, lcolor("`navy'") lwidth(medthick)),	///
			title("Total old-age pension spending, share of GDP, `y0'-`y1'", size(medlarge) color("`navy'"))	///
			ytitle("Percent of GDP") xtitle("Year") `ycommon' `gcommon' legend(off)
	cx_save 15_oldage_spending_gdp
}


********************************************************************************
//	11  GOVERNMENT TOP-UP PER RECIPIENT, BY WAGE QUINTILE AND GENDER
if `has_sub' == 0 display as text "No pensioner receives a government top-up: charts 11 and 12 are skipped"
else {
	use `stock', clear
	keep if pension_type == 1 & !missing(wage_decile_ret) & sub_n > 0
	generate quintile = ceil(wage_decile_ret / 2)
	collapse (sum) sub_sum sub_n, by(year pension_class gender quintile)
	generate topup_per_recipient_thousands = sub_sum / sub_n / 1000
	keep year pension_class gender quintile topup_per_recipient_thousands
	cx_labels
	label values pension_class cx_sys
	label values gender cx_gen
	decode pension_class, generate(system)
	decode gender, generate(gender_name)
	cx_xlsx 11_topup_per_recipient_by_quintile_gender data
	drop system gender_name
	reshape wide topup_per_recipient_thousands, i(year pension_class gender) j(quintile)
	forvalues q = 1/5 {
		capture confirm variable topup_per_recipient_thousands`q'
		if _rc generate topup_per_recipient_thousands`q' = 0
		replace topup_per_recipient_thousands`q' = 0 if missing(topup_per_recipient_thousands`q')
	}
	generate c1 = topup_per_recipient_thousands1
	generate c2 = c1 + topup_per_recipient_thousands2
	generate c3 = c2 + topup_per_recipient_thousands3
	generate c4 = c3 + topup_per_recipient_thousands4
	generate c5 = c4 + topup_per_recipient_thousands5
	local panel = 0
	local panels ""
	foreach c of local classes {
		foreach g in 1 2 {
			local ++panel
			local panels "`panels' cx_p`panel'"
			local lab = cond(`ncls' > 1, "${cx_lab`c'} - ", "") + cond(`g' == 1, "Men", "Women")
			quietly count if pension_class == `c' & gender == `g'
			if r(N) > 0 {
				twoway 	(area c5 year if pension_class == `c' & gender == `g', color("`maroon'") lcolor("`maroon'"))	///
						(area c4 year if pension_class == `c' & gender == `g', color("`rose'") lcolor("`rose'"))		///
						(area c3 year if pension_class == `c' & gender == `g', color("`navy'") lcolor("`navy'"))	///
						(area c2 year if pension_class == `c' & gender == `g', color("`steel'") lcolor("`steel'"))	///
						(area c1 year if pension_class == `c' & gender == `g', color("`lsteel'") lcolor("`lsteel'")),	///
						title("`lab'", size(medsmall) color("`navy'") position(11)) ytitle("Thousands, `curr' per month") xtitle("Year")	///
						`ycommon' `gcommon' legend(order(5 "Q1" 4 "Q2" 3 "Q3" 2 "Q4" 1 "Q5") rows(1) position(6) size(small)) name(cx_p`panel', replace) nodraw
			}
			else {
				twoway scatteri 0 0, title("`lab' (no recipients)", size(medsmall) color("`navy'") position(11)) `gcommon' name(cx_p`panel', replace) nodraw
			}
		}
	}
	graph combine `panels', cols(2) graphregion(color(white))	///
		title("Government top-up per recipient, by wage quintile and gender, `y0'-`y1'", size(medlarge) color("`navy'"))
	cx_save 11_topup_per_recipient_by_quintile_gender


	****************************************************************************
	//	12  SHARE RECEIVING A TOP-UP AND AVERAGE SIZE, BY WAGE DECILE AT RETIREMENT
	//	    (stock of old-age pensioners at the end of the projection)
	use `stock', clear
	keep if pension_type == 1 & year == `y1' & !missing(wage_decile_ret)
	collapse (sum) n_pay sub_n subpct_sum, by(pension_class wage_decile_ret)
	cx_labels
	label values pension_class cx_sys
	decode pension_class, generate(system)
	generate share_receiving_topup_pct = 100 * sub_n / n_pay
	generate avg_topup_pct_of_own_wage = subpct_sum / sub_n
	rename (n_pay sub_n) (pensioners recipients)
	cx_xlsx 12_topup_share_and_size_by_decile data
	//	chart: all systems together
	use `stock', clear
	keep if pension_type == 1 & year == `y1' & !missing(wage_decile_ret)
	collapse (sum) n_pay sub_n subpct_sum, by(wage_decile_ret)
	generate share_receiving_topup_pct = 100 * sub_n / n_pay
	generate avg_topup_pct_of_own_wage = subpct_sum / sub_n
	twoway 	(bar share_receiving_topup_pct wage_decile_ret, barwidth(0.65) color("`navy'")),	///
			title("Share receiving a top-up", size(medsmall) color("`navy'") position(11)) ytitle("Percent of pensioners") xtitle("Wage decile at retirement")	///
			xlabel(1(1)10, labsize(small) nogrid) ylabel(0(20)100, angle(0) grid glcolor(gs14) labsize(small)) `gcommon' legend(off) name(cx_a, replace) nodraw
	twoway 	(bar avg_topup_pct_of_own_wage wage_decile_ret, barwidth(0.65) color("`maroon'")),	///
			title("Average top-up of recipients", size(medsmall) color("`navy'") position(11)) ytitle("Percent of the recipient's own wage") xtitle("Wage decile at retirement")	///
			xlabel(1(1)10, labsize(small) nogrid) ylabel(#6, angle(0) grid glcolor(gs14) labsize(small)) `gcommon' legend(off) name(cx_b, replace) nodraw
	graph combine cx_a cx_b, cols(2) graphregion(color(white))	///
		title("Government top-up: share receiving and average size, by wage decile, `y1'", size(medlarge) color("`navy'"))	///
		note("Pensioner stock in `y1'; top-up = government-financed component of the pension, as a percent of the recipient's own wage.", size(vsmall) color(gs8))
	cx_save 12_topup_share_and_size_by_decile
}


********************************************************************************
//	13  SHARE RETIRING WITH A LUMP SUM, BY WAGE DECILE AND YEAR
if `has_lump' == 0 display as text "No new retiree takes a lump sum: chart 13 is skipped"
else {
	use `newret', clear
	keep if !missing(wage_decile_ret)
	generate w_all  = weight
	generate w_lump = weight * (gets_lumpsum == 1)
	preserve
		collapse (sum) w_all w_lump, by(year pension_class wage_decile_ret)
		generate lump_sum_share_pct = 100 * w_lump / w_all
		cx_labels
		label values pension_class cx_sys
		decode pension_class, generate(system)
		rename (w_all w_lump) (new_retirees take_lump_sum)
		cx_xlsx 13_lump_sum_share_by_decile_and_year data
	restore
	tempfile lsfile
	preserve
		collapse (sum) w_all w_lump, by(year wage_decile_ret)
		generate lump_sum_share_pct = 100 * w_lump / w_all
		save `lsfile'
	restore
	collapse (sum) w_all w_lump, by(wage_decile_ret)
	generate lump_sum_share_pct = 100 * w_lump / w_all
	twoway 	(bar lump_sum_share_pct wage_decile_ret, barwidth(0.65) color("`grey'")),	///
			title("By wage decile at retirement (all years)", size(medsmall) color("`navy'") position(11)) ytitle("Percent of new retirees") xtitle("Wage decile at retirement")	///
			xlabel(1(1)10, labsize(small) nogrid) ylabel(0(20)100, angle(0) grid glcolor(gs14) labsize(small)) `gcommon' legend(off) name(cx_a, replace) nodraw
	use `lsfile', clear
	twoway 	(line lump_sum_share_pct year if wage_decile_ret == 1, lcolor("`maroon'") lwidth(medthick))		///
			(line lump_sum_share_pct year if wage_decile_ret == 5, lcolor("`steel'") lwidth(medthick))		///
			(line lump_sum_share_pct year if wage_decile_ret == 10, lcolor("`navy'") lwidth(medthick)),	///
			title("By year, for deciles 1, 5 and 10", size(medsmall) color("`navy'") position(11)) ytitle("Percent of new retirees") xtitle("Year")	///
			ylabel(0(20)100, angle(0) grid glcolor(gs14) labsize(small)) xlabel(, labsize(small) nogrid) `gcommon'	///
			legend(order(1 "Decile 1" 2 "Decile 5" 3 "Decile 10") rows(1) position(6) size(small)) name(cx_b, replace) nodraw
	graph combine cx_a cx_b, cols(2) graphregion(color(white))	///
		title("Share retiring with a lump sum, `y0'-`y1'", size(medlarge) color("`navy'"))
	cx_save 13_lump_sum_share_by_decile_and_year
}


********************************************************************************
//	14  RETIREMENT OUTCOMES BY WAGE DECILE
//	    lump-sum share (when there are lump sums), replacement rate and income adequacy, lifetime pension (all years pooled)
use `newret', clear
keep if !missing(wage_decile_ret)
generate w_all  = weight
generate w_lump = weight * (gets_lumpsum == 1)
tempfile outc1 outc2
preserve
	collapse (sum) w_all w_lump, by(wage_decile_ret)
	generate lump_sum_share_pct = 100 * w_lump / w_all
	keep wage_decile_ret lump_sum_share_pct
	save `outc1'
restore
keep if gets_lumpsum != 1 & !missing(pension_benefit) & !missing(replacement_rate)
generate double lifetime_multiple = pension_benefit * `payper' * life_expectancy / (12 * average_wage)
generate double w = weight
foreach v in replacement_rate income_adequacy lifetime_multiple {
	generate double wx_`v' = w * `v'
}
collapse (sum) w wx_replacement_rate wx_income_adequacy wx_lifetime_multiple, by(wage_decile_ret)
generate replacement_rate_pct       = wx_replacement_rate / w
generate income_adequacy_pct        = wx_income_adequacy / w
generate lifetime_pension_multiple  = wx_lifetime_multiple / w
rename w pensioners
keep wage_decile_ret pensioners replacement_rate_pct income_adequacy_pct lifetime_pension_multiple
merge 1:1 wage_decile_ret using `outc1', nogenerate
order wage_decile_ret lump_sum_share_pct replacement_rate_pct income_adequacy_pct lifetime_pension_multiple pensioners
if `has_lump' == 0 drop lump_sum_share_pct
cx_xlsx 14_retirement_outcomes_by_decile data
generate dec_a = wage_decile_ret - 0.2
generate dec_b = wage_decile_ret + 0.2
local panels "cx_b cx_c"
if `has_lump' == 1 {
	local panels "cx_a cx_b cx_c"
	twoway 	(bar lump_sum_share_pct wage_decile_ret, barwidth(0.65) color("`grey'")),	///
			title("Share taking a lump sum", size(medsmall) color("`navy'") position(11)) ytitle("Percent of outcomes") xtitle("Wage decile at retirement")	///
			xlabel(1(1)10, labsize(small) nogrid) ylabel(0(20)100, angle(0) grid glcolor(gs14) labsize(small)) `gcommon' legend(off) name(cx_a, replace) nodraw
}
twoway 	(bar replacement_rate_pct dec_a, barwidth(0.4) color("`maroon'"))	///
		(bar income_adequacy_pct dec_b, barwidth(0.4) color("`navy'")),		///
		title("Replacement rate and income adequacy, pensioners", size(medsmall) color("`navy'") position(11)) ytitle("Percent") xtitle("Wage decile at retirement")	///
		xlabel(1(1)10, labsize(small) nogrid) ylabel(#6, angle(0) grid glcolor(gs14) labsize(small)) `gcommon'	///
		legend(order(1 "Replacement rate (own wage)" 2 "Income adequacy (economy-average wage)") cols(1) position(6) size(small)) name(cx_b, replace) nodraw
twoway 	(bar lifetime_pension_multiple wage_decile_ret, barwidth(0.65) color("`steel'")),	///
		title("Total pension received over the lifetime", size(medsmall) color("`navy'") position(11)) ytitle("Multiples of the annual economy-average wage") xtitle("Wage decile at retirement")	///
		xlabel(1(1)10, labsize(small) nogrid) ylabel(#6, angle(0) grid glcolor(gs14) labsize(small)) `gcommon' legend(off) name(cx_c, replace) nodraw
graph combine `panels', cols(2) graphregion(color(white))	///
	title("Retirement outcomes across the wage distribution, new retirees `y0'-`y1'", size(medlarge) color("`navy'"))	///
	note("All new old-age retirees of `y0'-`y1' pooled, by wage decile at retirement. Lifetime pension = initial monthly pension x `payper' payments x expected years of life" ///
		 "at retirement, divided by the annual economy-average wage.", size(vsmall) color(gs8))
cx_save 14_retirement_outcomes_by_decile


********************************************************************************
//	16  AVERAGE REPLACEMENT RATE BY YEAR, AND BY PENSION CLASS
use `newret', clear
keep if gets_lumpsum != 1 & !missing(pension_benefit) & !missing(replacement_rate)
generate double w  = weight
generate double wx = weight * replacement_rate
tempfile rr_all
preserve
	collapse (sum) w wx, by(year)
	generate avg_replacement_rate_pct = wx / w
	generate pension_class = 0
	save `rr_all'
restore
collapse (sum) w wx, by(year pension_class)
generate avg_replacement_rate_pct = wx / w
append using `rr_all'
label define cx_sys0 0 "All new retirees" 1 "`lab_db'" 2 "`lab_dc'", replace
label values pension_class cx_sys0
decode pension_class, generate(group)
rename w pensioners
keep year group pension_class pensioners avg_replacement_rate_pct
sort pension_class year
cx_xlsx 16_replacement_rate_by_year_and_class data
if `ncls' > 1 {
	twoway 	(line avg_replacement_rate_pct year if pension_class == 0, lcolor("`navy'") lwidth(medthick)),	///
			title("All new retirees", size(medsmall) color("`navy'") position(11)) ytitle("Percent of own wage") xtitle("Year")	///
			`ycommon' `gcommon' legend(off) name(cx_a, replace) nodraw
	twoway 	(line avg_replacement_rate_pct year if pension_class == 1, lcolor("`steel'") lwidth(medthick))		///
			(line avg_replacement_rate_pct year if pension_class == 2, lcolor("`navy'") lwidth(medthick)),	///
			title("By pension class", size(medsmall) color("`navy'") position(11)) ytitle("Percent of own wage") xtitle("Year")	///
			`ycommon' `gcommon' legend(order(1 "`lab_db'" 2 "`lab_dc'") rows(1) position(6) size(small)) name(cx_b, replace) nodraw
	graph combine cx_a cx_b, cols(2) graphregion(color(white))	///
		title("Average replacement rate of new retirees, `y0'-`y1'", size(medlarge) color("`navy'"))
}
else {
	twoway 	(line avg_replacement_rate_pct year if pension_class == 0, lcolor("`navy'") lwidth(medthick)),	///
			title("Average replacement rate of new retirees, `y0'-`y1'", size(medlarge) color("`navy'")) ytitle("Percent of own wage") xtitle("Year")	///
			`ycommon' `gcommon' legend(off)
}
cx_save 16_replacement_rate_by_year_and_class

********************************************************************************
//	17-20  OLD-AGE AND SURVIVOR PENSIONS (all pension types in payment)
if `ntypes' < 2 display as text "Only one pension type in payment: charts 17-20 are skipped"
else {
	//	17  Pensions in payment by type (stacked)
	use `stock', clear
	collapse (sum) pensions=n_pay benefit_sum=ben_sum, by(year pension_type)
	fillin year pension_type
	replace pensions = 0 if missing(pensions)
	replace benefit_sum = 0 if missing(benefit_sum)
	drop _fillin
	tempfile bytype
	save `bytype'
	bysort year: egen double _tot = total(pensions)
	quietly summarize _tot
	cx_unit `r(max)'
	drop _tot
	generate pensions_${cx_unit} = pensions / ${cx_div}
	generate type = ""
	foreach t of local types {
		replace type = "`tlab`t''" if pension_type == `t'
	}
	preserve
		keep year pension_type type pensions pensions_${cx_unit}
		cx_xlsx 17_pensions_by_type data
	restore
	keep year pension_type pensions_${cx_unit}
	reshape wide pensions_${cx_unit}, i(year) j(pension_type)
	local cum = "0"
	local areas ""
	local order ""
	local k = 0
	foreach t of local types {
		local ++k
		local cum = "`cum' + pensions_${cx_unit}`t'"
		generate cum`t' = `cum'
		local areas `"(area cum`t' year, color("`tcol`t''") lcolor("`tcol`t''")) `areas'"'
		local order `"`=`ntypes' - `k' + 1' "`tlab`t''" `order'"'
	}
	twoway 	`areas',	///
			title("Pensions in payment, by type, `y0'-`y1'", size(medlarge) color("`navy'"))	///
			ytitle("${cx_Unit}") xtitle("Year") `ycommon' `gcommon'	///
			legend(order(`order') rows(1) position(6) size(small))
	cx_save 17_pensions_by_type

	//	18  Spending by type: share of GDP (nominal billions in the Excel file)
	use `bytype', clear
	generate double spending_billions = `payper' * benefit_sum / 1e9
	if `has_gdp' == 1 {
		merge m:1 year using `gdp', nogenerate keep(1 3)
		generate double spending_pct_gdp = 100 * `payper' * benefit_sum / gdp
		local v15 = "spending_pct_gdp"
		local yt15 = "Percent of GDP"
		local tt15 = "Pension spending by type, share of GDP, `y0'-`y1'"
	}
	else {
		local v15 = "spending_billions"
		local yt15 = "Billions of `curr' per year (nominal)"
		local tt15 = "Pension spending by type, `y0'-`y1'"
	}
	generate type = ""
	foreach t of local types {
		replace type = "`tlab`t''" if pension_type == `t'
	}
	preserve
		capture drop gdp
		drop benefit_sum
		cx_xlsx 18_spending_by_type data
	restore
	keep year pension_type `v15'
	reshape wide `v15', i(year) j(pension_type)
	local cum = "0"
	local areas ""
	local order ""
	local k = 0
	foreach t of local types {
		local ++k
		replace `v15'`t' = 0 if missing(`v15'`t')
		local cum = "`cum' + `v15'`t'"
		generate cum`t' = `cum'
		local areas `"(area cum`t' year, color("`tcol`t''") lcolor("`tcol`t''")) `areas'"'
		local order `"`=`ntypes' - `k' + 1' "`tlab`t''" `order'"'
	}
	twoway 	`areas',	///
			title("`tt15'", size(medlarge) color("`navy'"))	///
			ytitle("`yt15'") xtitle("Year") `ycommon' `gcommon'	///
			legend(order(`order') rows(1) position(6) size(small))
	cx_save 18_spending_by_type

	//	19  Average pension by type: nominal, and as a share of the average contributor wage
	use `bytype', clear
	generate double avg_pension_thousands = benefit_sum / pensions / 1000
	merge m:1 year using `aff', nogenerate keep(1 3) keepusing(avg_wage)
	generate double avg_pension_pct_avg_wage = 100 * benefit_sum / pensions / avg_wage
	generate type = ""
	foreach t of local types {
		replace type = "`tlab`t''" if pension_type == `t'
	}
	preserve
		keep year pension_type type avg_pension_thousands avg_pension_pct_avg_wage avg_wage
		cx_xlsx 19_average_pension_by_type data
	restore
	keep year pension_type avg_pension_thousands avg_pension_pct_avg_wage
	reshape wide avg_pension_thousands avg_pension_pct_avg_wage, i(year) j(pension_type)
	local l1 ""
	local l2 ""
	local order ""
	local k = 0
	foreach t of local types {
		local ++k
		local l1 `"`l1' (line avg_pension_thousands`t' year, lcolor("`tcol`t''") lwidth(medthick))"'
		local l2 `"`l2' (line avg_pension_pct_avg_wage`t' year, lcolor("`tcol`t''") lwidth(medthick))"'
		local order `"`order' `k' "`tlab`t''""'
	}
	twoway `l1', title("Thousands of `curr' per month (nominal)", size(medsmall) color("`navy'") position(11)) ytitle("") xtitle("Year")	///
		`ycommon' `gcommon' legend(order(`order') rows(1) position(6) size(small)) name(cx_a, replace) nodraw
	twoway `l2', title("Percent of the average contributor wage", size(medsmall) color("`navy'") position(11)) ytitle("") xtitle("Year")	///
		`ycommon' `gcommon' legend(order(`order') rows(1) position(6) size(small)) name(cx_b, replace) nodraw
	graph combine cx_a cx_b, cols(2) graphregion(color(white))	///
		title("Average pension in payment, by type, `y0'-`y1'", size(medlarge) color("`navy'"))
	cx_save 19_average_pension_by_type

	//	20  Pensions in payment by age and type, selected years
	use `stock', clear
	keep if inlist(year, `=subinstr(trim("`distyears'"), " ", ",", .)')
	collapse (sum) pensions=n_pay, by(year pension_type age)
	replace pensions = pensions / 1000
	rename pensions pensions_thousands
	generate type = ""
	foreach t of local types {
		replace type = "`tlab`t''" if pension_type == `t'
	}
	cx_xlsx 20_pensions_by_age_and_type data
	drop type
	reshape wide pensions_thousands, i(year age) j(pension_type)
	local panels ""
	sort year age
	foreach y of local distyears {
		local bars ""
		local order ""
		local k = 0
		foreach t of local types {
			local ++k
			capture replace pensions_thousands`t' = 0 if missing(pensions_thousands`t')
			local bars `"`bars' (line pensions_thousands`t' age if year == `y', lcolor("`tcol`t''") lwidth(medthick))"'
			local order `"`order' `k' "`tlab`t''""'
		}
		twoway `bars', title("`y'", size(medsmall) color("`navy'") position(11)) ytitle("Thousands") xtitle("Age")	///
			`ycommon' `gcommon' legend(order(`order') rows(1) position(6) size(small)) name(cx_y`y', replace) nodraw
		local panels "`panels' cx_y`y'"
	}
	graph combine `panels', cols(`: word count `distyears'') ycommon graphregion(color(white))	///
		title("Pensions in payment by age and type", size(medlarge) color("`navy'"))
	cx_save 20_pensions_by_age_and_type
}


********************************************************************************
//	21  THEORETICAL DISTRIBUTION OF NEW AFFILIATES (ENTRANTS) BY AGE AND GENDER (all projection years pooled)
if `has_affbk' == 1 {
	use `affbk', clear
	collapse (sum) entrants=num_new_affiliates, by(gender age)
	bysort gender: egen double _t = total(entrants)
	generate double share_pct = 100 * entrants / _t
	drop _t
	label values gender cx_gen
	cx_labels
	decode gender, generate(gender_name)
	cx_xlsx 21_entrants_age_distribution data
	twoway 	(line share_pct age if gender == 1, lcolor("`navy'") lwidth(medthick))	///
			(line share_pct age if gender == 2, lcolor("`maroon'") lwidth(medthick) lpattern(dash)),	///
			title("Distribution of new affiliates (entrants) by age, `y0'-`y1'", size(medlarge) color("`navy'"))	///
			ytitle("Percent of entrants of each gender") xtitle("Age at entry") `ycommon' `gcommon'	///
			legend(order(1 "Men" 2 "Women") rows(1) position(6) size(small))	///
			note("New affiliates of all projection years (`y0'-`y1'), weighted.", size(vsmall) color(gs8))
	cx_save 21_entrants_age_distribution
}


********************************************************************************
//	22, 23, 24  POPULATION (UN projections in the population input file)
if `has_pop' == 1 {
	use `pop', clear
	keep if inrange(year, `=`y0' - 1', `y1')
	sort year
	//	22  Growth rates
	generate double growth_total_pct   = 100 * (pop / pop[_n - 1] - 1)
	generate double growth_working_pct = 100 * (p_work / p_work[_n - 1] - 1)
	preserve
		keep if year >= `y0'
		keep year growth_total_pct growth_working_pct
		cx_xlsx 22_population_growth_rates data
		twoway 	(line growth_total_pct year, lcolor("`navy'") lwidth(medthick))	///
				(line growth_working_pct year, lcolor("`maroon'") lwidth(medthick) lpattern(dash)),	///
				title("Population growth rates of `country_name', `y0'-`y1'", size(medlarge) color("`navy'"))	///
				ytitle("Percent a year") xtitle("Year") `ycommon' `gcommon'	///
				legend(order(1 "Total population" 2 "Age 15-`ra_m1'") rows(1) position(6) size(small))	///
				note("Population of the country (UN World Population Prospects), not of the public service. `ra_note'.", size(vsmall) color(gs8))
		cx_save 22_population_growth_rates
	restore

	//	23  Dependency ratios
	keep if year >= `y0'
	generate double old_age_dependency_pct = 100 * p_old / p_work
	generate double support_ratio          = p_work / p_old
	generate double total_dependency_pct   = 100 * (p_child + p_old) / p_work
	preserve
		keep year old_age_dependency_pct support_ratio total_dependency_pct
		cx_xlsx 23_dependency_ratios data
	restore
	//	As in Report 2025: old-age dependency and the support ratio on the left axis, total dependency on the right axis
	twoway 	(line old_age_dependency_pct year, lcolor("`maroon'") lwidth(medthick))	///
			(line support_ratio year, lcolor("`steel'") lwidth(medthick) lpattern(dash))	///
			(line total_dependency_pct year, lcolor("`navy'") lwidth(medthick) yaxis(2)),	///
			title("Dependency ratios of `country_name', `y0'-`y1'", size(medlarge) color("`navy'"))	///
			ytitle("Old-age dependency (%), support ratio") ytitle("Total dependency (%)", axis(2)) xtitle("Year")	///
			ylabel(#6, angle(0) grid glcolor(gs14) labsize(small)) ylabel(#6, angle(0) labsize(small) axis(2)) xlabel(, labsize(small) nogrid)	///
			yscale(range(0)) yscale(range(0) axis(2)) graphregion(color(white) margin(small)) plotregion(color(white) lcolor(white))	///
			legend(order(1 "Old-age dependency: (`ra_fixed'+) / (15-`ra_m1'), %" 2 "Support ratio: (15-`ra_m1') / (`ra_fixed'+)" 3 "Total dependency: (0-14 + `ra_fixed'+) / (15-`ra_m1'), % (right axis)") cols(1) position(6) size(small))	///
			note("Population of the country (UN World Population Prospects), not of the public service. `ra_note'.", size(vsmall) color(gs8))
	cx_save 23_dependency_ratios

	//	24  Population by age group (every 5 years)
	keep if mod(year, 5) == 0 | year == `y0'
	quietly summarize pop
	cx_unit `=r(max) * 1000'
	foreach v in pop p_child p_work p_old {
		generate double `v'_s = `v' * 1000 / ${cx_div}
	}
	generate double c1 = p_child_s
	generate double c2 = c1 + p_work_s
	generate double c3 = c2 + p_old_s
	preserve
		keep year pop p_child p_work p_old
		rename (pop p_child p_work p_old) (total_thousands age_0_14_thousands age_15_`ra_m1'_thousands age_`ra_fixed'_plus_thousands)
		cx_xlsx 24_population_by_age_group data
	restore
	twoway 	(bar c3 year, barwidth(3.6) color("`maroon'"))	///
			(bar c2 year, barwidth(3.6) color("`steel'"))	///
			(bar c1 year, barwidth(3.6) color("`lsteel'")),	///
			title("Population of `country_name' by age group, `y0'-`y1'", size(medlarge) color("`navy'"))	///
			ytitle("${cx_Unit}") xtitle("Year") `ycommon' `gcommon'	///
			legend(order(3 "0-14" 2 "15-`ra_m1'" 1 "`ra_fixed' and over") rows(1) position(6) size(small))	///
			note("Population of the country (UN World Population Prospects), not of the public service. `ra_note'.", size(vsmall) color(gs8))
	cx_save 24_population_by_age_group
}


********************************************************************************
//	25  LENGTH OF SERVICE BY AGE AND GENDER
local panels ""
if `has_affbk' == 1 {
	use `affbk', clear
	keep if year == `y0' & num_contributors > 0
	generate double service_years = los / 12
	keep year age gender num_contributors service_years
	tempfile s25a
	save `s25a'
	twoway 	(line service_years age if gender == 1 & num_contributors >= 100, lcolor("`navy'") lwidth(medthick))	///
			(line service_years age if gender == 2 & num_contributors >= 100, lcolor("`maroon'") lwidth(medthick) lpattern(dash)),	///
			title("Contributors, `y0'", size(medsmall) color("`navy'") position(11)) ytitle("Years of service") xtitle("Age")	///
			`ycommon' `gcommon' legend(order(1 "Men" 2 "Women") rows(1) position(6) size(small)) name(cx_a, replace) nodraw
	local panels "cx_a"
}
if `has_newret_los' == 1 {
	use `newret', clear
	keep if !missing(los) & !missing(age_retired) & gets_lumpsum != 1
	generate double w = weight
	generate double wx = weight * los / 12
	collapse (sum) w wx, by(gender age_retired)
	generate double service_years = wx / w
	keep if w >= 1
	rename w new_retirees
	tempfile s25b
	save `s25b'
	twoway 	(line service_years age_retired if gender == 1, lcolor("`navy'") lwidth(medthick))	///
			(line service_years age_retired if gender == 2, lcolor("`maroon'") lwidth(medthick) lpattern(dash)),	///
			title("New old-age retirees, at retirement (`y0'-`y1')", size(medsmall) color("`navy'") position(11)) ytitle("Years of service") xtitle("Age at retirement")	///
			`ycommon' `gcommon' legend(order(1 "Men" 2 "Women") rows(1) position(6) size(small)) name(cx_b, replace) nodraw
	local panels "`panels' cx_b"
}
else display as text "The new-retiree chart data has no length of service (runs before 12 Nov 2026): chart 25 shows contributors only"
if "`panels'" != "" {
	clear
	if `has_affbk' == 1 {
		use `s25a', clear
		generate group = "Contributors"
	}
	if `has_newret_los' == 1 {
		preserve
			use `s25b', clear
			rename age_retired age
			generate group = "New retirees at retirement"
			tempfile s25c
			save `s25c'
		restore
		append using `s25c'
	}
	cx_labels
	label values gender cx_gen
	decode gender, generate(gender_name)
	cx_xlsx 25_length_of_service_by_age_gender data
	graph combine `panels', cols(`: word count `panels'') graphregion(color(white))	///
		title("Length of service by age and gender", size(medlarge) color("`navy'"))
	cx_save 25_length_of_service_by_age_gender
}


********************************************************************************
//	26  AVERAGE BASE SALARY OF CONTRIBUTORS BY AGE AND GENDER (first projection year)
if `has_affbk' == 1 {
	use `affbk', clear
	keep if year == `y0' & num_contributors > 0
	generate double salary_thousands = wage / 1000
	keep year age gender num_contributors salary_thousands
	//	ages with fewer than 100 contributors of a gender are not drawn (they are in the Excel file)
	cx_labels
	label values gender cx_gen
	decode gender, generate(gender_name)
	cx_xlsx 26_salary_by_age_gender data
	twoway 	(line salary_thousands age if gender == 1 & num_contributors >= 100, lcolor("`navy'") lwidth(medthick))	///
			(line salary_thousands age if gender == 2 & num_contributors >= 100, lcolor("`maroon'") lwidth(medthick) lpattern(dash)),	///
			title("Average monthly salary of contributors by age, `y0'", size(medlarge) color("`navy'"))	///
			ytitle("Thousands of `curr' per month") xtitle("Age") `ycommon' `gcommon'	///
			legend(order(1 "Men" 2 "Women") rows(1) position(6) size(small))
	cx_save 26_salary_by_age_gender
}


********************************************************************************
//	27, 28  AVERAGE OLD-AGE AND SURVIVOR PENSION BY AGE AND GENDER, FIRST AND LAST YEAR OF THE PROJECTION
//	The width of each bar is proportional to the share of that year's pensions of the type at that age and gender
//	(the widest bar is the largest cell). Amounts in first-year prices when the run saved a price index (chart_prices.dta).
tempfile prices2728
local real2728 = 0
capture confirm file "`chartdir'/chart_prices.dta"
if _rc == 0 {
	use "`chartdir'/chart_prices.dta", clear
	save `prices2728'
	local real2728 = 1
}
foreach t in 1 3 {
	local nn = cond(`t' == 1, "27", "28")
	local nm = cond(`t' == 1, "oldage", "survivor")
	use `stock', clear
	keep if pension_type == `t' & inlist(year, `y0', `y1') & n_pay > 0
	if _N == 0 {
		display as text "No `tlab`t'' pensions in `y0' or `y1': chart `nn' is skipped"
		continue
	}
	//	survivors are spread over all adult ages: 5-year age groups; old-age pensions: single ages from 50
	local step = cond(`t' == 1, 1, 5)
	if `step' > 1 replace age = `step' * floor(age / `step')
	collapse (sum) ben_sum n_pay, by(year gender age)
	if `real2728' == 1 {
		merge m:1 year using `prices2728', keep(1 3) nogenerate
		replace ben_sum = ben_sum / price_index
		drop price_index
	}
	generate double avg_pension_thousands = ben_sum / n_pay / 1000
	rename n_pay pensions
	bysort year: egen double _tot = total(pensions)
	generate double share_of_pensions_pct = 100 * pensions / _tot
	drop _tot ben_sum
	if `step' > 1 rename age age_group_start
	cx_labels
	label values gender cx_gen
	decode gender, generate(gender_name)
	cx_xlsx `nn'_`nm'_pension_by_age_gender data
	if `step' > 1 rename age_group_start age
	//	cells with very few pensions make the bars jump: drawn from 50 pensions in the cell (old-age: ages 50 and over)
	local amin = cond(`t' == 1, 50, 0)
	keep if pensions >= 50 & age >= `amin'
	//	rectangles: men to the left of the middle of the age slot, women to the right
	bysort year: egen double _maxsh = max(share_of_pensions_pct)
	generate double _w  = 0.45 * `step' * share_of_pensions_pct / _maxsh
	generate double _mid = age + (`step' - 1) / 2 * (`step' > 1) + (`step' > 1) * 0.5
	generate double _xl = cond(gender == 1, _mid - _w, _mid)
	generate double _xr = cond(gender == 1, _mid, _mid + _w)
	expand 3
	bysort year gender age: generate byte _k = _n
	generate double x    = cond(_k == 1, _xl, cond(_k == 2, _xr, .))
	generate double ytop = cond(_k < 3, avg_pension_thousands, .)
	generate double ybot = cond(_k < 3, 0, .)
	sort year gender age _k
	local yt = "Thousands of `curr' per month" + cond(`real2728' == 1, " (`y0' prices)", " (nominal)")
	local xt = cond(`step' > 1, "Age (5-year groups)", "Age")
	local panels ""
	foreach y in `y0' `y1' {
		twoway 	(rarea ytop ybot x if gender == 1 & year == `y', cmissing(n) color("`navy'") lwidth(none))	///
				(rarea ytop ybot x if gender == 2 & year == `y', cmissing(n) color("`rose'") lwidth(none)),	///
				title("`y'", size(medsmall) color("`navy'") position(11)) ytitle("`yt'") xtitle("`xt'") `ycommon' `gcommon'	///
				legend(order(1 "Men" 2 "Women") rows(1) position(6) size(small)) name(cx_y`y', replace) nodraw
		local panels "`panels' cx_y`y'"
	}
	local yc = cond(`real2728' == 1, "ycommon", "")
	local nt1 = "Bar width proportional to the share of the year's `=lower("`tlab`t''")' pensions at that age and gender."
	local nt2 = cond(`t' == 1, "Ages under 50 and ages with fewer than 50 pensions of a gender are not drawn (all ages are in the Excel file).", "Age groups with fewer than 50 pensions of a gender are not drawn (they are in the Excel file).")
	graph combine `panels', cols(2) `yc' graphregion(color(white))	///
		title("Average `=lower("`tlab`t''")' pension by age and gender, `y0' and `y1'", size(medlarge) color("`navy'"))	///
		note("`nt1'" "`nt2'", size(vsmall) color(gs8))
	cx_save `nn'_`nm'_pension_by_age_gender
}


********************************************************************************
//	29  CONTRIBUTORS AND BENEFICIARIES (every 5 years), AND THE RATIO OF BENEFICIARIES TO CONTRIBUTORS
use `stock', clear
collapse (sum) beneficiaries=n_pay, by(year)
merge 1:1 year using `aff', nogenerate keep(1 3) keepusing(num_contributors)
rename num_contributors contributors
generate double beneficiaries_per_contributor = beneficiaries / contributors
cx_xlsx 29_contributors_and_beneficiaries data
keep if mod(year, 5) == 0 | year == `y0'
quietly summarize contributors
cx_unit `r(max)'
generate double c_s = contributors / ${cx_div}
generate double b_s = beneficiaries / ${cx_div}
generate yc = year - 0.9
generate yb = year + 0.9
twoway 	(bar c_s yc, barwidth(1.8) color("`navy'"))	///
		(bar b_s yb, barwidth(1.8) color("`rose'"))	///
		(line beneficiaries_per_contributor year, lcolor("`maroon'") lwidth(medthick) yaxis(2)),	///
		title("Contributors and beneficiaries, `y0'-`y1'", size(medlarge) color("`navy'"))	///
		ytitle("${cx_Unit}") ytitle("Beneficiaries per contributor", axis(2)) xtitle("Year")	///
		ylabel(#6, angle(0) grid glcolor(gs14) labsize(small)) ylabel(#6, angle(0) labsize(small) axis(2)) xlabel(, labsize(small) nogrid)	///
		yscale(range(0)) yscale(range(0) axis(2)) graphregion(color(white) margin(small)) plotregion(color(white) lcolor(white))	///
		legend(order(1 "Contributors" 2 "Beneficiaries (all pension types)" 3 "Beneficiaries per contributor (right axis)") rows(1) position(6) size(small))
cx_save 29_contributors_and_beneficiaries


********************************************************************************
//	30, 31  FINANCING: SURPLUS/DEFICIT AND TOTAL GOVERNMENT COST, SHARE OF GDP
if `has_fin' == 1 {
	use `fin', clear
	keep if inrange(year, `y0', `y1') & !missing(balance_pct_gdp)
	quietly summarize year
	local f0 = r(min)
	local f1 = r(max)
	preserve
		keep year revenue_pct_gdp spending_pct_gdp admin_costs_pct_gdp balance_pct_gdp
		cx_xlsx 30_balance_pct_gdp data
	restore
	twoway 	(bar balance_pct_gdp year, barwidth(0.8) color("`rose'"))	///
			(line revenue_pct_gdp year, lcolor("`navy'") lwidth(medthick))	///
			(line spending_pct_gdp year, lcolor("`maroon'") lwidth(medthick)),	///
			title("Surplus/deficit of the pension fund, share of GDP, `f0'-`f1'", size(medlarge) color("`navy'"))	///
			ytitle("Percent of GDP") xtitle("Year") yline(0, lcolor(gs10)) ylabel(#6, angle(0) grid glcolor(gs14) labsize(small)) xlabel(, labsize(small) nogrid)	///
			graphregion(color(white) margin(small)) plotregion(color(white) lcolor(white))	///
			legend(order(1 "Balance (revenue - spending - administration)" 2 "Contribution revenue" 3 "Pension spending") rows(2) position(6) size(small))
	cx_save 30_balance_pct_gdp

	//	Government cost = employer contributions it pays as employer + the Treasury transfer that covers the deficit
	generate double gov_cost_pct_gdp = contrib_employer_pct_gdp + treasury_transfer_pct_gdp
	preserve
		keep year contrib_employer_pct_gdp treasury_transfer_pct_gdp gov_cost_pct_gdp
		cx_xlsx 31_government_cost_pct_gdp data
	restore
	generate double c1 = contrib_employer_pct_gdp
	generate double c2 = gov_cost_pct_gdp
	twoway 	(area c2 year, color("`rose'") lcolor("`rose'"))	///
			(area c1 year, color("`steel'") lcolor("`steel'"))	///
			(line gov_cost_pct_gdp year, lcolor("`maroon'") lwidth(medthick)),	///
			title("Total government cost, share of GDP, `f0'-`f1'", size(medlarge) color("`navy'"))	///
			ytitle("Percent of GDP") xtitle("Year") `ycommon' `gcommon'	///
			legend(order(2 "Employer contributions" 1 "Treasury transfer (deficit)" 3 "Total") rows(1) position(6) size(small))
	cx_save 31_government_cost_pct_gdp
}

********************************************************************************
//	32-38  CHARTS THAT USE THE INDIVIDUAL RECORDS OF THE MICROSIMULATION
//	Hiring cohorts: before y0-30, then 10 years, then 5-year groups up to the base year, and members hired in the projection
local hg_lab1 = "Before `=`y0' - 30'"
local hg_lab2 = "`=`y0' - 30'-`=`y0' - 21'"
local hg_lab3 = "`=`y0' - 20'-`=`y0' - 16'"
local hg_lab4 = "`=`y0' - 15'-`=`y0' - 11'"
local hg_lab5 = "`=`y0' - 10'-`=`y0' - 6'"
local hg_lab6 = "`=`y0' - 5'-`=`y0' - 1'"
local hg_lab7 = "Hired from `y0'"
local hg_col1 = "`grey'"
local hg_col2 = "`lsteel'"
local hg_col3 = "`steel'"
local hg_col4 = "`navy'"
local hg_col5 = "`maroon'"
local hg_col6 = "`rose'"
local hg_col7 = "214 196 168"
capture program drop cx_hiregroup
program define cx_hiregroup
	args y0
	generate byte hire_group = 7 if hire_year >= `y0'
	replace hire_group = 6 if hire_year >= `y0' - 5  & hire_year < `y0'
	replace hire_group = 5 if hire_year >= `y0' - 10 & hire_year < `y0' - 5
	replace hire_group = 4 if hire_year >= `y0' - 15 & hire_year < `y0' - 10
	replace hire_group = 3 if hire_year >= `y0' - 20 & hire_year < `y0' - 15
	replace hire_group = 2 if hire_year >= `y0' - 30 & hire_year < `y0' - 20
	replace hire_group = 1 if hire_year <  `y0' - 30
end

//	Price index of the run (startyear = 1), saved with the chart data by the engine
tempfile prices
local has_prices = 0
capture confirm file "`chartdir'/chart_prices.dta"
if _rc == 0 {
	use "`chartdir'/chart_prices.dta", clear
	save `prices'
	local has_prices = 1
}

//	New retirees: hiring year from the length of affiliation when the engine did not save it
use `newret', clear
capture confirm variable hire_year
if _rc {
	capture confirm variable loa
	if _rc == 0 generate int hire_year = year - floor(loa / 12)
}
capture confirm variable hire_year
local has_hire = (_rc == 0)
save `newret', replace


********************************************************************************
//	32  NEW OLD-AGE PENSIONS BY YEAR AND HIRING COHORT
if `has_hire' == 0 display as text "The new-retiree chart data has no hiring year: chart 32 is skipped (it needs a run from 12 Nov 2026)"
else {
	use `newret', clear
	keep if !missing(hire_year)
	cx_hiregroup `y0'
	collapse (sum) new_pensions=weight, by(year hire_group)
	generate cohort = ""
	forvalues g = 1/7 {
		replace cohort = "`hg_lab`g''" if hire_group == `g'
	}
	cx_xlsx 32_new_pensions_by_hiring_cohort data
	drop cohort
	reshape wide new_pensions, i(year) j(hire_group)
	local cum = "0"
	local bars ""
	local order ""
	local k = 0
	forvalues g = 1/7 {
		capture confirm variable new_pensions`g'
		if _rc continue
		replace new_pensions`g' = 0 if missing(new_pensions`g')
		local ++k
		local cum = "`cum' + new_pensions`g' / 1000"
		generate double cum`g' = `cum'
		local bars `"(bar cum`g' year, barwidth(0.8) color("`hg_col`g''") lwidth(none)) `bars'"'
		local order `"`order' `g' "`hg_lab`g''""'
	}
	//	legend order follows the drawing order (the last group is drawn first)
	local nb = `k'
	local order ""
	local k = 0
	forvalues g = 1/7 {
		capture confirm variable cum`g'
		if _rc continue
		local ++k
		local order `"`order' `=`nb' - `k' + 1' "`hg_lab`g''""'
	}
	twoway 	`bars',	///
			title("New old-age pensions by year and hiring cohort, `y0'-`y1'", size(medlarge) color("`navy'"))	///
			ytitle("Thousands") xtitle("Year of retirement") `ycommon' `gcommon'	///
			legend(order(`order') rows(2) position(6) size(small) title("Year of hiring", size(small)))
	cx_save 32_new_pensions_by_hiring_cohort
}


********************************************************************************
//	33  DISTRIBUTION OF THE REPLACEMENT RATE OF NEW OLD-AGE PENSIONS
use `newret', clear
keep if gets_lumpsum != 1 & !missing(pension_benefit) & !missing(replacement_rate)
if _N == 0 display as text "No replacement rates in the new-retiree data: chart 33 is skipped"
else {
	generate double at_100 = 100 * (replacement_rate >= 99.99)
	collapse (p10) p10=replacement_rate (p25) p25=replacement_rate (p50) p50=replacement_rate	///
			 (p75) p75=replacement_rate (p90) p90=replacement_rate (mean) mean=replacement_rate share_at_100_pct=at_100	///
			 (rawsum) new_pensions=weight [aweight = weight], by(year)
	cx_xlsx 33_replacement_rate_distribution data
	twoway 	(rarea p10 p90 year, color("`lsteel'%60") lwidth(none))	///
			(rarea p25 p75 year, color("`steel'%70") lwidth(none))	///
			(line p50 year, lcolor("`navy'") lwidth(medthick))	///
			(line share_at_100_pct year, lcolor("`maroon'") lwidth(medthick) lpattern(dash)),	///
			title("Replacement rate of new old-age pensions, `y0'-`y1'", size(medlarge) color("`navy'"))	///
			ytitle("Percent") xtitle("Year of retirement") `ycommon' `gcommon'	///
			legend(order(3 "Median" 2 "25th-75th percentile" 1 "10th-90th percentile" 4 "Share at 100% of the reference wage") rows(2) position(6) size(small))	///
			note("Pension at award / reference wage, weighted.", size(vsmall) color(gs8))
	cx_save 33_replacement_rate_distribution
}


********************************************************************************
//	34  EXPECTED LIFETIME PENSION AGAINST LIFETIME CONTRIBUTIONS, BY HIRING COHORT AND GENDER
//	Members hired in the projection (all their contributions are in the run). Expected lifetime pension = pension at award x
//	payments a year x life expectancy at retirement, in startyear prices; contributions = employee + legal employer rate, startyear prices.
local ok34 = 0
use `newret', clear
capture confirm variable contrib_real_cum
if _rc == 0 & `has_hire' == 1 & `has_prices' == 1 {
	keep if hire_year >= `y0' & gets_lumpsum != 1 & !missing(pension_benefit, life_expectancy, contrib_real_cum) & contrib_real_cum > 0
	if _N > 0 local ok34 = 1
}
if `ok34' == 0 display as text "No new retirees hired in the projection with lifetime contributions (or no price index): chart 34 is skipped"
else {
	merge m:1 year using `prices', keep(1 3) nogenerate
	generate double pension_real   = weight * pension_benefit * `payper' * life_expectancy / price_index
	generate double contrib_real   = weight * contrib_real_cum
	generate int hire_cohort = 5 * floor(hire_year / 5)
	collapse (sum) pension_real contrib_real new_pensions=weight, by(hire_cohort gender)
	generate double ratio = pension_real / contrib_real
	cx_labels
	label values gender cx_gen
	decode gender, generate(gender_name)
	rename (pension_real contrib_real) (expected_lifetime_pension_real lifetime_contributions_real)
	cx_xlsx 34_lifetime_pension_vs_contributions data
	//	cohorts with few retirees are not drawn
	generate x_m = hire_cohort + 1.25
	generate x_w = hire_cohort + 3.75
	//	Only cohorts hired at least 40 years before the end of the projection: for later cohorts only the members with
	//	short careers have retired by the end, which pulls the ratio down (all cohorts are in the Excel file)
	local last34 = `y1' - 40
	twoway 	(bar ratio x_m if gender == 1 & new_pensions >= 50 & hire_cohort + 4 <= `last34', barwidth(2.5) color("`navy'"))	///
			(bar ratio x_w if gender == 2 & new_pensions >= 50 & hire_cohort + 4 <= `last34', barwidth(2.5) color("`rose'")),	///
			title("Expected lifetime pension per unit of contributions, hired `y0'-`last34'", size(medlarge) color("`navy'"))	///
			ytitle("Lifetime pension / lifetime contributions") xtitle("Year of hiring (5-year groups)") yline(1, lcolor(gs8) lpattern(dash))	///
			`ycommon' `gcommon' legend(order(1 "Men" 2 "Women") rows(1) position(6) size(small))	///
			note("Members hired in `y0'-`last34' (later cohorts have not finished retiring by `y1'). Pension at award x `payper' payments x life expectancy at retirement;" ///
				 "contributions at the employee + legal employer rate. Both in `y0' prices, undiscounted; the pension keeps its real value (price indexation).", size(vsmall) color(gs8))
	cx_save 34_lifetime_pension_vs_contributions
}


********************************************************************************
//	35  HOW MEMBERS LEAVE THE ACTIVE POPULATION, BY HIRING COHORT AND GENDER (all exits in the projection)
capture confirm file "`chartdir'/chart_exits.dta"
if _rc display as text "No exit data (chart_exits.dta, runs from 12 Nov 2026): chart 35 is skipped"
else {
	use "`chartdir'/chart_exits.dta", clear
	keep if !missing(outcome, hire_year)
	cx_hiregroup `y0'
	collapse (sum) n, by(gender hire_group outcome)
	bysort gender hire_group: egen double _t = total(n)
	generate double share_pct = 100 * n / _t
	drop _t
	generate cohort = ""
	forvalues g = 1/7 {
		replace cohort = "`hg_lab`g''" if hire_group == `g'
	}
	label define cx_out 1 "Died before the minimum service" 2 "Died with the minimum service" 3 "Retired with a pension" 4 "Retired with a lump sum" 5 "Left with no pension or lump sum", replace
	label values outcome cx_out
	decode outcome, generate(outcome_name)
	cx_labels
	label values gender cx_gen
	decode gender, generate(gender_name)
	rename n exits
	cx_xlsx 35_exits_by_hiring_cohort data
	keep gender hire_group outcome share_pct
	reshape wide share_pct, i(gender hire_group) j(outcome)
	forvalues o = 1/5 {
		capture confirm variable share_pct`o'
		if _rc generate share_pct`o' = 0
		replace share_pct`o' = 0 if missing(share_pct`o')
	}
	label define cx_hg 1 "`hg_lab1'" 2 "`hg_lab2'" 3 "`hg_lab3'" 4 "`hg_lab4'" 5 "`hg_lab5'" 6 "`hg_lab6'" 7 "`hg_lab7'", replace
	label values hire_group cx_hg
	foreach g in 1 2 {
		local gname = cond(`g' == 1, "Men", "Women")
		graph hbar share_pct1 share_pct2 share_pct3 share_pct4 share_pct5 if gender == `g', over(hire_group, label(labsize(small))) stack	///
			bar(1, color("`maroon'")) bar(2, color("`rose'")) bar(3, color("`navy'")) bar(4, color("`steel'")) bar(5, color("`grey'"))	///
			title("`gname'", size(medsmall) color("`navy'") position(11)) ytitle("Percent of the members who left") ylabel(0(20)100, angle(0) labsize(small) grid glcolor(gs14))	///
			legend(order(1 "Died, under min. service" 2 "Died, min. service met" 3 "Retired, pension" 4 "Retired, lump sum" 5 "Left with nothing") cols(2) size(vsmall) symxsize(*0.6) position(6))	///
			graphregion(color(white)) plotregion(color(white)) name(cx_g`g', replace) nodraw
	}
	graph combine cx_g1 cx_g2, cols(2) graphregion(color(white))	///
		title("How members leave the active population, by year of hiring, `y0'-`y1'", size(medlarge) color("`navy'"))	///
		note("Deaths and retirements of `y0'-`y1'. Recent cohorts have had fewer exits, mostly deaths, by the end of the projection.", size(vsmall) color(gs8))
	cx_save 35_exits_by_hiring_cohort
}


********************************************************************************
//	36  HOW LONG SURVIVOR PENSIONS LAST, BY AGE OF THE SURVIVOR AT THE START (survivor pensions that start in the projection)
local penfile = "`outdir'/1_PROSTv2-`simname'-Pensioners-`y0'-`y1'.dta"
local ok36 = 0
capture confirm file "`penfile'"
if _rc == 0 {
	capture use pension_type startyear pension_end_year weight status age age_died pension_age_award using "`penfile'", clear
	if _rc {
		capture use pension_type startyear pension_end_year weight status age age_died using "`penfile'", clear
		if _rc == 0 generate pension_age_award = .
	}
	if _rc == 0 {
		keep if pension_type == 3 & startyear >= `y0'
		if _N > 0 local ok36 = 1
	}
}
if `ok36' == 0 display as text "No survivor pensions with an end year in the saved pensioner file: chart 36 is skipped"
else {
	//	Age at the start: saved by the engine (pension_age_award); otherwise back from the age at death or at the end
	replace pension_age_award = age_died - (pension_end_year - startyear) if missing(pension_age_award) & !missing(age_died, pension_end_year)
	replace pension_age_award = age - (`y1' + 1 - startyear) if missing(pension_age_award) & missing(pension_end_year)
	generate byte ended = !missing(pension_end_year)
	generate int  dur   = cond(ended, pension_end_year, `y1') - startyear + 1
	generate byte ag = 1 if pension_age_award < 25
	replace ag = 2 if inrange(pension_age_award, 25, 49)
	replace ag = 3 if inrange(pension_age_award, 50, 64)
	replace ag = 4 if pension_age_award >= 65 & !missing(pension_age_award)
	drop if missing(ag)
	//	Kaplan-Meier: share still paid after d years (pensions still paid at the end of the projection are censored)
	generate double ev = weight * ended
	collapse (sum) ev all=weight, by(ag dur)
	generate int _neg = -dur
	bysort ag (_neg): generate double at_risk = sum(all)
	drop _neg
	sort ag dur
	generate double still_paid_pct = 1 - ev / at_risk
	by ag: replace still_paid_pct = still_paid_pct * still_paid_pct[_n - 1] if _n > 1
	replace still_paid_pct = 100 * still_paid_pct
	label define cx_ag 1 "Under 25" 2 "25-49" 3 "50-64" 4 "65 and over", replace
	label values ag cx_ag
	decode ag, generate(age_at_start)
	rename (dur ev all) (years_paid pensions_ended pensions)
	cx_xlsx 36_survivor_pension_duration data
	//	start each curve at 100% in year 0
	bysort ag (years_paid): generate byte _first = (_n == 1)
	expand 2 if _first == 1, generate(_new)
	drop _first
	replace years_paid = 0 if _new == 1
	replace still_paid_pct = 100 if _new == 1
	sort ag years_paid
	keep if years_paid <= 50
	local agcol1 = "`rose'"
	local agcol2 = "`steel'"
	local agcol3 = "`navy'"
	local agcol4 = "`maroon'"
	local aglab1 = "Under 25"
	local aglab2 = "25-49"
	local aglab3 = "50-64"
	local aglab4 = "65 and over"
	quietly levelsof ag, local(ags)
	local lines ""
	local order ""
	local k = 0
	foreach a of local ags {
		local ++k
		local lines `"`lines' (line still_paid_pct years_paid if ag == `a', connect(J) lcolor("`agcol`a''") lwidth(medthick))"'
		local order `"`order' `k' "`aglab`a''""'
	}
	twoway 	`lines',	///
			title("How long survivor pensions last, pensions starting `y0'-`y1'", size(medlarge) color("`navy'"))	///
			ytitle("Percent still paid") xtitle("Years since the pension started") ylabel(0(20)100, angle(0) grid glcolor(gs14) labsize(small)) xlabel(, labsize(small) nogrid) `gcommon'	///
			legend(order(`order') rows(1) position(6) size(small) title("Age of the survivor at the start", size(small)))	///
			note("Survivor pensions that start in `y0'-`y1' (Kaplan-Meier; pensions still paid in `y1' are censored)." ///
				 "A pension ends at death, at the end age of a child's pension, or at the end of a temporary spouse pension.", size(vsmall) color(gs8))
	cx_save 36_survivor_pension_duration
}


********************************************************************************
//	37  OLD-AGE PENSION SPENDING BY WAGE DECILE AT RETIREMENT, SELECTED YEARS
use `stock', clear
keep if pension_type == 1 & inlist(year, `=subinstr(trim("`distyears'"), " ", ",", .)')
replace wage_decile_ret = 0 if missing(wage_decile_ret)
collapse (sum) ben_sum n_pay, by(year wage_decile_ret)
bysort year: egen double _t = total(ben_sum)
generate double spending_share_pct = 100 * ben_sum / _t
drop _t
generate decile = cond(wage_decile_ret == 0, "In payment in the base year (no decile)", string(wage_decile_ret))
rename n_pay pensions
keep year wage_decile_ret decile pensions spending_share_pct
cx_xlsx 37_spending_by_wage_decile data
local ny : word count `distyears'
local bw = 0.8 / `ny'
local bars ""
local order ""
local k = 0
local ycol1 = "`lsteel'"
local ycol2 = "`steel'"
local ycol3 = "`navy'"
local ycol4 = "`maroon'"
local ycol5 = "`rose'"
foreach y of local distyears {
	local ++k
	local col = "`ycol`=min(`k', 5)''"
	generate double x`k' = wage_decile_ret + (`k' - (`ny' + 1) / 2) * `bw'
	local bars `"`bars' (bar spending_share_pct x`k' if year == `y', barwidth(`bw') color("`col'"))"'
	local order `"`order' `k' "`y'""'
}
twoway 	`bars',	///
		title("Old-age pension spending by wage decile at retirement, `=subinstr(trim("`distyears'"), " ", ", ", .)'", size(medlarge) color("`navy'"))	///
		ytitle("Percent of old-age pension spending") xtitle("Wage decile at retirement (0 = pensions in payment in the base year)")	///
		xlabel(0(1)10, labsize(small) nogrid) `ycommon' `gcommon' legend(order(`order') rows(1) position(6) size(small))
cx_save 37_spending_by_wage_decile


********************************************************************************
//	38  PENSIONS IN PAYMENT IN THE BASE YEAR AGAINST PENSIONS AWARDED IN THE PROJECTION
use `stock', clear
capture confirm variable new_pension
if _rc display as text "The pensioner chart data has no award period (runs before 12 Nov 2026): chart 38 is skipped"
else {
	keep if !missing(new_pension)
	collapse (sum) pensions=n_pay benefit_sum=ben_sum, by(year new_pension)
	generate double spending = `payper' * benefit_sum
	local sv = "spending_billions"
	local st = "Billions of `curr' per year"
	generate double spending_billions = spending / 1e9
	if `has_gdp' == 1 {
		merge m:1 year using `gdp', nogenerate keep(1 3)
		generate double spending_pct_gdp = 100 * spending / gdp
		local sv = "spending_pct_gdp"
		local st = "Percent of GDP"
	}
	generate group = cond(new_pension == 1, "Awarded from `y0'", "In payment in the base year")
	preserve
		keep year group pensions spending_billions `=cond(`has_gdp' == 1, "spending_pct_gdp", "")'
		cx_xlsx 38_base_vs_new_pensions data
	restore
	keep year new_pension pensions `sv'
	reshape wide pensions `sv', i(year) j(new_pension)
	foreach v in pensions0 pensions1 `sv'0 `sv'1 {
		capture confirm variable `v'
		if _rc generate `v' = 0
		replace `v' = 0 if missing(`v')
	}
	generate double _tot = pensions0 + pensions1
	quietly summarize _tot
	cx_unit `r(max)'
	drop _tot
	generate double p0 = pensions0 / ${cx_div}
	generate double p1 = p0 + pensions1 / ${cx_div}
	generate double s0 = `sv'0
	generate double s1 = s0 + `sv'1
	twoway 	(area p1 year, color("`steel'") lcolor("`steel'")) (area p0 year, color("`maroon'") lcolor("`maroon'")),	///
			title("Pensions in payment", size(medsmall) color("`navy'") position(11)) ytitle("${cx_Unit}") xtitle("Year")	///
			`ycommon' `gcommon' legend(order(2 "In payment in the base year" 1 "Awarded from `y0'") rows(1) position(6) size(small)) name(cx_a, replace) nodraw
	twoway 	(area s1 year, color("`steel'") lcolor("`steel'")) (area s0 year, color("`maroon'") lcolor("`maroon'")),	///
			title("Spending (`st')", size(medsmall) color("`navy'") position(11)) ytitle("") xtitle("Year")	///
			`ycommon' `gcommon' legend(order(2 "In payment in the base year" 1 "Awarded from `y0'") rows(1) position(6) size(small)) name(cx_b, replace) nodraw
	graph combine cx_a cx_b, cols(2) graphregion(color(white))	///
		title("Pensions in payment in the base year and awarded in the projection, `y0'-`y1'", size(medlarge) color("`navy'"))	///
		note("All pension types. Survivor pensions of base-year pensioners who die in the projection count as awarded in the projection.", size(vsmall) color(gs8))
	cx_save 38_base_vs_new_pensions
}

********************************************************************************
//	39  PENSIONS IN PAYMENT AS A SHARE OF THE POPULATION OF THE COUNTRY
if `has_pop' == 0 display as text "No population file: chart 39 is skipped"
else {
	use `stock', clear
	generate double oldage = n_pay * (pension_type == 1)
	collapse (sum) pensions=n_pay oldage_pensions=oldage, by(year)
	merge 1:1 year using `pop', keep(1 3) nogenerate
	//	the UN population is in thousands
	generate double pensions_pct_population      = 100 * pensions / (pop * 1000)
	generate double oldage_pct_population_ra     = 100 * oldage_pensions / (p_old * 1000)
	rename (pop p_old) (population_thousands population_`ra_fixed'_plus_thousands)
	keep year pensions oldage_pensions population_thousands population_`ra_fixed'_plus_thousands pensions_pct_population oldage_pct_population_ra
	rename oldage_pct_population_ra oldage_pct_population_`ra_fixed'_plus
	cx_xlsx 39_pensions_share_of_population data
	twoway 	(line pensions_pct_population year, lcolor("`navy'") lwidth(medthick)),	///
			title("All pensions in payment, percent of the population", size(medsmall) color("`navy'") position(11)) ytitle("Percent") xtitle("Year")	///
			`ycommon' `gcommon' legend(off) name(cx_a, replace) nodraw
	twoway 	(line oldage_pct_population_`ra_fixed'_plus year, lcolor("`maroon'") lwidth(medthick)),	///
			title("Old-age pensions, percent of the population aged `ra_fixed'+", size(medsmall) color("`navy'") position(11)) ytitle("Percent") xtitle("Year")	///
			`ycommon' `gcommon' legend(off) name(cx_b, replace) nodraw
	graph combine cx_a cx_b, cols(2) graphregion(color(white))	///
		title("Pensions in payment as a share of the population of `country_name', `y0'-`y1'", size(medlarge) color("`navy'"))	///
		note("Population of the country (UN World Population Prospects). All pensions: old-age, survivor and other pensions in payment.", size(vsmall) color(gs8))
	cx_save 39_pensions_share_of_population
}

capture graph drop _all
display as result _n "Charts and Excel files saved in `chartdir'"
if "$cx_xlsx_failed" != "" display as error "Excel files not updated (open in Excel?):$cx_xlsx_failed"
global cx_xlsx_failed ""
