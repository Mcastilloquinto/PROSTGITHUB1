*===================================================================================================
* PROSTv2 engine module: programs/mata_functions.do
* Purpose : Mata: anchor_search (employment-rate multiplier) and assign_brackets (wage-band lookup).
* Inputs  : -
* Outputs : Mata functions
* Origin  : legacy engine lines 101-182, copied verbatim on 16 Nov 2026.
* Included by run_model.do: shares its local macros. Parameters come only from the compiled
* rule spec and scenario (build/params/<scenario>/); do not write rule values here.
*===================================================================================================
//	MATA FUNCTION: employment-rate multiplier of the labour-market anchor (Stage 5).
//	Finds log(multiplier) such that the mean year-end employment probability equals the target. The function is increasing and
//	continuous in log(multiplier), so the Illinois (regula falsi) root finder converges in about 10 evaluations instead of the
//	30 passes of a bisection. Each evaluation is vectorised in Mata (no new Stata variables). Result: scalar anchor_logmult.
	mata:
	real scalar anchor_eval(real colvector p, real colvector tin, real colvector tout, real colvector one, real scalar x, real scalar target, real scalar lo, real scalar hi)
	{
		real colvector ta, to, pss, rr, ravg, pend
		real scalar m
		m    = exp(x)
		ta   = rowmin((rowmax((tin * m,  lo * one)), hi * one))
		to   = rowmin((rowmax((tout / m, lo * one)), hi * one))
		pss  = ta :/ (ta + to)
		rr   = one - ta - to
		ravg = (one - rr:^12) :/ (12 * (one - rr))
		pend = pss + (p - pss) :* ravg
		return(mean(pend) - target)
	}

	// The search on the rows where the variable vsel is not 0 (one group of the employment targets by group:
	// labour_market.targets_by_group; option C of Marola, folded in 24 Nov 2026). vsel = "" uses every row.
	void anchor_search_sel(string scalar vp, string scalar vtin, string scalar vtout, string scalar vsel, real scalar target,
	                   real scalar lo, real scalar hi, real scalar range, real scalar maxit, real scalar tol)
	{
		real colvector p, tin, tout, one
		real scalar a, b, c, fa, fb, fc, i, side
		if (vsel == "") {
			st_view(p=., ., vp)
			st_view(tin=., ., vtin)
			st_view(tout=., ., vtout)
		}
		else {
			st_view(p=., ., vp, vsel)
			st_view(tin=., ., vtin, vsel)
			st_view(tout=., ., vtout, vsel)
		}
		one = J(rows(tin), 1, 1)
		a = -range
		b = range
		fa = anchor_eval(p, tin, tout, one, a, target, lo, hi)
		fb = anchor_eval(p, tin, tout, one, b, target, lo, hi)
		c = (a + b) / 2
		if (fa >= 0) c = a			// target below what the lowest multiplier gives
		else if (fb <= 0) c = b		// target above what the highest multiplier gives
		else {
			side = 0
			for (i = 1; i <= maxit; i++) {
				c  = (fa * b - fb * a) / (fa - fb)
				fc = anchor_eval(p, tin, tout, one, c, target, lo, hi)
				if (abs(fc) < tol | abs(b - a) < tol) break
				if (fc * fb > 0) {
					b = c
					fb = fc
					if (side == -1) fa = fa / 2
					side = -1
				}
				else {
					a = c
					fa = fc
					if (side == 1) fb = fb / 2
					side = 1
				}
			}
		}
		st_numscalar("anchor_logmult", c)
	}

	void anchor_search(string scalar vp, string scalar vtin, string scalar vtout, real scalar target,
	                   real scalar lo, real scalar hi, real scalar range, real scalar maxit, real scalar tol)
	{
		anchor_search_sel(vp, vtin, vtout, "", target, lo, hi, range, maxit, tol)
	}

	// MATA FUNCTION: wage-bracket assignment of the DB pension parameters (Stage 0).
	// Gives each row the values of the LOWEST bracket whose threshold is at or above the reference wage (rows above all the thresholds, or
	// with a missing reference wage, are left unchanged): the same result as one `replace ... if reference_wage <= threshold' per
	// parameter and bracket (6 x brackets passes over the data), in one pass.
	void assign_brackets(string scalar vref, string scalar vars, real rowvector thr, real matrix vals)
	{
		real colvector ref
		real matrix X
		real scalar i, b, n, nb
		st_view(ref=., ., vref)
		st_view(X=., ., tokens(vars))
		n  = rows(ref)
		nb = cols(thr)
		for (i = 1; i <= n; i++) {
			for (b = 1; b <= nb; b++) {
				if (ref[i] <= thr[b]) {
					X[i, .] = vals[b, .]
					break
				}
			}
		}
	}
	end

	
