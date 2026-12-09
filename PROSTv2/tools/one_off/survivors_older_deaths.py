"""One-off (17 Nov 2026): survivors - family settings by age of the deceased (user decision).
Table V.8 of the IMSS valuation describes all insured workers (average age 37). People who die at
50 or older rarely leave children under 16. The scenario can now give other family settings from
an age of the deceased (survivor_behaviour.older_deaths), for the deaths of active members; the
engine then builds the survivors of the younger and of the older deceased separately.
Without older_deaths nothing changes. Audit trail only."""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def edit(path, fn):
    p = ROOT / path
    raw = p.read_bytes().decode("utf-8")
    crlf = "\r\n" in raw
    s = fn(raw.replace("\r\n", "\n"))
    if crlf:
        s = s.replace("\n", "\r\n")
    p.write_bytes(s.encode("utf-8"))
    print("patched", path)


def one(s, old, new, what):
    if s.count(old) != 1:
        sys.exit(f"{what}: expected one match, found {s.count(old)}: {old[:90]!r}")
    return s.replace(old, new)


def engine(s):
    start = "					prost_survivors, year(`=`yr' + `lag'') start(`=`yr' + `lag'') claim(${db_surv_claim_rate})"
    end = "					prost_tempfile surv_act`yr'\n"
    if s.count(start) != 1 or s.count(end) != 1:
        sys.exit("engine markers not found")
    a, b = s.find(start), s.find(end)
    call = s[a:b]                                   # the existing call, ending with a newline
    ind = "\t"
    call_in = "".join(ind + l + "\n" for l in call.rstrip("\n").split("\n"))
    old_call = (call_in.replace("claim(${db_surv_claim_rate})", "claim(`o_claim')").replace("multi(${db_surv_multi_share})", "multi(`o_multi')")
                .replace("orphan(${db_surv_orphan_share})", "orphan(`o_orph')").replace("parent(${db_surv_parent_rate})", "parent(`o_par')"))
    new = (
        "					// Family settings by age of the deceased (survivor_behaviour.older_deaths): the same for everybody, or other\n"
        "					// settings from an age (older people rarely leave children). The two groups are built separately.\n"
        "					if missing(${db_survo_from_age}) {\n" + call_in +
        "					}\n"
        "					else {\n"
        "						tempfile dead young\n"
        "						save `dead'\n"
        "						local have_young = 0\n"
        "						keep if age < ${db_survo_from_age}\n"
        "						if _N > 0 {\n" + "".join("\t" + l + "\n" for l in call_in.rstrip("\n").split("\n")) +
        "							save `young'\n"
        "							local have_young = 1\n"
        "						}\n"
        "						use `dead', clear\n"
        "						keep if age >= ${db_survo_from_age}\n"
        "						if _N > 0 {\n"
        "							local o_claim = cond(missing(${db_survo_claim_rate}),   ${db_surv_claim_rate},   ${db_survo_claim_rate})\n"
        "							local o_multi = cond(missing(${db_survo_multi_share}),  ${db_surv_multi_share},  ${db_survo_multi_share})\n"
        "							local o_orph  = cond(missing(${db_survo_orphan_share}), ${db_surv_orphan_share}, ${db_survo_orphan_share})\n"
        "							local o_par   = cond(missing(${db_survo_parent_rate}),  ${db_surv_parent_rate},  ${db_survo_parent_rate})\n"
        + "".join("\t" + l + "\n" for l in old_call.rstrip("\n").split("\n")) +
        "							if `have_young' append using `young'\n"
        "						}\n"
        "						else use `young', clear\n"
        "					}\n")
    return s[:a] + new + s[b:]


def compiler(s):
    s = one(s, '''    spd = sb.get("pensioner_deaths") or {}''', '''    spd = sb.get("pensioner_deaths") or {}
    sod = sb.get("older_deaths") or {}''', "compiler")
    return one(s, '''        ("db_survp_orphan_share", spd.get("orphan_only_share", "."), "num"), ("db_survp_parent_rate", spd.get("parents_only_rate", "."), "num"),''',
               '''        ("db_survp_orphan_share", spd.get("orphan_only_share", "."), "num"), ("db_survp_parent_rate", spd.get("parents_only_rate", "."), "num"),
        ("db_survo_from_age", sod.get("from_age", "."), "num"), ("db_survo_claim_rate", sod.get("claim_rate", "."), "num"),
        ("db_survo_multi_share", sod.get("multi_survivor_share", "."), "num"), ("db_survo_orphan_share", sod.get("orphan_only_share", "."), "num"),
        ("db_survo_parent_rate", sod.get("parents_only_rate", "."), "num"),''', "compiler")


def schema(s):
    return one(s, '''        "pensioner_deaths": {\n''', '''        "older_deaths": {
          "type": "object", "additionalProperties": false, "required": ["from_age"],
          "description": "Family settings for active members who die at from_age or older, where they differ from the settings above (older people rarely leave children)",
          "properties": {
            "from_age": { "type": "number", "minimum": 0 },
            "claim_rate": { "type": "number", "minimum": 0, "maximum": 1 },
            "multi_survivor_share": { "type": "number", "minimum": 0, "maximum": 1 },
            "orphan_only_share": { "type": "number", "minimum": 0, "maximum": 1 },
            "parents_only_rate": { "type": "number", "minimum": 0, "maximum": 1 }
          }
        },
        "pensioner_deaths": {\n''', "schema")


def scenario(s):
    return one(s, "  # Deaths of old-age pensioners: a spouse only, with probability 0.43", """\
  # Deaths in service at 50 or older (user decision of 17 Nov 2026): a spouse, or parents, but no children under 16.
  # Parents: those aged 72 and over in table V.8 (a parent is taken to be at least 22 years older than the deceased).
  older_deaths: {from_age: 50, multi_survivor_share: 0, orphan_only_share: 0, parents_only_rate: PARENT72}
  # Deaths of old-age pensioners: a spouse only, with probability 0.43""", "scenario")


edit("engine/blocks/survivors_of_active_members.do", engine)
edit("tools/engine_tables.py", compiler)
edit("schema/scenario.schema.json", schema)
edit("scenarios/MEX/baseline.yaml", scenario)
print("done (replace PARENT72 in scenarios/MEX/baseline.yaml with the value from the calibration script)")
