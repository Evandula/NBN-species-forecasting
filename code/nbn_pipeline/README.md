# NBN species forecasting – pipeline

Forecasts the probability that each of nine species is recorded in each grid cell of its target region in 2026, from the observation system reconstructed from NBN Atlas records, an ENFA environmental filter, and the species' own recording history.

## How to run

1. Set `DATA_DIR` in `00_settings.R`.
2. Run all scripts with this folder (`code/nbn_pipeline`) as the working directory: `setwd()` to it before running.
3. Once: `00_grid_10km.R`, then the three scripts in `predictors/`.
4. For each species: set `SPECIES` in `00_settings.R`, then run `01` to `06` in order.

| Script | Does | Writes |
|---|---|---|
| `00_settings.R` | data folder, species, shared settings | – |
| `00_species_config.R` | target group, region, ENFA variables per species | – |
| `00_functions.R` | grid references, record placement, record cleaning | – |
| `00_grid_10km.R` | 10 km grid from the contest 5 km grid | `uk_grid_10km.gpkg`, `grid10_lookup.csv` |
| `predictors/landcover.R` | land cover shares, CORINE 2006 | `extra/landcover_5km.csv` |
| `predictors/water_coast.R` | water, rivers and coast, Ordnance Survey | `extra/water_coast_5km.csv` |
| `predictors/steep_ground.R` | share of steep ground, Copernicus GLO-30 | `extra/steep_5km.csv` |
| `01_download_counts.R` | target-group counts per 2 km square from the NBN Atlas (needs internet) | `effort/obs_2km/<SPECIES>/` |
| `02_observation_system.R` | nine observation-system variables | `effort/obs_system_<SPECIES>.csv` |
| `03_labels.R` | recorded / not recorded per cell and year | `effort/labels_<SPECIES>.csv` |
| `04_enfa.R` | environmental plausibility surface | `effort/enfa_<SPECIES>.csv` |
| `05_species_history.R` | years since last record, recent records nearby | `effort/focal_history_<SPECIES>.csv` |
| `06_fit_forecast.R` | fit, validate, score, forecast 2026 | `predictions/` |

## Data (paths relative to `DATA_DIR`)

From the contest repository:
- `env_predictors/uk_grid_5km.gpkg`
- `env_predictors/gridded/gridden_env_<year>.txt` (2000–2010)
- `NBN-atlas/species/<SPECIES>/records-2026-08-04.txt`

External downloads:
- CORINE Land Cover 2006, UK: `env_predictors/extra/Corine_UK_06/data/CLC06_UK.shp`
- OS OpenMap Local, GB: `env_predictors/extra/opmplc_gpkg_gb/Data/opmplc_gb.gpkg`
- OS Open Rivers, GB: `env_predictors/extra/oprvrs_gpkg_gb/Data/oprvrs_gb.gpkg`
- Copernicus GLO-30 DEM, as slope in degrees, British National Grid, sea masked: `dem/Copernicus_GB_bng-SLOPE_land.tif`

## Derived layers included

`derived/` holds the predictor layers and the 10 km grid already built by
`predictors/` and `00_grid_10km.R`. Copy its contents into `DATA_DIR` to skip
those steps.

These are per-cell summaries of: CORINE Land Cover 2006 (© European Union,
Copernicus Land Monitoring Service); OS OpenMap Local and OS Open Rivers
(contains OS data © Crown copyright and database right, Open Government
Licence); Copernicus GLO-30 DEM (© DLR e.V. and Airbus Defence and Space,
provided under COPERNICUS by the European Union and ESA).

R packages: sf, dplyr, tidyr, terra, httr2, dbarts, ranger, xgboost.
