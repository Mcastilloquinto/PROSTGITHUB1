"""One-off (17 Nov 2026): survivors, stage 1 - restoration of prior service on return (user input).
LSS art. 150 (art. 182 of the 1973 law): rights are conserved for a quarter of the weeks
contributed after leaving, at least 12 months. LSS art. 151: a person who returns after
  3 years or less   : prior weeks count at once
  3 to 6 years      : prior weeks count after 26 new weeks
  more than 6 years : prior weeks count after 52 new weeks
The condition on a deceased active member gets `restored_after_return`. Audit trail only."""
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
    ('''                      "properties": { "share_of_service": { "type": "number", "minimum": 0 }, "min_months": { "type": "number", "minimum": 0 } }
                    }''',
     '''                      "properties": { "share_of_service": { "type": "number", "minimum": 0 }, "min_months": { "type": "number", "minimum": 0 } }
                    },
                    "restored_after_return": {
                      "type": "array", "minItems": 1, "maxItems": 2,
                      "description": "A person who returns after a long absence: prior service counts again only after this much new service. One or two steps, in increasing order of absence.",
                      "items": {
                        "type": "object", "additionalProperties": false, "required": ["inactive_over", "new_service"],
                        "properties": { "inactive_over": { "$ref": "#/$defs/duration" }, "new_service": { "$ref": "#/$defs/duration" } }
                      }
                    }'''),
])
edit("tools/engine_tables.py", [
    ('''"surv_min_service", "surv_keep_share", "surv_keep_min_months"]''',
     '''"surv_min_service", "surv_keep_share", "surv_keep_min_months",
            "surv_restore_y1", "surv_restore_m1", "surv_restore_y2", "surv_restore_m2"]'''),
    ('''        keep_r = (cond.get("insured_within") or {}) if isinstance(cond, dict) else {}''',
     '''        keep_r = (cond.get("insured_within") or {}) if isinstance(cond, dict) else {}
        rest = (cond.get("restored_after_return") or []) if isinstance(cond, dict) else []
        if rest and not keep_r:
            raise CompileError(f"{what}.active_member_condition.restored_after_return needs insured_within")
        rest = [(years_of(r["inactive_over"]), years_of(r["new_service"]) * 12) for r in rest] + [(None, None), (None, None)]
        if rest[1][0] is not None and rest[1][0] <= rest[0][0]:
            raise CompileError(f"{what}.active_member_condition.restored_after_return: steps must be in increasing order of absence")'''),
    ('''                         "surv_keep_share": keep_r.get("share_of_service"), "surv_keep_min_months": keep_r.get("min_months")})''',
     '''                         "surv_keep_share": keep_r.get("share_of_service"), "surv_keep_min_months": keep_r.get("min_months"),
                         "surv_restore_y1": rest[0][0], "surv_restore_m1": rest[0][1], "surv_restore_y2": rest[1][0], "surv_restore_m2": rest[1][1]})'''),
])
edit("engine/load/rules_db.do", [
    ('surv_min_service surv_keep_share surv_keep_min_months"',
     'surv_min_service surv_keep_share surv_keep_min_months surv_restore_y1 surv_restore_m1 surv_restore_y2 surv_restore_m2"'),
])
edit("engine/blocks/survivors_of_active_members.do", [
    ("""\
				capture confirm variable surv_idle_months
				if _rc generate surv_idle_months = cond(dens > 0, 0, cond(missing(spell_length), 12, spell_length + 12))
				else replace surv_idle_months = cond(dens > 0, 0, cond(missing(surv_idle_months), 12, surv_idle_months + 12))
""", """\
				capture confirm variable surv_idle_months
				if _rc {
					generate surv_idle_months = cond(dens > 0, 0, cond(missing(spell_length), 12, spell_length + 12))
					generate surv_wait_months = 0
				}
				else {
					// Return after a long absence (restored_after_return): months of new contributions still needed before
					// the earlier service counts again. Set from the absence that ends this year, then reduced by the months
					// worked this year. With no such rule the two thresholds are missing and nothing is set.
					replace surv_wait_months = 0 if missing(surv_wait_months)
					replace surv_wait_months = ${db_surv_restore_m2} if dens > 0 & !missing(surv_idle_months) & surv_idle_months > ${db_surv_restore_y2} * 12
					replace surv_wait_months = max(surv_wait_months, ${db_surv_restore_m1}) if dens > 0 & !missing(surv_idle_months) & surv_idle_months > ${db_surv_restore_y1} * 12 & !(surv_idle_months > ${db_surv_restore_y2} * 12)
					replace surv_wait_months = max(surv_wait_months - dens, 0) if dens > 0
					replace surv_idle_months = cond(dens > 0, 0, cond(missing(surv_idle_months), 12, surv_idle_months + 12))
				}
"""),
    ("				if !missing(${db_surv_keep_share}) drop if surv_idle_months > max(${db_surv_keep_share} * los, ${db_surv_keep_min_months})\n",
     "				// Not covered: out of the system for longer than the conservation period, or back from a long absence without\n"
     "				// the new contributions that restore the earlier service\n"
     "				if !missing(${db_surv_keep_share}) drop if surv_idle_months > max(${db_surv_keep_share} * los, ${db_surv_keep_min_months}) | surv_wait_months > 0\n"),
])
edit("rules/MEX/rules.yaml", [
    ("""\
    # 150 weeks contributed, and still insured: contributing, or within the conservation of rights
    # (a quarter of the time contributed, at least 12 months; art. 150 of the 1997 law - TODO: the 1973 article)
    active_member_condition: {min_service: {weeks: 150}, insured_within: {share_of_service: 0.25, min_months: 12}}
""", """\
    # 150 weeks contributed, and still insured. Conservation of rights (art. 182 of the 1973 law, art. 150 of
    # the 1997 law): after leaving, the right lasts a quarter of the weeks contributed, at least 12 months.
    # Return after an absence (art. 151 of the 1997 law): up to 3 years, earlier weeks count at once; 3 to 6
    # years, after 26 new weeks; more than 6 years, after 52 new weeks.
    active_member_condition:
      min_service: {weeks: 150}
      insured_within: {share_of_service: 0.25, min_months: 12}
      restored_after_return:
      - {inactive_over: {years: 3}, new_service: {weeks: 26}}
      - {inactive_over: {years: 6}, new_service: {weeks: 52}}
"""),
])
print("done")
