library(scoringutils)
library(EpiNow2)
library(rlang)
library(dplyr)
library(tidyr)
library(readr)
library(yaml)
library(writexl)
library(ggplot2)
library(RColorBrewer)

# Check that EpiNow2 version is 1.8 or later
if (packageVersion("EpiNow2") < "1.8.0") {
  stop(
    "EpiNow2 version 1.8 or later is required to use extraction functions
  for scoring. Please update EpiNow2, re-run each nowcast, and try again."
  )
}

# This script calculate scoring metrics for nowcasts of measles cases in SC.
# This is not indicative of all options for scoring.

# -----------------------------------------------------------
# SET FOLDERS FOR ANALYSIS OUTPUT
# -----------------------------------------------------------
data_out_folder <- file.path("analysis")
plots_out_folder <- file.path("analysis", "plots")

if (!dir.exists(plots_out_folder)) {
  dir.create(plots_out_folder, recursive = TRUE)
}


# ----------------------------------------------------------
# GET DIRECTORY FOR CONFIGURATION
# ----------------------------------------------------------
out_dir <- Sys.getenv("OUTDIR")

# If not set, read input/config file to construct out_dir variable
if (is.na(out_dir) || out_dir == "") {
  cat("OUTDIR environment variable is not set.\n")
  cat("Generating out_dir variable from config file under inputs/ instead.\n")
  config <- read_yaml(file.path("input", "config.yaml"))
  out_dir <- paste0(
    "output/rt_analysis_",
    config$date,
    "_",
    config$reporting_delay_type,
    "_",
    config$state
  )
}

eval_period <- config$eval_days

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
temp_ll <- list()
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

  # Extract all samples but exclude forecast period (horizon > 0)
  # get_predictions() only extracts reported_cases variable from sampples
  nowcast_samples <- nowcast |>
    get_predictions(format = "sample") |>
    filter(horizon <= 0) |>
    mutate(vintage_date = !!vintage_date)

  # For scoring, limit samples to specified period prior to vint date
  # vint date is horizon = 0
  horizon_limit <- 0 - (eval_period - 1)

  samples_list[[i]] <- nowcast_samples |>
    filter(horizon >= horizon_limit)

  # Get cumulative summary of predicted reported cases
  this_summary_by_sample <- nowcast_samples |>
    arrange(horizon) |>
    group_by(sample) |>
    mutate(cuml_cases = cumsum(predicted)) |>
    slice_tail() |>
    ungroup() |>
    reframe(
      median = median(cuml_cases),
      lower_50 = quantile(cuml_cases, 0.25),
      upper_50 = quantile(cuml_cases, 0.75),
      lower_90 = quantile(cuml_cases, 0.05),
      upper_90 = quantile(cuml_cases, 0.95)
    ) |>
    mutate(vintage_date = !!vintage_date) |>
    mutate(
      summary_by_sample_50 = paste0(
        round(median),
        " (",
        round(lower_50),
        " - ",
        round(upper_50),
        ")"
      ),
      summary_by_sample_90 = paste0(
        round(median),
        " (",
        round(lower_90),
        " - ",
        round(upper_90),
        ")"
      )
    ) |>
    select(vintage_date, median, summary_by_sample_50, summary_by_sample_90)

  # Add qualitative summary of nowcast for the vintage to list for scoring table
  qual_sum <- nowcast |>
    summary() |>
    filter(measure == "Expected change in reports") |>
    pull(estimate)

  this_summary <- cbind(this_summary_by_sample, tibble(qual_sum = !!qual_sum))

  nowcast_summary[[i]] <- this_summary

  # Get cuml case counts at time of vintage
  this_temp_ll <- read_csv(file.path(folder, "rash_onset_counts.csv")) |>
    mutate(date = as.Date(date)) |>
    rename(temp = confirm) |>
    mutate(cuml_temp = cumsum(temp)) |>
    mutate(vintage_date = !!vintage_date) |>
    select(vintage_date, date, temp, cuml_temp)

  temp_ll[[i]] <- this_temp_ll
}

# ----------------------------------------------------------------
# COMBINE RESULTS AND ADD FINAL LL FOR PROPER SCORING
# ----------------------------------------------------------------

