# =============================================================================
# Figure: 2026 forecasts for the nine species (run after 06 for all nine)
#
# One panel per species: ensemble probability of a record in 2026 in its
# target region, on one shared colour scale. Cells recorded in 2023-2024 are
# outlined.
#
# Input   predictions/forecast_<species>_2026_<Region>.csv
#         predictions/validation_<SPECIES>.csv
# Output  predictions/figure_forecasts_2026.png
# =============================================================================
library(sf); library(dplyr)
source("00_settings.R")

g5  <- st_read(GRID_5KM,  quiet = TRUE) |> st_transform(27700)
g10 <- st_read(GRID_10KM, quiet = TRUE) |> st_transform(27700)

BRK <- c(0, 0.01, 0.05, 0.1, 0.2, 0.3, 0.5, 0.7, 1)
PAL <- hcl.colors(length(BRK) - 1, "YlOrRd", rev = TRUE)

panel <- function(sp) {
  reg  <- SPECIES_CONFIG[[sp]]$region
  grid <- if (sp %in% c("Vipera_berus", "Pandion_haliaetus")) g10 else g5

  fc <- read.csv(file.path(PRED_DIR, sprintf("forecast_%s_2026_%s.csv",
                                             tolower(sp), gsub(" ", "_", reg))))
  v  <- read.csv(file.path(PRED_DIR, paste0("validation_", sp, ".csv")))
  hits <- unique(v$grid_id[v$recorded == 1 & v$Region == reg])

  m <- merge(grid[, "grid_id"], fc[, c("grid_id", "occurrence_probability_2026")],
             by = "grid_id")
  col <- PAL[cut(m$occurrence_probability_2026, BRK, include.lowest = TRUE, labels = FALSE)]

  plot(st_geometry(m), col = col, border = NA,
       main = gsub("_", " ", sp), font.main = 3, cex.main = 1)
  plot(st_geometry(m[m$grid_id %in% hits, ]), add = TRUE, border = "black", lwd = 0.4)
}

draw <- function() {
  layout(matrix(c(1:9, 10, 10, 10), nrow = 4, byrow = TRUE),
         heights = c(1, 1, 1, 0.25))
  par(mar = c(0.5, 0.5, 2, 0.5))
  for (sp in names(SPECIES_CONFIG)) panel(sp)
  par(mar = c(0, 0, 0, 0)); plot.new()
  legend("center", legend = paste0(head(BRK, -1), "-", BRK[-1]), fill = PAL,
         horiz = TRUE, bty = "n", cex = 0.85,
         title = "Probability of a record in 2026")
}

draw()
out <- file.path(PRED_DIR, "figure_forecasts_2026.png")
png(out, width = 2400, height = 2700, res = 220); draw(); dev.off()
message("Figure written: ", out)
