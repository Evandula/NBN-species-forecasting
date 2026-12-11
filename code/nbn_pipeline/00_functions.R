# =============================================================================
# 00  Helper functions used by more than one script
#
#   osgb_to_en()      National Grid reference -> south-west corner and size
#   place_records()   assigns NBN occurrence records to grid cells
#   read_species()    reads and cleans one species' NBN records
# =============================================================================

# ---- National Grid reference -> easting, northing (south-west corner), size ----
# Handles numeric references (ST66, SU1234) and tetrads (ST66D).
letter_index <- function(ch) {
  i <- vapply(ch, \(x) utf8ToInt(x) - 65L, integer(1), USE.NAMES = FALSE)
  ifelse(i > 7, i - 1L, i)                                  # the grid letters skip I
}

osgb_to_en <- function(gr) {
  gr  <- toupper(gsub(" ", "", gr))
  out <- data.frame(easting = rep(NA_real_, length(gr)), northing = NA_real_,
                    size = NA_real_)

  hundred <- function(g) {
    l1 <- letter_index(substr(g, 1, 1)); l2 <- letter_index(substr(g, 2, 2))
    cbind(((l1 - 2) %% 5) * 5 + (l2 %% 5), (19 - (l1 %/% 5) * 5) - (l2 %/% 5))
  }

  num <- grepl("^[A-HJ-Z]{2}[0-9]+$", gr) & nchar(gsub("[^0-9]", "", gr)) %% 2 == 0
  if (any(num)) {
    g <- gr[num]; h <- hundred(g)
    digits <- substr(g, 3, nchar(g)); half <- nchar(digits) / 2; scale <- 10^(5 - half)
    out$easting[num]  <- h[, 1] * 1e5 + as.numeric(substr(digits, 1, half)) * scale
    out$northing[num] <- h[, 2] * 1e5 + as.numeric(substr(digits, half + 1, 2 * half)) * scale
    out$size[num]     <- scale
  }

  tet <- grepl("^[A-HJ-Z]{2}[0-9]{2}[A-NP-Z]$", gr)
  if (any(tet)) {
    g <- gr[tet]; h <- hundred(g)
    i <- match(substr(g, 5, 5), strsplit("ABCDEFGHIJKLMNPQRSTUVWXYZ", "")[[1]]) - 1
    out$easting[tet]  <- h[, 1] * 1e5 + as.numeric(substr(g, 3, 3)) * 1e4 + (i %/% 5) * 2000
    out$northing[tet] <- h[, 2] * 1e5 + as.numeric(substr(g, 4, 4)) * 1e4 + (i %%  5) * 2000
    out$size[tet]     <- 2000
  }
  out
}

# ---- Read and clean one species' records -------------------------------------
# Verified, unique, located, uncertainty within COARSE_LIMIT, years in `years`.
# Returns points in British National Grid.
read_species <- function(years) {
  rec <- read.csv(REC_FILE) |>
    filter(Identification.verification.status %in% ACCEPTED) |>
    distinct(Occurrence.ID, .keep_all = TRUE) |>
    filter(Year %in% years,
           !is.na(Latitude..WGS84.), !is.na(Longitude..WGS84.),
           Coordinate.Uncertainty..m. <= COARSE_LIMIT)
  st_as_sf(rec, coords = c("Longitude..WGS84.", "Latitude..WGS84."), crs = 4326) |>
    st_transform(27700)
}

# ---- Assign records to grid cells ---------------------------------------------
# Records within FINE_LIMIT go to the cell containing their point (w = 1).
# Coarser records are stored at the centre of their 10 km square: the square is
# rebuilt and the record shared equally among the cells it overlaps by more
# than MIN_OVERLAP, or the single largest overlap if none does (w = 1 / cells).
# Returns one row per record and cell: .row (record), grid_id, w.
place_records <- function(pts, grid) {
  pts$.row <- seq_len(nrow(pts))
  unc <- pts$Coordinate.Uncertainty..m.

  fine <- st_join(pts[unc <= FINE_LIMIT, ".row"], grid[, "grid_id"], join = st_within) |>
    st_drop_geometry() |> filter(!is.na(grid_id)) |> mutate(w = 1)

  crs <- pts[unc > FINE_LIMIT, ".row"]
  if (nrow(crs) == 0) return(fine)

  boxes <- st_sf(.row = crs$.row,
                 geometry = st_buffer(st_geometry(crs), 5000, endCapStyle = "SQUARE"))
  ov    <- suppressWarnings(st_intersection(boxes, grid[, "grid_id"]))
  ov$a  <- as.numeric(st_area(ov))

  coarse <- st_drop_geometry(ov) |>
    group_by(.row) |> filter(a > MIN_OVERLAP | a == max(a)) |>
    mutate(w = 1 / n()) |> ungroup() |> select(.row, grid_id, w)

  bind_rows(fine, coarse)
}
