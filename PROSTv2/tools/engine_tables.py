"""Turn a validated rule spec + scenario into the parameter tables the Stata engine loads.

The engine keeps the table layout it has always read (one table per former workbook
sheet, in the engine's own units: contribution rates in percent, wage-unit multiples,
etc.). This module is the only place that knows that layout; spec authors never see it.

Written to build/params/<scenario>/:
    settings.csv                  key, value, type   (run settings and switches)
    db_policy.csv  db_accrual.csv  db_min_pension.csv  db_max_pension.csv
    db_indexation.csv  db_survivor.csv  db_job_categories.csv  db_wage_units.csv
    db_early_routes.csv  db_flat_component.csv  db_flat_service.csv  db_index_decided.csv
    dc_policy.csv  dc_min_pension.csv  dc_max_pension.csv  dc_contributions.csv
    dc_employer.csv  dc_employee.csv  dc_self_employed.csv  dc_government_subsidy.csv
    dc_performance.csv  dc_wage_units.csv

A country with no funded DC scheme gets neutral DC tables (zero rates, no minimum), so
the engine needs no special case.

Anything the spec asks for that the engine cannot compute yet raises CompileError with a
plain message; nothing is silently dropped.
"""
import csv
from decimal import Decimal
from fractions import Fraction
from pathlib import Path


class CompileError(Exception):
    pass


# ------------------------------------------------------------------ small helpers
def is_steps(x):
    return isinstance(x, list) and bool(x) and all(isinstance(s, dict) and "value" in s for s in x)


def steps(x, what):
    """-> list of (from_year or None, value)."""
    if is_steps(x):
        for s in x:
            if "cohort_from" in s:
                raise CompileError(f"{what}: values by birth cohort (cohort_from) are in the library but the engine cannot apply them yet")
        return [(s["from"], s["value"]) for s in x]
    return [(None, x)]


def at(x, year, what="value"):
    """Value in force in `year` (the first value if the year is before the first step)."""
    st = steps(x, what)
    val = st[0][1]
    for y, v in st:
        if y is None or y <= year:
            val = v
    return val


def step_years(x, what="value"):
    return {y for y, _ in steps(x, what) if y is not None}


def f(x):
    """Spec number (number or "a/b") -> float."""
    if x is None:
        return None
    if isinstance(x, bool):
        return 1 if x else 0
    if isinstance(x, str):
        a, b = x.split("/")
        return float(Fraction(a.strip()) / Fraction(b.strip()))
    return x


def pct(x):
    """Fraction -> percent, exactly (0.07 -> 7, not 7.000000000000001)."""
    if x is None:
        return None
    return Decimal(repr(float(f(x)))) * 100


def years_of(d):
    """Duration -> years."""
    if d is None:
        return None
    if isinstance(d, dict):
        k, v = next(iter(d.items()))
        return float(Fraction(str(v)) / {"years": 1, "months": 12, "weeks": 52}[k])
    return d


def out(v):
    if v is None:
        return ""
    if isinstance(v, bool):
        return "1" if v else "0"
    if isinstance(v, Decimal):
        s = format(v.normalize(), "f")
        return s
    if isinstance(v, float):
        return str(int(v)) if v.is_integer() and abs(v) < 1e15 else repr(v)
    return str(v)


def write(path, cols, rows):
    with open(path, "w", newline="", encoding="utf-8") as fh:
        w = csv.writer(fh)
        w.writerow(cols)
        for r in rows:
            w.writerow([out(r.get(c)) for c in cols])


def money(m):
    """-> (amount float or None, unit or None)"""
    if m is None:
        return None, None
    return f(m["amount"]), m["unit"]


class Units:
    def __init__(self, spec, base_year):
        self.currency = spec["currency"]
        self.ref = spec.get("reference_amounts") or {}
        self.base_year = base_year
        self.years = {base_year}

    def is_moving(self, unit):
        return unit in self.ref and len(step_years(self.ref[unit]["values"])) > 0

    def unit_years(self, unit):
        return step_years(self.ref[unit]["values"]) if unit in self.ref else set()

    def money_years(self, x, what):
        """Years that need a table row for a money parameter: its own dated steps; or, for
        an undated amount in a reference unit, every year the unit has a value."""
        ys = step_years(x, what)
        if ys:
            return ys
        v = at(x, self.base_year, what)
        if isinstance(v, dict) and v.get("unit") in self.ref:
            return self.unit_years(v["unit"])
        return set()

    def rows(self):
        rows = []
        for y in sorted(self.years):
            rows.append({"year": y, "wage_unit_name": "Currency", "wage_unit_symbol": self.currency, "wage_unit_value": 1, "wage_unit_freq": "monthly"})
            for uid, u in self.ref.items():
                rows.append({"year": y, "wage_unit_name": u["label"], "wage_unit_symbol": uid,
                             "wage_unit_value": f(at(u["values"], y)), "wage_unit_freq": u["period"]})
        return rows


def sheet_years(units, *year_sets):
    ys = set().union(*year_sets) if year_sets else set()
    ys = ys or {units.base_year}
    # Every year from the first to the last step (24 Nov 2026): the engine reads the row of min(year, last year),
    # so a schedule with a gap (65 from 2024, 66 from 2030) left 2025-2029 without a row and the run stopped with
    # r(198). Each filled year carries the step in force, so tables without gaps are unchanged.
    ys = set(range(min(ys), max(ys) + 1))
    units.years |= ys
    return sorted(ys)


def engine_rule(given, supported, what):
    if given is not None and given not in supported:
        raise CompileError(f"{what}: '{given}' is in the library but the engine only supports {' or '.join(supported)} here for now")


# Growth of a threshold after its last dated value -> code read by the engine (prost_grow)
GROW = {"fixed": 0, "prices": 1, "wages": 2, "minimum_pension_index": 3}
GROW_AS_FLOOR = 4        # ceiling only: each year the ceiling rises by the amount the floor rises
NO_AGE_CAP = 999         # retirement.model_age_range without max: the model is evaluated at every age


def grow_code(rule):
    """Engine code of a growth rule: 0-3 (GROW), or "c:<c1>:<c2>:<c3>" for {coefficients: {inflation, real_wage,
    anchor}}: growth = (c1 x inflation + c2 x real wage growth + c3 x anchor) / 100, the form of the minimum-pension
    index (option A of Marola, folded in 23 Nov 2026)."""
    if isinstance(rule, dict):
        c = rule["coefficients"]
        return "c:{}:{}:{}".format(*(f(c.get(k, 0)) or 0 for k in ("inflation", "real_wage", "anchor")))
    return GROW[rule]


def grow(block, key, default, what, funded=False):
    """Code of the growth rule `key` of a spec block (None = block absent -> default)."""
    rule = (block or {}).get(key, default)
    if funded and rule == "minimum_pension_index":
        raise CompileError(f"{what}.{key}: a funded scheme has no minimum-pension index; use fixed, prices or wages")
    return grow_code(rule)


def ceiling_grow(cb, what):
    """Growth code of the contribution ceiling: `ceiling_after_last_step`, else the rule of the floor."""
    cb = cb or {}
    rule = cb.get("ceiling_after_last_step")
    if rule is None:
        return grow(cb, "after_last_step", "fixed", what)
    if rule == "same_amount_as_floor":
        if cb.get("floor") is None or cb.get("ceiling") is None:
            raise CompileError(f"{what}.ceiling_after_last_step: same_amount_as_floor needs a floor and a ceiling")
        return GROW_AS_FLOOR
    return grow_code(rule)


def covered_last_year(cb, units, base_year):
    """Last year for which the spec dates a floor or a ceiling; from the next year the running values grow."""
    cb = cb or {}
    ys = set()
    for k in ("floor", "ceiling"):
        if cb.get(k) is not None:
            ys |= units.money_years(cb[k], k)
    return max(ys) if ys else base_year


# ------------------------------------------------------------------ early-retirement routes
ROUTE_COLS = ["year", "route", "route_id", "from_age_male", "from_age_female", "min_service_male", "min_service_female",
              "reduction_per_year", "group"]
ROUTE_ANY_AGE = 0        # from_age of a route with no age condition
ROUTE_CLOSED = 999       # from_age of a route that is not open to that sex


def _sex(x, which):
    return x[which] if isinstance(x, dict) and "male" in x else x


def early_route_list(el, adj, sid):
    """The early-retirement routes of a scheme, in one form.

    A spec gives either `early_routes`, or the older keys `early_age` (an age, with the scheme's minimum
    service) and `early_with_service` (a length of service, at any age), which are translated here. Every
    translated route takes the reduction of `adjustments.early.reduction_per_year`, as before."""
    default_red = (adj.get("early") or {}).get("reduction_per_year", 0)
    if "early_routes" in el:
        for k in ("early_age", "early_with_service"):
            if k in el:
                raise CompileError(f"{sid}.eligibility: give early_routes or {k}, not both")
        ids = [r["id"] for r in el["early_routes"]]
        if len(set(ids)) != len(ids):
            raise CompileError(f"{sid}.eligibility.early_routes: route ids must be different")
        groups = {g["id"] for g in el.get("groups") or []}
        routes = []
        for r in el["early_routes"]:
            what = f"{sid}.eligibility.early_routes[{r['id']}]"
            ap = r.get("applies_to") or {}
            if ap.get("group") is not None and ap["group"] not in groups:
                raise CompileError(f"{what}.applies_to.group: {ap['group']} is not in eligibility.groups")
            red = r.get("reduction", None)
            if red is None:
                red = default_red
            elif red == "none":
                red = 0
            elif "per_month" in red:
                pm = red["per_month"]
                x12 = lambda v: float(Decimal(repr(float(f(v)))) * 12)      # exactly 12 times the monthly figure
                red = [{"from": s["from"], "value": x12(s["value"])} for s in pm] if is_steps(pm) else x12(pm)
            else:
                red = red["per_year"]
            routes.append({"id": r["id"], "from_age": r.get("from_age"), "min_service": r.get("min_service"),
                           "reduction": red, "sex": ap.get("sex", "all"), "group": ap.get("group") or 0})
        return routes
    routes = []
    if "early_age" in el:
        routes.append({"id": "early_age", "from_age": {"age": el["early_age"]}, "min_service": None,
                       "reduction": default_red, "sex": "all", "group": 0})
    if el.get("early_with_service") is not None:
        routes.append({"id": "early_with_service", "from_age": None, "min_service": el["early_with_service"],
                       "reduction": default_red, "sex": "all", "group": 0})
    return routes


def route_years(routes, na):
    ys = set()
    for r in routes:
        fa = r["from_age"]
        if fa is not None and "age" in fa:
            ys |= step_years(_sex(fa["age"], "male"), "route age") | step_years(_sex(fa["age"], "female"), "route age")
        if fa is not None and "years_before_normal" in fa:
            ys |= step_years(_sex(na, "male"), "normal_age") | step_years(_sex(na, "female"), "normal_age")
        if r["min_service"] is not None:
            ys |= step_years(_sex(r["min_service"], "male"), "route service") | step_years(_sex(r["min_service"], "female"), "route service")
        ys |= step_years(r["reduction"], "route reduction")
    return ys


