# Run comparison

- A: `tests\golden\MOZ` (MOZ_golden)
- B: `build\stage\a3\runs` (MOZ_golden)
- relative tolerance: 0

| file | rows A | rows B | common cols | only in A | only in B | cells differing | max abs diff | max rel diff | result |
|---|---|---|---|---|---|---|---|---|---|
| Affiliates-2025-2100.dta | 94,471 | 94,471 | 174 | 0 | 0 | 377,884 | 0 | 0 | DIFFERENT |
| Financing.csv | | | | | | 0 | 0 | 0 | **identical (bytes)** |
| Inyear-Affiliate-Reporting-Breakdowns.csv | | | | | | 0 | 0 | 0 | **identical (bytes)** |
| Inyear-Affiliate-Reporting-Totals.csv | | | | | | 0 | 0 | 0 | **identical (bytes)** |
| Inyear-Pensioner-Reporting-Breakdowns.csv | | | | | | 0 | 0 | 0 | **identical (bytes)** |
| Inyear-Pensioner-Reporting-Totals.csv | | | | | | 0 | 0 | 0 | **identical (bytes)** |
| Pensioners-2025-2100.csv | 326,746 | 326,746 | 81 | 0 | 0 | 0 | 0 | 0 | **identical (contents)** |
| Pensioners-2025-2100.dta | 326,746 | 326,746 | 81 | 0 | 0 | 0 | 0 | 0 | **identical (contents)** |


**Affiliates-2025-2100.dta**
- left out of the comparison (--ignore-cols): dc_pension_elig_mincont, dc_pension_elig_minpen, dc_pension_elig_age, dc_pension_elig_early, dc_pension_elig, dc_covered_wage, dc_employer_ssc, dc_employee_ssc, dc_government_ssc, dc_total_contrib, dc_pension_benefit, dc_gov_pension, dc_pension_minpen, dc_pension_maxpen, dc_annuity_factor, dc_annuity_factor_next, dc_annuity, avg_dc_covered_wage, dc_contributions
- columns with most differing cells: employer_ssc_rate (94,471), gov_subsidy (94,471), government_ssc_rate (94,471), employee_ssc_rate (94,471)
- largest relative difference in: employer_ssc_rate

**Pensioners-2025-2100.csv**
- left out of the comparison (--ignore-cols): dc_pension_benefit, dc_gov_pension, dc_pension_minpen, dc_pension_maxpen, dc_annuity_factor

**Pensioners-2025-2100.dta**
- left out of the comparison (--ignore-cols): dc_pension_benefit, dc_gov_pension, dc_pension_minpen, dc_pension_maxpen, dc_annuity_factor
