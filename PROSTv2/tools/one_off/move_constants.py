"""One-off (17 Nov 2026): replace the engine's numeric literals by the names in engine/constants.do.
Audit trail only - it refuses to run twice (every replacement count is asserted)."""
import re
import sys
from pathlib import Path

E = Path(__file__).resolve().parents[2] / "engine"


def sub(rel, old, new, count, regex=False):
    p = E / rel
    s = p.read_text(encoding="utf-8")
    n = len(re.findall(old, s)) if regex else s.count(old)
    if n != count:
        sys.exit(f"{rel}: expected {count} x {old!r}, found {n}")
    s = re.sub(old, new, s) if regex else s.replace(old, new)
    p.write_text(s, encoding="utf-8", newline="")
    print(f"{rel}: {count} x {old!r}")



M = "`days_per_month'"
sub("load/rules_dc.do", "* 30.4 if", f"* {M} if", 7)
sub("load/rules_db.do", "* 30.4 if", f"* {M} if", 3)

lm = "sim/labour_market_and_wages.do"
sub(lm, ", 0.0001), 0.9999)", ", `prob_floor'), `prob_ceiling')", 5)
sub(lm, "floored/capped at 0.0001-0.9999 regardless", "floored/capped at prob_floor-prob_ceiling regardless", 1)
sub(lm, "\t\tlocal max_retries = 20\n", "", 1)
sub(lm, "quietly replace dens = 1 if dens == 0\t\t// Backstop", "quietly replace dens = `new_aff_min_months' if dens == 0\t\t// Backstop", 1)
sub(lm, "log(max(contribution_density, 0.001))", "log(max(contribution_density, `density_log_floor'))", 1)
sub(lm, "\"transition_out\", `target_emp_rate')",
    "\"transition_out\", `target_emp_rate', `prob_floor', `prob_ceiling', `anchor_log_range', `anchor_max_iter', `anchor_tol')", 1)
sub("sim/annual_reference_values.do", "log(max(contribution_density, 0.001))", "log(max(contribution_density, `density_log_floor'))", 1)
sub("setup/baseyear_affiliates.do", "log(max(contribution_density, 0.001))", "log(max(contribution_density, `density_log_floor'))", 1)
sub("sim/retirement.do", "max(retire_prob, 0.0001)", "max(retire_prob, `prob_floor')", 1)
sub("sim/retirement.do", "`mpi_rate', 0.001)", "`mpi_rate', `annuity_min_spread')", 1)
sub("blocks/funded_dc.do", "`dc_pension_growth', 0.001)", "`dc_pension_growth', `annuity_min_spread')", 1)

W = "`age_group_width'"
for rel in ("pens/update_stock.do", "pens/append_new_pensions.do", "sim/new_affiliates.do", "setup/baseyear_affiliates.do"):
    sub(rel, "floor(age / 5) * 5", f"floor(age / {W}) * {W}", 1)

mf = "programs/mata_functions.do"
sub(mf, "real scalar x, real scalar target)", "real scalar x, real scalar target, real scalar lo, real scalar hi)", 1)
sub(mf, "(tin * m,  0.0001 * one)), 0.9999 * one))", "(tin * m,  lo * one)), hi * one))", 1)
sub(mf, "(tout / m, 0.0001 * one)), 0.9999 * one))", "(tout / m, lo * one)), hi * one))", 1)
sub(mf, "string scalar vtout, real scalar target)",
    "string scalar vtout, real scalar target,\n\t                   real scalar lo, real scalar hi, real scalar range, real scalar maxit, real scalar tol)", 1)
sub(mf, "a = -10\n", "a = -range\n", 1)
sub(mf, "b = 10\n", "b = range\n", 1)
sub(mf, ", target)\n", ", target, lo, hi)\n", 3)
sub(mf, "i <= 100;", "i <= maxit;", 1)
sub(mf, "if (abs(fc) < 1e-12 | abs(b - a) < 1e-12) break", "if (abs(fc) < tol | abs(b - a) < tol) break", 1)
print("done")
