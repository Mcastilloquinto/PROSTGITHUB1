"""One-off (17 Nov 2026): survivors, stage 1. Family settings can differ for the deaths of
pensioners (old people: a spouse, rarely children or dependent parents) and of active members
(scenario: survivor_behaviour.pensioner_deaths). Without that block the same settings apply to
both, as before. Audit trail only."""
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


edit("engine/pens/mortality_and_survivors.do", [
    ("					prost_survivors, year(`=`yr' + `lag'') start(`=`yr' + `lag'') claim(${db_surv_claim_rate}) multi(${db_surv_multi_share}) nrec(",
     "					// Family settings for the death of a pensioner, when the scenario gives them (pensioner_deaths); else the general ones\n"
     "					local p_claim = cond(missing(${db_survp_claim_rate}),   ${db_surv_claim_rate},   ${db_survp_claim_rate})\n"
     "					local p_multi = cond(missing(${db_survp_multi_share}),  ${db_surv_multi_share},  ${db_survp_multi_share})\n"
     "					local p_orph  = cond(missing(${db_survp_orphan_share}), ${db_surv_orphan_share}, ${db_survp_orphan_share})\n"
     "					local p_par   = cond(missing(${db_survp_parent_rate}),  ${db_surv_parent_rate},  ${db_survp_parent_rate})\n"
     "					prost_survivors, year(`=`yr' + `lag'') start(`=`yr' + `lag'') claim(`p_claim') multi(`p_multi') nrec("),
    ("orphan(${db_surv_orphan_share}) pctorphan(${db_surv_pct_orphan}) parent(${db_surv_parent_rate})",
     "orphan(`p_orph') pctorphan(${db_surv_pct_orphan}) parent(`p_par')"),
])
edit("tools/engine_tables.py", [
    ('''        ("db_surv_parents", sb.get("parents_per_family", 1), "num"), ("db_surv_parent_gap", sb.get("parent_age_gap", 25), "num"),''',
     '''        ("db_surv_parents", sb.get("parents_per_family", 1), "num"), ("db_surv_parent_gap", sb.get("parent_age_gap", 25), "num"),
        ("db_survp_claim_rate", spd.get("claim_rate", "."), "num"), ("db_survp_multi_share", spd.get("multi_survivor_share", "."), "num"),
        ("db_survp_orphan_share", spd.get("orphan_only_share", "."), "num"), ("db_survp_parent_rate", spd.get("parents_only_rate", "."), "num"),'''),
    ('''    sb, jc, ch = sc.get("survivor_behaviour") or {}, sc.get("job_categories") or {}, sc.get("charts") or {}''',
     '''    sb, jc, ch = sc.get("survivor_behaviour") or {}, sc.get("job_categories") or {}, sc.get("charts") or {}
    spd = sb.get("pensioner_deaths") or {}'''),
])
edit("schema/scenario.schema.json", [
    ('        "parent_age_gap": { "type": "number", "description": "Years by which a parent is older than the deceased" },\n',
     '        "parent_age_gap": { "type": "number", "description": "Years by which a parent is older than the deceased" },\n'
     '        "pensioner_deaths": {\n'
     '          "type": "object", "additionalProperties": false,\n'
     '          "description": "Family settings for the death of a pensioner, where they differ from those of an active member (the settings above)",\n'
     '          "properties": {\n'
     '            "claim_rate": { "type": "number", "minimum": 0, "maximum": 1 },\n'
     '            "multi_survivor_share": { "type": "number", "minimum": 0, "maximum": 1 },\n'
     '            "orphan_only_share": { "type": "number", "minimum": 0, "maximum": 1 },\n'
     '            "parents_only_rate": { "type": "number", "minimum": 0, "maximum": 1 }\n'
     '          }\n'
     '        },\n'),
])
print("done")