def route_values(r, na, y, what):
    """-> (from_age male, from_age female, min_service male, min_service female, reduction per year) in year y."""
    ages, svc = [], []
    for which in ("male", "female"):
        if r["sex"] not in ("all", which):
            ages.append(ROUTE_CLOSED)
            svc.append(None)
            continue
        fa = r["from_age"]
        normal = f(at(_sex(na, which), y))
        if fa is None:
            a = ROUTE_ANY_AGE
        elif "age" in fa:
            a = f(at(_sex(fa["age"], which), y))
        else:
            a = normal - f(fa["years_before_normal"])
        if a != ROUTE_ANY_AGE and a > normal:
            raise CompileError(f"{what}: the age of an early route ({a} in {y}) is above the normal age ({normal})")
        ages.append(a)
        ms = r["min_service"]
        svc.append(years_of(at(_sex(ms, which), y)) if ms is not None else None)
    return ages[0], ages[1], svc[0], svc[1], f(at(r["reduction"], y))


def route_summary(routes, na, y, what):
    """Earliest age by sex over the routes open to everyone, and the shortest service that opens
    retirement at any age (None if there is no such route): the two figures the engine keeps on the policy table."""
    early = {w: f(at(_sex(na, w), y)) for w in ("male", "female")}
    any_age = None
    for r in routes:
        if r["group"]:
            continue
        am, af, sm, sf, _ = route_values(r, na, y, what)
        for w, a in (("male", am), ("female", af)):
            if a not in (ROUTE_ANY_AGE, ROUTE_CLOSED):
                early[w] = min(early[w], a)
        if r["from_age"] is None and r["sex"] == "all" and sm is not None:
            if sm != sf:
                raise CompileError(f"{what}: a route at any age must ask the same service of men and women for now")
            any_age = sm if any_age is None else min(any_age, sm)
    return early["male"], early["female"], any_age


# ------------------------------------------------------------------ DB tables
def db_tables(s, fin, units, base_year):
    T = {}
    el, rw, acc, ix = s["eligibility"], s["reference_wage"], s["accrual"], s["indexation"]
    sid = s["id"]
    con = s.get("contributions") or {}
    cb = s.get("contribution_base") or {}
    ls = s.get("lump_sum") or {"enabled": False}
    adj = s.get("adjustments") or {}
    pay = (s.get("payment") or {}).get("periods_per_year", 12)

    def sex(x, which):
        return x[which] if isinstance(x, dict) and "male" in x else x

    na = el["normal_age"]
    routes = early_route_list(el, adj, sid)
    engine_rule(adj.get("late", {}).get("method"), ["none", "linear"], f"{sid}.adjustments.late.method")
    engine_rule(adj.get("early", {}).get("method"), ["linear"], f"{sid}.adjustments.early.method")
    if acc["form"] == "linear" and (acc.get("schedule") or acc.get("service_period_reform")):
        raise CompileError(f"{sid}.accrual: form linear takes rate_per_year (and max_rate), not a schedule or a service_period_reform")
    if ls.get("basis", "employee_contributions") != "employee_contributions":
        raise CompileError(f"{sid}.lump_sum.basis: a DB scheme refunds employee_contributions")

    # ---- policy
    emp_rate = (con.get("employee") or {}).get("rate", 0)
    er_rate = (con.get("employer") or {}).get("rate", 0)
    paid = fin.get("employer_rate_paid", er_rate)
    admin = fin.get("admin_cost_share", 0)
    disc = fin.get("valuation_discount_rate")
    if disc is None:
        raise CompileError(f"scenario finance.{sid}.valuation_discount_rate is required for a DB scheme")
    reform = acc.get("service_period_reform") or {}
    tvs = [sex(na, "male"), sex(na, "female"), el.get("mandatory_age"),
           ls.get("enabled"), ls.get("interest_rate", 0), disc, emp_rate, er_rate, pay,
           con.get("stop_after_service"), rw.get("years", 1), paid, admin]
    ys = sheet_years(units, *[step_years(t, f"{sid} policy") for t in tvs if t is not None],
                     route_years([r for r in routes if not r["group"]], na),
                     units.money_years(cb.get("floor"), "floor") if cb.get("floor") else set(),
                     units.money_years(cb.get("ceiling"), "ceiling") if cb.get("ceiling") else set())
    rows = []
    for y in ys:
        fl_a, fl_u = money(at(cb.get("floor"), y)) if cb.get("floor") is not None else (0, None)
        ce_a, ce_u = money(at(cb.get("ceiling"), y)) if cb.get("ceiling") is not None else (None, None)
        if fl_u and ce_u and fl_u != ce_u:
            raise CompileError(f"{sid}.contribution_base: floor and ceiling must use the same unit")
        early_m, early_f, any_age_service = route_summary(routes, na, y, f"{sid}.eligibility")
        rows.append({
            "year": y,
            "retage_male": f(at(sex(na, "male"), y)), "retage_female": f(at(sex(na, "female"), y)),
            "retage_early_male": early_m, "retage_early_female": early_f,
            "too_old_to_retire": f(at(el.get("mandatory_age"), y)) if el.get("mandatory_age") is not None else None,
            "lumpsum_flag": f(at(ls.get("enabled"), y)), "lumpsum_interest_rate": f(at(ls.get("interest_rate", 0), y)),
            "discount_rate": f(at(disc, y)),
            "contribution_rate_ee": pct(at(emp_rate, y)), "contribution_rate_er": pct(at(er_rate, y)),
            "covered_wage_floor": fl_a if fl_a is not None else 0, "covered_wage_ceiling": ce_a,
            "covered_wage_unit_symbol": fl_u or ce_u or units.currency,
            "pay_periods": at(pay, y),
            "early_service_years": any_age_service,
            "contrib_stop_service": years_of(at(con.get("stop_after_service"), y)) if con.get("stop_after_service") is not None else None,
            "ref_wage_n": at(rw.get("years", 1), y),
            "contrib_rate_er_paid": pct(at(paid, y)), "admin_cost_share": pct(at(admin, y)),
            "accrual_reform_year": reform.get("from_year"), "accrual_rate_post": f(reform.get("rate")),
        })
    T["db_policy"] = (list(rows[0]), rows)

    # ---- early-retirement routes (one row per table year and route; no row = no early retirement)
    rows = []
    if routes:
        for y in sheet_years(units, route_years(routes, na)):
            for k, r in enumerate(routes, 1):
                am, af, sm, sf, red_r = route_values(r, na, y, f"{sid}.eligibility.early_routes[{r['id']}]")
                rows.append({"year": y, "route": k, "route_id": r["id"], "from_age_male": am, "from_age_female": af,
                             "min_service_male": sm, "min_service_female": sf, "reduction_per_year": red_r, "group": r["group"]})
    T["db_early_routes"] = (ROUTE_COLS, rows)

    # ---- accrual (one row per table year and wage band)
    red = adj.get("early", {}).get("reduction_per_year", 0)
    if acc["form"] == "linear":
        # rate x service = (rate x minimum service) at the minimum service + rate for each further year
        sched = {base_year: [{"up_to": None, "linear_rate": f(acc["rate_per_year"]), "max_rate": acc.get("max_rate")}]}
    else:
        sched = {t["from"]: t["bands"] for t in acc["schedule"]}
    ys = sheet_years(units, set(sched), step_years(el["min_service"], "min_service"), step_years(red, "early reduction"))
    rows = []
    for y in ys:
        bands = sched[max([k for k in sched if k <= y] or [min(sched)])]
        ms = years_of(at(el["min_service"], y))
        for b, band in enumerate(bands, 1):
            up_a, up_u = money(band["up_to"]) if band["up_to"] is not None else (1e15, units.currency)
            if "linear_rate" in band:
                band = dict(band, base_rate=band["linear_rate"] * ms, increment_per_year=band["linear_rate"])
            base = f(band["base_rate"])
            rows.append({
                "year": y, "bracket": b, "ref_wage_upper": up_a, "ref_wage_unit_symbol": up_u,
                "min_service_req": ms,
                "accrual_rate": (base / ms) if ms else f(band["increment_per_year"]),   # reported only; not used by the formula
                "standard_rate": base,
                "accrual_max": f(band["max_rate"]) if band.get("max_rate") is not None else 1e15,
                "early_penalty": f(at(red, y)), "late_bonus": f(band["increment_per_year"]),
            })
    T["db_accrual"] = (list(rows[0]), rows)

    # ---- flat component of the pension (accrual.flat_component): amount in currency a month, by dated step;
    #      the service that gives the full amount, for every year between its first and last step
    fc = acc.get("flat_component")
    rows, rows_s = [], []
    if fc:
        what = f"{sid}.accrual.flat_component"
        pro = fc.get("pro_rata", True)
        if pro and fc.get("full_after") is None:
            raise CompileError(f"{what}: pro_rata needs full_after (the service that gives the full amount)")
        for y in sorted(units.money_years(fc["amount"], what) or {base_year}):
            a, u = money(at(fc["amount"], y))
            if u in units.ref:
                if units.ref[u]["period"] != "monthly":
                    raise CompileError(f"{what}.amount: the reference amount {u} must be monthly")
                a = a * f(at(units.ref[u]["values"], y))
            rows.append({"year": y, "flat_amount": a, "flat_pro_rata": int(pro), "flat_cap": fc.get("cap", 1)})
        if pro:
            fa = fc["full_after"]
            ys = sorted(step_years(_sex(fa, "male"), what) | step_years(_sex(fa, "female"), what) | {base_year})
            for y in range(min(ys), max(ys) + 1):
                rows_s.append({"year": y, "full_after_male": years_of(at(_sex(fa, "male"), y)), "full_after_female": years_of(at(_sex(fa, "female"), y))})
    T["db_flat_component"] = (["year", "flat_amount", "flat_pro_rata", "flat_cap"], rows)
    T["db_flat_service"] = (["year", "full_after_male", "full_after_female"], rows_s)

    # ---- increases of pensions in payment already decided (indexation.decided_rates)
    T["db_index_decided"] = (["year", "rate"], [{"year": d["year"], "rate": f(d["rate"])} for d in ix.get("decided_rates") or []])

    # ---- disability (AN20, user decision of 19 Nov 2026): one row per year from the base year to the last dated step
    T["db_disability"] = (DIS_COLS, disability_rows(s.get("disability") or {}, units, base_year, sid))

    # ---- minimum pension
    mp = s.get("minimum_pension")
    T["db_min_pension"] = (MINPEN_COLS + ["minpen_index_wage"], min_pension_rows(mp, units, sid, db=True, min_service=(s.get("eligibility") or {}).get("min_service")))

    # ---- maximum pension
    T["db_max_pension"] = max_pension_table(s.get("maximum_pension"), units, sid)

    # ---- indexation
    val = rw.get("valorization") or {"prices": 0, "real_wages": 0, "anchor": 0}
    mpi = ix.get("minimum_pension_index", ix["in_payment"])
    parts = [("alpha", ix["in_payment"]), ("revalor", val), ("mpi", mpi)]
    ys = sheet_years(units, *[step_years(w.get(k, 0), "indexation") for _, w in parts for k in ("prices", "real_wages", "anchor")])
    rows = []
    for y in ys:
        g = lambda w, k: f(at(w.get(k, 0), y))
        rows.append({"year": y, "alpha1": g(ix["in_payment"], "prices"), "alpha2": g(ix["in_payment"], "real_wages"), "alpha3": g(ix["in_payment"], "anchor"),
                     "revalor_inflation_coeff": g(val, "prices"), "revalor_realwage_coeff": g(val, "real_wages"), "revalor_anchor_coeff": g(val, "anchor"),
                     "mpi_inflation_coeff": g(mpi, "prices"), "mpi_realwage_coeff": g(mpi, "real_wages"), "mpi_anchor_coeff": g(mpi, "anchor")})
    T["db_indexation"] = (list(rows[0]), rows)

    # ---- survivors (a list of beneficiary classes; one table row per dated year)
    T["db_survivor"] = survivor_table(s, units, sid)

    # ---- job categories
    rows = []
    for c in el.get("categories") or []:
        st = steps(c["normal_age"], "category normal_age")
        if len(st) != 1 or st[0][0] is None:
            raise CompileError(f"{sid}.eligibility.categories[{c['id']}].normal_age: the engine takes one dated value per category (- {{from: YEAR, value: AGE}})")
        rows.append({"job_cat": c["id"], "job_cat_label": c["label"], "retage_max": f(st[0][1]), "from_year": st[0][0]})
    if rows and [r["job_cat"] for r in rows] != list(range(1, len(rows) + 1)):
        raise CompileError(f"{sid}.eligibility.categories: ids must be 1, 2, 3, ... in order")
    T["db_job_categories"] = (["job_cat", "job_cat_label", "retage_max", "from_year"], rows)
    return T


