# =============================================================================
# 00  Settings shared by every script
#
# The only file to edit. Set the data folder once, and the species before each
# run. Every other script sources this file, so run them all with this folder
# (code/nbn_pipeline) as the working directory.
# =============================================================================

DATA_DIR <- "C:/Users/BenavidesRiosE/Documents/data"   # folder holding the data
SPECIES  <- "Triturus_cristatus"                        # one of the nine, see below

# Euplagia_quadripunctaria, Fratercula_arctica, Haliaeetus_albicilla,
# Lutra_lutra, Pandion_haliaetus, Pipistrellus_pipistrellus,
# Sciurus_vulgaris, Triturus_cristatus, Vipera_berus

source("00_species_config.R")   # GROUP, REGION, ENFA_VARS for SPECIES
source("00_functions.R")        # helpers used by several scripts

# ---- Resolution: 10 km for the adder and the osprey, 5 km otherwise ----------
TEN_KM    <- SPECIES %in% c("Vipera_berus", "Pandion_haliaetus")
GRID_5KM  <- file.path(DATA_DIR, "env_predictors/uk_grid_5km.gpkg")
GRID_10KM <- file.path(DATA_DIR, "env_predictors/uk_grid_10km.gpkg")
LOOKUP_10 <- file.path(DATA_DIR, "env_predictors/grid10_lookup.csv")
GRID_FILE <- if (TEN_KM) GRID_10KM else GRID_5KM

# ---- Folders and species files -----------------------------------------------
EXTRA_DIR  <- file.path(DATA_DIR, "env_predictors/extra")   # predictor layers
EFFORT_DIR <- file.path(DATA_DIR, "effort")                 # per-species tables
OBS_DIR    <- file.path(EFFORT_DIR, "obs_2km", SPECIES)     # downloaded counts
PRED_DIR   <- file.path(DATA_DIR, "predictions")            # forecasts and scores
REC_FILE   <- file.path(DATA_DIR, "NBN-atlas/species", SPECIES,
                        "records-2026-08-04.txt")
for (d in c(EXTRA_DIR, EFFORT_DIR, OBS_DIR, PRED_DIR))
  dir.create(d, recursive = TRUE, showWarnings = FALSE)

species_file <- function(prefix)
  file.path(EFFORT_DIR, paste0(prefix, "_", SPECIES, ".csv"))

# ---- Time --------------------------------------------------------------------
START_YEAR  <- 2005        # first year of target-group counts
LAST_YEAR   <- 2024        # last complete year of records
GAP         <- 2           # a year is predicted from records ending GAP years earlier
RECENT      <- 5           # years counted as "recent"
PRED_YEARS  <- 2011:2026   # years for which predictors are built
TRAIN_YEARS <- 2011:2022
TEST_YEARS  <- 2023:2024
FORECAST    <- 2026

# ---- Record cleaning ---------------------------------------------------------
ACCEPTED     <- c("Accepted", "Accepted - considered correct", "Accepted - correct")
FINE_LIMIT   <- 5000       # m: records this precise are placed by their point
COARSE_LIMIT <- 10000      # m: records up to this are spread over their 10 km square
MIN_OVERLAP  <- 5e6        # m2: smallest overlap credited to a cell

message("=== ", SPECIES, " | region ", REGION, " | ",
        if (TEN_KM) "10 km" else "5 km", " ===")
