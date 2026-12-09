*===================================================================================================
* PROSTv2 engine module: programs/prost_tempfile.do
* Purpose : Temporary files that live for the whole run.
*           Stata deletes a `tempfile' when the program that declared it ends. The engine's
*           modules are programs, and many files written by one module are read by another
*           (the mortality table, each year's new pensions, the yearly reporting files ...).
*           These are declared with prost_tempfile instead: it puts a unique file name in a
*           GLOBAL macro, in a folder of the run inside Stata's temporary folder.
* Programs: prost_tempfile_start            once, before the first module
*           prost_tempfile <name> [<name>]  global <name> = path of a new file (not yet created)
*           prost_tempfile_clean            once, at the end: erases the files and the folder
* Note    : if a run stops on an error the files stay in the temporary folder until the next
*           clean-up of that folder; the next run starts a new folder.
*           (Marola, 6 Dec 2026: the next run in the same Stata session got the same folder name and stopped;
*           prost_tempfile_start now takes the next free name.)
*===================================================================================================
capture program drop prost_tempfile_start
program define prost_tempfile_start
	tempfile t
	global prost_tmp_dir "`t'_prost"
	// CORRECTION [Marola, 6 Dec 2026]: Stata gives the same temporary name again in the same session. When the folder of
	// an earlier run is still there (a run that stopped on an error, or the unit tests, which do not erase theirs), mkdir
	// failed and the run stopped with r(693). The folder with the next free number is used instead.
	// Original: mkdir "${prost_tmp_dir}"
	local k = 1
	capture mkdir "${prost_tmp_dir}"
	while _rc & `k' < 100 {
		local ++k
		global prost_tmp_dir "`t'_prost`k'"
		capture mkdir "${prost_tmp_dir}"
	}
	if _rc {
		display as error "could not create a temporary folder: ${prost_tmp_dir}"
		exit 693
	}
	global prost_tmp_n = 0
end

capture program drop prost_tempfile
program define prost_tempfile
	foreach n of local 0 {
		global prost_tmp_n = ${prost_tmp_n} + 1
		global `n' "${prost_tmp_dir}/prost_${prost_tmp_n}.dta"
	}
end

capture program drop prost_tempfile_clean
program define prost_tempfile_clean
	forvalues i = 1/${prost_tmp_n} {
		capture erase "${prost_tmp_dir}/prost_`i'.dta"
	}
	capture rmdir "${prost_tmp_dir}"
end
