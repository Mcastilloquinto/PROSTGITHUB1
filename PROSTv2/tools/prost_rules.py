"""Validate PROSTv2 rule specs and scenarios (YAML) and compile them to the long-format
parameter tables that the Stata engine loads.

    python tools/prost_rules.py validate rules/MOZ/rules.yaml
    python tools/prost_rules.py validate scenarios/MOZ/baseline.yaml
    python tools/prost_rules.py compile  scenarios/MOZ/baseline.yaml      # scenario + its rule spec

`compile` writes, in build/params/<scenario>/:
  - the engine tables (tools/engine_tables.py): settings.csv and one table per parameter
    group, in the layout and units the Stata engine reads;
  - _all_rules_long.csv and _all_scenario_long.csv: every value of the spec, one row per
    value, for inspection and review:

    scheme, block, parameter, band, sex, category, from_year, cohort_from,
    value, text, unit, source

Numbers are written with full precision (shortest text that reads back to the same
double). Exit code 0 = valid, 1 = invalid (errors printed one per line, with the place in
the file), 2 = usage or file error.

PROTOTYPE (Phase 1b). The table is a generic flattening of the spec; the mapping of each
row to the engine module that reads it is added in Phase 1c/1d.
"""
import ast
import csv
import json
import sys
from fractions import Fraction
from pathlib import Path

import yaml
from jsonschema import Draft202012Validator
from referencing import Registry, Resource

sys.path.insert(0, str(Path(__file__).resolve().parent))
import engine_tables  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
SCHEMA_DIR = ROOT / "schema"
OUT_DIR = ROOT / "build" / "params"

# Blocks the schema accepts but no engine module computes yet (docs/block_library.md, status N)
# [Marola, 6 Dec 2026] "basic" left both sets: a non-contributory pension (scheme type basic, block basic with the
# switch paid_to) has an engine module now (blocks/non_contributory.do).
NOT_IN_ENGINE = {"points", "ndc", "means_test", "life_expectancy_link"}
NOT_IN_ENGINE_TYPES = {"points", "ndc", "social_assistance"}

CUSTOM_VARS = {"age", "service", "reference_wage", "wage", "year", "birth_year", "sex_male",
               "normal_age", "min_service", "minimum_pension"}
CUSTOM_FUNCS = {"min", "max", "cond", "floor", "ceil"}
CUSTOM_NODES = (ast.Expression, ast.BinOp, ast.UnaryOp, ast.BoolOp, ast.Compare, ast.Call,
                ast.Name, ast.Constant, ast.Load, ast.Add, ast.Sub, ast.Mult, ast.Div,
                ast.USub, ast.UAdd, ast.And, ast.Or, ast.Lt, ast.LtE, ast.Gt, ast.GtE,
                ast.Eq, ast.NotEq)


# ---------------------------------------------------------------- loading
class UniqueKeyLoader(yaml.SafeLoader):
    """YAML loader that refuses a key written twice in the same mapping."""

    def construct_mapping(self, node, deep=False):
        seen = set()
        for key_node, _ in node.value:
            key = self.construct_object(key_node, deep=deep)
            if key in seen:
                raise yaml.constructor.ConstructorError(
                    None, None, f"the key '{key}' appears twice", key_node.start_mark)
            seen.add(key)
        return super().construct_mapping(node, deep)


def load_yaml(path):
    with open(path, encoding="utf-8") as f:
        return yaml.load(f, Loader=UniqueKeyLoader)


def validator(name):
    store = {}
    for p in SCHEMA_DIR.glob("*.schema.json"):
        store[p.name] = json.loads(p.read_text(encoding="utf-8"))
    registry = Registry().with_resources(
        [(f"prostv2/{n}", Resource.from_contents(s)) for n, s in store.items()])
    return Draft202012Validator(store[name], registry=registry)


def where(path):
    out = ""
    for p in path:
        out += f"[{p}]" if isinstance(p, int) else (("." if out else "") + str(p))
    return out or "(top level)"


