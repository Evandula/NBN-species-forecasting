# =============================================================================
# 00  10 km grid (run once)
#
# Merges the contest 5 km grid into 10 km cells, drawn from the corner of the
# contest grid so that each 10 km cell holds four whole 5 km cells. Used for
# the adder and the osprey.
#
# Input   uk_grid_5km.gpkg
# Output  uk_grid_10km.gpkg   10 km cells; region = most common among its 5 km cells
#         grid10_lookup.csv   5 km grid_id -> 10 km grid_id
# =============================================================================
library(sf); library(dplyr)
source("00_settings.R")

g5 <- st_read(GRID_5KM, quiet = TRUE) |> st_transform(27700)

g10 <- st_make_grid(g5, cellsize = 10000)
g10 <- st_sf(grid_id = seq_along(g10), geometry = g10)

idx  <- st_within(st_centroid(st_geometry(g5)), g10)
look <- data.frame(grid_id_5km = g5$grid_id,
                   grid_id = vapply(idx, \(i) if (length(i)) i[1] else NA_integer_,
                                    integer(1)))

reg <- data.frame(grid_id = look$grid_id, Region = g5$Region) |>
  filter(!is.na(grid_id), !is.na(Region)) |>
  count(grid_id, Region) |>
  group_by(grid_id) |> slice_max(n, n = 1, with_ties = FALSE) |> ungroup() |>
  select(grid_id, Region)

g10 <- g10 |> left_join(reg, by = "grid_id")
g10 <- g10[!is.na(g10$Region), ]          # drop boxes with no land

message("10 km cells: ", nrow(g10))
print(table(g10$Region))
st_write(g10, GRID_10KM, delete_dsn = TRUE, quiet = TRUE)
write.csv(look, LOOKUP_10, row.names = FALSE)
