*===================================================================================================
* PROSTv2 engine module: pens/append_new_pensions.do
* Purpose : Add this year's new pensions and last year's pending survivor pensions.
* Inputs  : pensioners<year>, surv_pen_pending
* Outputs : pensioner_id, pension_benefit_award
* Origin  : legacy engine lines 4629-4658, copied verbatim on 16 Nov 2026.
* Program : prost_append_new_pensions <year>. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
*===================================================================================================
capture program drop prost_append_new_pensions
program define prost_append_new_pensions
	args yr
		************************************************************************
		************************************************************************
		timer on 21
		// Stage 1: Append years pensioners
		append using ${pensioners`yr'}
		// MOZ: survivor pensions of the pensioners who died last year
		if "${surv_pen_pending}" != "" {
			append using ${surv_pen_pending}
			global surv_pen_pending = ""
		}
		// New pensioners (and new survivor records) have no age group yet
		replace age_grp = floor(age / ${age_group_width}) * ${age_group_width} if missing(age_grp)
		// Benefit at award of the new pensions (before any indexation)
		replace pension_age_award     = age             if missing(pension_benefit_award) & status != 99
		replace pension_benefit_award = pension_benefit if missing(pension_benefit_award) & status != 99

		
		// Give new pensioners a new id number
		summarize pensioner_id, meanonly
		local max_pensioner_id = r(max)
		replace pensioner_id = `max_pensioner_id' + (_n - ${last_pensioner_row}) if missing(pensioner_id)
		
		// Reset died_flag to zero
		replace died_flag = 0
		
		// Compute pension adequacy metrics
		// 		replace replacement_rate = 100 * pension_benefit / reference_wage 	// Income replacement rate (pension benefit / reference wage)
// 		replace income_adequacy  = 100 * pension_benefit /  average_wage 		// Income adequacy metric (pension benefit / average wage)
end