def schema_errors(doc, schema_name):
    errs = []
    for e in sorted(validator(schema_name).iter_errors(doc), key=lambda e: list(map(str, e.absolute_path))):
        msg = e.message
        if e.validator in ("oneOf", "anyOf") and e.context:
            # report the most specific reason instead of "is not valid under any of the given schemas"
            deepest = max(e.context, key=lambda c: len(c.absolute_path))
            if len(deepest.absolute_path) > len(e.absolute_path):
                msg = f"{deepest.message} (at {where(deepest.absolute_path)})"
            else:
                shown = json.dumps(e.instance, default=str)[:60]
                msg = f"{shown} is not accepted here; expected a number (or a fraction such as \"1/35\"), " \
                      "a {years|months|weeks: n} period, an {amount, unit} amount, or a list of {from, value} steps, " \
                      "whichever this parameter takes (see docs/block_library.md)"
        errs.append(f"{where(e.absolute_path)}: {msg}")
    return errs


# ---------------------------------------------------------------- semantic checks
def is_steps(x):
    return isinstance(x, list) and x and all(isinstance(s, dict) and "value" in s and ("from" in s or "cohort_from" in s) for s in x)


def is_money(x):
    return isinstance(x, dict) and set(x) == {"amount", "unit"}


def walk(node, path=()):
    yield path, node
    if isinstance(node, dict):
        for k, v in node.items():
            yield from walk(v, path + (k,))
    elif isinstance(node, list):
        for i, v in enumerate(node):
            yield from walk(v, path + (i,))


def check_expression(expr):
    try:
        tree = ast.parse(expr, mode="eval")
    except SyntaxError as e:
        return f"cannot be read: {e.msg}"
    for n in ast.walk(tree):
        if not isinstance(n, CUSTOM_NODES):
            return f"'{type(n).__name__}' is not allowed in a custom expression"
        if isinstance(n, ast.Call) and not (isinstance(n.func, ast.Name) and n.func.id in CUSTOM_FUNCS):
            return "only the functions " + ", ".join(sorted(CUSTOM_FUNCS)) + " are allowed"
        if isinstance(n, ast.Name) and n.id not in CUSTOM_VARS | CUSTOM_FUNCS:
            return f"unknown variable '{n.id}' (allowed: {', '.join(sorted(CUSTOM_VARS))})"
        if isinstance(n, ast.Constant) and not isinstance(n.value, (int, float)):
            return "only numbers are allowed as constants"
    return None


def rule_checks(spec):
    errs, warns, todos = [], [], []
    sources = set(spec.get("sources", {}))
    units = {spec.get("currency")} | set(spec.get("reference_amounts", {}))
    ids = [s.get("id") for s in spec.get("schemes", [])]
    for i in set(ids):
        if ids.count(i) > 1:
            errs.append(f"schemes: the scheme id '{i}' is used {ids.count(i)} times")
    for path, node in walk(spec):
        key = path[-1] if path else None
        if key == "source" and isinstance(node, str):
            if node.upper().startswith("TODO"):
                todos.append(f"{where(path[:-1])}: {node}")
            elif node not in sources:
                errs.append(f"{where(path)}: '{node}' is not in the sources list (add it there, or start the text with TODO)")
        if is_money(node) and node["unit"] not in units:
            errs.append(f"{where(path)}: unit '{node['unit']}' is neither the currency ({spec.get('currency')}) nor a reference amount ({', '.join(sorted(u for u in units if u != spec.get('currency'))) or 'none defined'})")
        if is_steps(node):
            for kind in ("from", "cohort_from"):
                ys = [s[kind] for s in node if kind in s]
                if ys != sorted(ys) or len(set(ys)) != len(ys):
                    errs.append(f"{where(path)}: the '{kind}' years must increase and not repeat (found {ys})")
        if key == "bands" and isinstance(node, list):
            ups = [b.get("up_to") for b in node if isinstance(b, dict)]
            if any(u is None for u in ups[:-1]):
                errs.append(f"{where(path)}: only the last band may have up_to: null")
            amts = [float(Fraction(str(u["amount"]).replace(" ", ""))) for u in ups if is_money(u)]
            if amts != sorted(amts):
                errs.append(f"{where(path)}: band limits (up_to) must increase")
    for i, s in enumerate(spec.get("schemes", [])):
        if s.get("type") in NOT_IN_ENGINE_TYPES:
            warns.append(f"schemes[{i}] ({s.get('id')}): scheme type '{s['type']}' is in the library but has no engine module yet")
        for b in NOT_IN_ENGINE & set(s):
            warns.append(f"schemes[{i}].{b}: this block is in the library but has no engine module yet")
    for i, l in enumerate(spec.get("links", [])):
        for k in ("from", "to", "benefit", "reduced_by", "target", "first", "second"):
            if k in l and l[k] not in ids:
                errs.append(f"links[{i}].{k}: '{l[k]}' is not a scheme id ({', '.join(map(str, ids))})")
    for i, c in enumerate(spec.get("custom", [])):
        if c.get("scheme") not in ids:
            errs.append(f"custom[{i}].scheme: '{c.get('scheme')}' is not a scheme id")
        bad = check_expression(c.get("expression", ""))
        if bad:
            errs.append(f"custom[{i}].expression: {bad}")
        warns.append(f"custom[{i}] ({c.get('id')}): custom rule replaces {c.get('replaces')} in scheme {c.get('scheme')}")
    return errs, warns, todos


