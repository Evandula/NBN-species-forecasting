# =============================================================================
# Predictor layer: water and coast per 5 km cell, from Ordnance Survey (run once)
#
#   pond_share      % of the cell under surface water (includes ponds)
#   dist_water_km   cell centre to nearest surface water
#   river_km        length of watercourse in the cell (network links through
#                   lakes excluded)
#   dist_river_km   cell centre to nearest watercourse
#   coastal         1 if the cell touches tidal water
#   dist_coast_km   cell centre to nearest tidal water
#
# Great Britain only (Northern Ireland excluded).
#
# Input   extra/opmplc_gpkg_gb/Data/opmplc_gb.gpkg   (OS OpenMap Local)
#         extra/oprvrs_gpkg_gb/Data/oprvrs_gb.gpkg   (OS Open Rivers)
# Output  extra/water_coast_5km.csv
# =============================================================================
library(sf); library(dplyr)
source("00_settings.R")

opm_file <- file.path(EXTRA_DIR, "opmplc_gpkg_gb/Data/opmplc_gb.gpkg")
riv_file <- file.path(EXTRA_DIR, "oprvrs_gpkg_gb/Data/oprvrs_gb.gpkg")

grid    <- st_read(GRID_5KM, quiet = TRUE) |> st_transform(27700)
grid    <- grid[!is.na(grid$Region) & grid$Region != "Northern Ireland", ]
centres <- st_centroid(st_geometry(grid))
out     <- data.frame(grid_id = grid$grid_id)

nearest_km <- function(layer) {
  i <- st_nearest_feature(centres, layer)
  as.numeric(st_distance(centres, st_geometry(layer)[i], by_element = TRUE)) / 1000
}

# ---- Surface water --------------------------------------------------------------
wat <- st_read(opm_file, layer = "surface_water_area", quiet = TRUE) |> st_make_valid()
ov  <- suppressWarnings(st_intersection(wat[, attr(wat, "sf_column")], grid[, "grid_id"]))
a   <- data.frame(grid_id = ov$grid_id, m2 = as.numeric(st_area(ov))) |>
  group_by(grid_id) |> summarise(m2 = sum(m2), .groups = "drop")
out <- out |> left_join(a, by = "grid_id") |>
  mutate(pond_share = 100 * coalesce(m2, 0) / 25e6) |> select(-m2)
out$dist_water_km <- nearest_km(wat)
rm(wat, ov, a); gc()

# ---- Watercourses ------------------------------------------------------------------
riv <- st_read(riv_file, layer = "watercourse_link", quiet = TRUE)
if ("fictitious" %in% names(riv))
  riv <- riv[!(riv$fictitious %in% c(TRUE, "true", "TRUE", 1)), ]

ov  <- suppressWarnings(st_intersection(riv[, attr(riv, "sf_column")], grid[, "grid_id"]))
l   <- data.frame(grid_id = ov$grid_id, m = as.numeric(st_length(ov))) |>
  group_by(grid_id) |> summarise(m = sum(m), .groups = "drop")
out <- out |> left_join(l, by = "grid_id") |>
  mutate(river_km = coalesce(m, 0) / 1000) |> select(-m)
out$dist_river_km <- nearest_km(riv)
rm(riv, ov, l); gc()

# ---- Coast --------------------------------------------------------------------------
tid <- st_read(opm_file, layer = "tidal_water", quiet = TRUE) |> st_make_valid()
out$coastal       <- as.integer(lengths(st_intersects(grid, tid)) > 0)
out$dist_coast_km <- nearest_km(tid)

print(summary(out))
write.csv(out, file.path(EXTRA_DIR, "water_coast_5km.csv"), row.names = FALSE)
