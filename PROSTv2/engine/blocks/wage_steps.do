*===================================================================================================
* PROSTv2 engine module: blocks/wage_steps.do
* Purpose : Wage growth with one wage decile WITHIN SEX AND AGE kept for life (docs/wage_decile_plan.md;
*           user decisions of 19 Nov 2026). One rule for every country (wage_growth_method = 2):
*             wage(t) = wage(t-1) x (1 + aggregate wage growth) x step(sex, age - 1, lifetime decile)
*           then the engine's existing rescaling to the scenario's average-wage growth. The step table comes
*           from pre-processing (Mexico: the longitudinal data; Mozambique and Albania: the base-year wages
*           at each age). Ages not in the table: step 1.
*           Lifetime decile (wage_decile_life):
*             base year, contributors: wage ranked among the contributors of the same sex aged a-2 .. a+2;
*             base year, non-contributors: reference wage ranked the same way at the age they last worked
*               (age - whole years of the base file's run of months without contributions);
*             new affiliates: the decile drawn for them (uniform 1-10), which is a decile within sex and age
*               because the entrant-wage table is ranked within sex and age group.
*           Reports: wage_decile = system-wide decile of each year's wages (0 when not working).
*           With wage_growth_method = 1 (the old life-cycle regression) none of this runs.
* Programs: prost_load_wage_steps          once: the step table
*           prost_lifetime_decile          base year: wage_decile_life
*           prost_wage_steps               yearly: wages of the workers grown by aggregate growth x step
*           prost_report_decile            yearly: system-wide wage_decile of this year's wages
*           Values come only from the scenario's files, never from this file.
*===================================================================================================
capture program drop prost_load_wage_steps
program define prost_load_wage_steps
	if "${wage_growth_method}" != "2" exit
	cd "${lifecycledir}"
	import delimited using "${wage_step_data}", clear asdouble varnames(1) case(preserve)
	keep gender age decile wage_step
	rename (age decile) (age_step wage_decile_life)
	isid gender age_step wage_decile_life
	prost_tempfile wage_steps_db
	save ${wage_steps_db}, replace
	noisily display as text "Wage growth: lifetime deciles within sex and age, steps from ${wage_step_data}"
end

*	Base year. Needs gender age dens wage reference_wage weight spell_length (the base file's value: for a
*	non-contributor the run of months without contributions) and wage_decile_ref (fallback).
*	New affiliates of the year (wages.rerank_entrants; critique of Marola, 18 Nov 2026, folded in 24 Nov 2026): the decile
*	drawn for an entrant picks the row of the entrant-wage table, and the entrant's wage is drawn from it; the lifetime
*	decile is then where that wage falls among the contributors of the same sex aged a-2 .. a+2 - the base-year cut
*	points grown with the wage table since the base year (wstats_index). Without the switch the drawn decile is kept.
capture program drop prost_rerank_entrants
program define prost_rerank_entrants
	args yr
	if "${wage_growth_method}" != "2" | "${rerank_entrants}" != "1" exit
	quietly {
		capture drop age_key
		generate int age_key = min(max(age, ${life_kmin}), ${life_kmax}) if new_affiliate_flag == `yr' & dens > 0 & !missing(wage)
		join c1 c2 c3 c4 c5 c6 c7 c8 c9, from(${life_cuts}) by(gender age_key) keep(1 3) nogenerate
		tempvar d
		generate byte `d' = 1 if !missing(age_key, c1)
		forvalues k = 1/9 {
			replace `d' = `d' + (wage >= c`k' * ${wstats_index}) if !missing(`d')
		}
		count if !missing(`d') & `d' != wage_decile_life
		local moved = r(N)
		count if !missing(`d')
		local n = r(N)
		replace wage_decile_life = `d' if !missing(`d')
		drop c1-c9 age_key `d'
	}
	noisily display as text "Entrants `yr': lifetime decile from the drawn wage; " `moved' " of " `n' " moved from the drawn decile"
end

capture program drop prost_lifetime_decile
program define prost_lifetime_decile
	if "${wage_growth_method}" != "2" exit
	quietly {
		// Cut points of the contributors' wages by sex and age, ages a-2 .. a+2 (weighted)
		summarize age if dens > 0 & wage > 0 & !missing(wage), meanonly
		local amin = r(min)
		local amax = r(max)
		tempname cuts
		frame create `cuts' byte gender int age_key double(c1 c2 c3 c4 c5 c6 c7 c8 c9)
		forvalues g = 1/2 {
			forvalues a = `amin'/`amax' {
				count if gender == `g' & dens > 0 & wage > 0 & !missing(wage) & inrange(age, `a' - 2, `a' + 2)
				if r(N) >= 10 {
					_pctile wage [aweight = weight] if gender == `g' & dens > 0 & wage > 0 & !missing(wage) & inrange(age, `a' - 2, `a' + 2), nquantiles(10)
					frame post `cuts' (`g') (`a') (r(r1)) (r(r2)) (r(r3)) (r(r4)) (r(r5)) (r(r6)) (r(r7)) (r(r8)) (r(r9))
				}
			}
		}
		frame `cuts' {
			summarize age_key, meanonly
			local kmin = r(min)
			local kmax = r(max)
			global life_kmin = r(min)		// kept for prost_rerank_entrants
			global life_kmax = r(max)
			prost_tempfile life_cuts
			save ${life_cuts}, replace
		}
		frame drop `cuts'
		// Value ranked and age of the ranking
		tempvar val
		generate double `val' = cond(dens > 0, wage, reference_wage)
		capture drop age_key
		generate int age_key = cond(dens > 0, age, age - floor(cond(missing(spell_length), 0, spell_length) / 12))
		replace age_key = min(max(age_key, `kmin'), `kmax')
		join c1 c2 c3 c4 c5 c6 c7 c8 c9, from(${life_cuts}) by(gender age_key) keep(1 3) nogenerate
		capture drop wage_decile_life
		generate byte wage_decile_life = 1 if !missing(`val', c1)
		forvalues k = 1/9 {
			replace wage_decile_life = wage_decile_life + (`val' >= c`k') if !missing(wage_decile_life)
		}
		count if missing(wage_decile_life)
		local n_fb = r(N)
		replace wage_decile_life = wage_decile_ref if missing(wage_decile_life)
		drop c1-c9 age_key
	}
	noisily display as text "Lifetime wage deciles (within sex and age): " _N " affiliates; " `n_fb' " without a wage or a cell take their system-wide decile"
	noisily tabulate wage_decile_life if dens > 0
	noisily tabulate wage_decile_life if dens == 0
end

*	Yearly: grow the wages of the workers (dens > 0). Needs wage_growth (aggregate, %), gender, age, wage_decile_life.
capture program drop prost_wage_steps
program define prost_wage_steps
	quietly {
		capture drop wage_step
		capture drop age_step
		generate int age_step = age - 1		// the step from last year's age to this year's
		join wage_step, from(${wage_steps_db}) by(gender age_step wage_decile_life) keep(1 3) nogenerate
		replace wage_step = 1 if missing(wage_step)
		replace sim_wage_growth = 100 * ((1 + wage_growth / 100) * wage_step - 1)
		replace wage = wage * (1 + (sim_wage_growth / 100)) if dens > 0
		drop wage_step age_step
	}
end

*	Yearly: system-wide wage decile of this year's wages for the reports (weighted; 0 when not working).
capture program drop prost_report_decile
program define prost_report_decile
	quietly {
		tempvar d
		xtile `d' = wage [aweight = weight] if dens > 0 & !missing(wage), nquantiles(10)
		replace wage_decile = `d' if dens > 0 & !missing(`d')
		replace wage_decile = 0 if dens == 0
	}
end