## Get Final LL
latest_folder <- max(nowcasts)
ll <- read_csv(file.path(latest_folder, "rash_onset_counts.csv")) |>
  mutate(date = as.Date(date))

## Bind Samples
all_samples <- bind_rows(samples_list) |>
  left_join(ll, by = "date")

## Bind nowcast summaries
nowcast_summary_table <- bind_rows(nowcast_summary)

## Track cuml LL at time of vintage for scoring table
## As well as final cuml LL at time of scoring
all_temp_ll <- bind_rows(temp_ll)

temp_cuml_vints <- all_temp_ll |>
  arrange(date) |>
  group_by(vintage_date) |>
  slice_tail() |>
  select(vintage_date, cuml_temp)

incl_vints <- temp_cuml_vints |>
  distinct(vintage_date) |>
  pull()

## Get final cuml LL values for each vintage date
## use complete function in case final day with cases
## is earlier than final vintage date
final_ll <- ll |>
  mutate(date = as.Date(date)) |>
  complete(
    date = seq.Date(min(date), max(as.Date(vint)), by = "day"),
    fill = list(confirm = 0)
  )
cuml_ll_final <- final_ll |>
  mutate(cuml_confirm = cumsum(confirm)) |>
  filter(date %in% incl_vints) |>
  select(date, cuml_confirm) |>
  rename(vintage_date = date)

# ---------------------------------------------------------
# CREATE FORECAST OBJECT FOR SCORINGUTILS, SCORE, SUMMARIZE
# ----------------------------------------------------------
## We previously gathered samples instead of quantiles to maximize
## scoring flexibility, but utlimately decided will only use the quantiles
## for scoring (i.e. WIS over CRPS)
obj <- as_forecast_sample(
  all_samples,
  forecast_unit = c("vintage_date", "date"),
  observed = "confirm",
  predicted = "predicted",
  sample_id = "sample"
)

## Convert to forecast quantile object
obj_quant <- obj |> as_forecast_quantile()

## Score forecasts using scoringutils
ncast_scored_quant <- score(obj_quant) |>
  summarize_scores(by = "vintage_date")

# -----------------------------------------------------------
# GET RELATIVE PERFORMANCE
# -----------------------------------------------------------

## Across cumulative outbreak
cuml_vec <- cuml_ll_final$cuml_confirm

## Distance from final cuml value
temp_diff <- abs((cuml_vec - temp_cuml_vints$cuml_temp) / cuml_vec)
ncast_diff <- abs((cuml_vec - nowcast_summary_table$median) / cuml_vec)

## Improvement (if temp closer to final, ncast improvment is negative)
ncast_rel_improvement <- temp_diff - ncast_diff

## Proportion of cuml provisional cases in cuml final cases
## in each eval window
prop_temp_in_confirm <- all_samples |>
  group_by(vintage_date, date) |>
  reframe(median = median(predicted)) |>
  left_join(final_ll, by = "date") |>
  left_join(
    all_temp_ll[, c("vintage_date", "date", "temp")],
    by = c("vintage_date", "date")
  ) |>
  group_by(vintage_date) |>
  mutate(
    pred = cumsum(median),
    confirmed = cumsum(confirm),
    provisional = cumsum(temp)
  ) |>
  slice_tail() |>
  mutate(prop = provisional / confirmed) |>
  pull(prop)


# ----------------------------------------------------------
# CREATE SUMMARY TABLE OF SCORES AND OUTPUT
# ----------------------------------------------------------
summary <- tibble(
  vintage_date = ncast_scored_quant$vintage_date,
  cuml_ncast_50 = nowcast_summary_table$summary_by_sample_50,
  cuml_ncast_90 = nowcast_summary_table$summary_by_sample_90,
  cuml_temp_ll = temp_cuml_vints$cuml_temp,
  cuml_ll = cuml_ll_final$cuml_confirm,
  wis = round(ncast_scored_quant$wis, 3),
  underprediction = round(ncast_scored_quant$underprediction, 3),
  overprediction = round(ncast_scored_quant$overprediction, 3),
  dispersion = round(ncast_scored_quant$dispersion, 3),
  coverage_50 = round(ncast_scored_quant$interval_coverage_50, 3),
  coverage_90 = round(ncast_scored_quant$interval_coverage_90, 3),
  prop_temp_in_confirm = round(prop_temp_in_confirm, 3) * 100,
  ncast_improvement = round(ncast_rel_improvement, 3) * 100,
  qualitative_summary = nowcast_summary_table$qual_sum
)

