"""One-off (17 Nov 2026): CLAUDE.md after Phase 3 (one test command)."""
import sys
from pathlib import Path

p = Path(__file__).resolve().parents[2] / "CLAUDE.md"
s = p.read_text(encoding="utf-8")


def between(start, end, new):
    global s
    if s.count(start) != 1:
        sys.exit(f"start marker found {s.count(start)} times: {start!r}")
    a = s.find(start)
    b = s.find(end, a)
    if b < 0:
        sys.exit(f"end marker not found: {end!r}")
    s = s[:a] + new + s[b:]


between("**Run all tests** (until Phase 3 provides one command)", "A golden changes only through", """**Run all tests - required before saying any change is done:**

```
powershell -File tests\\run_all.ps1                   # everything, about 20 minutes; exit code 0 = all passed
powershell -File tests\\run_all.ps1 -SkipRegression   # about 1 minute; NOT a full test run
```

| Group | What it checks | A failure means |
|---|---|---|
| schema | Every spec and scenario validates and compiles; 19 deliberately broken ones are rejected (`tests\\test_schema.py`). | The validator lets a wrong file through, or a project file is invalid. |
| migration | The compiled golden rules equal the original workbooks, cell by cell (`tests\\test_compiled_vs_workbook.py`). | The compiler changed a rule value. |
| unit | 115 hand-calculated cases of the pension blocks (`tests\\unit\\`). The arithmetic is in the comments of each test. | A formula changed. |
| regression | The Mozambique (10%) and Mexico (0.1%) golden scenarios are run and compared with `tests\\golden`. **Tolerance zero**: the model is deterministic, so every cell of every output file must be equal (`.dta` compared by content). | Results changed. If that was intended and approved, update the golden; if not, find the cause. |
| benchmarks | Model against external figures (`tests\\benchmarks\\benchmarks.yaml`). Targets are still `TODO`: the checks report the model's values and cannot fail until targets are entered. | The model is outside the tolerance of a target. |

Report the summary the runner prints. A change to a pension block needs a unit test with a
hand-calculated case; a new rule key needs a schema test (a broken value that must be rejected).
Blocks without unit tests (labour market and wages, retirement decision, new affiliates,
indexation in payment, reporting) are covered by the regression test only.

""")
s = s.replace("6. **Run the tests before saying a change is done** (commands below), and report what they show.",
              "6. **Run all tests before saying a change is done** (`powershell -File tests\\run_all.ps1`), and report what they show.")
s = s.replace("- The alternative values of the rule switches have had a smoke test only; unit tests with\n  hand-calculated cases are Phase 3.\n",
              "- Of the rule switches, the late-retirement credit, the DC lump-sum payout, the growth rules and the unit conversion\n  have unit tests; the survivor start dates and the top-up payer have had a smoke test only (`tests\\switches\\`).\n")
p.write_text(s, encoding="utf-8", newline="")
print("CLAUDE.md updated")
