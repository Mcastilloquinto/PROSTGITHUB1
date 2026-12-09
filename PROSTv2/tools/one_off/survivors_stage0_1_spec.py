"""One-off (17 Nov 2026): survivors, stages 0-1, spec side (plan approved by the user).
The survivors block becomes a list of beneficiary classes (spouse, child, parent) with their own
shares and conditions, an own service condition, and settings for orphan-only and parent-only
families. Schema, compiler, and the Mozambican specs rewritten in the new form (same values).
Each replacement must match exactly once. Audit trail only."""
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


def between(s, start, end, new, what):
    if s.count(start) != 1:
        sys.exit(f"{what}: start marker found {s.count(start)} times: {start[:70]!r}")
    a = s.find(start)
    b = s.find(end, a)
    if b < 0:
        sys.exit(f"{what}: end marker not found: {end[:70]!r}")
    return s[:a] + new + s[b:]


def one(s, old, new, what):
    if s.count(old) != 1:
        sys.exit(f"{what}: expected one match, found {s.count(old)}: {old[:80]!r}")
    return s.replace(old, new)


SCHEMA_SURV = '''        "survivors": {
          "type": "object", "additionalProperties": false, "required": ["enabled", "source"],
          "description": "Pensions for the family of a member or pensioner of THIS scheme who dies. Beneficiaries are a list of classes, each with its own share of the deceased's pension.",
          "properties": {
            "enabled": { "type": "boolean" },
            "on_death_of": { "type": "array", "items": { "enum": ["pensioner", "active_member"] }, "uniqueItems": true },
            "active_member_condition": {
              "description": "Service the deceased active member needed: the scheme's old-age minimum, none, or an own duration",
              "oneOf": [
                { "enum": ["scheme_min_service", "none"] },
                { "type": "object", "additionalProperties": false, "required": ["min_service"], "properties": { "min_service": { "$ref": "#/$defs/duration" } } }
              ]
            },
            "base": {
              "type": "object", "additionalProperties": false,
              "description": "What the shares apply to",
              "properties": {
                "for_pensioner": { "enum": ["pension_in_payment"] },
                "for_active_member": { "enum": ["accrued_pension"] }
              }
            },
            "family_share": { "$ref": "#/$defs/tv_number", "description": "Flat rule: a spouse with children receives this total share (instead of spouse share + a share per child)" },
            "family_cap": { "$ref": "#/$defs/tv_number", "description": "Ceiling on the sum of a family's shares; above it every share is reduced in proportion" },
            "classes": {
              "type": "array", "minItems": 1,
              "items": {
                "type": "object", "additionalProperties": false, "required": ["class"],
                "properties": {
                  "class": { "enum": ["spouse", "child", "parent"] },
                  "share": { "$ref": "#/$defs/tv_number", "description": "Share of the deceased's pension for one beneficiary of the class" },
                  "share_if_no_parent": { "$ref": "#/$defs/tv_number", "description": "child: share when no parent survives (orphan of both)" },
                  "life_pension_from_age": { "$ref": "#/$defs/tv_number", "description": "spouse: younger spouses get a temporary pension" },
                  "temporary_years": { "$ref": "#/$defs/tv_number" },
                  "end_age": { "$ref": "#/$defs/tv_number", "description": "child: the pension ends at this age" },
                  "student_end_age": { "$ref": "#/$defs/tv_number" },
                  "only_if_no": { "type": "array", "items": { "enum": ["spouse", "child"] }, "uniqueItems": true, "description": "parent: paid only when no beneficiary of these classes exists" }
                }
              }
            },
            "death_grant": {
              "type": "object", "additionalProperties": false, "required": ["months"],
              "properties": { "months": { "$ref": "#/$defs/tv_number" } }
            },
            "starts": {
              "type": "object", "additionalProperties": false,
              "properties": {
                "after_pensioner_death": { "enum": ["year_after_death", "year_of_death"] },
                "after_active_member_death": { "enum": ["year_after_death", "year_of_death"] }
              }
            },
            "source": { "$ref": "#/$defs/source" }
          },
          "if": { "properties": { "enabled": { "const": true } } },
          "then": { "required": ["on_death_of", "classes"] }
        },
'''


