"""One-off (17 Nov 2026): survivors - a spouse returns to the full share when the children's
pensions end (user decision of 17 Nov 2026).
A spouse in a family with children can have a reduced share (family ceiling, or the flat rule).
prost_survivors now records, on such a spouse record, the year from which the share of a spouse
alone applies (when the last child reaches the ordinary end age) and the factor to apply;
prost_update_stock applies it once. Only families made of several records are affected
(records_per_family > 1); Mozambique (one record per family) is unchanged. Audit trail only."""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def edit(path, pairs):
    p = ROOT / path
    raw = p.read_bytes().decode("utf-8")
    crlf = "\r\n" in raw
    s = raw.replace("\r\n", "\n")
    for old, new in pairs:
        if s.count(old) != 1:
            sys.exit(f"{path}: expected one match, found {s.count(old)}: {old[:90]!r}")
        s = s.replace(old, new)
    if crlf:
        s = s.replace("\n", "\r\n")
    p.write_bytes(s.encode("utf-8"))
    print("patched", path)


edit("engine/programs/prost_survivors.do", [
    ("		replace age = max(round(age), 0)\n", """\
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
"""),
    ("		keep gender age weight pension_benefit surv_end_age surv_end_year\n", """\
		local stepvars ""
		if `stepup' local stepvars "surv_full_year surv_full_factor"
		keep gender age weight pension_benefit surv_end_age surv_end_year `stepvars'
"""),
    ("//	Parents: pargap years older than the deceased, life pension.\n",
     "//	Parents: pargap years older than the deceased, life pension.\n"
     "//	A spouse with a reduced share (family cap or flat rule, families of several records) returns to the share of a\n"
     "//	spouse alone when the last child's pension ends (surv_full_year, surv_full_factor).\n"),
])
edit("engine/pens/update_stock.do", [
    ("		// MOZ: temporary pensions of young spouses end after surv_spouse_temp_years\n", """\
		// A spouse whose share was reduced because of the children returns to the full share when the last child's pension
		// has ended (set by prost_survivors; the variables exist only when a scheme creates such families)
		capture confirm variable surv_full_year
		if _rc == 0 {
			replace db_pension_benefit = db_pension_benefit * surv_full_factor if !missing(surv_full_year, surv_full_factor) & year >= surv_full_year & status != 99
			replace pension_benefit    = pension_benefit    * surv_full_factor if !missing(surv_full_year, surv_full_factor) & year >= surv_full_year & status != 99
			replace surv_full_year = . if year >= surv_full_year
		}
		// MOZ: temporary pensions of young spouses end after surv_spouse_temp_years
"""),
])
print("done")
