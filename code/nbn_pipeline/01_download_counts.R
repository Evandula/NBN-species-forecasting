# =============================================================================
# 01  Download target-group record counts from the NBN Atlas
#
# For each year 2005-2024, counts of target-group records (focal species
# excluded) per 2 km square, from the NBN Atlas records web service:
#   group        target-group records per 2 km square
#   all          records of any taxon per 2 km square
#   month_01-12  target-group records per 2 km square, by month
#   group_10km   target-group records per 10 km square
#
# Output  effort/obs_2km/<SPECIES>/obs_<year>.csv, one file per year.
#         Years already saved are skipped, so an interrupted run can resume.
# Needs   internet access.
# =============================================================================
library(httr2)
source("00_settings.R")

nbn_facet <- function(fqs, facet) {
  resp <- request("https://records-ws.nbnatlas.org/occurrences/search") |>
    req_url_query(q = "*:*", fq = fqs, facets = facet,
                  flimit = -1, pageSize = 0, .multi = "explode") |>
    req_retry(max_tries = 3) |>
    req_perform() |>
    resp_body_json(simplifyVector = TRUE)
  r <- resp$facetResults$fieldResult[[1]]
  if (is.null(r) || NROW(r) == 0) return(NULL)
  r <- r[r$label != "Not supplied", c("label", "count")]
  if (nrow(r) == 0) NULL else r
}

no_focal <- sprintf('-taxon_name:"%s"', gsub("_", " ", SPECIES))

year_counts <- function(year) {
  base <- c(GROUP, no_focal, sprintf("year:%d", year))
  out  <- list()

  g <- nbn_facet(base, "grid_ref_2000")
  if (is.null(g)) return(NULL)
  out[[1]] <- data.frame(measure = "group", key = g$label, n = g$count)

  Sys.sleep(0.5)
  a <- nbn_facet(sprintf("year:%d", year), "grid_ref_2000")
  if (!is.null(a)) out[[2]] <- data.frame(measure = "all", key = a$label, n = a$count)

  for (m in 1:12) {
    Sys.sleep(0.5)
    mm <- nbn_facet(c(base, sprintf("month:%d", m)), "grid_ref_2000")
    if (!is.null(mm))
      out[[length(out) + 1]] <- data.frame(measure = sprintf("month_%02d", m),
                                           key = mm$label, n = mm$count)
  }

  Sys.sleep(0.5)
  t10 <- nbn_facet(base, "grid_ref_10000")
  if (!is.null(t10))
    out[[length(out) + 1]] <- data.frame(measure = "group_10km",
                                         key = t10$label, n = t10$count)
  do.call(rbind, out)
}

for (year in START_YEAR:LAST_YEAR) {
  f <- file.path(OBS_DIR, sprintf("obs_%d.csv", year))
  if (file.exists(f)) { message(year, ": already saved"); next }

  d <- tryCatch(year_counts(year), error = function(e) {
    message(year, ": FAILED, ", conditionMessage(e)); NULL })
  if (is.null(d)) next

  d$species <- SPECIES; d$year <- year
  write.csv(d, f, row.names = FALSE)
  message(year, ": ", sum(d$measure == "group"), " squares, ",
          sum(d$n[d$measure == "group"]), " records")
}
