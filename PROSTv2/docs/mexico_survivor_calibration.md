# Mexico: family settings of the survivor block

Built by `tools/calibrate_survivor_settings_MEX.py` from table V.8 of the IMSS valuation of the Invalidity and Life
Insurance at 31 December 2022 (`va-siv-2022.pdf`, page 56 of the document). Method and assumptions: see the script.

| Per death of | spouses | orphans | parents | mean age of spouse | mean age of parent | students / children |
|---|---|---|---|---|---|---|
| an insured man | 0.7914 | 1.0558 | 0.1610 | 43.2 | 57.9 | 0.29 |
| an insured woman | 0.4829 | 0.7565 | 0.2591 | 49.5 | 60.9 | 0.38 |
| combined (60.7% men) | 0.6702 | 0.9382 | 0.1995 | 45.7 | 59.1 | 0.33 |

Settings for `survivor_behaviour` of the Mexican scenario:

```yaml
  claim_rate: 0.6702
  multi_survivor_share: 0.7
  children_per_family: 2
  orphan_only_share: 0
  parents_only_rate: 0.1995
  parents_per_family: 1
  student_share: 0.33
```

Deaths in service at 50 or older (`older_deaths`, decision of 17 Nov 2026): a spouse with the same probability, no
children under 16, and parents aged 72 and over only: 0.0163 per deceased man, 0.0439 per deceased woman,
0.0271 combined.

```yaml
  older_deaths: {from_age: 50, multi_survivor_share: 0, orphan_only_share: 0, parents_only_rate: 0.0271}
```

Deaths of old-age pensioners (`pensioner_deaths`): not from this table. A spouse only, with probability 0.43 = DB
widow(er) pensions that end in a year (about 53,900 of 1.11 million, by the mortality table) per death of a DB old-age
pensioner (about 126,100), from the base-year stocks in the client's aggregated data
(`MEX\1 Input from client - aggregated data.xlsx`, sheet RAW); see `tools/one_off/survivors_pensioner_claim_rate.py`.

Assumed, not from the table: two children in a family with children; one parent in a parents-only family; no
children without a surviving parent (the table does not separate them); the age gap between the deceased and the
spouse (the table has no age of the deceased).
