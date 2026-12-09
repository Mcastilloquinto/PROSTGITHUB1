"""One-off (17 Nov 2026): survivors, stage 1 - conservation of rights.
Found when the first Mexican run paid survivors for every dead affiliate with 150 weeks, including
people who stopped contributing long ago. Under the law a former contributor keeps the right for a
period equal to a quarter of the time contributed, at least 12 months (LSS art. 150). The condition
on a deceased active member can now also say how recently he or she must have contributed:

    active_member_condition:
      min_service: {weeks: 150}
      insured_within: {share_of_service: 0.25, min_months: 12}

Without insured_within nothing changes (Mozambique). Audit trail only."""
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


edit("schema/rules.schema.json", [
    ('''                { "type": "object", "additionalProperties": false, "required": ["min_service"], "properties": { "min_service": { "$ref": "#/$defs/duration" } } }''',
     '''                { "type": "object", "additionalProperties": false, "required": ["min_service"],
                  "properties": {
                    "min_service": { "$ref": "#/$defs/duration" },
                    "insured_within": {
                      "type": "object", "additionalProperties": false, "required": ["share_of_service", "min_months"],
                      "description": "Conservation of rights: the deceased contributed this year, or stopped no longer ago than this share of the service, and at least min_months",
                      "properties": { "share_of_service": { "type": "number", "minimum": 0 }, "min_months": { "type": "number", "minimum": 0 } }
                    }
                  } }'''),
])
edit("tools/engine_tables.py", [
    ('''            "surv_pct_orphan", "surv_pct_parent", "surv_min_service"]''',
     '''            "surv_pct_orphan", "surv_pct_parent", "surv_min_service", "surv_keep_share", "surv_keep_min_months"]'''),
    ('''        own = years_of(cond["min_service"]) if isinstance(cond, dict) else None''',
     '''        own = years_of(cond["min_service"]) if isinstance(cond, dict) else None
        keep_r = (cond.get("insured_within") or {}) if isinstance(cond, dict) else {}'''),
    ('''                         "surv_min_service": own})''',
     '''                         "surv_min_service": own,
                         "surv_keep_share": keep_r.get("share_of_service"), "surv_keep_min_months": keep_r.get("min_months")})'''),
])
edit("engine/load/rules_db.do", [
    ('surv_pct_orphan surv_pct_parent surv_min_service"', 'surv_pct_orphan surv_pct_parent surv_min_service surv_keep_share surv_keep_min_months"'),
])
edit("engine/blocks/survivors_of_active_members.do", [
    ("		global has_surv_act_`yr' = 0\n		if ${db_survivor_mode} == 2 {\n", """\
		global has_surv_act_`yr' = 0
		// Conservation of rights (active_member_condition.insured_within): months since the person last contributed.
		// 0 in a year with contributions, otherwise 12 more each year. At the start, a person who is not contributing
		// has been out for the length of the current spell in the base data plus this year.
		if ${db_survivor_mode} == 2 {
			if !missing(${db_surv_keep_share}) {
				capture confirm variable surv_idle_months
				if _rc generate surv_idle_months = cond(dens > 0, 0, cond(missing(spell_length), 12, spell_length + 12))
				else replace surv_idle_months = cond(dens > 0, 0, cond(missing(surv_idle_months), 12, surv_idle_months + 12))
			}
		}
		if ${db_survivor_mode} == 2 {
"""),
    ("				keep if status == 99 & !missing(mortality) & pension_class == 1", """\
				if !missing(${db_surv_keep_share}) drop if surv_idle_months > max(${db_surv_keep_share} * los, ${db_surv_keep_min_months})
				keep if status == 99 & !missing(mortality) & pension_class == 1"""),
])
edit("rules/MEX/rules.yaml", [
    ("    active_member_condition: {min_service: {weeks: 150}}\n",
     "    # 150 weeks contributed, and still insured: contributing, or within the conservation of rights\n"
     "    # (a quarter of the time contributed, at least 12 months; art. 150 of the 1997 law - TODO: the 1973 article)\n"
     "    active_member_condition: {min_service: {weeks: 150}, insured_within: {share_of_service: 0.25, min_months: 12}}\n"),
])
print("done")
