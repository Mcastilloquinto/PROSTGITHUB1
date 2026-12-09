*===================================================================================================
* PROSTv2 engine module: report/timing.do
* Purpose : Timing profile.
* Inputs  : timers
* Outputs : Timing-Profile.txt
* Origin  : legacy engine lines 5373-5440, copied verbatim on 16 Nov 2026.
*===================================================================================================
* Program : prost_timing. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
************************************************************************
capture program drop prost_timing
program define prost_timing
// 	Timer summary: identify which section of the code takes the longest.
//	Uses Mata's timer_value() to pull each timer's accumulated seconds
//	(timer on/off with the same number accumulates automatically across
//	all `forvalues yr' iterations, so each row below is a TOTAL across the
//	whole horizon, not a single year).
************************************************************************
timer off 26
timer off 1

	preserve
		clear
		set obs 26
		generate timer_num = _n
		generate section = ""
		replace section = "01 - TOTAL (whole script)"                                  if timer_num == 1
		replace section = "02 - Initialization (STEP 0.1-1.12)"                        if timer_num == 2
		replace section = "03 - Baseyear setup (STEP 2)"                               if timer_num == 3
		replace section = "04 - Affiliate loop: Stage 00 (DC policy carry-forward)"     if timer_num == 4
		replace section = "05 - Affiliate loop: Stage 0 (DB policy carry-forward)"      if timer_num == 5
		replace section = "06 - Affiliate loop: Stage 1 (new affiliates)"               if timer_num == 6
		replace section = "07 - Affiliate loop: Stage 2 (project forward)"              if timer_num == 7
		replace section = "08 - Affiliate loop: Stage 3 (compute variables)"            if timer_num == 8
		replace section = "09 - Affiliate loop: Stage 4 (mortality)"                    if timer_num == 9
		replace section = "10 - Affiliate loop: Stage 5 (transition hazards / wage dynamics)"  if timer_num == 10
		replace section = "11 - Affiliate loop: Stage 6 (mortality)"                    if timer_num == 11
		replace section = "12 - Affiliate loop: Stage 7 (disability/survivor)"          if timer_num == 12
		replace section = "13 - Affiliate loop: Stage 8 (indexation)"                   if timer_num == 13
		replace section = "14 - Affiliate loop: Stage 9 (DC iacc update)"               if timer_num == 14
		replace section = "15 - Affiliate loop: Stage 10 (DB pension layers)"           if timer_num == 15
		replace section = "16 - Affiliate loop: Stage 11 (retirement decision)"         if timer_num == 16
		replace section = "17 - Affiliate loop: Stage 13 (in-year reporting)"           if timer_num == 17
		replace section = "18 - Affiliate loop: Stage 14 (save pension-transition db)"  if timer_num == 18
		replace section = "19 - Affiliate post-loop (export + histograms)"              if timer_num == 19
		replace section = "20 - Pensioner baseyear setup"                               if timer_num == 20
		replace section = "21 - Pensioner loop: Stage 1 (append year)"                  if timer_num == 21
		replace section = "22 - Pensioner loop: Stage 2 (mortality)"                    if timer_num == 22
		replace section = "23 - Pensioner loop: Stage 3 (indexation)"                   if timer_num == 23
		replace section = "24 - Pensioner loop: Stage 4 (in-year reporting)"            if timer_num == 24
		replace section = "25 - Pensioner loop: Stage 5 (update values)"                if timer_num == 25
		replace section = "26 - Final reporting/export"                                 if timer_num == 26

		generate double seconds = .
		quietly forvalues t = 1/26 {
			mata: st_store(`t', "seconds", timer_value(`t')[1,1])
		}
		gsort -seconds

		list section seconds, sep(0) noobs

		local timing_logpath = "${outdir}\1_PROSTv2-${simname}-Timing-Profile.txt"
		capture file close tfile
		file open tfile using "`timing_logpath'", write replace
		file write tfile "Timing profile - ${simname}  (horizon=${horizon}, samplesize=${samplesize}pct)" _n
		file write tfile "Sorted by total elapsed seconds, most expensive section first" _n
		file write tfile "================================================================" _n
		quietly count
		local nrows = r(N)
		forvalues i = 1/`nrows' {
			local sec_label = section[`i']
			local sec_time  = seconds[`i']
			file write tfile %-58s "`sec_label'" %12.2f (`sec_time') " sec" _n
		}
		file close tfile

		noisily display as result _n "Timing profile saved to: `timing_logpath'"
	restore
end
