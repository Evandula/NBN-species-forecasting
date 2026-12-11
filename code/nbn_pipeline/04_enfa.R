# =============================================================================
# 04  Environmental plausibility (ENFA), one value per cell
#
# Presences: the species' records 2000-2010, weighted as in place_records().
# Background: cells with target-group records in at least SEARCH_MIN years of
# 2005-2010.
# Variables: the four in ENFA_VARS, from the contest gridded predictors
# (averaged 2000-2010) and the layers built in predictors/. For 10 km species
# the 5 km values are averaged into 10 km cells.
#
# suitability = 1 - pchisq(D2, df = 4), where D2 is the Mahalanobis distance of
# a cell from the species' mean, scaled by the species' covariance.
#
# Input   gridded/gridden_env_<year>.txt, extra/landcover_5km.csv,
#         extra/water_coast_5km.csv, extra/steep_5km.csv, effort/obs_2km/<SPECIES>/
# Output  effort/enfa_<SPECIES>.csv   grid_id, enfa_suitability
# =============================================================================
library(sf); library(dplyr); library(tidyr)
source("00_settings.R")

ENFA_YEARS   <- 2000:2010
SEARCH_YEARS <- 2005:2010
SEARCH_MIN   <- 2

message("ENFA variables: ", paste(ENFA_VARS, collapse = ", "))

# ---- Environment table -------------------------------------------------------------
env_patt  <- file.path(DATA_DIR, "env_predictors/gridded/gridden_env_%d.txt")
grid_vars <- setdiff(names(read.csv(sprintf(env_patt, ENFA_YEARS[1]))),
                     c("grid_id", "Region", "Longitude..WGS84.", "Latitude..WGS84.",
                       "env_year", "anthrop_lu", "nature_lu"))

env <- bind_rows(lapply(ENFA_YEARS, \(y)
                        read.csv(sprintf(env_patt, y))[, c("grid_id", grid_vars)])) |>
  group_by(grid_id) |>
  summarise(across(everything(), \(v) mean(v, na.rm = TRUE)), .groups = "drop") |>
  left_join(read.csv(file.path(EXTRA_DIR, "landcover_5km.csv")),   by = "grid_id") |>
  left_join(read.csv(file.path(EXTRA_DIR, "water_coast_5km.csv")), by = "grid_id") |>
  left_join(read.csv(file.path(EXTRA_DIR, "steep_5km.csv"))[, c("grid_id", "steep_share")],
            by = "grid_id")

if (TEN_KM) {
  env <- env |>
    rename(grid_id_5km = grid_id) |>
    left_join(read.csv(LOOKUP_10), by = "grid_id_5km") |>
    filter(!is.na(grid_id)) |>
    group_by(grid_id) |>
    summarise(across(-grid_id_5km, \(v) mean(v, na.rm = TRUE)), .groups = "drop")
}

missing <- setdiff(ENFA_VARS, names(env))
if (length(missing)) stop("not in the table: ", paste(missing, collapse = ", "))

env <- env[, c("grid_id", ENFA_VARS)] |> filter(if_all(all_of(ENFA_VARS), is.finite))
message("Cells with all variables: ", nrow(env))

# ---- Presences ---------------------------------------------------------------------------
grid <- st_read(GRID_FILE, quiet = TRUE) |> st_transform(27700)
pts  <- read_species(ENFA_YEARS)

pres <- place_records(pts, grid) |>
  group_by(grid_id) |> summarise(w = sum(w), .groups = "drop")
message("Presence cells: ", nrow(pres))

# ---- Background: searched cells ----------------------------------------------------------
searched <- bind_rows(lapply(SEARCH_YEARS, \(y) {
  f <- file.path(OBS_DIR, sprintf("obs_%d.csv", y))
  if (!file.exists(f)) return(NULL)
  read.csv(f) |> filter(measure == "group") |> distinct(key) |> mutate(year = y)
}))

xy <- osgb_to_en(searched$key)
ok <- !is.na(xy$easting) & xy$size == 2000
searched <- searched[ok, ]
centres  <- st_as_sf(data.frame(e = xy$easting[ok] + 1000, n = xy$northing[ok] + 1000),
                     coords = c("e", "n"), crs = 27700)
inside   <- st_within(centres, grid)
searched$grid_id <- grid$grid_id[vapply(inside, \(i) if (length(i)) i[1] else NA_integer_,
                                        integer(1))]

bg_cells <- searched |> filter(!is.na(grid_id)) |>
  distinct(grid_id, year) |> count(grid_id) |> filter(n >= SEARCH_MIN) |> pull(grid_id)
message("Background cells: ", length(bg_cells))

# ---- ENFA --------------------------------------------------------------------------------
bg  <- env |> filter(grid_id %in% bg_cells)
Z   <- scale(as.matrix(bg[, ENFA_VARS]))
ctr <- attr(Z, "scaled:center"); scl <- attr(Z, "scaled:scale")
if (any(scl == 0)) stop("no variation across the background: ",
                        paste(ENFA_VARS[scl == 0], collapse = ", "))

w <- pres$w[match(bg$grid_id, pres$grid_id)]; w[is.na(w)] <- 0
if (sum(w) == 0) stop("no presence cells inside the background")
w <- w / sum(w)

m  <- as.vector(t(Z) %*% w)                      # species mean (marginality vector)
Rg <- cov(Z)                                     # background covariance
Rs <- t(Z) %*% (w * Z) - m %*% t(m)              # species covariance

message("Marginality: ", round(sqrt(sum(m^2)), 2),
        " | specialisation: ", round(sqrt(mean(diag(Rg)) / mean(diag(Rs))), 2))

Zall <- scale(as.matrix(env[, ENFA_VARS]), center = ctr, scale = scl)
d    <- sweep(Zall, 2, m)
D2   <- rowSums((d %*% solve(Rs)) * d)

out <- data.frame(grid_id = env$grid_id,
                  enfa_suitability = 1 - pchisq(D2, df = length(ENFA_VARS)))
print(summary(out$enfa_suitability))
write.csv(out, species_file("enfa"), row.names = FALSE)
