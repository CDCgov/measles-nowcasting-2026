library(scoringutils)
#install.packages("EpiNow2", repos = "https://packagemanager.posit.co/cran/__linux__/jammy/latest")
library(EpiNow2)
library(rlang)
library(dplyr)
library(readr)
library(yaml)

# Check that EpiNow2 version is 1.8 or later
if (packageVersion("EpiNow2") < "1.8.0") {
  stop("EpiNow2 version 1.8 or later is required to use extraction functions
  for scoring. Please update EpiNow2, re-run each nowcast, and try again.")
}

# This script calculate scoring metrics for nowcasts of measles cases in SC
# per Bosse et al. (2023), we will use the following metrics to
# evaluate nowcasts (using log-transformed case counts and nowcasts):
# - CRPS (Continuous Ranked Probability Score)
# - Prediction Interval (PI) coverage

# NOTE: use log(x+1) transformation to handle zero counts

# ----------------------------------------------------------
# GET OUTPUT DIRECTORY AND CONFIGURATION
# ----------------------------------------------------------
out_dir <- Sys.getenv("OUTDIR")

# If not set, read input/config file to construct out_dir variable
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

# ----------------------------------------------------------
# COMPILE SET OF NOWCAST NAMES TO COMPARE
# ----------------------------------------------------------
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

# ----------------------------------------------------------
# EXTRACT VINTAGE NOWCAST RESULTS AND ADD COMPARISON LL
# ----------------------------------------------------------
samp_list <- list()

for (i in seq_along(nowcasts)) {
  # Each folder has the specified config with parameters
  folder <- nowcasts[i]
  config <- read_yaml(file.path(folder, "config.yaml"))
  vintage_date <- config$date

  # Exclude nowcasts later than the validation date.
  # This validates the pipeline using data available at the time.
  if (vintage_date > vint) {
    print("skipping vintage later than validation date")
    next
  }

  print(paste0("Processing nowcast: ", folder))
  nowcast <- read_rds(file.path(folder, "rt_fit_rw.rds"))
  samp <- nowcast |>
    get_samples() |>
    filter(
      .data$type == "estimate based on partial data" &
        .data$variable == "reported_cases"
    ) |>
    mutate(vintage_date = !!vintage_date)
  samp_list[[i]] <- samp
}

## Combine nowcast samples and add comparison LL for scoring
latest_folder <- max(nowcasts)
ll <- read_csv(file.path(latest_folder, "rash_onset_counts.csv")) |>
  mutate(date = as.Date(date))

ncasts <- bind_rows(samp_list) |>
  left_join(ll, by = "date") |>
  select(-strat)

# ---------------------------------------------------------
# CREATE FORECAST OBJECT FOR SCORINGUTILS, SCORE, SUMMARIZE
# ----------------------------------------------------------
obj <- as_forecast_sample(
  ncasts,
  forecast_unit = c("vintage_date", "date"),
  observed = "confirm",
  predicted = "value",
  sample_id = "sample"
) |>
  transform_forecasts(fun = log_shift, offset = 1, append = TRUE)

obj_quant <- obj |> as_forecast_quantile()

## Score forecasts using scoringutils
ncast_scored <- score(obj) |>
  filter(scale == "log") |>
  summarize_scores(by = "vintage_date")

ncast_scored_quant <- score(obj_quant) |>
  filter(scale == "log") |>
  summarize_scores(by = "vintage_date")

write_csv(ncast_scored, file.path(out_dir, "scores_continuous.csv"))
write_csv(ncast_scored_quant, file.path(out_dir, "scores_quantile.csv"))

summary <- tibble(
  vintage_date = ncast_scored$vintage_date,
  crps = ncast_scored$crps,
  wis = ncast_scored_quant$wis,
  coverage_50 = ncast_scored_quant$interval_coverage_50,
  coverage_90 = ncast_scored_quant$interval_coverage_90
)

write_csv(summary, file.path(out_dir, "scores_summary.csv"))
