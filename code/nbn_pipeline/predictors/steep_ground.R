# =============================================================================
# Predictor layer: steep ground per 5 km cell, from Copernicus GLO-30 (run once)
#
#   steep_share   % of the land in the cell on slopes of 15-45 degrees
#
# Input   dem/Copernicus_GB_bng-SLOPE_land.tif
#         slope in degrees from the Copernicus GLO-30 DEM, in British National
#         Grid, with the sea masked (NA)
# Output  extra/steep_5km.csv
# =============================================================================
library(terra); library(sf)
source("00_settings.R")

slope_file  <- file.path(DATA_DIR, "dem/Copernicus_GB_bng-SLOPE_land.tif")
STEEP_RANGE <- c(15, 45)   # degrees
AGG_FACT    <- 5           # 30 m -> 150 m before extraction, to limit memory

grid <- st_read(GRID_5KM, quiet = TRUE) |> st_transform(27700)
grid <- grid[!is.na(grid$Region) & grid$Region != "Northern Ireland", ]

slope <- rast(slope_file)
steep <- ifel(slope >= STEEP_RANGE[1] & slope <= STEEP_RANGE[2], 1, 0)   # NA over sea
steep <- aggregate(steep, fact = AGG_FACT, fun = "mean", na.rm = TRUE)

ss  <- terra::extract(steep, vect(grid), fun = "mean", na.rm = TRUE)[, 2]
out <- data.frame(grid_id = grid$grid_id, steep_share = 100 * ss)

print(summary(out$steep_share))
write.csv(out, file.path(EXTRA_DIR, "steep_5km.csv"), row.names = FALSE)
