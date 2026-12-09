"""One-off (17 Nov 2026): statuses in docs/open_questions.md after the user's decisions on B1, F1, F2, F4, F10."""
from pathlib import Path

P = Path(__file__).resolve().parents[2] / "docs" / "open_questions.md"
s = P.read_text(encoding="utf-8")
PAIRS = [
    ("Would be 100× too large if switched on. | open |",
     "Would be 100× too large if switched on. | **fixed 17 Nov 2026** (approved): the rate is divided by 100. Both goldens unchanged. |"),
    ("| open (the Mexican 0.1% affiliate and pensioner files are already in `tests/golden/inputs/MEX/`) |",
     "| **closed 17 Nov 2026** (approved): done for the Mozambique and Mexico 0.1% goldens with `tests/golden/freeze_inputs.py`. |"),
    ("Convert Mexico to a `macro_assumptions_MEX.csv` and drop the old form? | open |",
     "Convert Mexico to a `macro_assumptions_MEX.csv` and drop the old form? | **tested 17 Nov 2026, not done**: Mexico is not identical on a single macro file (same numbers of pensions; average pension -0.16% in 2050). The macro file defines real wage growth as the compounded rate, the two-file form as wage growth - cpi, and the Mexican minimum-pension index uses real wage growth. Moving Mexico means accepting that change and making a new Mexico golden; the Mozambique golden would also have to move off the two-file form. Your decision. |"),
    ("| F1 | **Programmed withdrawal**", "| F1 (deferred 17 Nov 2026) | **Programmed withdrawal**"),
    ("| F2 | **Actuarial** early", "| F2 (deferred 17 Nov 2026) | **Actuarial** early"),
]
for old, new in PAIRS:
    assert s.count(old) == 1, old
    s = s.replace(old, new)
P.write_text(s, encoding="utf-8", newline="")
print("open_questions.md updated")