def schema_rules(s):
    return between(s, '        "survivors": {\n', '        "disability": {', SCHEMA_SURV, "rules schema")


def schema_scenario(s):
    return one(s, '        "student_share": { "type": "number", "minimum": 0, "maximum": 1 },\n',
               '        "student_share": { "type": "number", "minimum": 0, "maximum": 1 },\n'
               '        "orphan_only_share": { "type": "number", "minimum": 0, "maximum": 1, "description": "Share of the claims that are children without a surviving parent" },\n'
               '        "parents_only_rate": { "type": "number", "minimum": 0, "maximum": 1, "description": "Probability that a death leaves dependent parents and no spouse or child" },\n'
               '        "parents_per_family": { "type": "number", "minimum": 0 },\n'
               '        "parent_age_gap": { "type": "number", "description": "Years by which a parent is older than the deceased" },\n',
               "scenario schema")


COMPILER_SURV = '''    # ---- survivors (a list of beneficiary classes; one table row per dated year)
    sv = s.get("survivors") or {"enabled": False}
    cols = ["year", "surv_pct_single", "surv_pct_multi", "surv_pct_child", "surv_family_cap", "surv_spouse_min_age",
            "surv_spouse_temp_years", "surv_child_end_age", "surv_child_student_age", "surv_grant_flag", "surv_grant_months",
            "surv_pct_orphan", "surv_pct_parent", "surv_min_service"]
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
                         "surv_min_service": own})
    T["db_survivor"] = (cols, rows)

'''


def compiler(s):
    s = between(s, "    # ---- survivors\n", "    # ---- job categories", COMPILER_SURV, "compiler")
    s = one(s, '''        ("surv_active_min_service", int(sv.get("active_member_condition", "min_service") == "min_service"), "num"),''',
            '''        ("surv_active_min_service", int(sv.get("active_member_condition", "scheme_min_service") != "none"), "num"),''', "compiler")
    s = one(s, '''("db_surv_student_share", sb.get("student_share", 0), "num"),''',
            '''("db_surv_student_share", sb.get("student_share", 0), "num"),
        ("db_surv_orphan_share", sb.get("orphan_only_share", 0), "num"), ("db_surv_parent_rate", sb.get("parents_only_rate", 0), "num"),
        ("db_surv_parents", sb.get("parents_per_family", 1), "num"), ("db_surv_parent_gap", sb.get("parent_age_gap", 25), "num"),''', "compiler")
    return s


MOZ_OLD = '''      active_member_condition: min_service
      base: pension_in_payment_or_accrued
      single_survivor_share: 0.5
      family_share: 0.7
      family_cap: 1
      children: {end_age: 18}
'''
MOZ_NEW = '''      active_member_condition: scheme_min_service   # the deceased needed the old-age minimum service
      base: {for_pensioner: pension_in_payment, for_active_member: accrued_pension}
      family_share: 0.7                  # a spouse with children: 70% in total (flat rule)
      family_cap: 1
      classes:
        - class: spouse
          share: 0.5                     # a spouse alone
        - class: child
          end_age: 18
'''


def moz(s):
    return one(s, MOZ_OLD, MOZ_NEW, "MOZ rules")


def alternatives(s):
    return one(s, '''    ("      active_member_condition: min_service", "      active_member_condition: none"),''',
               '''    ("      active_member_condition: scheme_min_service", "      active_member_condition: none"),''', "make_alternatives")


edit("schema/rules.schema.json", schema_rules)
edit("schema/scenario.schema.json", schema_scenario)
edit("tools/engine_tables.py", compiler)
edit("rules/MOZ/rules.yaml", moz)
edit("tests/golden/rules_MOZ_golden.yaml", moz)
edit("tests/switches/make_alternatives.py", alternatives)
print("done")