# Every money column is followed by its unit column: the engine converts each amount with its unit
MINPEN_COLS = ["year", "minpen_base", "minpen_base_unit", "minpen_refwage", "minpen_refwage_unit", "minpen_adj1", "minpen_adj2",
               "minpen_age", "minpen_age_max", "minpen_age_step", "minpen_age_lvl", "minpen_age_lvl_unit", "minpen_age_pct",
               "minpen_yos", "minpen_yos_max", "minpen_yos_step", "minpen_yos_lvl", "minpen_yos_lvl_unit", "minpen_yos_pct",
               "minpen_wage_step", "minpen_wage_lvl", "minpen_wage_lvl_unit", "minpen_wage_pct"]


def min_pension_rows(mp, units, sid, db, min_service=None):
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
    # by_service.relative_to_min_service [Marola, 6 Dec 2026]: `from` and `to` are years ABOVE the minimum service of
    # the scheme in each year, so the service steps start where the right to a pension starts and move with it when
    # the minimum service changes (article 170 of the Mexican law and its transition table 2021-2031: the first
    # column is the minimum number of weeks of the year). Default false: `from` and `to` are years of service.
    rel = bool(bs.get("relative_to_min_service", False))
    if ba.get("relative_to_min_service"):
        raise CompileError(f"{what}.by_age.relative_to_min_service: only by_service takes it")
    ms_years = set()
    if rel:
        if min_service is None or (isinstance(min_service, dict) and ("male" in min_service or "female" in min_service)):
            raise CompileError(f"{what}.by_service.relative_to_min_service needs eligibility.min_service of the scheme, the same for men and women")
        ms_years = step_years(min_service, f"{sid}.eligibility.min_service")
    rows = []
    for y in sheet_years(units, units.money_years(mp["amount"], what), *[units.money_years(m, what) for m in extra], ms_years):
        a, u = money(at(mp["amount"], y))
        yos_from, yos_to = bs.get("from", 0), bs.get("to", 0)
        if rel:
            ms = years_of(at(min_service, y))
            yos_from, yos_to = yos_from + ms, yos_to + ms
        rows.append({"year": y, "minpen_base": a if a is not None else 0, "minpen_base_unit": u or c,
                     "minpen_refwage": rw_a, "minpen_refwage_unit": rw_u, "minpen_adj1": bw.get("from_multiple", 0), "minpen_adj2": bw.get("to_multiple", 0),
                     "minpen_age": ba.get("from", 0), "minpen_age_max": ba.get("to", 0), "minpen_age_step": ba.get("steps_per_year", 0),
                     "minpen_age_lvl": al_a, "minpen_age_lvl_unit": al_u, "minpen_age_pct": f(ba.get("add_share", 0)),
                     "minpen_yos": yos_from, "minpen_yos_max": yos_to, "minpen_yos_step": bs.get("steps_per_year", 0),
                     "minpen_yos_lvl": sl_a, "minpen_yos_lvl_unit": sl_u, "minpen_yos_pct": f(bs.get("add_share", 0)),
                     "minpen_wage_step": bw.get("steps_per_multiple", 0), "minpen_wage_lvl": wl_a, "minpen_wage_lvl_unit": wl_u,
                     "minpen_wage_pct": f(bw.get("add_share", 0)),
                     "minpen_index_wage": 1 if mp.get("after_last_step") == "wages" else 0})
    return rows


def max_pension_table(mx, units, sid):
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


# ------------------------------------------------------------------ DC tables
def tier_rows(tiers, units, value_key, rate_col, convert, default_year):
    """Dated wage-band tables -> rows (year, bracket, wage_upper, wage_unit_symbol, <rate_col>)."""
    if not tiers:
        units.years.add(default_year)
        return [{"year": default_year, "bracket": 1, "wage_upper": 1e15, "wage_unit_symbol": units.currency, rate_col: 0}]
    rows = []
    for t in tiers:
        units.years.add(t["from"])
        for b, band in enumerate(t["bands"], 1):
            up_a, up_u = money(band["up_to"]) if band["up_to"] is not None else (1e15, units.currency)
            rows.append({"year": t["from"], "bracket": b, "wage_upper": up_a, "wage_unit_symbol": up_u, rate_col: convert(band.get(value_key))})
    return rows


