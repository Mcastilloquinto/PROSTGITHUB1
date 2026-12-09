*===================================================================================================
* PROSTv2 engine module: pens/update_stock.do
* Purpose : Age + 1; deaths and ended survivor pensions leave the stock.
* Inputs  : -
* Outputs : status, pension_end_*
* Origin  : legacy engine lines 5042-5080, copied verbatim on 16 Nov 2026.
* Program : prost_update_stock <year>. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
*===================================================================================================
capture program drop prost_update_stock
program define prost_update_stock
	args yr
		// Drop reporting variables
		capture drop retired
		capture drop disabled
		capture drop widowed
		capture drop deceased	

		
		
		************************************************************************
		************************************************************************
		timer off 24
		timer on 25
		// Stage 5: Update values
		replace age     = age  + 1 if status != 99
		replace age_grp = floor(age / ${age_group_width}) * ${age_group_width}
		replace year    = year + 1
		
		// Update status for those who recently died
		replace status = 99 		if died_flag == 1 // Status 99 means dead
		// MOZ: children's survivor pensions end at the end age (last benefit, year and reason kept for diagnostics)
		local _end_age = "!missing(surv_end_age) & age >= surv_end_age & status != 99"
		replace pension_benefit_last = pension_benefit if `_end_age'
		replace pension_end_year     = `yr'            if `_end_age'
		replace pension_end_reason   = 2               if `_end_age'
		local _end_yr = "!missing(surv_end_year) & year >= surv_end_year & status != 99"
		replace pension_benefit_last = pension_benefit if `_end_yr' & missing(pension_end_reason)
		replace pension_end_reason   = 3               if `_end_yr' & missing(pension_end_reason)
		replace pension_end_year     = `yr'            if `_end_yr' & pension_end_reason == 3
		replace pension_benefit    = . if !missing(surv_end_age) & age >= surv_end_age & status != 99
		replace db_pension_benefit = . if !missing(surv_end_age) & age >= surv_end_age & status != 99
		replace status = 99 if !missing(surv_end_age) & age >= surv_end_age & status != 99
		// A spouse whose share was reduced because of the children returns to the full share when the last child's pension
		// has ended (set by prost_survivors; the variables exist only when a scheme creates such families)
		capture confirm variable surv_full_year
		if _rc == 0 {
			replace db_pension_benefit = db_pension_benefit * surv_full_factor if !missing(surv_full_year, surv_full_factor) & year >= surv_full_year & status != 99
			replace pension_benefit    = pension_benefit    * surv_full_factor if !missing(surv_full_year, surv_full_factor) & year >= surv_full_year & status != 99
			replace surv_full_year = . if year >= surv_full_year
		}
		// MOZ: temporary pensions of young spouses end after surv_spouse_temp_years
		replace pension_benefit    = . if !missing(surv_end_year) & year >= surv_end_year & status != 99
		replace db_pension_benefit = . if !missing(surv_end_year) & year >= surv_end_year & status != 99
		replace status = 99 if !missing(surv_end_year) & year >= surv_end_year & status != 99

		
		
		timer off 25
end
