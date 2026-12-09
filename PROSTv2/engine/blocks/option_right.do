*===================================================================================================
* PROSTv2 engine module: blocks/option_right.do
* Purpose : Block links (option right): DB members who qualify in the DC scheme take the higher pension.
* Inputs  : dc_option_right
* Outputs : pension_class_switch, pension_class
* Origin  : legacy engine lines 3956-3992, copied verbatim on 16 Nov 2026.
* Program : prost_option_right <year>. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
*===================================================================================================
capture program drop prost_option_right
program define prost_option_right
	args yr
		************************************************************************		
		

		
// 		// Rough rule: DB pensioners retire if eligible and if hit the maximum replacement rate (or are too old) and are not dead (status == 99)
// 		// Note: No early retirement right now
// 		replace status = 2 if db_pension_elig_mincont & db_pension_elig_age &  db_replacement_rate >= `db_accrual_max' & status != 99 & pension_class == 1
//		
// 		// Rough rule: DC pensioners retire when reaching retiremen age and having the minimum contributions (no early retirement for now)
// 		replace status = 2 if dc_pension_elig_age & dc_pension_elig_mincont & status != 99 & pension_class == 2
//		
// 		// People who are too old to retire, then take pseudo retirement (and maybe get a lumpsum)
// 		replace status = 2 if age >= `db_too_old_to_retire'
//		
		// Option right: DB-class retirees (transition generation) take the higher of the DB and the DC pension.
		// The DC pension is the account annuity within the DC minimum and maximum, if the DC conditions are met.
		// Those who prefer the DC pension are moved to pension_class = 2 (DB benefit set to zero) and the switch is recorded.
		if ${dc_option_right} == 1 {
			tempvar opt_ok opt_dc
			generate byte `opt_ok' = (status == 2 & pension_class == 1 & dc_pension_elig_mincont == 1 & (dc_pension_elig_age == 1 | dc_pension_elig_early == 1))
			generate double `opt_dc' = max(min(dc_annuity, dc_pension_maxpen), dc_pension_minpen) if `opt_ok' == 1
			replace pension_class_switch = (`opt_ok' == 1 & `opt_dc' > db_pension_benefit & !missing(`opt_dc')) if status == 2 & pension_class == 1
			quietly summarize weight if status == 2 & `opt_ok' == 1, meanonly
			local opt_n_ok = r(sum)
			quietly summarize weight if pension_class_switch == 1 & status == 2 & pension_class == 1, meanonly
			noisily display as text "Option right `yr': DB-class retirees able to choose = " %10.0fc `opt_n_ok' " | choose DC = " %10.0fc r(sum)
			replace dc_pension_benefit = `opt_dc'       if pension_class_switch == 1 & status == 2 & pension_class == 1
			replace dc_gov_pension     = max(dc_pension_minpen - dc_annuity, 0) if pension_class_switch == 1 & status == 2 & pension_class == 1
			replace minimum_pension    = (dc_gov_pension > 0) if pension_class_switch == 1 & status == 2 & pension_class == 1
			replace dc_pension_elig    = 1              if pension_class_switch == 1 & status == 2 & pension_class == 1
			replace db_pension_benefit = 0              if pension_class_switch == 1 & status == 2 & pension_class == 1
			replace db_gov_pension     = 0              if pension_class_switch == 1 & status == 2 & pension_class == 1
			replace db_pension_elig    = 0              if pension_class_switch == 1 & status == 2 & pension_class == 1
			replace pension_class      = 2              if pension_class_switch == 1 & status == 2 & pension_class == 1
			drop `opt_ok' `opt_dc'
		}
end
