"""One-off (17 Nov 2026): survivors, stage 1 - months since the last contribution in the base year.
The set-up of the base-year affiliates sets spell_length to 0 for people who are not working (the
labour-market models count months WORKED), and so discards the base file's run of months NOT
worked - which is what the conservation of rights needs. When a scheme has the rule
(setting surv_track_idle = 1) that value is kept in surv_idle_months before it is discarded.
Nothing changes for a country without the rule. Audit trail only."""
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


edit("engine/setup/baseyear_affiliates.do", [
    ("	generate byte new_spell_baseyear = (dens > 0 & dens < 12) | (dens == loa)\n", """\
	// Conservation of survivor rights (survivors.active_member_condition.insured_within): months since the last
	// contribution at the end of the base year = the base file's run of months not worked, kept here before it is set to 0
	if ${surv_track_idle} == 1 {
		generate surv_idle_months = cond(dens > 0, 0, cond(missing(spell_length), 0, spell_length))
		generate surv_wait_months = 0
	}
	generate byte new_spell_baseyear = (dens > 0 & dens < 12) | (dens == loa)
"""),
])
edit("tools/engine_tables.py", [
    ('''        ("surv_active_min_service", int(sv.get("active_member_condition", "scheme_min_service") != "none"), "num"),''',
     '''        ("surv_active_min_service", int(sv.get("active_member_condition", "scheme_min_service") != "none"), "num"),
        ("surv_track_idle", int(isinstance(sv.get("active_member_condition"), dict) and "insured_within" in sv["active_member_condition"]), "num"),'''),
])
edit("engine/blocks/survivors_of_active_members.do", [
    ("		// 0 in a year with contributions, otherwise 12 more each year. At the start, a person who is not contributing\n"
     "		// has been out for the length of the current spell in the base data plus this year.\n",
     "		// 0 in a year with contributions, otherwise 12 more each year. The starting value is the run of months not worked\n"
     "		// in the base data (set in setup/baseyear_affiliates.do); new affiliates start at 0.\n"),
])
print("done")
