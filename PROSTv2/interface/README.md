# PROSTv2 run interface

A page in the browser for running the model without editing YAML files or using an AI assistant. It runs on the
user's own computer (a small Python server on `localhost`, nothing is sent anywhere).

## Start it

Double-click **`Start PROSTv2 interface.bat`** (in this folder). A black window opens (keep it open while you work)
and the browser shows the page at http://localhost:8765. Close the black window to stop it.

Or, from the PROSTv2 folder:

```
python interface/server.py
```

Needs: Python 3 with `pyyaml` and `jsonschema` (`python -m pip install pyyaml jsonschema`), and Stata. The first time,
check the Stata program under **Settings** (it is looked for in `C:\Program Files\Stata*`).

## Use it

1. **Scenario**: choose the scenario to start from (country baselines, test scenarios, the golden scenarios, and
   scenarios saved earlier from the page). Give the new scenario a name and a description. Change the settings: every
   option of the scenario schema is listed with its explanation; options not used yet are under *Add an option*;
   × removes an option (back to the model's default). Changed values are highlighted.
2. **Policy rules**: the main policy parameters of each scheme (contribution base and rates, eligibility ages and
   service, reference wage, accrual, minimum pension, indexation, adjustments; the other blocks are folded). A number
   with **by year** can be turned into a schedule (one row per year from which the value applies).
3. **Check and run**: the list of changes; **Check** runs the model's own validator and compiler on them without
   saving; **Save scenario** writes it; **Save and run** writes it and starts the run in the background.
4. **Runs and results**: the runs started from the page, their status (the last projection year reached), and for a
   finished run the main results of the Financing report (spending, contributions and balance as shares of GDP,
   spending as a share of the wage bill, contributors and pensioners) and the charts, when the run had *Charts* on.

## What it writes

It never changes an existing scenario, rules file, golden or input file.

| File | What |
|---|---|
| `scenarios/<COUNTRY>/user/<name>.yaml` | the scenario, with a header listing what was changed from the starting scenario |
| `scenarios/<COUNTRY>/user/rules_<name>.yaml` | a copy of the rules, only when policy values were changed (header lists the changes) |
| `build/interface/check/` | temporary copies for *Check* |
| `build/interface/runs.json` | the runs started from the page |
| `interface/settings.json` | the Stata program of this computer |

Runs go through `tests/run_staged.ps1` (a frozen copy of the engine). Outputs: the scenario's output folder; for
Mexico `World Bank\Mexico\Outputs\<tag>` and Albania `World Bank\Albania\Outputs\runs\<tag>` when the scenario
writes to `build/`; otherwise `build/stage/<tag>/runs`.

## Limits of this first version

- The policy editor changes values that the rules file already has, and adds rows to schedules; it does not add new
  blocks or schemes (edit the YAML for that, see `docs/`).
- Sources: a changed rule keeps the source of its block; the header of the rules copy records the change. Say in the
  description which reform the scenario is.
- One person per computer; the page is not meant to be shared on a network.