def scenario_checks(sc, base):
    errs, todos = [], []
    rules = ROOT / sc.get("rules", "")
    if not rules.is_file():
        errs.append(f"rules: file not found: {sc.get('rules')}")
    folder = (ROOT / sc["data"]["input_folder"]).resolve()
    if not folder.is_dir():
        errs.append(f"data.input_folder: folder not found: {folder}")
    else:
        # [Marola, 8 Dec 2026] CHANGE: data.no_hope_backlog is a choice (keep/remove), not a file; the cap file of
        # data.pensioners_in_affiliate_file is checked too. Original line:
        #   files = [(("data", k), v) for k, v in sc["data"].items() if isinstance(v, str) and k != "input_folder"]
        files = [(("data", k), v) for k, v in sc["data"].items() if isinstance(v, str) and k not in ("input_folder", "no_hope_backlog")]
        mef = (sc["data"].get("pensioners_in_affiliate_file") or {}).get("max_eligible_file")
        if mef:
            files.append((("data", "pensioners_in_affiliate_file", "max_eligible_file"), mef))
        # [Marola, 8 Dec 2026] the file of retirement.claim_without_service
        cws = (sc.get("retirement") or {}).get("claim_without_service") or {}
        for k in ("rates_file", "counts_file"):
            if cws.get(k):
                files.append((("retirement", "claim_without_service", k), cws[k]))
        for sec in ("macro", "labour_market", "retirement", "wages", "survivor_behaviour", "job_categories"):
            for k, v in (sc.get(sec) or {}).items():
                if isinstance(v, str) and (k.endswith("_file") or k in ("model", "rate_table", "lifecycle_model", "job_entry_model", "job_exit_model")):
                    files.append(((sec, k), v))
        for path, f in files:
            if not (folder / f).is_file():
                errs.append(f"{where(path)}: file not found in the input folder: {f}")
    for path, node in walk(sc):
        if path and path[-1] == "source" and isinstance(node, str) and "TODO" in node.upper():
            todos.append(f"{where(path[:-1])}: {node}")
    if rules.is_file():
        spec = load_yaml(rules)
        ids = {s.get("id") for s in spec.get("schemes", [])}
        if spec.get("country") != sc.get("country"):
            errs.append(f"country: the scenario says {sc.get('country')} but the rule spec says {spec.get('country')}")
        for k in (sc.get("finance") or {}):
            if k not in ids:
                errs.append(f"finance.{k}: '{k}' is not a scheme id of the rule spec ({', '.join(sorted(ids))})")
    return errs, [], todos


