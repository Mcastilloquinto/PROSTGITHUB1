"""One-off (17 Nov 2026): compiler side of the rule switches (tools/engine_tables.py).
Each replacement must match exactly once. Audit trail only."""
import sys
from pathlib import Path

P = Path(__file__).resolve().parents[1] / "engine_tables.py"
s = P.read_text(encoding="utf-8")


def rep(old, new):
    global s
    if s.count(old) != 1:
        sys.exit(f"expected exactly one match, found {s.count(old)}:\n{old[:100]}")
    s = s.replace(old, new)


rep('''def engine_rule(given, supported, what):
    if given is not None and given not in supported:
        raise CompileError(f"{what}: '{given}' is in the library but the engine only supports {' or '.join(supported)} here for now")
''', '''def engine_rule(given, supported, what):
    if given is not None and given not in supported:
        raise CompileError(f"{what}: '{given}' is in the library but the engine only supports {' or '.join(supported)} here for now")


# Growth of a threshold after its last dated value -> code read by the engine (prost_grow)
GROW = {"fixed": 0, "prices": 1, "wages": 2, "minimum_pension_index": 3}


def grow(block, key, default, what, funded=False):
    """Code of the growth rule `key` of a spec block (None = block absent -> default)."""
    rule = (block or {}).get(key, default)
    if funded and rule == "minimum_pension_index":
        raise CompileError(f"{what}.{key}: a funded scheme has no minimum-pension index; use fixed, prices or wages")
    return GROW[rule]
''')
rep('''    engine_rule(cb.get("after_last_step"), ["minimum_pension_index"], f"{sid}.contribution_base.after_last_step")
    engine_rule(adj.get("late", {}).get("method"), ["none"], f"{sid}.adjustments.late.method")
''', '''    engine_rule(adj.get("late", {}).get("method"), ["none", "linear"], f"{sid}.adjustments.late.method")
''')
rep('''        engine_rule(st.get("after_pensioner_death"), ["year_after_death"], f"{sid}.survivors.starts.after_pensioner_death")
        engine_rule(st.get("after_active_member_death"), ["year_of_death"], f"{sid}.survivors.starts.after_active_member_death")
        engine_rule(sv.get("active_member_condition"), ["min_service"], f"{sid}.survivors.active_member_condition")
''', '')
rep('''    if db:
        engine_rule(mp.get("after_last_step"), ["minimum_pension_index", "wages"], what + ".after_last_step")
    else:
        engine_rule(mp.get("after_last_step"), ["wages"], what + ".after_last_step")
    engine_rule(mp.get("top_up_paid_by"), ["government"], what + ".top_up_paid_by")
''', '')
rep('''    engine_rule(cb.get("after_last_step"), ["wages"], f"{sid}.contribution_base.after_last_step")
    engine_rule(con.get("tiers_after_last_step"), ["wages", "fixed"], f"{sid}.contributions.tiers_after_last_step")
    if dc["payout"]["type"] != "annuity":
        raise CompileError(f"{sid}.funded_dc.payout.type: only 'annuity' has an engine module")
''', '''    if dc["payout"]["type"] == "programmed_withdrawal":
        raise CompileError(f"{sid}.funded_dc.payout.type: 'programmed_withdrawal' has no engine module yet (annuity and lump_sum do)")
''')
rep('''    tiers_rule = (dc or {}).get("contributions", {}).get("tiers_after_last_step", "wages")
    bands_rule = db["accrual"].get("bands_after_last_step", "wages")
    if dc is not None and tiers_rule != bands_rule:
        raise CompileError("accrual.bands_after_last_step and contributions.tiers_after_last_step must be the same (both wages or both fixed) in the engine for now")
    engine_rule(bands_rule, ["wages", "fixed"], f"{db['id']}.accrual.bands_after_last_step")
''', '''    # ---- rule choices of the spec that the engine reads as switches
    dbid = db["id"]
    dcid = dc["id"] if dc else "dc"
    dmp, dmx = db.get("minimum_pension"), db.get("maximum_pension")
    late = (db.get("adjustments") or {}).get("late") or {"method": "none"}
    inc = steps(late.get("increment_per_year", 0), "adjustments.late.increment_per_year")
    if len(inc) != 1:
        raise CompileError(f"{dbid}.adjustments.late.increment_per_year: the engine takes one value (not a dated list)")
    if late["method"] == "linear" and not f(inc[0][1]):
        raise CompileError(f"{dbid}.adjustments.late: method linear needs increment_per_year")
    sv = db.get("survivors") or {}
    st = sv.get("starts") or {}
    if dc is None:
        # No funded scheme: the neutral DC values move as they always did (they are not used by any result)
        g_dc = dict(covered=2, minpen=2, supp=2, maxpen=2, tiers=2, topup=1, payout=1)
    else:
        cmp_, cmx = dc.get("minimum_pension"), dc.get("maximum_pension")
        g_dc = dict(
            covered=grow(dc.get("contribution_base"), "after_last_step", "fixed", f"{dcid}.contribution_base", funded=True),
            minpen=grow(cmp_, "after_last_step", "wages", f"{dcid}.minimum_pension", funded=True),
            supp=grow(cmp_, "supplements_after_last_step", "fixed", f"{dcid}.minimum_pension", funded=True),
            maxpen=grow(cmx, "after_last_step", "fixed", f"{dcid}.maximum_pension", funded=True),
            tiers=grow(dc.get("contributions"), "tiers_after_last_step", "wages", f"{dcid}.contributions", funded=True),
            topup=int((cmp_ or {}).get("top_up_paid_by", "government") == "government"),
            payout={"annuity": 1, "lump_sum": 3}[dc["funded_dc"]["payout"]["type"]])
    switches = [
        ("grow_db_covered", grow(db.get("contribution_base"), "after_last_step", "fixed", f"{dbid}.contribution_base"), "num"),
        ("grow_db_minpen", grow(dmp, "after_last_step", "minimum_pension_index", f"{dbid}.minimum_pension"), "num"),
        ("grow_db_minpen_supp", grow(dmp, "supplements_after_last_step", "fixed", f"{dbid}.minimum_pension"), "num"),
        ("grow_db_maxpen", grow(dmx, "after_last_step", "fixed", f"{dbid}.maximum_pension"), "num"),
        ("grow_db_bands", grow(db["accrual"], "bands_after_last_step", "wages", f"{dbid}.accrual"), "num"),
        ("grow_dc_covered", g_dc["covered"], "num"), ("grow_dc_minpen", g_dc["minpen"], "num"),
        ("grow_dc_minpen_supp", g_dc["supp"], "num"), ("grow_dc_maxpen", g_dc["maxpen"], "num"),
        ("grow_dc_tiers", g_dc["tiers"], "num"),
        ("db_late_method", {"none": 0, "linear": 1}[late["method"]], "num"),
        ("db_late_increment", f(inc[0][1]) or 0, "num"),
        ("db_late_max_years", late.get("max_years", "."), "num"),
        ("surv_start_pensioner", int(st.get("after_pensioner_death", "year_after_death") == "year_after_death"), "num"),
        ("surv_start_active", int(st.get("after_active_member_death", "year_of_death") == "year_after_death"), "num"),
        ("surv_active_min_service", int(sv.get("active_member_condition", "min_service") == "min_service"), "num"),
        ("db_topup_gov", int((dmp or {}).get("top_up_paid_by", "government") == "government"), "num"),
        ("dc_topup_gov", g_dc["topup"], "num"),
        ("dc_payout", g_dc["payout"], "num"),
    ]
''')
rep('''        ("index_thresholds", int(bands_rule == "wages"), "num"),
''', '')
rep('''    ]
    return S
''', '''    ]
    return S + switches
''')
P.write_text(s, encoding="utf-8", newline="")
print("engine_tables.py patched")
