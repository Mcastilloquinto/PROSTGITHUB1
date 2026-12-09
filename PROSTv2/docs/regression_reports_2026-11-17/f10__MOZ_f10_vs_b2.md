# Run comparison

- A: `build\stage\b2\runs` (MOZ_golden)
- B: `build\stage\f10\runs` (MOZ_golden)
- relative tolerance: 0

| file | rows A | rows B | common cols | only in A | only in B | cells differing | max abs diff | max rel diff | result |
|---|---|---|---|---|---|---|---|---|---|
| Affiliates-2025-2100.dta | 94,471 | 94,471 | 174 | 0 | 0 | 1,020,576 | 2048 | 0.0521 | DIFFERENT |
| Financing.csv | 76 | 76 | 35 | 0 | 0 | 1,634 | 1.45992e+06 | 2.02e-08 | DIFFERENT |
| Inyear-Affiliate-Reporting-Breakdowns.csv | 314,996 | 314,996 | 26 | 0 | 0 | 13,261 | 4 | 1.9e-07 | DIFFERENT |
| Inyear-Affiliate-Reporting-Totals.csv | 76 | 76 | 27 | 0 | 0 | 4 | 0.5 | 1.08e-07 | DIFFERENT |
| Inyear-Pensioner-Reporting-Breakdowns.csv | 98,310 | 98,310 | 21 | 0 | 0 | 14,472 | 2 | 2.17e-07 | DIFFERENT |
| Inyear-Pensioner-Reporting-Totals.csv | 76 | 76 | 21 | 0 | 0 | 10 | 0.06 | 1.2e-07 | DIFFERENT |
| Macro-assumptions.csv | - | yes | | | | | | | only in one run |
| Pensioners-2025-2100.csv | 326,746 | 326,746 | 81 | 0 | 0 | 693,526 | 8 | 0.0521 | DIFFERENT |
| Pensioners-2025-2100.dta | 326,746 | 326,746 | 81 | 0 | 0 | 693,831 | 8 | 0.0521 | DIFFERENT |


**Affiliates-2025-2100.dta**
- left out of the comparison (--ignore-cols): dc_pension_elig_mincont, dc_pension_elig_minpen, dc_pension_elig_age, dc_pension_elig_early, dc_pension_elig, dc_covered_wage, dc_employer_ssc, dc_employee_ssc, dc_government_ssc, dc_total_contrib, dc_pension_benefit, dc_gov_pension, dc_pension_minpen, dc_pension_maxpen, dc_annuity_factor, dc_annuity_factor_next, dc_annuity, avg_dc_covered_wage, dc_contributions
- columns with most differing cells: wage (94,471), contrib_real_cum (94,471), wage_mean_decile (94,471), wage_min_decile (94,471), wage_max_decile (94,471), wage_growth (94,471), pindex_realwage (94,471), avg_wage_ind (94,471)
- largest relative difference in: pindex_realwage

**Financing.csv**
- columns with most differing cells: wage_bill (76), contrib_wage_bill (76), contrib_employee (76), contrib_employer (76), contrib_employer_legal (76), revenue (76), spend_oldage (76), spending (76)
- largest relative difference in: balance_pct_gdp

**Inyear-Affiliate-Reporting-Breakdowns.csv**
- columns with most differing cells: wage (13,261)
- largest relative difference in: wage

**Inyear-Affiliate-Reporting-Totals.csv**
- columns with most differing cells: wage (4)
- largest relative difference in: wage

**Inyear-Pensioner-Reporting-Breakdowns.csv**
- columns with most differing cells: avg_pension (4,308), income_adequacy (4,092), reference_wage (3,748), average_wage (1,208), replacement_rate (1,116)
- largest relative difference in: income_adequacy

**Inyear-Pensioner-Reporting-Totals.csv**
- columns with most differing cells: reference_wage (6), avg_pension (2), income_adequacy (2)
- largest relative difference in: income_adequacy

**Pensioners-2025-2100.csv**
- left out of the comparison (--ignore-cols): dc_pension_benefit, dc_gov_pension, dc_pension_minpen, dc_pension_maxpen, dc_annuity_factor
- columns with most differing cells: pindex_realwage (326,746), wage (106,595), contrib_real_cum (105,159), pension_benefit_award (33,028), pension_benefit_last (33,028), reference_wage (31,660), pension_benefit (12,194), db_pension_benefit (12,194)
- largest relative difference in: pindex_realwage

**Pensioners-2025-2100.dta**
- left out of the comparison (--ignore-cols): dc_pension_benefit, dc_gov_pension, dc_pension_minpen, dc_pension_maxpen, dc_annuity_factor
- columns with most differing cells: pindex_realwage (326,746), wage (106,595), contrib_real_cum (105,159), pension_benefit_award (33,028), pension_benefit_last (33,028), reference_wage (31,660), pension_benefit (12,194), db_pension_benefit (12,194)
- largest relative difference in: pindex_realwage
