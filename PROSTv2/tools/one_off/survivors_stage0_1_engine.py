"""One-off (17 Nov 2026): survivors, stages 0-1, engine side. The callers of prost_survivors pass
the new rule values (orphan share, parent share) and family settings; the service condition of an
active member can be the block's own. Defaults leave Mozambique unchanged. Audit trail only."""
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


EXTRA = (" ///\n\t\t\t\t\t\torphan(${db_surv_orphan_share}) pctorphan(${db_surv_pct_orphan}) parent(${db_surv_parent_rate}) "
         "nparent(${db_surv_parents}) pctparent(${db_surv_pct_parent}) pargap(${db_surv_parent_gap})")
edit("engine/blocks/survivors_of_active_members.do", [
    ("tempyears(${db_surv_spouse_temp_years}) ageshift(`lag')", "tempyears(${db_surv_spouse_temp_years}) ageshift(`lag')" + EXTRA),
    ("& (${surv_active_min_service} == 0 | (los / 12) >= db_min_service_req)	// survivors.active_member_condition",
     "& (${surv_active_min_service} == 0 | (los / 12) >= cond(missing(${db_surv_min_service}), db_min_service_req, ${db_surv_min_service}))	// survivors.active_member_condition: none, the scheme's minimum service, or the block's own"),
])
edit("engine/pens/mortality_and_survivors.do", [
    ("tempyears(${db_surv_spouse_temp_years}) ageshift(`lag')", "tempyears(${db_surv_spouse_temp_years}) ageshift(`lag')" + EXTRA),
])
edit("engine/load/rules_db.do", [
    ('surv_child_end_age surv_child_student_age surv_grant_flag surv_grant_months"',
     'surv_child_end_age surv_child_student_age surv_grant_flag surv_grant_months surv_pct_orphan surv_pct_parent surv_min_service"'),
    ("			if missing(${db_surv_grant_months_`s_yr'})      global db_surv_grant_months_`s_yr' = 0\n",
     "			if missing(${db_surv_grant_months_`s_yr'})      global db_surv_grant_months_`s_yr' = 0\n"
     "			if missing(${db_surv_pct_orphan_`s_yr'})        global db_surv_pct_orphan_`s_yr' = -1					// children alone: the per-child share\n"
     "			if missing(${db_surv_pct_parent_`s_yr'})        global db_surv_pct_parent_`s_yr' = 0						// no pension for parents\n"
     "			// (surv_min_service stays missing = the scheme's own minimum service)\n"),
])
print("done")