def dc_tables(s, fin, units, base_year):
    T = {}
    cur = units.currency
    if s is None:   # no funded DC scheme: neutral tables
        y = base_year
        units.years.add(y)
        T["dc_policy"] = (["year", "retage_male", "retage_female", "retage_early_male", "retage_early_female", "min_service_req"],
                          [{"year": y, "retage_male": 999, "retage_female": 999, "retage_early_male": 999, "retage_early_female": 999, "min_service_req": 999}])
        T["dc_min_pension"] = (DC_MINPEN_COLS, [{k: v for k, v in min_pension_rows(None, units, "dc", db=False)[0].items() if k in DC_MINPEN_COLS}])
        T["dc_max_pension"] = max_pension_table(None, units, "dc")
        T["dc_contributions"] = (DC_CONTRIB_COLS, [{"year": y, "employee_rate": 0, "employer_rate": 0, "selfemployed_rate": 0, "government_rate": 0,
                                                    "covered_wage_floor": 0, "covered_wage_ceiling": None, "wage_unit_symbol": cur}])
        for name, col in (("employer", "employer_rate"), ("employee", "employee_rate"), ("self_employed", "selfemp_rate")):
            T[f"dc_{name}"] = (["year", "bracket", "wage_upper", "wage_unit_symbol", col], tier_rows(None, units, "rate", col, pct, y))
        r = tier_rows(None, units, "amount", "subsidy_lcu", lambda v: 0, y)
        for row in r:
            row["frequency"] = "monthly"
        T["dc_government_subsidy"] = (["year", "bracket", "wage_upper", "wage_unit_symbol", "subsidy_lcu", "frequency"], r)
        T["dc_performance"] = (DC_PERF_COLS, [{"year": y, "dc_return_gross": 0, "dc_fees_mer": 0, "dc_fees_flat": 0, "fees_frequency": "monthly",
                                               "dc_annuity_rate": 0, "dc_annuity_indexed": 1}])
        return T

    sid = s["id"]
    el, con, dc = s["eligibility"], s["contributions"], s["funded_dc"]
    cb = s.get("contribution_base") or {}
    for k in ("early_with_service", "early_routes", "groups", "mandatory_age", "categories", "insured_condition"):
        if k in el:
            raise CompileError(f"{sid}.eligibility.{k}: not available for a funded DC scheme in the engine yet")
    if dc["payout"]["type"] == "programmed_withdrawal":
        raise CompileError(f"{sid}.funded_dc.payout.type: 'programmed_withdrawal' has no engine module yet (annuity and lump_sum do)")
    # Survivors of the members of a funded DC scheme (Mexico Ley 97, survivors stage 2): the block may be written
    # (and is checked by the schema) but the engine does not pay it yet, so switching it on must not pass silently
    # Survivors of the members of a funded DC scheme (Mexico Ley 97, survivors stage 2c-2d, 19 Nov 2026): deaths in
    # service; the base must be a share of the second reference wage (the last N weeks) and the financing the capital
    # sum net of the account. Deaths of DC pensioners (cover bought with the annuity) are stage 3: none paid yet.
    sv_dc = s.get("survivors") or {}
    if sv_dc.get("enabled"):
        fam = (sv_dc.get("base") or {}).get("for_active_member")
        if not (isinstance(fam, dict) and "share_of_reference_wage" in fam):
            raise CompileError(f"{sid}.survivors.base.for_active_member: a funded DC scheme takes share_of_reference_wage")
        if (sv_dc.get("financing") or {}).get("method") != "capital_sum_net_of_account":
            raise CompileError(f"{sid}.survivors.financing.method: capital_sum_net_of_account is the only method in the engine")
    if (s.get("disability") or {}).get("enabled"):
        raise CompileError(f"{sid}.disability: disability pensions of a funded DC scheme are not in the engine yet "
                           "(disability stage D3); keep enabled: false")

    def sex(x, which):
        return x[which] if isinstance(x, dict) and "male" in x else x

    na, ea = el["normal_age"], el.get("early_age", el["normal_age"])
    rows = []
    for y in sheet_years(units, *[step_years(t, f"{sid} policy") for t in (sex(na, "male"), sex(na, "female"), sex(ea, "male"), sex(ea, "female"), el["min_service"])]):
        rows.append({"year": y, "retage_male": f(at(sex(na, "male"), y)), "retage_female": f(at(sex(na, "female"), y)),
                     "retage_early_male": f(at(sex(ea, "male"), y)), "retage_early_female": f(at(sex(ea, "female"), y)),
                     "min_service_req": years_of(at(el["min_service"], y))})
    T["dc_policy"] = (list(rows[0]), rows)
    T["dc_min_pension"] = (DC_MINPEN_COLS, [{k: v for k, v in r.items() if k in DC_MINPEN_COLS} for r in min_pension_rows(s.get("minimum_pension"), units, sid, db=False, min_service=el["min_service"])])
    T["dc_max_pension"] = max_pension_table(s.get("maximum_pension"), units, sid)

    payer = lambda p: (con.get(p) or {})
    rates = [payer(p).get("rate", 0) for p in ("employee", "employer", "self_employed", "government")]
    # contribution_base.above [Marola, 6 Dec 2026]: the base starts at a wage level and is the part of the wage
    # between that level and the ceiling (a second pillar on the wage above the first pillar's ceiling). The column
    # covered_wage_above is written only when the rules have the key, so the table of other countries does not change.
    above = cb.get("above")
    if above is not None and cb.get("floor") is not None:
        raise CompileError(f"{sid}.contribution_base: 'above' and 'floor' cannot be used together (the base starts at 'above')")
    # above: first_tier_ceiling = the base starts at the ceiling of the first pillar of each year (the engine reads that
    # ceiling, so the two bases meet exactly whatever the ceiling does): no column in the table, setting dc_base_above_on = 2
    if above == "first_tier_ceiling":
        above = None
    rows = []
    for y in sheet_years(units, *[step_years(r, "DC rate") for r in rates],
                         units.money_years(cb.get("floor"), "floor") if cb.get("floor") else set(),
                         units.money_years(cb.get("ceiling"), "ceiling") if cb.get("ceiling") else set(),
                         units.money_years(above, "above") if above is not None else set()):
        fl_a, fl_u = money(at(cb.get("floor"), y)) if cb.get("floor") is not None else (0, None)
        ce_a, ce_u = money(at(cb.get("ceiling"), y)) if cb.get("ceiling") is not None else (None, None)
        if fl_u and ce_u and fl_u != ce_u:
            raise CompileError(f"{sid}.contribution_base: floor and ceiling must use the same unit")
        row = {"year": y, "employee_rate": pct(at(rates[0], y)), "employer_rate": pct(at(rates[1], y)),
               "selfemployed_rate": pct(at(rates[2], y)), "government_rate": pct(at(rates[3], y)),
               "covered_wage_floor": fl_a if fl_a is not None else 0, "covered_wage_ceiling": ce_a, "wage_unit_symbol": fl_u or ce_u or cur}
        if above is not None:
            ab_a, ab_u = money(at(above, y))
            if ce_u and ab_u != ce_u:
                raise CompileError(f"{sid}.contribution_base: 'above' and 'ceiling' must use the same unit")
            if ce_a is not None and ab_a >= ce_a:
                raise CompileError(f"{sid}.contribution_base: 'above' ({ab_a}) must be below the ceiling ({ce_a}) in {y}")
            row["covered_wage_above"] = ab_a
            row["wage_unit_symbol"] = ce_u or ab_u or cur
        rows.append(row)
    T["dc_contributions"] = (DC_CONTRIB_COLS + (["covered_wage_above"] if above is not None else []), rows)
    y0 = rows[0]["year"]
    for name, p, col in (("employer", "employer", "employer_rate"), ("employee", "employee", "employee_rate"), ("self_employed", "self_employed", "selfemp_rate")):
        T[f"dc_{name}"] = (["year", "bracket", "wage_upper", "wage_unit_symbol", col], tier_rows(payer(p).get("tiers"), units, "rate", col, pct, y0))
    sub = payer("government").get("flat_subsidy")
    rows, freq = [], "monthly"
    if sub:
        for t in sub:
            units.years.add(t["from"])
            for b, band in enumerate(t["bands"], 1):
                up_a, up_u = money(band["up_to"]) if band["up_to"] is not None else (1e15, cur)
                a, u = money(band["amount"])
                freq = units.ref[u]["period"] if u in units.ref else "monthly"
                if u in units.ref and f(at(units.ref[u]["values"], t["from"])) != 1:
                    raise CompileError(f"{sid}.contributions.government.flat_subsidy: amounts must be in {cur} (or a reference amount equal to 1 {cur})")
                rows.append({"year": t["from"], "bracket": b, "wage_upper": up_a, "wage_unit_symbol": up_u, "subsidy_lcu": a, "frequency": freq})
    else:
        rows = tier_rows(None, units, "amount", "subsidy_lcu", lambda v: 0, y0)
        for r in rows:
            r["frequency"] = "monthly"
    T["dc_government_subsidy"] = (["year", "bracket", "wage_upper", "wage_unit_symbol", "subsidy_lcu", "frequency"], rows)

    # Fees and the annuity discount rate are assumptions: they come from finance.<scheme> of the scenario
    fees, po = fin, dc["payout"]
    if po["type"] == "annuity" and fin.get("annuity_discount_rate") is None:
        raise CompileError(f"scenario finance.{sid}.annuity_discount_rate is required for an annuity payout")
    disc_a = fin.get("annuity_discount_rate", 0)
    gross = fin.get("gross_return")
    if gross is None:
        raise CompileError(f"scenario finance.{sid}.gross_return is required for a funded DC scheme")
    flat = fees.get("flat_fee")
    tv = [gross, fees.get("asset_fee", 0), disc_a, po.get("indexed", True)]
    rows = []
    for y in sheet_years(units, *[step_years(t, "DC performance") for t in tv]):
        rows.append({"year": y, "dc_return_gross": f(at(gross, y)), "dc_fees_mer": f(at(fees.get("asset_fee", 0), y)),
                     "dc_fees_flat": money(at(flat, y))[0] if flat else 0, "fees_frequency": "monthly",
                     "dc_annuity_rate": f(at(disc_a, y)), "dc_annuity_indexed": f(at(po.get("indexed", True), y))})
    T["dc_performance"] = (DC_PERF_COLS, rows)
    # Survivors of DC members (same layout as db_survivor.csv; empty when the block is off)
    T["dc_survivor"] = survivor_table(s, units, sid)
    return T


DC_MINPEN_COLS = MINPEN_COLS
DC_CONTRIB_COLS = ["year", "employee_rate", "employer_rate", "selfemployed_rate", "government_rate", "covered_wage_floor", "covered_wage_ceiling", "wage_unit_symbol"]
DC_PERF_COLS = ["year", "dc_return_gross", "dc_fees_mer", "dc_fees_flat", "fees_frequency", "dc_annuity_rate", "dc_annuity_indexed"]

REFWAGE_TYPE = {"moving_average": 1, "best_of_career": 2, "best_of_last": 3, "final_average": 4, "lifetime_average": 5}

def survivor_table(s, units, sid):
    """Survivor rule table of a scheme (a list of beneficiary classes; one row per dated year). The same layout for
    the DB scheme (db_survivor.csv) and a funded DC scheme (dc_survivor.csv): the survivor structure is the same
    in every scheme and country (user decision of 19 Nov 2026)."""
    sv = s.get("survivors") or {"enabled": False}
    cols = ["year", "surv_pct_single", "surv_pct_multi", "surv_pct_child", "surv_family_cap", "surv_spouse_min_age",
            "surv_spouse_temp_years", "surv_child_end_age", "surv_child_student_age", "surv_grant_flag", "surv_grant_months",
            "surv_pct_orphan", "surv_pct_parent", "surv_min_service", "surv_keep_share", "surv_keep_min_months",
            "surv_restore_y1", "surv_restore_m1", "surv_restore_y2", "surv_restore_m2"]
    rows = []
    if sv.get("enabled"):
        what = f"{sid}.survivors"
        if set(sv.get("on_death_of", [])) != {"pensioner", "active_member"}:
            raise CompileError(f"{what}.on_death_of: the engine pays survivors of both pensioners and active members")
        cl = {}
        for c in sv["classes"]:
            if c["class"] in cl:
                raise CompileError(f"{what}.classes: class '{c['class']}' is listed twice")
            cl[c["class"]] = c
        sp, ch, pa, dg = cl.get("spouse"), cl.get("child"), cl.get("parent") or {}, sv.get("death_grant") or {}
        if sp is None or sp.get("share") is None:
            raise CompileError(f"{what}.classes: a spouse class with a share is required")
        if ch is None or ch.get("end_age") is None:
            raise CompileError(f"{what}.classes: a child class with an end_age is required")
        if ch.get("share") is None and sv.get("family_share") is None:
            raise CompileError(f"{what}: give classes.child.share (a share per child) or family_share (a flat share for a spouse with children)")
        if pa and pa.get("share") is None:
            raise CompileError(f"{what}.classes: the parent class needs a share")
        if pa and set(pa.get("only_if_no", ["spouse", "child"])) != {"spouse", "child"}:
            raise CompileError(f"{what}.classes.parent.only_if_no: the engine pays parents only when there is no spouse and no child")
        cond = sv.get("active_member_condition", "scheme_min_service")
        own = years_of(cond["min_service"]) if isinstance(cond, dict) else None
        keep_r = (cond.get("insured_within") or {}) if isinstance(cond, dict) else {}
        rest = (cond.get("restored_after_return") or []) if isinstance(cond, dict) else []
        if rest and not keep_r:
            raise CompileError(f"{what}.active_member_condition.restored_after_return needs insured_within")
        rest = [(years_of(r["inactive_over"]), years_of(r["new_service"]) * 12) for r in rest] + [(None, None), (None, None)]
        if rest[1][0] is not None and rest[1][0] <= rest[0][0]:
            raise CompileError(f"{what}.active_member_condition.restored_after_return: steps must be in increasing order of absence")
        keys = [sp["share"], sv.get("family_share"), ch.get("share"), sv.get("family_cap"), sp.get("life_pension_from_age"),
                sp.get("temporary_years"), ch["end_age"], ch.get("student_end_age"), dg.get("months"), ch.get("share_if_no_parent"), pa.get("share")]
        for y in sheet_years(units, *[step_years(k, "survivors") for k in keys if k is not None]):
            g = lambda k: f(at(k, y)) if k is not None else None
            months = g(dg.get("months"))
            rows.append({"year": y, "surv_pct_single": g(sp["share"]), "surv_pct_multi": g(sv.get("family_share")),
                         "surv_pct_child": g(ch.get("share")), "surv_family_cap": g(sv.get("family_cap")),
                         "surv_spouse_min_age": g(sp.get("life_pension_from_age")), "surv_spouse_temp_years": g(sp.get("temporary_years")),
                         "surv_child_end_age": g(ch["end_age"]), "surv_child_student_age": g(ch.get("student_end_age")),
                         "surv_grant_flag": 1 if months else 0, "surv_grant_months": months if months else None,
                         "surv_pct_orphan": g(ch.get("share_if_no_parent")), "surv_pct_parent": g(pa.get("share")),
                         "surv_min_service": own,
                         "surv_keep_share": keep_r.get("share_of_service"), "surv_keep_min_months": keep_r.get("min_months"),
                         "surv_restore_y1": rest[0][0], "surv_restore_m1": rest[0][1], "surv_restore_y2": rest[1][0], "surv_restore_m2": rest[1][1]})
    return cols, rows


