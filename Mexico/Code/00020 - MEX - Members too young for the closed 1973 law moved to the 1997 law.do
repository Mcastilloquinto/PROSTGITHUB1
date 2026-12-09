*===================================================================================================
* Mexico pre-processing 00020 [Marola, 8 Dec 2026] NEW
* Purpose : The 1973 law is closed: only workers insured before 1 July 1997 can choose it (Ley del
*           Seguro Social of 1995, transitory articles 3 and 11). The class split of the base-year
*           file (Mexico/Code 00015) is by age and leaves some members in the 1973-law class who were
*           children in 1997 (run MEX_v9_diag: 280 thousand members under 43 in 2025, the youngest
*           22, with new 1973-law pensions until 2059). This step moves to the 1997-law class every
*           1973-law member who was under the youngest working age in the last year of entry.
*           Nothing else in the record changes (the individual account is the same in both classes).
* Input   : Mexico/Inputs/synthetic_affiliates_1pct_sample_v5_annualized.dta
* Output  : Mexico/Inputs/synthetic_affiliates_1pct_sample_v6_annualized.dta
*           (scenario: data.affiliates)
* Country : the four parameters below are the only country-specific values
*===================================================================================================
clear all
set more off

local rootdir               "C:/Users/WB542352/PROST2_Project-main"
local base_year             = 2024      // run.base_year of the scenario: the ages of the file are ages in this year
local closed_last_entry_year = 1997     // last year in which a worker could enter the closed scheme
local youngest_working_age  = 15        // nobody enters insured work before this age
local closed_class          = 1         // pension_class of the closed scheme (1973 law)
local open_class            = 2         // pension_class of the open scheme (1997 law)

use "`rootdir'/Mexico/Inputs/synthetic_affiliates_1pct_sample_v5_annualized.dta", clear

* Youngest age in the base year of a member who could have entered by the last year of entry
local youngest_age_closed = `base_year' - `closed_last_entry_year' + `youngest_working_age'
display as text "Youngest possible age of a closed-scheme member in `base_year': `youngest_age_closed'"

generate byte _moved = pension_class == `closed_class' & age < `youngest_age_closed'

display as text "Members by class before the change (weighted)"
tabulate pension_class [iweight = weight]
display as text "Closed-scheme members too young, by age (weighted)"
tabulate age [iweight = weight] if _moved == 1

quietly summarize weight if _moved == 1
display as result "Moved to the open scheme: " %12.0fc r(sum) " members (" %9.0fc r(N) " records)"

replace pension_class = `open_class' if _moved == 1
drop _moved

display as text "Members by class after the change (weighted)"
tabulate pension_class [iweight = weight]
assert !(pension_class == `closed_class' & age < `youngest_age_closed')

compress
save "`rootdir'/Mexico/Inputs/synthetic_affiliates_1pct_sample_v6_annualized.dta", replace
