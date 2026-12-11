# =============================================================================
# Predictor layer: land cover per 5 km cell, from CORINE 2006 (run once)
#
#   broadleaf, conifer, mixed, woodland   % of the cell (woodland = sum of the three)
#   urban                                 % under artificial surfaces
#   heath                                 % under heath, moor and natural grassland
#   wetland, water, marine                % under each (CORINE minimum unit 25 ha)
#
# Input   extra/Corine_UK_06/data/CLC06_UK.shp
# Output  extra/landcover_5km.csv
# =============================================================================
library(sf); library(dplyr); library(tidyr)
source("00_settings.R")

clc_file <- file.path(EXTRA_DIR, "Corine_UK_06/data/CLC06_UK.shp")

GROUPS <- list(
  broadleaf = 311,
  conifer   = 312,
  mixed     = 313,
  urban     = c(111, 112, 121, 122, 123, 124, 131, 132, 133, 141, 142),
  heath     = c(321, 322, 324),
  wetland   = c(411, 412),
  water     = c(511, 512),
  marine    = c(521, 522, 523)
)

clc <- st_read(clc_file, quiet = TRUE)
code_col <- grep("^(CODE|CLC)", names(clc), value = TRUE, ignore.case = TRUE)[1]
if (is.na(code_col)) stop("class-code column not found: ", paste(names(clc), collapse = ", "))
clc$code <- as.integer(as.character(clc[[code_col]]))

grid <- st_read(GRID_5KM, quiet = TRUE) |> st_transform(27700)
clc  <- st_transform(clc, 27700) |> st_make_valid()

share_of <- function(codes, label) {
  sel <- clc[clc$code %in% codes, ]
  if (nrow(sel) == 0) return(setNames(data.frame(grid$grid_id, 0), c("grid_id", label)))
  ov <- suppressWarnings(st_intersection(grid[, "grid_id"], st_union(st_geometry(sel))))
  a  <- data.frame(grid_id = ov$grid_id, v = 100 * as.numeric(st_area(ov)) / 25e6) |>
    group_by(grid_id) |> summarise(v = sum(v), .groups = "drop")
  out <- data.frame(grid_id = grid$grid_id) |>
    left_join(a, by = "grid_id") |> mutate(v = coalesce(v, 0))
  setNames(out, c("grid_id", label))
}

lc <- Reduce(function(a, b) left_join(a, b, by = "grid_id"),
             lapply(names(GROUPS), \(g) share_of(GROUPS[[g]], g))) |>
  mutate(woodland = broadleaf + conifer + mixed)

message("Mean woodland share: ", round(mean(lc$woodland), 1), "% (about 13% expected for GB)")
write.csv(lc, file.path(EXTRA_DIR, "landcover_5km.csv"), row.names = FALSE)