# ------------------------------------------------------------------ disability (DB scheme; stage D1, 19 Nov 2026)
DIS_COLS = ["year", "req_share", "req_from_age", "req_years", "young_age", "young_years", "recent_years", "recent_window",
            "waiver_male", "waiver_female", "partial_share", "partial_needs_condition", "reduced_pro_rata", "reduced_min_years",
            "min_share_floor", "care_share"]


def disability_rows(d, units, base_year, sid):
    """Rule values of the disability block by year (empty when the block is off). Money is never written here:
    the minimum is a share of the contribution floor and the care supplement a share of the last wage, both
    taken by the engine from the values of the year."""
    if not d.get("enabled"):
        return []
    what = f"{sid}.disability"
    if d.get("base", "accrued_pension") != "accrued_pension":
        raise CompileError(f"{what}.base: only accrued_pension (the old-age formula, no age reduction) is in the engine for now")
    if d.get("at_normal_age", "keep") != "keep":
        raise CompileError(f"{what}.at_normal_age: a disability pension is kept for life (user decision of 19 Nov 2026)")
    c = d.get("condition") or {}
    ms = c.get("min_service") or {}
    if "share_of_years_since_age" in ms:
        req_share, req_age, req_years = f(ms["share_of_years_since_age"]["share"]), ms["share_of_years_since_age"]["age"], 0
    else:
        req_share, req_age, req_years = 0, 0, years_of(ms.get("fixed")) or 0
    ba = c.get("below_age") or {}
    rc = c.get("recent_contributions") or {}
    wv = c.get("recent_waived_with_service")
    deg = d.get("degrees") or {}
    part = deg.get("partial") or {}
    nm = d.get("when_condition_not_met") or {"method": "none"}
    mn = d.get("minimum")
    if mn is not None and mn.get("of") != "contribution_floor":
        raise CompileError(f"{what}.minimum.of: only contribution_floor is in the engine for now")
    if f(at((deg.get("full") or {}).get("share", 1), base_year)) != 1:
        raise CompileError(f"{what}.degrees.full.share: the full degree is the whole pension (1)")
    ys = sheet_years(units, {base_year}, step_years(wv) if wv is not None else set())
    rows = []
    for y in range(base_year, max(ys) + 1):
        rows.append({
            "year": y, "req_share": req_share, "req_from_age": req_age, "req_years": req_years,
            "young_age": ba.get("age", 0), "young_years": years_of(ba.get("min_service")) or 0,
            "recent_years": years_of(rc.get("min_service")) or 0, "recent_window": rc.get("within_years", 0),
            "waiver_male": years_of(at(_sex(wv, "male"), y)) if wv is not None else "",
            "waiver_female": years_of(at(_sex(wv, "female"), y)) if wv is not None else "",
            "partial_share": f(part.get("share", 0)), "partial_needs_condition": int(part.get("requires_condition", True)),
            "reduced_pro_rata": int(nm["method"] == "pro_rata_service"),
            "reduced_min_years": years_of(nm.get("min_service")) or 0,
            # net amounts (AN23): the share applies to the gross amount less the social contributions
            "min_share_floor": f(mn["share"]) * (1 - f(mn.get("net_of_contributions", 0))) if mn else "",
            "care_share": f((d.get("care_supplement") or {}).get("share_of_last_wage", 0)) * (1 - f((d.get("care_supplement") or {}).get("net_of_contributions", 0))),
        })
    return rows


def fractional_ages(db):
    """True if a normal age or the age of an early route is not a whole number in some year: the engine then
    gives each member a birth date within the year (age_frac) and compares age + age_frac with the ages."""
    el = db["eligibility"]
    na = el["normal_age"]
    routes = early_route_list(el, db.get("adjustments") or {}, db["id"])
    ys = step_years(_sex(na, "male")) | step_years(_sex(na, "female")) | route_years(routes, na) | {0}
    for y in ys:
        vals = [f(at(_sex(na, w), y)) for w in ("male", "female")]
        for r in routes:
            vals += list(route_values(r, na, y, "route")[:2])
        if any(float(v) != int(v) for v in vals):
            return True
    return False


def max_eligibility_age(ret, mand, base_year):
    """Oldest age at which a pension can still be claimed (C3, user decision of 18 Nov 2026: the same value as
    the rules' mandatory age, derived from it). The scenario key retirement.max_eligibility_age is accepted only
    when it equals the mandatory age, or when the rules give no mandatory age (then default 75)."""
    given = ret.get("max_eligibility_age")
    if mand is None:
        return given if given is not None else 75
    m = f(at(mand, base_year))
    if given is not None and float(given) != float(m):
        raise CompileError(f"retirement.max_eligibility_age ({given}) differs from eligibility.mandatory_age ({m}); "
                           "it is derived from the mandatory age: remove it from the scenario")
    return m


