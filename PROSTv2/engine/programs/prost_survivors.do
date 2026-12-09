*===================================================================================================
* PROSTv2 engine module: programs/prost_survivors.do
* Purpose : Program prost_survivors: deceased members -> survivor-pension records (block: survivors).
* Inputs  : dataset of deceased (gender age weight base_pension); options (rule values of the
*           survivors block of the deceased's scheme, and the family settings of the scenario)
* Outputs : survivor records in memory
* Origin  : legacy engine lines 190-258; generalised on 17 Nov 2026 (orphan-only and parent-only
*           families) for the Mexican rules. With orphan(0) and parent(0) it is the legacy program.
*===================================================================================================
//	SURVIVOR PENSIONS. In memory: one row per deceased (gender, age, weight, base_pension = the monthly pension the
//	survivors' shares apply to). Replaces them with survivor-pension records. Probabilities are applied as weights
//	(no random draw decides who has a family). A death gives one of four families:
//	  1. a spouse alone            : probability claim x (1 - multi - orphan); paid pct1
//	  2. a spouse with children    : probability claim x multi. Family share: pctm (flat rule, pctchild < 0) or
//	                                 pct1 + pctchild x nchild (per-child rule). With nrec = 1 the family is one record,
//	                                 paid to the spouse; with nrec > 1 it is the spouse and nrec - 1 child records
//	                                 (flat rule: equal shares; per-child rule: the spouse pct1 and the children the rest)
//	  3. children alone (orphan)   : probability claim x orphan; each child paid pctorphan (the per-child share if
//	                                 pctorphan < 0); one record per child
//	  4. parents alone (parent)    : probability parent, a rate per death (the law pays parents only when there is no
//	                                 spouse and no child); each parent paid pctparent
//	Every family's total share is capped at the family cap (cap): above it all shares are reduced in proportion.
//	Spouse: opposite sex, gap years younger than a male deceased (older than a female one). A spouse younger than minage
//	at the death gets a temporary pension for tempyears years (surv_end_year) instead of a life pension (minage = 0: none).
//	Children: 0 to childend - 1 years old (random), paid until childend; a share studshare of them until studend.
//	Parents: pargap years older than the deceased, life pension.
//	A spouse with a reduced share (family cap or flat rule, families of several records) returns to the share of a
//	spouse alone when the last child's pension ends (surv_full_year, surv_full_factor).
	capture program drop prost_survivors
	program define prost_survivors
		syntax, YEAR(integer) START(integer) CLAIM(real) MULTI(real) NREC(integer) PCT1(real) PCTM(real) PCTCHILD(real) ///
			NCHILD(real) CAP(real) GAP(real) CHILDEND(integer) STUDEND(integer) STUDSHARE(real) MINAGE(real) TEMPYEARS(real) AGESHIFT(integer) ///
			[ORPHAN(real 0) PCTORPHAN(real -1) PARENT(real 0) NPARENT(real 1) PCTPARENT(real 0) PARGAP(real 25) KEEPVARS(string)]
		// KEEPVARS: variables of the deceased carried to every survivor record (used by blocks/survivors_dc.do to trace a
		// family back to the deceased's account; empty for the DB scheme, so its records are unchanged)
		// Shares of the deceased's pension
		local p1 = min(`pct1', `cap')
		if `pctchild' < 0 {
			local pfam   = min(`pctm', `cap')
			local pspou  = `pfam' / `nrec'
			local pchild = `pfam' / `nrec'
		}
		else {
			local pfull  = `pct1' + `pctchild' * `nchild'
			local pfam   = min(`pfull', `cap')
			local pspou  = cond(`nrec' == 1, `pfam', `pct1' * `pfam' / `pfull')
			local pchild = cond(`nrec' > 1, (`pfam' - `pspou') / max(`nrec' - 1, 1), 0)
		}
		// Children alone: one record per child (the weight carries a fractional number of children)
		local norec = 0
		local porph = 0
		local worph = 0
		if `orphan' > 0 & `nchild' > 0 {
			local norec = max(ceil(`nchild'), 1)
			local porph = cond(`pctorphan' >= 0, `pctorphan', cond(`pctchild' >= 0, `pctchild', `pctm' / `nchild'))
			if `porph' * `nchild' > `cap' local porph = `cap' / `nchild'
			local worph = `nchild' / `norec'
		}
		// Parents alone
		local nprec = 0
		local ppar  = 0
		local wpar  = 0
		if `parent' > 0 & `pctparent' > 0 & `nparent' > 0 {
			local nprec = max(ceil(`nparent'), 1)
			local ppar  = `pctparent'
			if `ppar' * `nparent' > `cap' local ppar = `cap' / `nparent'
			local wpar  = `nparent' / `nprec'
		}
		local jo1 = 2 + `nrec'				// first orphan-only record
		local jp1 = `jo1' + `norec'			// first parent record
		generate long _d = _n
		expand 1 + `nrec' + `norec' + `nprec'
		bysort _d: generate int _j = _n
		generate double _w = cond(_j == 1, weight * `claim' * (1 - `multi' - `orphan'), weight * `claim' * `multi')
		generate double pension_benefit = cond(_j == 1, `p1', cond(_j == 2, `pspou', `pchild')) * base_pension
		generate byte _child = (_j >= 3)
		if `norec' > 0 | `nprec' > 0 {
			generate byte _parent = (_j >= `jp1')
			replace _child = 0 if _parent
			replace _w = weight * `claim' * `orphan' * `worph' if _j >= `jo1' & _j < `jp1'
			replace pension_benefit = `porph' * base_pension    if _j >= `jo1' & _j < `jp1'
			replace _w = weight * `parent' * `wpar'             if _parent
			replace pension_benefit = `ppar' * base_pension     if _parent
		}
		else generate byte _parent = 0
		generate double surv_end_age = cond(_child, `childend', .)
		replace age = cond(gender == 1, age - `gap', age + `gap') + `ageshift' if !_child & !_parent
		replace gender = 3 - gender if !_child & !_parent
		// H8 (user decision of 19 Nov 2026): the children's ages and sexes come from a random stream of their own,
		// seeded from the run's seed, the year and a call counter; the run's stream is restored afterwards, so
		// switching a survivor rule on or off does not move any other random draw of the run
		local _rng_state = c(rngstate)
		if "${surv_rng_n}" == "" global surv_rng_n = 1
		else global surv_rng_n = ${surv_rng_n} + 1
		local _base = 0
		if "${seed}" != "" local _base = ${seed}
		set seed `=mod(`_base' * 7919 + `year' * 31 + ${surv_rng_n}, 2147483647)'
		replace age = runiformint(0, `childend' - 1) if _child
		replace gender = runiformint(1, 2) if _child
		set rngstate `_rng_state'
		replace age = age + `pargap' + `ageshift' if _parent
		replace gender = cond(mod(_j - `jp1', 2) == 0, 2, 1) if _parent		// mother first, then father
		replace age = max(round(age), 0)
		// A spouse whose share was reduced because of the children (family cap, or the flat rule) returns to the share of
		// a spouse alone when the last child's pension ends. Recorded on the spouse record: the year from which the full
		// share applies (the stock year in which the youngest child reaches the ordinary end age; students are not waited
		// for) and the factor. Applied once by prost_update_stock.
		local stepup = (`nrec' > 1 & `pspou' < `p1')
		if `stepup' {
			generate double _left = `childend' - age if _child & _j <= 1 + `nrec'
			bysort _d: egen double _maxleft = max(_left)
			generate double surv_full_year   = `year' + _maxleft if _j == 2
			generate double surv_full_factor = `p1' / `pspou'    if _j == 2
			drop _left _maxleft
		}
		// Temporary pension for young spouses (age at the death below minage)
		generate double surv_end_year = .
		if `minage' > 0 & `tempyears' > 0 replace surv_end_year = `start' + `tempyears' if !_child & !_parent & (age - `ageshift') < `minage'
		// Children in education: paid until studend (a share studshare of the child records, as weights)
		if `studshare' > 0 & `studend' > `childend' {
			expand 2 if _child, generate(_stud)
			replace _w = _w * cond(_stud, `studshare', 1 - `studshare') if _child
			replace surv_end_age = `studend' if _child & _stud
			drop _stud
		}
		drop if _w <= 0 | missing(_w) | pension_benefit <= 0
		replace weight = _w
		local stepvars ""
		if `stepup' local stepvars "surv_full_year surv_full_factor"
		keep gender age weight pension_benefit surv_end_age surv_end_year `stepvars' `keepvars'
		generate double db_pension_benefit = pension_benefit
		generate double dc_pension_benefit = 0
		generate year          = `year'
		generate startyear     = `start'
		generate pension_class = 1
		generate pension_type  = 3
		generate pension_id    = 3
		generate status        = 4
		generate gets_lumpsum  = 0
		generate gov_minpen_subsidy = 0
		generate db_gov_pension = 0
		generate dc_gov_pension = 0
		generate minimum_pension = 0
		generate age_grp = floor(age / ${age_group_width}) * ${age_group_width}
		generate str9 pensioner_source = "survivor"
	end
