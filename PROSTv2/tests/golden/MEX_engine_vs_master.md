# Run comparison

- A: `C:\Users\Duncan\OneDrive\World Bank\PROSTv2\tests\golden\MEX` (MEX_golden)
- B: `C:\Users\Duncan\AppData\Local\Temp\claude\604faaf73b5afff6\aa37f66a-85e2-43af-bae5-af4c9760e983\scratchpad\MEX_master` (MEX_master)
- relative tolerance: 0

| file | rows A | rows B | common cols | only in A | only in B | cells differing | max abs diff | max rel diff | result |
|---|---|---|---|---|---|---|---|---|---|
| Affiliates-2025-2104.dta | 508,215 | 508,215 | 184 | 2 | 0 | 0 | 0 | 0 | **identical (contents)** |
| Financing.csv | yes | - | | | | | | | only in one run |
| Inyear-Affiliate-Reporting-Breakdowns.csv | | | | | | 0 | 0 | 0 | **identical (bytes)** |
| Inyear-Affiliate-Reporting-Totals.csv | | | | | | 0 | 0 | 0 | **identical (bytes)** |
| Inyear-Pensioner-Reporting-Breakdowns.csv | | | | | | 0 | 0 | 0 | **identical (bytes)** |
| Inyear-Pensioner-Reporting-Totals.csv | | | | | | 0 | 0 | 0 | **identical (bytes)** |
| Pensioners-2025-2104.csv | 1,179,962 | 1,179,962 | 67 | 9 | 0 | 0 | 0 | 0 | **identical (contents)** |
| Pensioners-2025-2104.dta | 1,179,962 | 1,179,962 | 67 | 9 | 0 | 0 | 0 | 0 | **identical (contents)** |


**Affiliates-2025-2104.dta**
- only in A: los_post, contrib_real_cum

**Pensioners-2025-2104.csv**
- only in A: surv_end_age, surv_end_year, pension_benefit_award, pension_age_award, pension_benefit_last, pension_end_year, pension_end_reason, contrib_real_cum, hire_year

**Pensioners-2025-2104.dta**
- only in A: surv_end_age, surv_end_year, pension_benefit_award, pension_age_award, pension_benefit_last, pension_end_year, pension_end_reason, contrib_real_cum, hire_year
