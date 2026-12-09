"""One-off (17 Nov 2026): A1 - what is not a legal rule belongs in the scenario (user decision,
repeated 17 Nov). The asset fee, the flat fee and the annuity discount rate of a funded DC scheme
were in the rule spec (funded_dc.fees, funded_dc.payout.annuity_discount_rate); they are market
values and assumptions, and move to finance.<scheme id> of the scenario, next to the assumed
return. No value changes. Audit trail only."""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def edit(path, pairs, regex=False):
    p = ROOT / path
    raw = p.read_bytes().decode("utf-8")
    crlf = "\r\n" in raw
    s = raw.replace("\r\n", "\n")
    for old, new in pairs:
        n = len(re.findall(old, s)) if regex else s.count(old)
        if n != 1:
            sys.exit(f"{path}: expected one match, found {n}: {old[:90]!r}")
        s = re.sub(old, new, s) if regex else s.replace(old, new)
    if crlf:
        s = s.replace("\n", "\r\n")
    p.write_bytes(s.encode("utf-8"))
    print("patched", path)


edit("schema/rules.schema.json", [
    (r'            "fees": \{\n(?:.*\n)*?            \},\n', ""),
    (r'                "annuity_discount_rate": \{ "\$ref": "#/\$defs/tv_number" \},\n', ""),
], regex=True)
edit("schema/scenario.schema.json", [
    ('            "gross_return": { "$ref": "rules.schema.json#/$defs/tv_number" },\n',
     '            "gross_return": { "$ref": "rules.schema.json#/$defs/tv_number" },\n'
     '            "asset_fee": { "$ref": "rules.schema.json#/$defs/tv_number", "description": "Funded DC: yearly fee as a share of the account" },\n'
     '            "flat_fee": { "$ref": "rules.schema.json#/$defs/tv_money", "description": "Funded DC: flat fee a month" },\n'
     '            "annuity_discount_rate": { "$ref": "rules.schema.json#/$defs/tv_number", "description": "Funded DC: real discount rate of the annuity factor" },\n'),
])
edit("tools/engine_tables.py", [
    ('    fees, po = dc.get("fees") or {}, dc["payout"]\n',
     '    # Fees and the annuity discount rate are assumptions: they come from finance.<scheme> of the scenario\n'
     '    fees, po = fin, dc["payout"]\n'
     '    if po["type"] == "annuity" and fin.get("annuity_discount_rate") is None:\n'
     '        raise CompileError(f"scenario finance.{sid}.annuity_discount_rate is required for an annuity payout")\n'
     '    disc_a = fin.get("annuity_discount_rate", 0)\n'),
    ('    tv = [gross, fees.get("asset_fee", 0), po.get("annuity_discount_rate", 0), po.get("indexed", True)]',
     '    tv = [gross, fees.get("asset_fee", 0), disc_a, po.get("indexed", True)]'),
    ('"dc_annuity_rate": f(at(po.get("annuity_discount_rate", 0), y)), "dc_annuity_indexed": f(at(po.get("indexed", True), y))})\n    T["dc_performance"] = (DC_PERF_COLS, rows)',
     '"dc_annuity_rate": f(at(disc_a, y)), "dc_annuity_indexed": f(at(po.get("indexed", True), y))})\n    T["dc_performance"] = (DC_PERF_COLS, rows)'),
])
for rules in ("rules/MEX/rules.yaml", "tests/golden/rules_MEX_golden.yaml"):
    edit(rules, [
        ("    fees: {asset_fee: 0.005}\n", ""),
        ("    payout: {type: annuity, annuity_discount_rate: 0.035, indexed: true, term: life_expectancy}\n"
         "    source: 'TODO: source of the fee and the annuity discount rate'\n",
         "    payout: {type: annuity, indexed: true, term: life_expectancy}\n"
         "    source: lss_1997\n"),
    ])
for scen in ("scenarios/MEX/baseline.yaml", "tests/golden/MEX_golden.yaml", "tests/golden/MEX_golden01.yaml"):
    edit(scen, [
        ("    gross_return: 0.05\n", "    gross_return: 0.05\n    asset_fee: 0.005               # yearly fee as a share of the account\n"
                                      "    annuity_discount_rate: 0.035   # real discount rate of the annuity factor\n"),
        ('    source: "TODO: source of the assumed return"', '    source: "TODO: source of the assumed return, the fee and the annuity discount rate"'),
    ])
edit("tests/switches/make_alternatives.py", [
    ('    ("    payout: {type: annuity, annuity_discount_rate: 0.035, indexed: true, term: life_expectancy}",',
     '    ("    payout: {type: annuity, indexed: true, term: life_expectancy}",'),
])
print("done")
