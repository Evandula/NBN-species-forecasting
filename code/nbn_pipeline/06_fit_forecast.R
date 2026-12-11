# =============================================================================
# 06  Fit, validate and forecast
#
# One row per cell and year; response = recorded (0/1); twelve predictors.
# BART, random forest and gradient boosting are fitted and averaged.
#   Validation  train 2011-2022, test 2023-2024, scored in REGION
#   Forecast    refit on 2011-2024, predict 2026
# Binomial deviance is reported per cell-year and summed over cell-years, for
# the ensemble and two baselines:
#   flat  the region's training recording rate, in every cell
#   past  each cell's share of training years with a record
#
# Input   effort/obs_system_, focal_history_, enfa_, labels_<SPECIES>.csv
# Output  predictions/validation_<SPECIES>.csv   test predictions
#         predictions/scores_<SPECIES>.csv       deviance table
#         predictions/forecast_<species>_2026_<Region>.csv   submission file
# =============================================================================
library(dplyr); library(tidyr); library(sf)
library(dbarts); library(ranger); library(xgboost)
source("00_settings.R")

SEED       <- 1
MAX_ROUNDS <- 3000        # boosting ceiling; rounds are chosen by cross-validation

PREDICTORS <- c("enfa_suitability", "effort", "coverage", "patchiness",
                "relevance_ratio", "months_recorded", "regularity",
                "recent_regularity", "years_since", "coarse_share",
                "years_since_focal", "neighbours_recent")

# ---- Table ------------------------------------------------------------------------
grid <- st_read(GRID_FILE, quiet = TRUE)

dat <- read.csv(species_file("obs_system")) |>
  left_join(read.csv(species_file("focal_history")), by = c("grid_id", "pred_year")) |>
  rename(year = pred_year) |>
  left_join(read.csv(species_file("enfa")),   by = "grid_id") |>
  left_join(read.csv(species_file("labels")), by = c("grid_id", "year")) |>
  left_join(st_drop_geometry(grid)[, c("grid_id", "Region")], by = "grid_id") |>
  filter(!is.na(Region), Region != "Northern Ireland") |>
  filter(complete.cases(across(all_of(PREDICTORS))))

train <- dat |> filter(year %in% TRAIN_YEARS, !is.na(recorded))
test  <- dat |> filter(year %in% TEST_YEARS,  !is.na(recorded))
fcast <- dat |> filter(year == FORECAST)
message("Train rows: ", nrow(train), " (", sum(train$recorded), " recorded) | ",
        "test rows: ", nrow(test), " (", sum(test$recorded), " recorded)")

# ---- Models -----------------------------------------------------------------------
fit_models <- function(tr, newdata_list) {
  x <- tr[, PREDICTORS]; y <- tr$recorded

  b  <- bart2(x, y, keepTrees = TRUE, verbose = FALSE, seed = SEED)
  rf <- ranger(x = x, y = factor(y), probability = TRUE, num.trees = 500, seed = SEED)

  dtr  <- xgb.DMatrix(as.matrix(x), label = y)
  par  <- list(objective = "binary:logistic", eval_metric = "logloss",
               eta = 0.05, max_depth = 4, subsample = 0.8, colsample_bytree = 0.8)
  cv   <- xgb.cv(par, dtr, nrounds = MAX_ROUNDS, nfold = 5,
                 early_stopping_rounds = 25, verbose = 0)
  el   <- as.data.frame(cv$evaluation_log)
  best <- which.min(el[[grep("^test_.*_mean$", names(el), value = TRUE)[1]]])
  message("  boosting rounds: ", best,
          if (best >= MAX_ROUNDS) " (ceiling reached: raise MAX_ROUNDS)" else "")
  gb   <- xgb.train(par, dtr, nrounds = best, verbose = 0)

  lapply(newdata_list, function(nd) {
    p <- data.frame(
      bart = colMeans(predict(b, nd[, PREDICTORS], type = "ev")),
      rf   = predict(rf, nd[, PREDICTORS])$predictions[, "1"],
      gb   = predict(gb, as.matrix(nd[, PREDICTORS])))
    p$mean <- rowMeans(p)
    p
  })
}

set.seed(SEED)
test <- bind_cols(test, fit_models(train, list(test = test))$test)

# ---- Score in REGION --------------------------------------------------------------
bin_dev <- function(y, p, eps = 1e-6) {
  p <- pmin(pmax(p, eps), 1 - eps)
  -2 * (y * log(p) + (1 - y) * log(1 - p))        # per cell-year
}

r    <- test |> filter(Region == REGION)
flat <- mean(train$recorded[train$Region == REGION])
past <- train |> filter(Region == REGION) |>
  group_by(grid_id) |> summarise(past = mean(recorded), .groups = "drop")
r    <- r |> left_join(past, by = "grid_id") |> mutate(past = coalesce(past, flat),
                                                       flat = flat)

scores <- do.call(rbind, lapply(c("bart", "rf", "gb", "mean", "flat", "past"), \(m) {
  d <- bin_dev(r$recorded, r[[m]])
  data.frame(species = SPECIES, region = REGION, model = m, cell_years = nrow(r),
             recorded = sum(r$recorded),
             deviance_mean = round(mean(d), 4), deviance_sum = round(sum(d), 1))
}))
print(scores, row.names = FALSE)

write.csv(scores, file.path(PRED_DIR, paste0("scores_", SPECIES, ".csv")), row.names = FALSE)
write.csv(test[, c("grid_id", "year", "Region", "recorded", "bart", "rf", "gb", "mean")],
          file.path(PRED_DIR, paste0("validation_", SPECIES, ".csv")), row.names = FALSE)

# ---- Forecast 2026 ---------------------------------------------------------------
all_years <- dat |> filter(year %in% c(TRAIN_YEARS, TEST_YEARS), !is.na(recorded))
fcast <- bind_cols(fcast, fit_models(all_years, list(fcast = fcast))$fcast)

out <- fcast |> filter(Region == REGION)
message("Forecast cells: ", nrow(out), " | mean probability ", round(mean(out$mean), 4))

xy  <- st_coordinates(st_centroid(st_geometry(st_transform(grid, 4326))))
idx <- match(out$grid_id, grid$grid_id)

submission <- data.frame(
  grid_id                     = out$grid_id,
  Region                      = REGION,
  `Longitude..WGS84.`         = xy[idx, 1],
  `Latitude..WGS84.`          = xy[idx, 2],
  occurrence_probability_2026 = out$mean,
  forecast_year               = FORECAST,
  check.names = FALSE)

fname <- sprintf("forecast_%s_2026_%s.csv", tolower(SPECIES), gsub(" ", "_", REGION))
write.csv(submission, file.path(PRED_DIR, fname), row.names = FALSE, quote = FALSE)
message("Submission written: ", fname)
