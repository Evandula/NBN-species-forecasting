# =============================================================================
# 05  Species history, per cell and predicted year
#
# From the labels of 03, using years from START_YEAR to GAP years before the
# predicted year:
#   years_since_focal  years since the species was last recorded in the cell,
#                      capped at CAP_FOCAL ("CAP_FOCAL or more, or never")
#   neighbours_recent  number of other cells within RADIUS_M with a record in
#                      the last RECENT years
#
# Input   effort/labels_<SPECIES>.csv
# Output  effort/focal_history_<SPECIES>.csv
# =============================================================================
library(sf); library(dplyr)
source("00_settings.R")

RADIUS_M  <- 25000
CAP_FOCAL <- 15

grid <- st_read(GRID_FILE, quiet = TRUE) |> st_transform(27700)
lab  <- read.csv(species_file("labels")) |> filter(year >= START_YEAR)

ids <- grid$grid_id
pos <- setNames(seq_along(ids), ids)

centres <- st_centroid(st_geometry(grid))
nb <- st_is_within_distance(centres, centres, RADIUS_M)
nb <- lapply(seq_along(nb), function(i) setdiff(nb[[i]], i))

rec_by_year <- lab |> filter(recorded == 1) |>
  group_by(year) |> summarise(cells = list(pos[as.character(grid_id)]), .groups = "drop")
has_record <- setNames(rec_by_year$cells, rec_by_year$year)

build_year <- function(py) {
  end <- py - GAP

  last <- rep(NA_integer_, length(ids))
  for (y in START_YEAR:end) {
    cs <- has_record[[as.character(y)]]
    if (!is.null(cs)) last[cs] <- y
  }
  years_since_focal <- pmin(ifelse(is.na(last), CAP_FOCAL, end - last), CAP_FOCAL)

  win <- max(START_YEAR, end - RECENT + 1):end
  flag <- logical(length(ids))
  flag[unique(unlist(has_record[as.character(win)]))] <- TRUE
  neighbours_recent <- vapply(nb, function(j) sum(flag[j]), integer(1))

  data.frame(grid_id = ids, pred_year = py,
             years_since_focal = years_since_focal,
             neighbours_recent = neighbours_recent)
}

focal <- bind_rows(lapply(PRED_YEARS, build_year))
message("Rows: ", nrow(focal))
write.csv(focal, species_file("focal_history"), row.names = FALSE)
