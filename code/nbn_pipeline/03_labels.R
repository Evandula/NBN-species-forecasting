# =============================================================================
# 03  Labels: was the species recorded in each cell in each year?
#
# From the raw NBN records of the focal species, 2005-2024. Records are placed
# with place_records() (00_functions.R).
#
# Input   NBN-atlas/species/<SPECIES>/records-2026-08-04.txt
# Output  effort/labels_<SPECIES>.csv   grid_id, year, recorded (0/1)
# =============================================================================
library(sf); library(dplyr); library(tidyr)
source("00_settings.R")

grid <- st_read(GRID_FILE, quiet = TRUE) |> st_transform(27700)
pts  <- read_species(START_YEAR:LAST_YEAR)
message("Records: ", nrow(pts), " | coarse: ",
        sum(pts$Coordinate.Uncertainty..m. > FINE_LIMIT))

hits <- place_records(pts, grid) |>
  mutate(year = pts$Year[.row]) |>
  distinct(grid_id, year)
message("Cell-years with a record: ", nrow(hits))

labels <- expand_grid(grid_id = grid$grid_id, year = START_YEAR:LAST_YEAR) |>
  left_join(mutate(hits, recorded = 1L), by = c("grid_id", "year")) |>
  mutate(recorded = coalesce(recorded, 0L))

print(aggregate(recorded ~ year, labels, sum))
write.csv(labels, species_file("labels"), row.names = FALSE)
