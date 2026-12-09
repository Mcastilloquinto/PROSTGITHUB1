*===================================================================================================
* PROSTv2 engine module: blocks/reference_wage_weeks.do
* Purpose : Second reference wage: the average monthly wage of the last N weeks WITH contributions,
*           revalued (Mexico, LSS 1997 art. 141: 500 weeks, revalued with prices; base of the survivor
*           and invalidity pensions of members of the 1997 law). Survivors stage 2b (19 Nov 2026).
*           Kept as ten yearly slots per affiliate: rw2_w<k> = monthly contributory wage of the k-th most
*           recent year with contributions, rw2_m<k> = months contributed in it. Each year:
*             1. every slot's wage is revalued (prices, wages or none, as the rule says);
*             2. an affiliate who contributed this year (dens > 0) has the slots shifted by one and this
*                year's wage and months put in slot 1;
*             3. rw2_avg = sum over the slots, most recent first, of wage x months, up to N weeks
*                (N / 52 x 12 months), divided by the months used.
*           Base year (decision H15 of 19 Nov 2026): the files have no past wages, so the slots are
*           filled with the base-year reference wage for min(service, 120) months (12 a slot, the
*           remainder in the last one); rw2_from_base = 1 marks the records whose average still
*           contains such months (reported in the log).
*           Switched on (rw2_on = 1) only when a survivors block uses share_of_reference_wage; otherwise
*           nothing is created: no effect on other countries or on the goldens.
* Inputs  : settings rw2_on, rw2_months, rw2_reval (0 none, 1 prices, 2 wages); pindex_inflation,
*           wage_growth_user (annual_reference_values); dens, avg_db_covered_wage, avg_dc_covered_wage,
*           reference_wage, los, pension_class
* Outputs : rw2_w1-rw2_w10, rw2_m1-rw2_m10, rw2_avg, rw2_from_base
* Programs: prost_rw2_setup (base year), prost_rw2_update (each year, after prost_reference_wage),
*           prost_rw2_average (the average of the slots; also used by the unit test)
*===================================================================================================
capture program drop prost_rw2_setup
program define prost_rw2_setup
	if "${rw2_on}" != "1" exit
	quietly {
		forvalues k = 1/10 {
			capture drop rw2_w`k'
			capture drop rw2_m`k'
			generate double rw2_m`k' = min(max(cond(missing(los), 0, los) - 12 * (`k' - 1), 0), 12)
			generate double rw2_w`k' = reference_wage if rw2_m`k' > 0
		}
		capture drop rw2_from_base
		capture drop rw2_new_months
		generate byte rw2_from_base = (rw2_m1 > 0)
		generate double rw2_new_months = 0
		prost_rw2_average
		count if rw2_from_base == 1
	}
	noisily display as text "Second reference wage (last ${rw2_months} months): " r(N) " base-year affiliates start from the base-year reference wage (H15)"
end

capture program drop prost_rw2_average
program define prost_rw2_average
	quietly {
		capture drop rw2_avg
		tempvar left sum used take
		generate double `left' = ${rw2_months}
		generate double `sum'  = 0
		generate double `used' = 0
		generate double `take' = .
		forvalues k = 1/10 {
			replace `take' = min(cond(missing(rw2_m`k'), 0, rw2_m`k'), `left')
			replace `take' = 0 if missing(rw2_w`k')
			replace `sum'  = `sum' + rw2_w`k' * `take' if `take' > 0
			replace `used' = `used' + `take'
			replace `left' = `left' - `take'
		}
		generate double rw2_avg = `sum' / `used' if `used' > 0
	}
end

capture program drop prost_rw2_update
program define prost_rw2_update
	if "${rw2_on}" != "1" exit
	quietly {
		// New affiliates (appended this year) start with empty slots
		replace rw2_new_months = 0 if missing(rw2_new_months)
		replace rw2_from_base  = 0 if missing(rw2_from_base)
		// 1. Revaluation of the slots (prices: the year's inflation; wages: the economy-wide wage growth)
		local g = 0
		if "${rw2_reval}" == "1" local g = ${pindex_inflation} / 100
		if "${rw2_reval}" == "2" local g = ${wage_growth_user}
		forvalues k = 1/10 {
			replace rw2_w`k' = rw2_w`k' * (1 + `g') if !missing(rw2_w`k')
		}
		// 2. This year's wage for those who contributed
		tempvar now
		generate double `now' = cond(pension_class == 2, avg_dc_covered_wage, avg_db_covered_wage) if dens > 0
		forvalues k = 10(-1)2 {
			replace rw2_w`k' = rw2_w`=`k' - 1' if dens > 0 & !missing(`now')
			replace rw2_m`k' = rw2_m`=`k' - 1' if dens > 0 & !missing(`now')
		}
		replace rw2_w1 = `now' if dens > 0 & !missing(`now')
		replace rw2_m1 = dens  if dens > 0 & !missing(`now')
		// Months contributed since the base year: once they reach N, the base-year slots are out of the average
		replace rw2_new_months = rw2_new_months + dens if dens > 0 & !missing(`now')
		replace rw2_from_base = 0 if rw2_new_months >= ${rw2_months}
		// 3. Average of the last N months with contributions
		prost_rw2_average
	}
end