# ------------------------------------------------------------------ settings
def settings(spec, sc, db, dc, root, legacy_dir):
    run, data, mac, lm, ret, wg = sc["run"], sc["data"], sc["macro"], sc["labour_market"], sc["retirement"], sc["wages"]
    o = run.get("outputs") or {}
    sb, jc, ch = sc.get("survivor_behaviour") or {}, sc.get("job_categories") or {}, sc.get("charts") or {}
    spd = sb.get("pensioner_deaths") or {}
    sod = sb.get("older_deaths") or {}
    indir = (root / data["input_folder"]).resolve()
    outdir = (root / o.get("folder", "build/runs")).resolve()
    stem = lambda p: p[:-5] if p and p.endswith(".ster") else (p or "")
    rw, el, ix = db["reference_wage"], db["eligibility"], db["indexation"]
    if rw["method"] not in REFWAGE_TYPE:
        raise CompileError(f"{db['id']}.reference_wage.method: '{rw['method']}' has no engine module yet")
    rtype = REFWAGE_TYPE[rw["method"]]
    ysteps = steps(rw.get("years", 1), "reference_wage.years")
    if rtype != 4 and len(ysteps) > 1:
        raise CompileError(f"{db['id']}.reference_wage.years: only the final_average method can change its number of years over time in the engine")
    n_last = ysteps[-1][1]
    links = spec.get("links") or []
    for l in links:
        if l["type"] not in ("option_right", "second_tier"):
            raise CompileError(f"links: '{l['type']}' has no engine module yet")
    option = any(l["type"] == "option_right" for l in links)
    if option and dc is None:
        raise CompileError("links: an option right needs a funded DC scheme")
    # Second pillar paid together with the first [Marola, 6 Dec 2026]. Everybody is in the first pillar (the DB
    # scheme: pension class 1); the members of the funded scheme (its membership block; everybody when it has none)
    # also contribute to an account and receive its pension on top. Settings are written only when the link exists.
    if (db.get("contribution_base") or {}).get("above") is not None:
        raise CompileError(f"{db['id']}.contribution_base.above: for a funded scheme only (the DB scheme's base goes from its floor to its ceiling)")
    tier2 = [l for l in links if l["type"] == "second_tier"]
    if len(tier2) > 1:
        raise CompileError("links: one second_tier link at most")
    tier2 = tier2[0] if tier2 else None
    tier2_set = []
    dc_above = ((dc or {}).get("contribution_base") or {}).get("above")
    if tier2:
        if dc is None:
            raise CompileError("links: second_tier needs a funded DC scheme")
        if option:
            raise CompileError("links: option_right and second_tier cannot be combined yet")
        if tier2["first"] != db["id"] or tier2["second"] != dc["id"]:
            raise CompileError(f"links: second_tier takes first: {db['id']} (the DB scheme) and second: {dc['id']} (the funded scheme)")
        factor = f(tier2.get("db_accrual_factor", 1))
        if tier2["split"] == "by_wage_band":
            if dc_above is None:
                raise CompileError(f"links: split by_wage_band needs {dc['id']}.contribution_base.above (the wage level where the second pillar starts)")
            if factor != 1:
                raise CompileError("links: db_accrual_factor is for split by_rate (with by_wage_band the first pillar's ceiling already limits its pension)")
        elif dc_above is not None:
            raise CompileError(f"links: split by_rate does not take {dc['id']}.contribution_base.above")
        if dc.get("minimum_pension"):
            raise CompileError(f"{dc['id']}.minimum_pension: a second pillar has no minimum of its own; the first pillar's minimum applies (links: minimum_on)")
        m = dc.get("membership") or {}
        rule_keys = [k for k in m if k in ("first_contribution_from", "birth_from")]
        if len(m) != len(rule_keys) or len(rule_keys) > 1:
            raise CompileError(f"{dc['id']}.membership: a second pillar takes first_contribution_from or birth_from (one of them), or no membership block (everybody)")
        member_rule = {"first_contribution_from": 1, "birth_from": 2}[rule_keys[0]] if rule_keys else 0
        tier2_set = [("tier2_on", 1, "num"), ("tier2_split", {"by_wage_band": 1, "by_rate": 2}[tier2["split"]], "num"),
                     ("tier2_factor", factor, "num"), ("tier2_carve_out", int(tier2["contributions"] == "carve_out"), "num"),
                     ("tier2_min_on_total", int(tier2["minimum_on"] == "total"), "num"),
                     ("tier2_member_rule", member_rule, "num"), ("tier2_member_year", m[rule_keys[0]] if rule_keys else 0, "num")]
    if dc_above == "first_tier_ceiling":
        if not tier2 or tier2["split"] != "by_wage_band":
            raise CompileError(f"{dc['id']}.contribution_base.above: first_tier_ceiling needs links second_tier with split by_wage_band")
        if (db.get("contribution_base") or {}).get("ceiling") is None:
            raise CompileError(f"{dc['id']}.contribution_base.above: first_tier_ceiling needs a ceiling in {db['id']}.contribution_base")
        tier2_set.append(("dc_base_above_on", 2, "num"))       # 2 = the ceiling of the first pillar of the year
    elif dc_above is not None:
        tier2_set.append(("dc_base_above_on", 1, "num"))       # 1 = the amount of the table (covered_wage_above)
    # funded_dc.payout.below_minimum [Marola, 6 Dec 2026]: lump_sum = a pension from the account below the minimum
    # pension (x below_minimum_multiple) is not paid; the account is paid in one sum. top_up (default) = as before.
    if dc is not None:
        po_ = dc["funded_dc"]["payout"]
        if po_.get("below_minimum", "top_up") == "lump_sum":
            if po_["type"] != "annuity":
                raise CompileError(f"{dc['id']}.funded_dc.payout.below_minimum: lump_sum is for an annuity payout")
            if not ((db if tier2 else dc).get("minimum_pension")):
                raise CompileError(f"{dc['id']}.funded_dc.payout.below_minimum: lump_sum needs a minimum pension to compare with "
                                   f"({'the first pillar' if tier2 else 'the scheme'} has none)")
            tier2_set += [("dc_below_min", 2, "num"), ("dc_below_min_mult", f(po_.get("below_minimum_multiple", 1)), "num")]
        elif "below_minimum_multiple" in po_:
            raise CompileError(f"{dc['id']}.funded_dc.payout.below_minimum_multiple is read only with below_minimum: lump_sum")
    dc_start = 9999
    if dc is not None and not tier2:
        m = dc.get("membership") or {}
        if "first_contribution_from" not in m:
            raise CompileError(f"{dc['id']}.membership.first_contribution_from is required when a DB and a DC scheme coexist")
        dc_start = m["first_contribution_from"]
    # ---- rule choices of the spec that the engine reads as switches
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
        # No funded scheme: the DC stages are skipped; these switches are never read
        g_dc = dict(covered=0, minpen=0, supp=0, maxpen=0, tiers=0, topup=1, payout=1, guar=1, stock=0)
        for blk, what in ((db.get("minimum_pension"), f"{dbid}.minimum_pension"),):
            if (blk or {}).get("paid_when", "every_year") != "every_year" or (blk or {}).get("stock_paid_by_government"):
                raise CompileError(f"{what}: paid_when and stock_paid_by_government are for funded schemes only")
    else:
        cmp_, cmx = dc.get("minimum_pension"), dc.get("maximum_pension")
        if (dc.get("contribution_base") or {}).get("ceiling_after_last_step") is not None:
            raise CompileError(f"{dcid}.contribution_base.ceiling_after_last_step: the engine reads it for the DB scheme only for now")
        if (cmp_ or {}).get("applied", "last") != "last":
            raise CompileError(f"{dcid}.minimum_pension.applied: a funded scheme has no early-retirement reduction")
        g_dc = dict(
            covered=grow(dc.get("contribution_base"), "after_last_step", "fixed", f"{dcid}.contribution_base", funded=True),
            minpen=grow(cmp_, "after_last_step", "wages", f"{dcid}.minimum_pension", funded=True),
            supp=grow(cmp_, "supplements_after_last_step", "fixed", f"{dcid}.minimum_pension", funded=True),
            maxpen=grow(cmx, "after_last_step", "fixed", f"{dcid}.maximum_pension", funded=True),
            tiers=grow(dc.get("contributions"), "tiers_after_last_step", "wages", f"{dcid}.contributions", funded=True),
            topup=int((cmp_ or {}).get("top_up_paid_by", "government") == "government"),
            payout={"annuity": 1, "lump_sum": 3}[dc["funded_dc"]["payout"]["type"]],
            guar={"every_year": 1, "account_exhausted": 2}[(cmp_ or {}).get("paid_when", "every_year")],
            stock=int(bool((cmp_ or {}).get("stock_paid_by_government", False))))
        if (db.get("minimum_pension") or {}).get("paid_when", "every_year") != "every_year" or (db.get("minimum_pension") or {}).get("stock_paid_by_government"):
            raise CompileError(f"{dbid}.minimum_pension: paid_when and stock_paid_by_government are for funded schemes only")
    switches = [
        ("has_dc", int(dc is not None), "num"),
        ("grow_db_covered", grow(db.get("contribution_base"), "after_last_step", "fixed", f"{dbid}.contribution_base"), "num"),
        ("grow_db_covered_max", ceiling_grow(db.get("contribution_base"), f"{dbid}.contribution_base"), "num"),
        ("db_covered_max_year", covered_last_year(db.get("contribution_base"), Units(spec, run["base_year"]), run["base_year"]), "num"),
        ("db_minpen_before_early", int((dmp or {}).get("applied", "last") == "before_early_reduction"), "num"),
        ("grow_db_minpen", grow(dmp, "after_last_step", "minimum_pension_index", f"{dbid}.minimum_pension"), "num"),
        ("grow_db_minpen_supp", grow(dmp, "supplements_after_last_step", "fixed", f"{dbid}.minimum_pension"), "num"),
        ("grow_db_maxpen", grow(dmx, "after_last_step", "fixed", f"{dbid}.maximum_pension"), "num"),
        ("grow_db_bands", grow(db["accrual"], "bands_after_last_step", "wages", f"{dbid}.accrual"), "num"),
        ("grow_dc_covered", g_dc["covered"], "num"), ("grow_dc_minpen", g_dc["minpen"], "num"),
        ("grow_dc_minpen_supp", g_dc["supp"], "num"), ("grow_dc_maxpen", g_dc["maxpen"], "num"),
        ("grow_dc_tiers", g_dc["tiers"], "num"),
        ("grow_db_flat", grow(db["accrual"].get("flat_component"), "after_last_step", "fixed", f"{dbid}.accrual.flat_component"), "num"),
        ("db_flat_on", int(bool(db["accrual"].get("flat_component"))), "num"),
        ("db_fractional_ages", int(fractional_ages(db)), "num"),
        ("db_late_method", {"none": 0, "linear": 1}[late["method"]], "num"),
        ("db_late_increment", f(inc[0][1]) or 0, "num"),
        ("db_late_max_years", late.get("max_years", "."), "num"),
        ("surv_start_pensioner", int(st.get("after_pensioner_death", "year_after_death") == "year_after_death"), "num"),
        ("surv_start_active", int(st.get("after_active_member_death", "year_of_death") == "year_after_death"), "num"),
        ("surv_active_min_service", int(sv.get("active_member_condition", "scheme_min_service") != "none"), "num"),
        ("surv_track_idle", int(isinstance(sv.get("active_member_condition"), dict) and "insured_within" in sv["active_member_condition"]), "num"),
        ("db_topup_gov", int((dmp or {}).get("top_up_paid_by", "government") == "government"), "num"),
        ("dc_topup_gov", g_dc["topup"], "num"),
        ("dc_payout", g_dc["payout"], "num"),
        ("dc_guar_mode", g_dc["guar"], "num"), ("dc_guar_stock", g_dc["stock"], "num"),
    ]
    # Conservation of rights for the DB old-age pension [Marola, 7 Dec 2026] (eligibility.insured_condition; off when
    # absent): the right lasts while the member contributes, or stopped no longer ago than share_of_service of the service
    # (at least min_months); kept for good once age and service are met while insured (kept_if_met_while_insured); after a
    # long absence the earlier service counts again only after the new service of restored_after_return
    # (engine/blocks/insured_condition_db.do)
    ic = el.get("insured_condition")
    ic_keep = (ic or {}).get("insured_within") or {}
    ic_rest = [(years_of(r["inactive_over"]), years_of(r["new_service"]) * 12) for r in ((ic or {}).get("restored_after_return") or [])]
    if len(ic_rest) > 2:
        raise CompileError(f"{dbid}.eligibility.insured_condition.restored_after_return: two steps at most")
    ic_rest += [(None, None), (None, None)]
    if ic_rest[1][0] is not None and ic_rest[1][0] <= ic_rest[0][0]:
        raise CompileError(f"{dbid}.eligibility.insured_condition.restored_after_return: steps must be in increasing order of absence")
    dot = lambda v: "." if v is None else v
    switches += [
        ("db_ic_on", int(ic is not None), "num"),
        ("db_ic_share", dot(ic_keep.get("share_of_service")), "num"),
        ("db_ic_min_months", dot(ic_keep.get("min_months")), "num"),
        ("db_ic_keep_met", int(bool((ic or {}).get("kept_if_met_while_insured", False))), "num"),
        ("db_ic_restore_y1", dot(ic_rest[0][0]), "num"), ("db_ic_restore_m1", dot(ic_rest[0][1]), "num"),
        ("db_ic_restore_y2", dot(ic_rest[1][0]), "num"), ("db_ic_restore_m2", dot(ic_rest[1][1]), "num"),
    ]
    # growth rules given as coefficients are strings ("c:..."), read by prost_grow as text
    switches = [(k, v, "str" if k.startswith("grow_") and isinstance(v, str) else t) for k, v, t in switches]
    # ---- second reference wage (survivors stage 2b): average of the last N weeks with contributions, revalued.
    # On only when a survivors block that is switched on bases the pension of a death in service on it.
    rw2 = None
    for s in (db, dc):
        sv_s = (s or {}).get("survivors") or {}
        fam = (sv_s.get("base") or {}).get("for_active_member")
        if sv_s.get("enabled") and isinstance(fam, dict) and "share_of_reference_wage" in fam:
            if s is db:
                raise CompileError(f"{dbid}.survivors.base.for_active_member: share_of_reference_wage is built for funded "
                                   "DC schemes (survivors stage 2); a DB scheme takes accrued_pension")
            rw2 = fam["share_of_reference_wage"]
    # ---- survivors of DC members (stages 2c-2d): base rate, floor, account above the capital sum, premium, heirs
    sv_dc = (dc.get("survivors") or {}) if dc else {}
    dc_surv_on = bool(sv_dc.get("enabled"))
    if dc_surv_on:
        if not (db.get("survivors") or {}).get("enabled"):
            raise CompileError(f"{dcid}.survivors: the engine needs the survivors block of {dbid} on as well (shared conservation of rights)")
        if (sv_dc.get("starts") or {}) != (db["survivors"].get("starts") or {}):
            raise CompileError(f"{dcid}.survivors.starts: must equal that of {dbid} (the survivor records of a year's deaths "
                               "join the pension stock together)")
        cdb = db["survivors"].get("active_member_condition") or {}
        cdc = sv_dc.get("active_member_condition") or {}
        for k in ("insured_within", "restored_after_return"):
            if (cdb.get(k) if isinstance(cdb, dict) else None) != (cdc.get(k) if isinstance(cdc, dict) else None):
                raise CompileError(f"{dcid}.survivors.active_member_condition.{k}: must equal that of {dbid} (one record of "
                                   "months since the last contribution serves both schemes)")
    fdc = sv_dc.get("financing") or {}
    fam_dc = ((sv_dc.get("base") or {}).get("for_active_member") or {}) if dc_surv_on else {}
    switches += [
        ("dc_survivor_mode", 2 if dc_surv_on else 0, "num"),
        ("dc_surv_rate", f(fam_dc["share_of_reference_wage"]["rate"]) if dc_surv_on else ".", "num"),
        ("dc_surv_floor", int(fam_dc.get("minimum", "none") == "scheme_minimum_pension") if dc_surv_on else 0, "num"),
        ("dc_surv_excess", {"raise_pensions": 1, "lump_sum": 2}[sv_dc.get("excess_of_account", "raise_pensions")] if dc_surv_on else 1, "num"),
        ("dc_surv_premium", f(at(fdc.get("premium_rate", 0), run["base_year"])) if dc_surv_on else 0, "num"),
        ("dc_surv_heirs", int(bool(fdc.get("heirs_get_account_when_no_pension", False))) if dc_surv_on else 0, "num"),
        # Stage 3: survivor cover of DC pensioners, bought with the annuity
        ("dc_surv_pen_cover", int(dc_surv_on and sv_dc.get("pensioner_cover") == "bought_with_annuity"), "num"),
    ]
    switches += [
        ("rw2_on", int(rw2 is not None), "num"),
        ("rw2_months", round(f(rw2["weeks"]) / 52 * 12, 6) if rw2 else ".", "num"),
        ("rw2_reval", {"none": 0, "prices": 1, "wages": 2}[rw2.get("revaluation", "prices")] if rw2 else 0, "num"),
    ]
    # ---- disability (DB scheme): rules in db_disability.csv, behaviour from the scenario
    dis_on = bool((db.get("disability") or {}).get("enabled"))
    dbh = sc.get("disability_behaviour") or {}
    if dis_on and not dbh.get("incidence_file"):
        raise CompileError(f"{dbid}.disability is on: the scenario needs disability_behaviour.incidence_file")
    mm = dbh.get("mortality_multiplier", 1)
    switches += [
        ("dis_on", int(dis_on), "num"),
        ("dis_incidence_data", dbh.get("incidence_file", "") if dis_on else "", "str"),
        ("dis_mort_mult", mm if not isinstance(mm, dict) else ".", "num"),
        ("dis_mort_data", mm.get("file", "") if isinstance(mm, dict) else "", "str"),
    ]
    behaviour = {"when_eligible": 1, "model": 2, "rate_table": 3}[ret["behaviour"]]
    mar = dict(ret.get("model_age_range") or {"min": 60, "max": 65})
    mar.setdefault("max", NO_AGE_CAP)   # no max: the model is used at every age (user, 19 Nov 2026)
    anchor = ret.get("anchor") or {"enabled": False}
    surv = (db.get("survivors") or {}).get("enabled", False)
    cats = bool(el.get("categories")) and jc.get("enabled", True)
    mand = el.get("mandatory_age")
    fin_dc = (sc.get("finance") or {}).get(dc["id"], {}) if dc else {}
    wa = data.get("working_age") or {"min": 15, "max": 64}
    S = [  # key, value, type
        ("seed", run["seed"], "num"),
        ("simname", sc["name"], "str"), ("country", sc["country"], "str"),
        ("indir", str(indir), "str"), ("outdir", str(outdir), "str"),
        ("baseyear_data", data["affiliates"], "str"), ("pensioners_data", data["pensioners"], "str"),
        ("affiliation_data", data["affiliation_rates"], "str"), ("population_data", data["population"], "str"),
        ("mortality_data", data["mortality"], "str"), ("life_expect_data", data["life_expectancy"], "str"),
        ("lm_assumptions", lm.get("assumptions_file", ""), "str"), ("macro_data", mac["macro_file"], "str"), ("gdp_shares", int(mac.get("gdp_shares", True)), "num"),
        ("job_entry_model", stem(lm.get("job_entry_model")), "str"), ("job_exit_model", stem(lm.get("job_exit_model")), "str"),
        ("pension_pull", int(lm.get("pension_pull", False)), "num"),
        ("entry_factor_data", lm.get("entry_hazard_factors") or "", "str"),
        # H1 (19 Nov 2026): the employment target ramps from the base-year rate (or a given rate) over N years
        ("lm_ramp_years", (lm.get("target_ramp") or {}).get("years", 0), "num"),
        ("lm_ramp_from", (lambda v: "." if v in (None, "base_year") else v)((lm.get("target_ramp") or {}).get("from", "base_year")), "num"),
        # [Marola, 8 Dec 2026] labour_market.target_hold_base_rate: the employment target is the base-year rate in every
        # year (no ramp, the assumptions file's rate is not used); labour_market.entry_within_population: new affiliates
        # of a cell of age x sex enter only up to the population not yet affiliated; labour_market.first_year_start_state:
        # "reference_month" = in the first projection year a person starts the year employed if he contributed in the
        # reference month of the base year (base-file variable contr_ref), instead of with probability months / 12
        ("lm_hold_base", int(bool(lm.get("target_hold_base_rate", False))), "num"),
        ("entry_cap", int(bool(lm.get("entry_within_population", False))), "num"),
        ("lm_start_ref", int(lm.get("first_year_start_state", "months") == "reference_month"), "num"),
        ("lifecycle_model", stem(wg.get("lifecycle_model")), "str"), ("retirement_model", stem(ret.get("model")), "str"),
        # Wage growth (docs/wage_decile_plan.md): 1 = life-cycle regression by system-wide decile (old rule);
        # 2 = one decile within sex and age for life, wage x (1 + aggregate growth) x step(sex, age, decile)
        ("wage_growth_method", {"lifecycle_model": 1, "lifetime_decile_steps": 2}[wg.get("growth_method", "lifecycle_model")], "num"),
        ("wage_step_data", wg.get("step_table") or "", "str"),
        ("baseyear", run["base_year"], "num"), ("horizon", run["horizon"], "num"),
        ("samplesize", run.get("sample_percent", 100), "num"),
        ("extended_output", int(o.get("person_year_file", False)), "num"), ("histograms", int(o.get("histograms", False)), "num"),
        ("working_age_min", wa["min"], "num"), ("working_age_max", wa["max"], "num"),
        ("cap_base_refwage", int(bool(data.get("cap_base_reference_wage", False))), "num"),
        # [Marola, 7 Dec 2026] data.pensioners_in_affiliate_file: share of the old-age DB pensioners still in the affiliate
        # file (0 = off; engine/setup/pensioners_in_affiliates.do)
        ("pia_share", (data.get("pensioners_in_affiliate_file") or {}).get("share", 0), "num"),
        # [Marola, 8 Dec 2026] data.pensioners_in_affiliate_file.max_eligible_file: cap on the eligible DB members by base-year age
        ("pia_max_file", (data.get("pensioners_in_affiliate_file") or {}).get("max_eligible_file", ""), "str"),
        # [Marola, 8 Dec 2026] data.pensioners_in_affiliate_file.max_eligible_by: age (default) = cap of each cell;
        # sex_total = cap on the total of each sex over the cells of the file
        ("pia_max_by", (data.get("pensioners_in_affiliate_file") or {}).get("max_eligible_by", "age"), "str"),
        # [Marola, 8 Dec 2026] data.no_hope_backlog: remove = take out the members who could no longer get a pension
        # before the first projection year (setup/no_hope_backlog.do); keep (default) = nothing
        ("nohope_backlog", int(data.get("no_hope_backlog", "keep") == "remove"), "num"),
        ("wage_by_months", int(bool(run.get("wage_average_over_months", False))), "num"),
        ("mortality_timing",int(bool(run.get("mortality_at_start_of_year", False))), "num"),
        ("closed_group", int(bool(lm.get("closed_group", False))), "num"),
        ("lm_group_file", lm.get("targets_by_group") or "", "str"),
        # [Marola, 8 Dec 2026] labour_market.contributors_over_population: the employment target of each group of sex and
        # age is its contributors over the population, held at the share of the first projection year
        # (engine/blocks/coverage_targets.do). yearly_change: assumed change of the share a year (all, or male and female)
        ("lm_cov_on", int(bool(lm.get("contributors_over_population"))), "num"),
        ("lm_cov_by_sex", int(bool((lm.get("contributors_over_population") or {}).get("by_sex", True))), "num"),
        ("lm_cov_ages", " ".join(str(a) for a in sorted((lm.get("contributors_over_population") or {}).get("age_groups") or [])), "str"),
        ("lm_cov_growth_1", (lambda c: c.get("male", c.get("all", 0)))((lm.get("contributors_over_population") or {}).get("yearly_change") or {}), "num"),
        ("lm_cov_growth_2", (lambda c: c.get("female", c.get("all", 0)))((lm.get("contributors_over_population") or {}).get("yearly_change") or {}), "num"),
        ("lm_cov_growth_until", (lambda c: c.get("until", "."))((lm.get("contributors_over_population") or {}).get("yearly_change") or {}), "num"),
        ("rerank_entrants",int(bool(wg.get("rerank_entrants", False))), "num"),
        ("never_claim_share","" if ret.get("never_claim_share") is None else str(ret["never_claim_share"]), "str"),
        ("never_claim_share_base", "" if ret.get("never_claim_share_base") is None else str(ret["never_claim_share_base"]), "str"),
        ("wage_adjustment", run.get("base_wage_factor", 1), "num"),
        ("max_eligibility_age", max_eligibility_age(ret, mand, run["base_year"]), "num"),
        ("too_old_to_retire", f(at(mand, run["base_year"])) if mand is not None else 150, "num"),
        ("max_reliable_age", wg.get("max_reliable_age", 60), "num"), ("wage_stats_max_age_grp", wg.get("pool_ages_from", 65), "num"),
        ("entrant_wage_data", wg.get("entrant_wages_file") or "", "str"),
        ("labor_market_mode", {"open": 1, "closed_workforce": 2}[lm["mode"]], "num"), ("workforce_data", lm.get("workforce_file", ""), "str"),
        ("retirement_rule", behaviour, "num"), ("retmodel_min_age", mar["min"], "num"), ("retmodel_max_age", mar["max"], "num"),
        ("retirement_rates_data", ret.get("rate_table", ""), "str"),
        ("retirement_anchor", int(anchor.get("enabled", False)), "num"), ("retirement_share", anchor.get("share_of_eligible", 0.125), "num"),
        ("job_cat_mode", int(cats), "num"), ("job_cat_data", jc.get("shares_file", ""), "str"),
        ("index_in_start_year", int(ix.get("first_indexation", "year_after_award") == "year_of_award"), "num"),
        ("dc_option_right", int(option), "num"), ("dc_return_is_real", int(fin_dc.get("return_is_real", True)), "num"),
        ("dc_year_start", dc_start, "num"),
        ("dc_early_minpen_mult", f(at((dc or {}).get("eligibility", {}).get("min_annuity_multiple_of_minimum", 0), run["base_year"])), "num"),
        ("dc_early_minpen_ref_age", "" if (dc or {}).get("eligibility", {}).get("min_annuity_reference_age") is None
            else str((dc or {}).get("eligibility", {}).get("min_annuity_reference_age")), "str"),
        ("db_ref_wage_n", n_last, "num"), ("db_ref_wage_m", at(rw.get("window", 100), run["base_year"]), "num"),
        ("db_ref_wage_type", rtype, "num"), ("db_ref_wage_max_n", rw.get("max_years_kept", max(v for _, v in ysteps)), "num"),
        ("db_survivor_mode", 2 if surv else 0, "num"), ("db_survivor_data", sb.get("estimates_file", ""), "str"),
        ("db_surv_claim_rate_user", sb.get("claim_rate") if sb.get("claim_rate") is not None else ".", "num"),
        ("db_surv_multi_share_user", sb.get("multi_survivor_share") if sb.get("multi_survivor_share") is not None else ".", "num"),
        ("db_surv_multi_n", sb.get("records_per_family", 1), "num"), ("db_surv_children", sb.get("children_per_family", 2), "num"),
        ("db_surv_spouse_gap", sb.get("spouse_age_gap", 5), "num"), ("db_surv_student_share", sb.get("student_share", 0), "num"),
        ("db_surv_orphan_share", sb.get("orphan_only_share", 0), "num"), ("db_surv_parent_rate", sb.get("parents_only_rate", 0), "num"),
        ("db_surv_parents", sb.get("parents_per_family", 1), "num"), ("db_surv_parent_gap", sb.get("parent_age_gap", 25), "num"),
        ("db_survp_claim_rate", spd.get("claim_rate", "."), "num"), ("db_survp_multi_share", spd.get("multi_survivor_share", "."), "num"),
        ("db_survp_orphan_share", spd.get("orphan_only_share", "."), "num"), ("db_survp_parent_rate", spd.get("parents_only_rate", "."), "num"),
        ("db_survo_from_age", sod.get("from_age", "."), "num"), ("db_survo_claim_rate", sod.get("claim_rate", "."), "num"),
        ("db_survo_multi_share", sod.get("multi_survivor_share", "."), "num"), ("db_survo_orphan_share", sod.get("orphan_only_share", "."), "num"),
        ("db_survo_parent_rate", sod.get("parents_only_rate", "."), "num"),
        # [Marola, 8 Dec 2026] survivor_behaviour.dc_in_service_factor: factor on the claim of DC deaths in service (default 1)
        ("dcs_surv_factor", sb.get("dc_in_service_factor", 1), "num"),
        ("retire_no_hope", int(ret.get("leave_if_no_hope_of_pension", False)), "num"),
        # [Marola, 8 Dec 2026] retirement.claim_without_service (sim/retirement.do): off when absent; cws_mode 1 = rates
        # file, 2 = counts file calibrated in the first projection year; cws_who 1 = members with no contribution in the year
        ("cws_on", int(bool(ret.get("claim_without_service"))), "num"),
        ("cws_data", (ret.get("claim_without_service") or {}).get("rates_file") or (ret.get("claim_without_service") or {}).get("counts_file") or "", "str"),
        ("cws_mode", 2 if (ret.get("claim_without_service") or {}).get("counts_file") else 1, "num"),
        ("cws_who", int((ret.get("claim_without_service") or {}).get("who", "not_contributing") == "not_contributing"), "num"),
        # [Marola, 8 Dec 2026] retirement.claim_without_service.after_oldest_age: exit (default) = leave with the balance
        # at the oldest age; keep = stay affiliated, out of the labour market, and claim at the rate of the last age
        ("cws_keep", int((ret.get("claim_without_service") or {}).get("after_oldest_age", "exit") == "keep"), "num"),
        # [Marola, 8 Dec 2026] claim_without_service.unclaimed_from_age and unclaimed_balance_to (blocks/unclaimed_accounts.do):
        # members not eligible for a pension who reach that age without contributing leave; their balance goes to the
        # member (default) or to a fund. Off when the age is absent
        ("cws_unclaimed_age", (ret.get("claim_without_service") or {}).get("unclaimed_from_age", "."), "num"),
        ("cws_unclaimed_to", (ret.get("claim_without_service") or {}).get("unclaimed_balance_to", "member"), "str"),
        # [Marola, 8 Dec 2026] rules <db>.account_at_award: share of a DB member's account paid to him at the DB award,
        # the rest to the government (blocks/db_account_at_award.do); off when absent
        ("db_acct_award_on", int(bool(db.get("account_at_award"))), "num"),
        ("db_acct_member_share", (db.get("account_at_award") or {}).get("paid_to_member_share", "."), "num"),
        ("retire_if_inactive", int(ret.get("claim_when_not_contributing", False)), "num"),
        ("drop_zero_pensions", int(not o.get("keep_zero_pensions", False)), "num"),
        ("output_charts", int(o.get("charts", False)), "num"),
        # [Marola, 6 Dec 2026] intermediate tables of engine/report/diagnostics.do (default off)
        ("diagnostics", int(bool(o.get("diagnostics", False))), "num"),
        # [Marola, 8 Dec 2026] outputs.diagnostics_coverage_tolerance: the Diag-0 coverage check fails above 1 + this (default 0)
        ("diag_cov_tol", o.get("diagnostics_coverage_tolerance", 0), "num"),
        ("charts_dir", str(outdir / "Charts"), "str"), ("chart_script", str(legacy_dir / "1b - PROSTv2 - Output charts.do"), "str"),
        ("chart_label_db", (ch.get("scheme_labels") or {}).get(db["id"], db["label"]), "str"),
        ("chart_label_dc", (ch.get("scheme_labels") or {}).get(dc["id"], dc["label"]) if dc else "DC system", "str"),
        ("chart_years", " ".join(map(str, ch.get("years", []))), "str"),
        ("chart_currency", ch.get("currency_label", spec["currency"]), "str"),
    ]
    return S + switches + female_wage_steps(wg.get("female_wage_path"), run) + tier2_set