# ---------------------------------------------------------------- compile
def num(x):
    """Number or "a/b" text -> float (exact fraction arithmetic, rounded once)."""
    if isinstance(x, bool):
        return 1.0 if x else 0.0
    if isinstance(x, str):
        a, b = x.split("/")
        return float(Fraction(a.strip()) / Fraction(b.strip()))
    return float(x)


def fmt(v):
    return "" if v is None else repr(float(v)) if not float(v).is_integer() else str(int(v))


def is_duration(x):
    return isinstance(x, dict) and len(x) == 1 and next(iter(x)) in ("years", "months", "weeks")


def leaf(x):
    """-> (value, text, unit) for a scalar-like node, or None if it is a container."""
    if x is None:
        return None, "none", ""
    if isinstance(x, bool):
        return (1 if x else 0), ("true" if x else "false"), ""
    if isinstance(x, (int, float)):
        return x, "", ""
    if isinstance(x, str):
        try:
            if "/" in x:
                return num(x), x, ""
        except (ValueError, ZeroDivisionError):
            pass
        return None, x, ""
    if is_money(x):
        return num(x["amount"]), "", x["unit"]
    if is_duration(x):
        k, v = next(iter(x.items()))
        years = Fraction(str(v)) / {"years": 1, "months": 12, "weeks": 52}[k]
        return float(years), f"{v} {k}", "years"
    if isinstance(x, list) and all(isinstance(i, (str, int, float)) for i in x):
        return None, "|".join(map(str, x)), ""
    return None


def flatten(node, rows, ctx, name, source):
    """ctx: dict(scheme, block, band, sex, category, from_year, cohort_from)."""
    if isinstance(node, dict) and "source" in node and isinstance(node["source"], str):
        source = node["source"]
    lf = leaf(node)
    if lf is not None:
        v, t, u = lf
        rows.append({**ctx, "parameter": name, "value": fmt(v), "text": t, "unit": u, "source": source})
        return
    if is_steps(node):
        for s in node:
            c = {**ctx, "from_year": s.get("from", ""), "cohort_from": s.get("cohort_from", "")}
            flatten(s["value"], rows, c, name, s.get("source", source))
        return
    if isinstance(node, dict) and set(node) == {"male", "female"}:
        for sex in ("male", "female"):
            flatten(node[sex], rows, {**ctx, "sex": sex}, name, source)
        return
    if isinstance(node, list):
        for i, item in enumerate(node, 1):
            c = dict(ctx)
            if isinstance(item, dict) and "bands" in item and "from" in item:      # dated table
                c["from_year"] = item["from"]
                for b, band in enumerate(item["bands"], 1):
                    for k, v in band.items():
                        flatten(v, rows, {**c, "band": b}, f"{name}.{k}" if name else k, source)
                continue
            if isinstance(item, dict) and "id" in item and "normal_age" in item:   # category
                c["category"] = item["id"]
                for k, v in item.items():
                    if k not in ("id", "source"):
                        flatten(v, rows, c, f"{name}.{k}", item.get("source", source))
                continue
            flatten(item, rows, c, f"{name}[{i}]", source)
        return
    if isinstance(node, dict):
        for k, v in node.items():
            if k in ("source", "note"):
                continue
            flatten(v, rows, ctx, f"{name}.{k}" if name else k, source)


COLS = ["scheme", "block", "parameter", "band", "sex", "category", "from_year", "cohort_from", "value", "text", "unit", "source"]
EMPTY = {c: "" for c in COLS}


