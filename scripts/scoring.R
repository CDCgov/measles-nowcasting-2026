library(scoringutils)
# get most recent EpiNow2 version to use get_predictions function for scoring
# ppm only has EpiNow2 version 1.7
# but get_predictions was added in 1.8 so need to use "latest"
#install.packages("EpiNow2", repos = "https://packagemanager.posit.co/cran/__linux__/jammy/latest")
library(EpiNow2)

# This script will calculate scoring metrics for nowcasts of rash onset counts

# per Bosse et al. (2023), we will use the following metrics to
# evaluate nowcasts (using log-transformed case counts and nowcasts):
# - CRPS (Continuous Ranked Probability Score)
# - Prediction Interval (PI) coverage

# NOTE: use log(x+1) transformation to handle zero counts

# LL to use as a "truth" for WIS and CRPS calculations across nowcast vintages
truth_vint <- "2026-02-17"

library(yaml)

# Get output directory from environment variable
out_dir <- Sys.getenv("OUTDIR")

if (is.na(out_dir) || out_dir == "") {
  cat("OUTDIR environment variable is not set.\n")
  cat("Generating out_dir variable from config file under inputs/ instead.\n")
  config <- read_yaml(file.path("input", "config.yaml"))
  out_dir <- paste0(
    "output/rt_analysis_",
    config$date, "_",
    config$reporting_delay_type, "_",
    config$state
  )
}

full_path <- here(out_dir)

# Set of nowcasts to compare against
fit_type <- config$reporting_delay_type
state <- config$state
vint <- config$date
analysis_date <- config$date

validation_set <- paste0(fit_type, "_", state)

nowcasts <- sort(list.files(
  "output",
  pattern = validation_set, # manual, fitted, or empirical
  full.names = TRUE
))


# extract estimates from nowcasts
nowcast <- readRDS("output//rt_analysis_2026-02-17_data_SC//rt_fit_rw.rds")
x <- EpiNow2::get_predictions(nowcast, format = "sample")
preds <- x |>
  dplyr::filter(horizon < 1 & sample == 5000)

names(nowcast)

library(rlang)
library(dplyr)
s <- EpiNow2::get_predictions(nowcast, format = "summary")
s <- summary(nowcast, type = "parameters", params = "reported_cases")
ncast <- s |>
  dplyr::filter(.data$type == "estimate based on partial data")
# we don't score the forecasted values (horizon > 0)
# need the nowcasted vals (estimates based on partial data)

samp <- get_samples(nowcast)
samp_filtered <- samp |>
  filter(
    .data$type == "estimate based on partial data" &
      .data$variable == "reported_cases"
  )

## LL to compare
ll <- read.csv("output/rt_analysis_2026-02-17_data_SC/rash_onset_counts.csv")
ll <- ll |> mutate(date = as.Date(date))

ncasts <- samp_filtered |>
  left_join(ll, by = "date") |>
  mutate(log_confirm = log(confirm + 1)) |>
  mutate(log_estimate = log(value + 1)) |>
  select(-strat)

# create forcast object for scoringutils
obj <- as_forecast_sample(
  ncasts,
  forecast_unit = "date", # add: target date (max date in vintage)
  observed = "confirm",
  predicted = "value",
  sample_id = "sample"
) |>
  transform_forecasts(fun = log_shift, offset = 1, append = TRUE)

# score
ncast_scored <- score(obj)
ncast_scored_log <- ncast_scored |> filter(scale == "log")

# once we add more nowcast vintages, compare score
nncast_scored_sum <- ncast_scored_log |>
  summarize_scores(by = "vintage_date")
