# Run comparison

- A: `build\stage\b2\runs` (MEX_golden01)
- B: `build\stage\f10\runs` (MEX_golden01)
- relative tolerance: 0

| file | rows A | rows B | common cols | only in A | only in B | cells differing | max abs diff | max rel diff | result |
|---|---|---|---|---|---|---|---|---|---|
| Affiliates-2025-2104.dta | 50,851 | 50,851 | 186 | 0 | 0 | 498,723 | 169895 | 0.0528 | DIFFERENT |
| Financing.csv | 80 | 80 | 35 | 0 | 0 | 480 | 6.4998e+09 | 0.00176 | DIFFERENT |
| Inyear-Affiliate-Reporting-Breakdowns.csv | 1,723,137 | 1,723,137 | 26 | 0 | 0 | 245,078 | 4.5 | 1.26e-06 | DIFFERENT |
| Inyear-Affiliate-Reporting-Totals.csv | 80 | 80 | 27 | 0 | 0 | 11 | 0.04 | 1.4e-07 | DIFFERENT |
| Inyear-Pensioner-Reporting-Breakdowns.csv | 137,802 | 137,802 | 21 | 0 | 0 | 328,464 | 4.49298e+07 | 0.5 | DIFFERENT |
| Inyear-Pensioner-Reporting-Totals.csv | 80 | 80 | 21 | 0 | 0 | 412 | 4.49296e+07 | 0.00216 | DIFFERENT |
| Macro-assumptions.csv | - | yes | | | | | | | only in one run |
| Pensioners-2025-2104.csv | 117,949 | 117,949 | 76 | 0 | 0 | 559,904 | 14639.5 | 1 | DIFFERENT |
| Pensioners-2025-2104.dta | 117,949 | 117,949 | 76 | 0 | 0 | 562,228 | 14639.5 | 1 | DIFFERENT |


**Affiliates-2025-2104.dta**
- columns with most differing cells: db_annuity_factor (50,851), db_annuity_factor_next (50,851), debug_db_revalorization_rate (50,851), debug_mpi_rate (50,851), wage_growth (50,851), pindex_realwage (50,851), reference_wage (14,395), implicit_tax (14,102)
- largest relative difference in: db_annuity_factor

**Financing.csv**
- columns with most differing cells: wage_bill (80), contrib_wage_bill (80), spend_oldage (80), spending (80), balance (80), treasury_transfer (80)
- largest relative difference in: spend_oldage

**Inyear-Affiliate-Reporting-Breakdowns.csv**
- columns with most differing cells: wage (245,078)
- largest relative difference in: wage

**Inyear-Affiliate-Reporting-Totals.csv**
- columns with most differing cells: wage (11)
- largest relative difference in: wage

**Inyear-Pensioner-Reporting-Breakdowns.csv**
- columns with most differing cells: government_pension_subsidy (98,224), reference_wage (91,264), replacement_rate (65,021), income_adequacy (34,029), avg_pension (33,418), average_wage (5,925), has_min_pension (583)
- largest relative difference in: has_min_pension

**Inyear-Pensioner-Reporting-Totals.csv**
- columns with most differing cells: government_pension_subsidy (80), reference_wage (80), replacement_rate (79), avg_pension (76), income_adequacy (75), has_min_pension (17), average_wage (5)
- largest relative difference in: reference_wage

**Pensioners-2025-2104.csv**
- columns with most differing cells: pindex_realwage (117,949), debug_db_revalorization_rate (113,303), debug_mpi_rate (113,303), reference_wage (38,896), wage_ref (28,118), wage_retired (21,339), db_pension_minpen (18,821), dc_pension_minpen (16,447)
- largest relative difference in: db_gov_pension

**Pensioners-2025-2104.dta**
- columns with most differing cells: pindex_realwage (117,949), debug_db_revalorization_rate (113,303), debug_mpi_rate (113,303), reference_wage (39,260), wage_ref (28,461), wage_retired (21,590), db_pension_minpen (18,821), dc_pension_minpen (17,288)
- largest relative difference in: db_gov_pension
