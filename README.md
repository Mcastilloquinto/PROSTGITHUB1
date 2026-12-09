# PROST2 project

Code of PROSTv2, the World Bank's pension microsimulation model, and the pre-processing steps that build its inputs
for Mexico, Mozambique and Albania. **The repository holds code only: no input data and no results** (they stay on the
team's shared drive; see "Data" below).

| Folder | What |
|---|---|
| `PROSTv2/` | The model: Stata engine (`engine/`, `run_model.do`), policy rules (`rules/<country>/rules.yaml`), scenarios (`scenarios/`), schemas, compiler and tools (`tools/`), tests (`tests/`), documentation (`docs/`, `CHANGELOG.md`) and the run interface (`interface/`). Start with `PROSTv2/CLAUDE.md` and `PROSTv2/docs/`. |
| `PROSTv2/interface/` | A browser page to choose a scenario, change its settings and policy rules, and run the model: double-click `Start PROSTv2 interface.bat` (see its README). |
| `Mexico/Code/` | Mexican pre-processing steps (numbered; outputs go to `Mexico/Inputs`). |
| `Albania/Code/` | Albanian pre-processing steps (read `Albania/Data`, write `Albania/Inputs`). |
| `Mozambique/Code/` | Mozambican pre-processing steps (`00…`–`11…`) and the earlier stand-alone model scripts (read `Mozambique/Data`, write `Mozambique/Inputs`). |
| `Mozambique/Docs/` | The Mozambican data-preparation notes (`*.md`). |

## Data

The folder layout the code expects, next to `PROSTv2/` (not in the repository):

```
World Bank/
  PROSTv2/                 engine (this repository)
  Mexico/Inputs, Outputs   Mexican inputs and results
  Albania/Data, Inputs, Outputs
  Mozambique/Data, Inputs, Outputs
```

Scenario files name their input folder relative to `PROSTv2/` (for example `../Mexico/Inputs`). The regression tests
(`PROSTv2/tests/run_all.ps1`) also need the frozen test inputs and golden outputs under `PROSTv2/tests/golden/`,
which are not in the repository: copy them from the shared drive.

## Requirements

Stata 18 or later (StataNow 19 used), Python 3 with `pyyaml`, `jsonschema` and `pandas`.
