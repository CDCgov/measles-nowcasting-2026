library(scoringutils)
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
# EXTRACT VINTAGE NOWCAST RESULTS AND CUMULATIVE LLs
# ----------------------------------------------------------
samples_list <- list()
temp_cuml_ll <- list()
nowcast_summary <- list()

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

  # Extract nowcast samples for the vintage
  # Filter to the relevant type and variable and add vintage date for scoring
  print(paste0("Processing nowcast: ", folder))
  nowcast <- read_rds(file.path(folder, "rt_fit_rw.rds"))
  this_samp <- nowcast |>
    get_samples() |>
    filter(
      .data$type == "estimate based on partial data" &
        .data$variable == "reported_cases"
    ) |>
    mutate(vintage_date = !!vintage_date)
  samples_list[[i]] <- this_samp

  # Get summary of nowcast for the vintage
  # option 1: summary by sample
  this_summary_by_sample <- nowcast |>
    get_samples() |>
    filter(variable == "reported_cases", type != "forecast") |>
    group_by(sample) |>
    mutate(cuml_cases = cumsum(value)) |>
    slice_tail() |>
    ungroup() |>
    reframe(
      median = median(cuml_cases),
      lower_50 = quantile(cuml_cases, 0.25),
      upper_50 = quantile(cuml_cases, 0.75)
    ) |>
    mutate(vintage_date = !!vintage_date) |>
    mutate(
      summary_by_sample = paste0(
        round(median), " (",
        round(lower_50), " - ",
        round(upper_50), ")"
      )
    ) |>
    select(vintage_date, summary_by_sample)

  # option 2: summary by day
  this_summary_by_day <- nowcast |>
    summary(type = "parameters") |>
    filter(variable == "reported_cases", type != "forecast") |>
    reframe(
      cuml_median = cumsum(median),
      cuml_lower_50 = cumsum(lower_50),
      cuml_upper_50 = cumsum(upper_50)
    ) |>
    slice_tail() |>
    mutate(vintage_date = !!vintage_date) |>
    mutate(
      summary_by_day = paste0(
        round(cuml_median), " (",
        round(cuml_lower_50), " - ",
        round(cuml_upper_50), ")"
      )
    ) |>
    select(vintage_date, summary_by_day)

  # merge both options
  this_summary_text <- merge(
    this_summary_by_sample,
    this_summary_by_day,
    by = "vintage_date"
  )
  nowcast_summary[[i]] <- this_summary_text

  # Get cuml case counts at time of vintage
  this_temp_cuml_ll <- read_csv(file.path(folder, "rash_onset_counts.csv")) |>
    mutate(date = as.Date(date)) |>
    mutate(cuml_confirm = cumsum(confirm)) |>
    mutate(vintage_date = !!vintage_date) |>
    select(vintage_date, cuml_confirm) |>
    slice_tail()

  temp_cuml_ll[[i]] <- this_temp_cuml_ll
}

## Combine nowcast samples and add comparison LL for scoring
latest_folder <- max(nowcasts)
ll <- read_csv(file.path(latest_folder, "rash_onset_counts.csv")) |>
  mutate(date = as.Date(date))

all_samples <- bind_rows(samples_list) |>
  left_join(ll, by = "date") |>
  select(-strat)

## Combine nowcast summaries
nowcast_summary_table <- bind_rows(nowcast_summary)

## Track cuml LL at time of vintage for scoring table
## As well as final cuml LL at time of scoring
all_temp_cuml_ll <- bind_rows(temp_cuml_ll)

incl_vints <- all_temp_cuml_ll |>
  distinct(vintage_date) |>
  pull()

cuml_ll_final <- ll |>
  mutate(cuml_confirm = cumsum(confirm)) |>
  filter(date %in% incl_vints) |>
  select(date, cuml_confirm) |>
  rename(vintage_date = date)

## If the vintage date is not in the cumulative ll,
## add it with the final cumulative count at that vintage
## E.g. if the vintage is 2026-01-23, but the cuml ll only has counts up to
## 2026-01-22, add a row for 2026-01-23 with the cuml count from 2026-01-22
if (!vint %in% unique(cuml_ll_final$vintage_date)) {
  final_cuml <- ll |>
    mutate(cuml_confirm = cumsum(confirm)) |>
    slice_tail() |>
    pull(cuml_confirm)

  cuml_ll_final <- rbind(
    cuml_ll_final,
    tibble(vintage_date = !!vint, cuml_confirm = final_cuml)
  )
}

# ---------------------------------------------------------
# CREATE FORECAST OBJECT FOR SCORINGUTILS, SCORE, SUMMARIZE
# ----------------------------------------------------------
obj <- as_forecast_sample(
  all_samples,
  forecast_unit = c("vintage_date", "date"),
  observed = "confirm",
  predicted = "value",
  sample_id = "sample"
) |>
  transform_forecasts(fun = log_shift, offset = 1, append = TRUE)

obj_quant <- obj |> as_forecast_quantile()

## Score forecasts using scoringutils

ncast_scored_log <- score(obj) |>
  filter(scale == "log") |>
  summarize_scores(by = "vintage_date")

ncast_scored_natural <- score(obj) |>
  filter(scale == "natural") |>
  summarize_scores(by = "vintage_date")

ncast_scored_quant <- score(obj_quant) |>
  filter(scale == "log") |>
  summarize_scores(by = "vintage_date")


summary <- tibble(
  vintage_date = ncast_scored_log$vintage_date,
  cuml_ncast_by_day = nowcast_summary_table$summary_by_day,
  cuml_ncast_by_sample = nowcast_summary_table$summary_by_sample,
  cuml_temp_ll = all_temp_cuml_ll$cuml_confirm,
  cuml_ll = cuml_ll_final$cuml_confirm,
  crps = round(ncast_scored_log$crps, 3),
  wis = round(ncast_scored_quant$wis, 3),
  coverage_50 = round(ncast_scored_quant$interval_coverage_50, 3),
  coverage_90 = round(ncast_scored_quant$interval_coverage_90, 3),
  ae_median = round(ncast_scored_natural$ae_median, 1)
)

write_csv(summary, file.path(out_dir, "scores_summary.csv"))
