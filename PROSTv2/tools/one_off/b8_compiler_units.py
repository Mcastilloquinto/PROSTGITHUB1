"""One-off (17 Nov 2026): B8, compiler side. Every money column of the minimum- and maximum-pension
tables is written with its unit column; amounts no longer have to be in the currency.
Replaces whole functions of tools/engine_tables.py between fixed markers. Audit trail only."""
import re
import sys
from pathlib import Path

P = Path(__file__).resolve().parents[1] / "engine_tables.py"
s = P.read_text(encoding="utf-8")


def between(start, end, new):
    global s
    a = s.find(start)
    b = s.find(end, a)
    if a < 0 or b < 0 or s.count(start) != 1:
        sys.exit(f"marker not found or not unique: {start!r}")
    s = s[:a] + new + s[b:]


between('    cols = ["year", "minpen_base", "minpen_base_unit"', "\n    # ---- maximum pension",
        '    T["db_min_pension"] = (MINPEN_COLS + ["minpen_index_wage"], min_pension_rows(mp, units, sid, db=True))\n')

between("def min_pension_rows(", "def max_pension_table(", '''# Every money column is followed by its unit column: the engine converts each amount with its unit
MINPEN_COLS = ["year", "minpen_base", "minpen_base_unit", "minpen_refwage", "minpen_refwage_unit", "minpen_adj1", "minpen_adj2",
               "minpen_age", "minpen_age_max", "minpen_age_step", "minpen_age_lvl", "minpen_age_lvl_unit", "minpen_age_pct",
               "minpen_yos", "minpen_yos_max", "minpen_yos_step", "minpen_yos_lvl", "minpen_yos_lvl_unit", "minpen_yos_pct",
               "minpen_wage_step", "minpen_wage_lvl", "minpen_wage_lvl_unit", "minpen_wage_pct"]


def min_pension_rows(mp, units, sid, db):
    c = units.currency
    if mp is None:
        y = sheet_years(units)[0]
        return [{"year": y, "minpen_base": 0, "minpen_base_unit": c, "minpen_refwage": 0, "minpen_refwage_unit": c, "minpen_adj1": 0, "minpen_adj2": 0,
                 "minpen_age": 0, "minpen_age_max": 0, "minpen_age_step": 0, "minpen_age_lvl": 0, "minpen_age_lvl_unit": c, "minpen_age_pct": 0,
                 "minpen_yos": 0, "minpen_yos_max": 0, "minpen_yos_step": 0, "minpen_yos_lvl": 0, "minpen_yos_lvl_unit": c, "minpen_yos_pct": 0,
                 "minpen_wage_step": 0, "minpen_wage_lvl": 0, "minpen_wage_lvl_unit": c, "minpen_wage_pct": 0, "minpen_index_wage": 0}]
    what = f"{sid}.minimum_pension"
    ba, bs, bw = mp.get("by_age") or {}, mp.get("by_service") or {}, mp.get("by_wage") or {}
    extra = [m for m in (bw.get("reference"), ba.get("add_amount"), bs.get("add_amount"), bw.get("add_amount")) if m]

    def amt(m):
        a, u = money(m) if m else (0, c)
        return a, (u or c)

    (rw_a, rw_u), (al_a, al_u), (sl_a, sl_u), (wl_a, wl_u) = (amt(bw.get("reference")), amt(ba.get("add_amount")),
                                                              amt(bs.get("add_amount")), amt(bw.get("add_amount")))
    rows = []
    for y in sheet_years(units, units.money_years(mp["amount"], what), *[units.money_years(m, what) for m in extra]):
        a, u = money(at(mp["amount"], y))
        rows.append({"year": y, "minpen_base": a if a is not None else 0, "minpen_base_unit": u or c,
                     "minpen_refwage": rw_a, "minpen_refwage_unit": rw_u, "minpen_adj1": bw.get("from_multiple", 0), "minpen_adj2": bw.get("to_multiple", 0),
                     "minpen_age": ba.get("from", 0), "minpen_age_max": ba.get("to", 0), "minpen_age_step": ba.get("steps_per_year", 0),
                     "minpen_age_lvl": al_a, "minpen_age_lvl_unit": al_u, "minpen_age_pct": f(ba.get("add_share", 0)),
                     "minpen_yos": bs.get("from", 0), "minpen_yos_max": bs.get("to", 0), "minpen_yos_step": bs.get("steps_per_year", 0),
                     "minpen_yos_lvl": sl_a, "minpen_yos_lvl_unit": sl_u, "minpen_yos_pct": f(bs.get("add_share", 0)),
                     "minpen_wage_step": bw.get("steps_per_multiple", 0), "minpen_wage_lvl": wl_a, "minpen_wage_lvl_unit": wl_u,
                     "minpen_wage_pct": f(bw.get("add_share", 0)),
                     "minpen_index_wage": 1 if mp.get("after_last_step") == "wages" else 0})
    return rows


''')

between("def max_pension_table(", "# ------------------------------------------------------------------ DC tables", '''def max_pension_table(mx, units, sid):
    cols = ["year", "pension_max", "pension_max_unit", "maxpen_age_threshold", "maxpen_age_scale", "maxpen_yos_threshold", "maxpen_yos_scale"]
    mx = mx or {"amount": None}
    a_s, s_s = mx.get("age_scale") or {}, mx.get("service_scale") or {}
    rows = []
    for y in sheet_years(units, units.money_years(mx["amount"], f"{sid}.maximum_pension") if mx["amount"] is not None else set()):
        a, u = money(at(mx["amount"], y)) if mx["amount"] is not None else (None, None)
        rows.append({"year": y, "pension_max": a, "pension_max_unit": u or units.currency,
                     "maxpen_age_threshold": a_s.get("threshold", 0), "maxpen_age_scale": f(a_s.get("rate", 0)),
                     "maxpen_yos_threshold": s_s.get("threshold", 0), "maxpen_yos_scale": f(s_s.get("rate", 0))})
    return cols, rows


''')
s, n = re.subn(r"(?m)^DC_MINPEN_COLS = \[[^\]]*\]", "DC_MINPEN_COLS = MINPEN_COLS", s)
assert n == 1, n
P.write_text(s, encoding="utf-8", newline="")
print("engine_tables.py patched")
