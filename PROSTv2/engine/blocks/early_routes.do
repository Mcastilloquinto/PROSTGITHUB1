*===================================================================================================
* PROSTv2 engine module: blocks/early_routes.do
* Purpose : Early retirement as a list of routes (rule block eligibility.early_routes).
*           A route is: an age (or none), a length of service (or the scheme's minimum only), a
*           reduction per year before the normal age, and the people it is open to (sex, group).
*           A member may retire early when any route is met; the lowest reduction of the routes met applies.
* Inputs  : compiled table db_early_routes (one row per table year and route)
* Outputs : globals db_n_routes, db_rt_<v>_<route> of the year; person flags from prost_early_routes
* Origin  : written 18 Nov 2026. Replaces the tests on db_retage_early_* and db_early_service_years in
*           the eligibility, expected-benefit and eligibility-gap modules (same results for the old keys).
* Programs: prost_load_early_routes          once: the table into globals, a value for every year
*           prost_year_early_routes <year>   the routes in force this year
*           prost_early_routes <age> <service> <met> <agemet> <open> <pen>   person flags (see below)
*           prost_route_years_to_elig <var>  years until the earliest route with an age (or the normal age) opens
* Table values: from_age 0 = no age condition; 999 = route closed to that sex; min_service empty =
*           no service condition beyond the scheme's minimum; group 0 = everyone.
*           Rule values come only from the compiled spec, never from this file.
*===================================================================================================
capture program drop prost_load_early_routes
program define prost_load_early_routes
	global db_n_routes = 0
	import delimited using "${paramdir}/db_early_routes.csv", clear asdouble varnames(1) case(preserve) encoding("utf-8") stringcols(3)
	if _N == 0 exit
	quietly summarize route, meanonly
	global db_n_routes = r(max)
	quietly summarize year, meanonly
	global db_routes_min_year = r(min)
	global db_routes_max_year = r(max)
	quietly levelsof year, local(table_years)
	// A value for every year between the first and the last table year: the latest table year at or before it
	forvalues y = ${db_routes_min_year}/${db_routes_max_year} {
		foreach t of local table_years {
			if `t' <= `y' local src = `t'
		}
		forvalues r = 1/${db_n_routes} {
			local k = 0
			foreach v in from_age_male from_age_female min_service_male min_service_female reduction_per_year group {
				local ++k
				local short : word `k' of agem agef svcm svcf red grp
				quietly summarize `v' if year == `src' & route == `r', meanonly
				global db_rt_`short'_`r'_`y' = r(mean)
			}
		}
	}
	forvalues r = 1/${db_n_routes} {
		quietly levelsof route_id if route == `r', local(rid) clean
		quietly summarize group if route == `r', meanonly
		if r(max) > 0 display as text "Early route `rid' is open to group " r(max) " only: it applies to affiliates whose variable elig_group has that value (to nobody if the variable is not in the data)"
	}
end

capture program drop prost_year_early_routes
program define prost_year_early_routes
	args yr
	if ${db_n_routes} == 0 exit
	local y = min(max(`yr', ${db_routes_min_year}), ${db_routes_max_year})
	forvalues r = 1/${db_n_routes} {
		foreach v in agem agef svcm svcf red grp {
			global db_rt_`v'_`r' = ${db_rt_`v'_`r'_`y'}
		}
	}
end

*	prost_early_routes <age expression> <service expression, in years> <met> <agemet> <open> <pen>
*	  met    = 1 if a route is met: its age, the scheme's minimum service, its own service, its group
*	  agemet = 1 if the age of a route that has an age condition is reached
*	  open   = 1 if the age of a route is reached, and its own service condition if it has one
*	  pen    = lowest reduction per year among the routes met (missing if none is met)
*	The four names must be new variables (tempvars of the caller).
capture program drop prost_early_routes
program define prost_early_routes
	args age_x svc_x met agemet open pen
	quietly {
		generate byte `met'    = 0
		generate byte `agemet' = 0
		generate byte `open'   = 0
		generate `pen' = .
		if "${db_n_routes}" == "" exit
		if ${db_n_routes} == 0 exit
		forvalues r = 1/${db_n_routes} {
			local grp ""
			if ${db_rt_grp_`r'} != 0 {
				capture confirm variable elig_group
				if _rc continue
				local grp "& elig_group == ${db_rt_grp_`r'}"
			}
			tempvar m
			generate byte `m' = 0
			forvalues g = 1/2 {
				local s : word `g' of m f
				local A ${db_rt_age`s'_`r'}
				local S ${db_rt_svc`s'_`r'}
				if `A' == 999 continue
				local own ""
				if "`S'" != "." local own "& `svc_x' >= `S'"
				replace `open' = 1 if gender == `g' & `age_x' >= `A' `own' `grp'
				replace `m'    = 1 if gender == `g' & `age_x' >= `A' & `svc_x' >= db_min_service_req `own' `grp'
				if `A' > 0 replace `agemet' = 1 if gender == `g' & `age_x' >= `A' `grp'
			}
			replace `met' = 1 if `m' == 1
			replace `pen' = min(`pen', ${db_rt_red_`r'}) if `m' == 1
			drop `m'
		}
	}
end

*	Years until a DB member can retire: the months until BOTH the age of a route and the service it asks
*	for are reached, for the route that opens first; the normal age with the minimum service counts as a
*	route. Routes without an age condition are not counted (as before this module existed).
*	los_gap (months of service missing for the scheme's minimum) must be up to date.
capture program drop prost_route_years_to_elig
program define prost_route_years_to_elig
	args target
	quietly {
		local agex "age"
		if "${db_fractional_ages}" == "1" local agex "(age + age_frac)"
		tempvar best
		generate double `best' = max(max(${db_retage_male}   - `agex', 0) * 12, los_gap) / 12 if gender == 1 & pension_class == 1
		replace         `best' = max(max(${db_retage_female} - `agex', 0) * 12, los_gap) / 12 if gender == 2 & pension_class == 1
		if "${db_n_routes}" != "" {
			forvalues r = 1/${db_n_routes} {
				local grp ""
				if ${db_rt_grp_`r'} != 0 {
					capture confirm variable elig_group
					if _rc continue
					local grp "& elig_group == ${db_rt_grp_`r'}"
				}
				forvalues g = 1/2 {
					local s : word `g' of m f
					local A ${db_rt_age`s'_`r'}
					local S ${db_rt_svc`s'_`r'}
					if `A' == 999 | `A' == 0 continue
					local own ""
					if "`S'" != "." local own ", 12 * `S' - los"
					replace `best' = min(`best', max(max(`A' - `agex', 0) * 12, los_gap `own') / 12) if gender == `g' & pension_class == 1 `grp'
				}
			}
		}
		replace `target' = `best' if inlist(gender, 1, 2) & pension_class == 1
	}
end