def female_wage_steps(path, run):
    """wages.female_wage_path: [{year, value}] = women's wages relative to men's as a multiple of the base-year gap
    (1 in the base year), straight lines between the points, constant after the last. Settings fem_step_<year> = the
    change of the year (only where it is not 1)."""
    if not path:
        return []
    pts = sorted([(run["base_year"], 1.0)] + [(int(p["year"]), float(f(p["value"]))) for p in path if int(p["year"]) > run["base_year"]])

    def val(y):
        if y >= pts[-1][0]:
            return pts[-1][1]
        for (y0, v0), (y1, v1) in zip(pts, pts[1:]):
            if y0 <= y <= y1:
                return v0 + (v1 - v0) * (y - y0) / (y1 - y0)
        return 1.0

    out = []
    for y in range(run["base_year"] + 1, run["base_year"] + run["horizon"] + 1):
        step = val(y) / val(y - 1)
        if abs(step - 1) > 1e-12:
            out.append((f"fem_step_{y}", repr(step), "num"))
    return out


def basic_tables(s, units):
    """Non-contributory pension (scheme type basic) [Marola, 6 Dec 2026]: one amount for the people of the age, with
    the switch basic.paid_to (everyone, no_pension, pension_below). Table nc_pension.csv (amount and threshold by year)
    and the settings nc_*; written only when the rules have a basic scheme. Engine: blocks/non_contributory.do."""
    sid, b, el = s["id"], s["basic"], s["eligibility"]
    if b["basis"] != "universal":
        raise CompileError(f"{sid}.basic.basis: '{b['basis']}' has no engine module yet (universal does)")
    for k in ("full_after", "pro_rata"):
        if k in b:
            raise CompileError(f"{sid}.basic.{k}: not read for basis universal")
    for k in ("contribution_base", "contributions", "reference_wage", "accrual", "funded_dc", "minimum_pension", "maximum_pension",
              "adjustments", "survivors", "disability", "lump_sum", "membership", "indexation"):
        if k in s:
            raise CompileError(f"{sid}.{k}: a basic (non-contributory) scheme does not take this block; the amount grows with basic.after_last_step")
    if b.get("coverage", "population") != "population":
        raise CompileError(f"{sid}.basic.coverage: 'members' is not in the engine yet (population is)")
    pt = b.get("paid_to", "everyone")
    thr = pt["pension_below"] if isinstance(pt, dict) else None
    code = 3 if thr is not None else {"everyone": 1, "no_pension": 2}[pt]

    def one_age(x, which):
        x = x[which] if isinstance(x, dict) and "male" in x else x
        st = steps(x, f"{sid}.eligibility.normal_age")
        if len(st) != 1:
            raise CompileError(f"{sid}.eligibility.normal_age: a basic scheme takes one age (not a dated list) for now")
        return f(st[0][1])

    rows = []
    for y in sheet_years(units, units.money_years(b["amount"], f"{sid}.basic.amount"),
                         units.money_years(thr, f"{sid}.basic.paid_to.pension_below") if thr is not None else set()):
        a, u = money(at(b["amount"], y))
        ta, tu = money(at(thr, y)) if thr is not None else (None, units.currency)
        rows.append({"year": y, "nc_amount": a, "nc_amount_unit": u, "nc_threshold": ta, "nc_threshold_unit": tu})
    g = grow(b, "after_last_step", "prices", f"{sid}.basic")
    S = [("nc_on", 1, "num"), ("nc_paid_to", code, "num"),
         ("nc_age_male", one_age(el["normal_age"], "male"), "num"), ("nc_age_female", one_age(el["normal_age"], "female"), "num"),
         ("grow_nc", g, "str" if isinstance(g, str) else "num"), ("nc_label", s["label"], "str"),
         ("nc_pay_periods", f(steps((s.get("payment") or {}).get("periods_per_year", 12), f"{sid}.payment.periods_per_year")[-1][1]), "num")]
    return {"nc_pension": (["year", "nc_amount", "nc_amount_unit", "nc_threshold", "nc_threshold_unit"], rows)}, S


