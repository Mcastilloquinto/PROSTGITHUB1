# Run comparison

- A: `build\stage\b6\runs` (MEX_golden01)
- B: `build\stage\b2\runs` (MEX_golden01)
- relative tolerance: 0

| file | rows A | rows B | common cols | only in A | only in B | cells differing | max abs diff | max rel diff | result |
|---|---|---|---|---|---|---|---|---|---|
| Affiliates-2025-2104.dta | 50,851 | 50,851 | 186 | 0 | 0 | 50,851 | 3832 | 0.00549 | DIFFERENT |
| Financing.csv | | | | | | 0 | 0 | 0 | **identical (bytes)** |
| Inyear-Affiliate-Reporting-Breakdowns.csv | | | | | | 0 | 0 | 0 | **identical (bytes)** |
| Inyear-Affiliate-Reporting-Totals.csv | | | | | | 0 | 0 | 0 | **identical (bytes)** |
| Inyear-Pensioner-Reporting-Breakdowns.csv | | | | | | 0 | 0 | 0 | **identical (bytes)** |
| Inyear-Pensioner-Reporting-Totals.csv | | | | | | 0 | 0 | 0 | **identical (bytes)** |
| Pensioners-2025-2104.csv | 117,949 | 117,949 | 76 | 0 | 0 | 62,899 | 3832 | 0.00549 | DIFFERENT |
| Pensioners-2025-2104.dta | 117,949 | 117,949 | 76 | 0 | 0 | 62,899 | 3832 | 0.00549 | DIFFERENT |


**Affiliates-2025-2104.dta**
- columns with most differing cells: id (50,851)
- largest relative difference in: id

**Pensioners-2025-2104.csv**
- columns with most differing cells: affiliate_id (62,899)
- largest relative difference in: affiliate_id

**Pensioners-2025-2104.dta**
- columns with most differing cells: affiliate_id (62,899)
- largest relative difference in: affiliate_id
