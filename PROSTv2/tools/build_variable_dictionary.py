"""Build docs/variable_dictionary.csv and docs/variable_dictionary.md from the code and the outputs.

    python tools/build_variable_dictionary.py

For every variable the engine creates (generate / egen) and every column of the golden output
files, one row: name, where it is created (module:line), storage type, the outputs it appears in,
and its meaning. The meaning comes, in this order, from
  1. docs/variable_notes.csv   (hand-written: name, unit, meaning) - edit this file to improve the dictionary;
  2. the comment on the line that creates the variable, or the comment line just above it;
  3. otherwise "TODO: describe".
Rerun after changing the engine. The script never invents a meaning.
"""
import csv
import re
from pathlib import Path

import pandas as pd

ROOT = Path(__file__).resolve().parents[1]
ENG = ROOT / "engine"
GOLD = ROOT / "tests" / "golden"
GEN = re.compile(r"^\s*(?:(?:quietly|capture|noisily|qui|cap)\s+)*(?:generate|gen|egen)\s+(?:(byte|int|long|float|double|str\d*)\s+)?([A-Za-z_]\w*)\s*=")
OUTPUTS = {  # label -> (folder, file suffix)
    "affiliates (final year)": "Affiliates-",
    "pensions": "Pensioners-",
    "affiliate yearly totals": "Inyear-Affiliate-Reporting-Totals",
    "affiliate yearly breakdowns": "Inyear-Affiliate-Reporting-Breakdowns",
    "pensioner yearly totals": "Inyear-Pensioner-Reporting-Totals",
    "pensioner yearly breakdowns": "Inyear-Pensioner-Reporting-Breakdowns",
    "financing": "Financing",
}


def columns(path):
    if path.suffix == ".dta":
        with pd.read_stata(path, iterator=True) as it:
            return list(it.variable_labels().items())
    return [(c, "") for c in pd.read_csv(path, nrows=0).columns]


def main():
    notes = {}
    nf = ROOT / "docs" / "variable_notes.csv"
    if nf.exists():
        for r in csv.DictReader(open(nf, encoding="utf-8")):
            notes[r["name"]] = (r.get("unit", ""), r["meaning"])
    V = {}
    for f in sorted(ENG.rglob("*.do")):
        rel = f.relative_to(ENG).as_posix()
        lines = f.read_text(encoding="utf-8").split("\n")
        for i, line in enumerate(lines):
            m = GEN.match(line)
            if not m or "`" in m.group(2):
                continue
            name = m.group(2)
            if name.startswith("_") or name in V:
                continue
            comment = line.split("//", 1)[1].strip() if "//" in line else ""
            if not comment and i and lines[i - 1].strip().startswith("//"):
                comment = lines[i - 1].strip().lstrip("/").strip()
            V[name] = dict(created=f"{rel}:{i + 1}", type=m.group(1) or "float", comment=comment, outputs=[], label="")
    for country in ("MOZ", "MEX"):
        d = GOLD / country
        for label, key in OUTPUTS.items():
            for p in sorted(d.glob(f"*{key}*")):
                if p.suffix == ".csv" and p.with_suffix(".dta").exists():
                    continue
                for c, lab in columns(p):
                    e = V.setdefault(c, dict(created="input data or reporting step", type="", comment="", outputs=[], label=""))
                    if label not in e["outputs"]:
                        e["outputs"].append(label)
                    e["label"] = e["label"] or (lab or "")
    rows, todo = [], 0
    for name in sorted(V):
        e = V[name]
        unit, meaning = notes.get(name, ("", ""))
        source = "notes"
        if not meaning:
            meaning, source = (e["label"], "label") if e["label"] else (e["comment"], "code comment")
        if not meaning:
            meaning, source = "TODO: describe", ""
            todo += 1
        rows.append(dict(name=name, unit=unit, meaning=meaning, meaning_from=source, type=e["type"],
                         created_in=e["created"], outputs="; ".join(e["outputs"])))
    out = ROOT / "docs" / "variable_dictionary.csv"
    with open(out, "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0]))
        w.writeheader()
        w.writerows(rows)
    in_out = [r for r in rows if r["outputs"]]
    md = ["# Variable dictionary", "",
          "Built by `tools/build_variable_dictionary.py` from the engine code, the golden output files and",
          "`docs/variable_notes.csv` (the hand-written meanings: edit that file, then rerun the script).",
          f"Full table: `docs/variable_dictionary.csv` ({len(rows)} variables; {todo} still marked `TODO: describe`).", "",
          "Codes: `status` 1 = alive and affiliated, 2 = retired, 3 = disabled, 4 = widowed, 99 = dead; `gender` 1 = male,",
          "2 = female; `pension_class` 1 = DB, 2 = DC; `pension_type` 1 = old age, 3 = survivor; 99 / 999 = total rows.",
          "Money is in local currency a month unless the unit says otherwise.", "",
          f"## Variables in the output files ({len(in_out)})", "",
          "| variable | unit | meaning | created in | outputs |", "|---|---|---|---|---|"]
    for r in in_out:
        md.append(f"| `{r['name']}` | {r['unit']} | {r['meaning'].replace('|', '/')} | `{r['created_in']}` | {r['outputs']} |")
    (ROOT / "docs" / "variable_dictionary.md").write_text("\n".join(md) + "\n", encoding="utf-8")
    print(f"{len(rows)} variables; {len(in_out)} in outputs; {todo} without a meaning -> {out}")


if __name__ == "__main__":
    main()