# ------------------------------------------------------------------ entry point
def build(spec, sc, root, out_dir):
    """Write every engine table for this scenario. Returns the list of files written."""
    dbs = [s for s in spec["schemes"] if s["type"] == "earnings_related_db"]
    dcs = [s for s in spec["schemes"] if s["type"] == "funded_dc"]
    basics = [s for s in spec["schemes"] if s["type"] == "basic"]     # non-contributory pension [Marola, 6 Dec 2026]
    if len(dbs) != 1 or len(dcs) > 1 or len(basics) > 1 or len(dbs) + len(dcs) + len(basics) != len(spec["schemes"]):
        raise CompileError("the engine currently simulates exactly one earnings_related_db scheme, at most one funded_dc scheme "
                           "and at most one basic (non-contributory) scheme")
    db, dc = dbs[0], (dcs[0] if dcs else None)
    fin = sc.get("finance") or {}
    base_year = sc["run"]["base_year"]
    units = Units(spec, base_year)
    T = {}
    T.update(db_tables(db, fin.get(db["id"], {}), units, base_year))
    # A country with no funded DC scheme has no DC tables at all: the engine skips the DC stages (has_dc = 0)
    if dc is not None:
        T.update(dc_tables(dc, fin.get(dc["id"], {}), units, base_year))
    nc_settings = []
    if basics:
        nc_T, nc_settings = basic_tables(basics[0], units)
        T.update(nc_T)
    ucols = ["year", "wage_unit_name", "wage_unit_symbol", "wage_unit_value", "wage_unit_freq"]
    T["db_wage_units"] = (ucols, units.rows())
    if dc is not None:
        T["dc_wage_units"] = (ucols, units.rows())
    out_dir.mkdir(parents=True, exist_ok=True)
    for stale in list(out_dir.glob("dc_*.csv")) + list(out_dir.glob("nc_*.csv")):
        stale.unlink()
    files = []
    for name, (cols, rows) in T.items():
        write(out_dir / f"{name}.csv", cols, rows)
        files.append(f"{name}.csv")
    S = settings(spec, sc, db, dc, root, root / "legacy") + nc_settings
    with open(out_dir / "settings.csv", "w", newline="", encoding="utf-8") as fh:
        w = csv.writer(fh)
        w.writerow(["key", "value", "type"])
        for k, v, t in S:
            w.writerow([k, out(v) if t == "num" else v, t])
    files.append("settings.csv")
    return files