file_name <- file.path(
  data_out_folder,
  paste0(vint, "_scores_summary.xlsx")
)

write_xlsx(summary, file_name)


# --------------------------------------------------------------
# EXPORT DATA FOR XLSX PLOT, DRAFT PLOT HERE
# --------------------------------------------------------------

## Gather data
plot_data <- summary |>
  select(vintage_date, qualitative_summary) |>
  mutate(date = as.Date(vintage_date)) |>
  select(-vintage_date) |>
  complete(
    date = seq.Date(
      min(final_ll$date),
      max(final_ll$date),
      by = "day"
    ),
    fill = list(qualitative_summary = NA)
  ) |>
  fill(everything(), .direction = "up") |>
  mutate(
    qualitative_summary = factor(
      qualitative_summary,
      levels = c(
        "Likely increasing",
        "Increasing",
        "Stable",
        "Likely decreasing",
        "Decreasing"
      )
    )
  ) |>
  left_join(final_ll, by = c("date"))

## Colors for nowcast categories
brewer_cols <- brewer.pal(7, "RdBu")
nowcast_cols <- c(
  "Likely increasing" = brewer_cols[3],
  "Increasing" = brewer_cols[2],
  "Stable" = "grey70",
  "Likely decreasing" = brewer_cols[5],
  "Decreasing" = brewer_cols[6]
)

## Initial LL date to limit graph
init_ll_date <- as.Date("2025-12-19")
lookback_date <- init_ll_date - 30

## Plot
plot <- plot_data |>
  filter(date >= lookback_date) |>
  ggplot(aes(x = date, y = confirm)) +
  geom_rect(
    aes(
      ymin = 0,
      ymax = max(confirm),
      xmin = date,
      xmax = lead(date),
      fill = qualitative_summary,
      color = qualitative_summary
    ),
  ) +
  geom_bar(stat = "identity", color = "black", fill = "black") +
  labs(
    x = "Date",
    y = "'Final' Daily Reported Cases"
  ) +
  scale_fill_manual(name = "Rt", values = nowcast_cols) +
  scale_color_manual(name = "Rt", values = nowcast_cols) +
  theme_minimal() +
  theme(
    legend.position = "bottom",
    legend.title = element_text(size = 14, face = "bold"),
    legend.text = element_text(size = 14),
    axis.title = element_text(size = 18, face = "bold"),
    axis.text = element_text(size = 18),
    plot.title = element_text(size = 14, face = "bold")
  ) +
  geom_label(
    aes(
      x = as.Date("2025-12-06"),
      y = 18,
      label = "Initial nowcast\n based on\n12/19 LL"
    ),
    size = 3
  ) +
  geom_vline(xintercept = as.Date("2025-12-19"), linetype = "dashed")


ggsave(
  file.path(
    plots_out_folder,
    paste0(vint, "_scores_summary_plot.png")
  ),
  plot = plot,
  width = 10,
  height = 6
)

## Plot data structured for Graphs in excel
## Need to make the Rt summaries binary columns
## Make binary column for initial LL date
## Include full date range

xlsx_data <- plot_data |>
  rename(`Daily Confirmed Cases` = confirm) |>
  mutate(present = 1) |>
  pivot_wider(
    names_from = qualitative_summary,
    values_from = present,
    values_fill = 0
  ) |>
  mutate(first_ll = ifelse(date == init_ll_date, 1, NA)) |>
  mutate(epi_week = lubridate::epiweek(date)) |>
  group_by(epi_week) |>
  mutate(`Weekly Confirmed Cases` = sum(`Daily Confirmed Cases`))

write_xlsx(
  xlsx_data,
  file.path(
    data_out_folder,
    paste0(vint, "_scores_plot_data.xlsx")
  )
)
