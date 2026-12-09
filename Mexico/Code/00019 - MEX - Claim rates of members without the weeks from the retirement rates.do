*===================================================================================================
* Mexico pre-processing 00019 [Marola, 8 Dec 2026] NEW
* Purpose : Members who reach the retirement ages without the weeks of contribution take the balance
*           of their individual account in one payment when they retire (Ley del Seguro Social,
*           arts. 154 and 162). They are assumed to leave at the same ages as the members who get a
*           pension: the claim rate at each age is the retirement rate of the eligible members
*           (Mexico/Code 00012, rates by years from the normal retirement age).
* Input   : Mexico/Inputs/Defaults/retirement/retirement_rates_MEX_pension_start_dates.csv
*           (year, gender, years_from_retage, retirement_rate, retirees, at_risk)
* Output  : Mexico/Inputs/Defaults/retirement/claim_rates_MEX_as_retirement.csv  (gender, age, rate)
*           read by the scenario: retirement.claim_without_service.rates_file
* Country : the two parameters below are the only country-specific values
*===================================================================================================
clear all
set more off

local rootdir               "C:/Users/WB542352/PROST2_Project-main"
local normal_retirement_age = 65        // age that years_from_retage counts from
local earliest_claim_age    = 60        // no claim before this age

import delimited "`rootdir'/Mexico/Inputs/Defaults/retirement/retirement_rates_MEX_pension_start_dates.csv", clear varnames(1)

generate age = `normal_retirement_age' + years_from_retage
rename retirement_rate rate
keep if age >= `earliest_claim_age' & !missing(rate)
assert rate >= 0 & rate <= 1
keep gender age rate
sort gender age
isid gender age
format rate %9.6f

export delimited "`rootdir'/Mexico/Inputs/Defaults/retirement/claim_rates_MEX_as_retirement.csv", replace
list, sepby(gender) noobs
