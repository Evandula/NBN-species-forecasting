# =============================================================================
# 02  Observation-system variables, per cell and predicted year
#
# From the target-group counts of 01. Each 2 km square is shared among the
# cells it overlaps, in proportion to area. For each predicted year, variables
# use records from START_YEAR to GAP years before that year:
#
#   effort             log(1 + target-group records)
#   coverage           2 km squares ever recorded, weighted by area in the cell
#   patchiness         share of records from the busiest 2 km square
#   relevance_ratio    target-group records / records of any taxon
#   months_recorded    mean number of months per year with a record
#   regularity         share of years with a record
#   recent_regularity  share of the last RECENT years with a record
#   years_since        years since the last record (window length if never)
#   coarse_share       share of records in the surrounding 10 km square not
#                      placed at 2 km
#
# Input   effort/obs_2km/<SPECIES>/
# Output  effort/obs_system_<SPECIES>.csv
# =============================================================================
library(sf); library(dplyr); library(tidyr)
source("00_settings.R")

raw <- bind_rows(lapply(list.files(OBS_DIR, full.names = TRUE), read.csv)) |>
  filter(year >= START_YEAR)
message("Years: ", min(raw$year), " to ", max(raw$year))

grid <- st_read(GRID_FILE, quiet = TRUE) |> st_transform(27700)

# ---- Share each 2 km square among the cells it overlaps -----------------------
squares <- raw |> filter(measure != "group_10km") |> distinct(key) |> pull(key)
sq_xy   <- osgb_to_en(squares)
keep    <- !is.na(sq_xy$easting) & sq_xy$size == 2000
message("2 km squares placed: ", sum(keep), " of ", length(squares))

sq_poly <- st_sf(key = squares[keep],
                 geometry = st_sfc(lapply(which(keep), function(i) {
                   e <- sq_xy$easting[i]; n <- sq_xy$northing[i]
                   st_polygon(list(cbind(c(e, e + 2000, e + 2000, e, e),
                                         c(n, n, n + 2000, n + 2000, n))))
                 }), crs = 27700))

ov <- suppressWarnings(st_intersection(sq_poly, grid[, "grid_id"]))
ov$share <- as.numeric(st_area(ov)) / 4e6                 # 2 km square = 4e6 m2
link <- st_drop_geometry(ov)[, c("key", "grid_id", "share")]
link <- link[link$share > 0.001, ]

# ---- One row per cell and year -------------------------------------------------
counts <- raw |> filter(measure != "group_10km") |>
  inner_join(link, by = "key", relationship = "many-to-many")

yearly <- counts |>
  group_by(grid_id, year) |>
  summarise(
    records     = sum(n[measure == "group"] * share[measure == "group"]),
    all_records = sum(n[measure == "all"]   * share[measure == "all"]),
    months      = n_distinct(measure[grepl("^month_", measure)]),
    .groups = "drop")

# Coarse share: cells are matched to National Grid 10 km squares by their centre
h10    <- raw |> filter(measure == "group_10km")
h10_xy <- osgb_to_en(h10$key)
ok     <- !is.na(h10_xy$easting)
h10    <- h10[ok, ]
h10$ix <- floor(h10_xy$easting[ok]  / 10000)
h10$iy <- floor(h10_xy$northing[ok] / 10000)

cell_xy <- st_coordinates(st_centroid(st_geometry(grid)))
cell10  <- data.frame(grid_id = grid$grid_id,
                      ix = floor(cell_xy[, 1] / 10000), iy = floor(cell_xy[, 2] / 10000))

placed10 <- counts |> filter(measure == "group") |>
  left_join(cell10, by = "grid_id") |>
  group_by(year, ix, iy) |> summarise(placed = sum(n * share), .groups = "drop")

coarse <- h10 |> group_by(year, ix, iy) |> summarise(total = sum(n), .groups = "drop") |>
  left_join(placed10, by = c("year", "ix", "iy")) |>
  mutate(placed = coalesce(placed, 0),
         coarse_share = pmax(0, pmin(1, 1 - placed / pmax(total, 1)))) |>
  select(year, ix, iy, coarse_share)

yearly <- yearly |> left_join(cell10, by = "grid_id") |>
  left_join(coarse, by = c("year", "ix", "iy")) |>
  select(-ix, -iy)

full <- expand_grid(grid_id = grid$grid_id, year = sort(unique(raw$year))) |>
  left_join(yearly, by = c("grid_id", "year")) |>
  mutate(across(c(records, all_records, months), \(v) coalesce(v, 0)),
         coarse_share = coalesce(coarse_share, 0))

tet <- counts |> filter(measure == "group") |>
  group_by(grid_id, key, year) |> summarise(n = sum(n * share), .groups = "drop")

# ---- Variables for each predicted year ------------------------------------------
build_year <- function(py) {
  end <- py - GAP
  if (end < START_YEAR + 2) return(NULL)
  yrs <- START_YEAR:end
  n_y <- length(yrs)

  w <- full |> filter(year %in% yrs)
  t <- tet  |> filter(year %in% yrs)

  cov_patch <- t |> group_by(grid_id, key) |>
    summarise(n = sum(n), .groups = "drop_last") |>
    summarise(patchiness = max(n) / pmax(sum(n), 1), .groups = "drop")

  cov_ever <- t |> distinct(grid_id, key) |>
    left_join(distinct(link, key, grid_id, share), by = c("grid_id", "key")) |>
    group_by(grid_id) |> summarise(coverage = sum(share), .groups = "drop")

  last <- w |> filter(records > 0) |>
    group_by(grid_id) |> summarise(last_year = max(year), .groups = "drop")

  w |> group_by(grid_id) |>
    summarise(
      effort            = log1p(sum(records)),
      relevance_ratio   = sum(records) / pmax(sum(all_records), 1),
      months_recorded   = mean(months),
      regularity        = sum(records > 0) / n_y,
      recent_regularity = sum(records > 0 & year > end - RECENT) / RECENT,
      coarse_share      = mean(coarse_share),
      .groups = "drop") |>
    left_join(cov_ever,  by = "grid_id") |>
    left_join(cov_patch, by = "grid_id") |>
    left_join(last,      by = "grid_id") |>
    mutate(coverage    = coalesce(coverage, 0),
           patchiness  = coalesce(patchiness, 0),
           years_since = coalesce(end - last_year, n_y),
           pred_year   = py) |>
    select(-last_year)
}

obs <- bind_rows(lapply(PRED_YEARS, build_year))
message("Rows: ", nrow(obs))
write.csv(obs, species_file("obs_system"), row.names = FALSE)