def compile_rules(spec):
    rows = []
    top = {**EMPTY, "scheme": "_system"}
    for k in ("country", "currency", "spec_version"):
        flatten(spec[k], rows, {**top, "block": "header"}, k, "")
    for rid, r in (spec.get("reference_amounts") or {}).items():
        for k, v in r.items():
            if k != "source":
                flatten(v, rows, {**top, "block": "reference_amounts"}, f"{rid}.{k}", r.get("source", ""))
    for s in spec["schemes"]:
        for k, v in s.items():
            if k in ("id", "source"):
                continue
            block = k if isinstance(v, (dict, list)) else "header"
            flatten(v, rows, {**EMPTY, "scheme": s["id"], "block": block}, "" if block != "header" else k, s.get("source", ""))
    for i, l in enumerate(spec.get("links") or [], 1):
        flatten(l, rows, {**top, "block": "links"}, f"link{i}", l.get("source", ""))
    for c in spec.get("custom") or []:
        flatten({k: v for k, v in c.items() if k != "id"}, rows, {**EMPTY, "scheme": c["scheme"], "block": "custom"}, c["id"], c.get("source", ""))
    return rows


def compile_scenario(sc):
    rows = []
    for k, v in sc.items():
        if k == "finance":
            for sid, f in v.items():
                flatten(f, rows, {**EMPTY, "scheme": sid, "block": "finance"}, "", f.get("source", ""))
        elif isinstance(v, dict):
            flatten(v, rows, {**EMPTY, "scheme": "_scenario", "block": k}, "", v.get("source", ""))
        else:
            flatten(v, rows, {**EMPTY, "scheme": "_scenario", "block": "header"}, k, "")
    return rows


def write_csv(rows, path):
    path.parent.mkdir(parents=True, exist_ok=True)
    with open(path, "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=COLS)
        w.writeheader()
        w.writerows(rows)


# ---------------------------------------------------------------- command line
def kind_of(doc):
    return "scenario" if isinstance(doc, dict) and "scenario_version" in doc else "rules"


def validate(path, quiet=False):
    try:
        doc = load_yaml(path)
    except (yaml.YAMLError, OSError) as e:
        print(f"INVALID  {path}\n  the file cannot be read as YAML: {e}")
        return None, False
    kind = kind_of(doc)
    errs = schema_errors(doc, f"{kind}.schema.json")
    warns, todos = [], []
    if not errs:
        e2, warns, todos = rule_checks(doc) if kind == "rules" else scenario_checks(doc, path)
        errs += e2
    if errs:
        print(f"INVALID  {path}  ({len(errs)} problem{'s' if len(errs) > 1 else ''})")
        for e in errs:
            print("  - " + e)
        return doc, False
    if not quiet:
        print(f"VALID    {path}  ({kind}; {len(todos)} TODO source{'s' if len(todos) != 1 else ''}, {len(warns)} warning{'s' if len(warns) != 1 else ''})")
        for w in warns:
            print("  warning: " + w)
        for t in todos:
            print("  TODO:    " + t)
    return doc, True


def main(argv):
    if len(argv) != 3 or argv[1] not in ("validate", "compile"):
        print(__doc__)
        return 2
    path = Path(argv[2])
    if not path.is_file():
        print(f"file not found: {path}")
        return 2
    doc, ok = validate(path)
    if not ok:
        return 1
    if argv[1] == "validate":
        return 0
    if kind_of(doc) != "scenario":
        print("compile needs a scenario file (it names the rule spec)")
        return 2
    spec, ok = validate(ROOT / doc["rules"])
    if not ok:
        return 1
    blocked = [s["id"] for s in spec["schemes"] if s["type"] in NOT_IN_ENGINE_TYPES or NOT_IN_ENGINE & set(s)]
    if blocked:
        print(f"CANNOT COMPILE: scheme(s) {', '.join(blocked)} use blocks that have no engine module yet")
        return 1
    out = OUT_DIR / doc["name"]
    try:
        files = engine_tables.build(spec, doc, ROOT, out)
    except engine_tables.CompileError as e:
        print(f"CANNOT COMPILE: {e}")
        return 1
    r, s = compile_rules(spec), compile_scenario(doc)
    write_csv(r, out / "_all_rules_long.csv")
    write_csv(s, out / "_all_scenario_long.csv")
    print(f"COMPILED {doc['name']}: {len(files)} engine tables, plus the long listings ({len(r)} rule rows, {len(s)} scenario rows), in {out}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
