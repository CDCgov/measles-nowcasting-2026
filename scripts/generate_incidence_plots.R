# Script to extract daily model estimates of case counts and
# confirmed final case counts from model objects.
# Save data into Excel-ready form to plot

library(tidyverse)
library(EpiNow2)
library(yaml)
library(ggplot2)

# -----------------------------------------------------------
# SET FOLDERS FOR ANALYSIS OUTPUT
# -----------------------------------------------------------
data_out_folder <- file.path("analysis")
plots_out_folder <- file.path("analysis", "plots")

if (!dir.exists(plots_out_folder)) {
  dir.create(plots_out_folder, recursive = TRUE)
}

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
    config$date,
    "_",
    config$reporting_delay_type,
    "_",
    config$state
  )
}

# Will keep last 30 days of case data for plotting
# but nowcast reports limited to eval_period
eval_period <- config$eval_days
case_data_limit <- 30
horizon_limit <- 0 - (case_data_limit - 1)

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

final_ll <- read.csv(file.path(
  "output",
  "rt_analysis_2026-03-17_data_SC",
  "rash_onset_counts.csv"
)) |>
  mutate(date = as.Date(date))

vints <- list()

for (i in seq_along(nowcasts)) {
  this_nowcast <- nowcasts[i]

  # extract vintage date for labeling
  this_vint <- stringr::str_match(this_nowcast, "rt_analysis_(.*?)_data_SC")[,
    2
  ]

  # read in nowcast data and format for plotting
  ncast <- readRDS(file.path(this_nowcast, "rt_fit_rw.rds"))
  temp_ll <- read.csv(file.path(this_nowcast, "rash_onset_counts.csv")) |>
    mutate(date = as.Date(date)) |>
    rename(provisional_confirm = confirm)

  vint_summary <- ncast |>
    get_predictions(format = "sample") |>
    filter(horizon <= 0 & horizon >= horizon_limit) |>
    group_by(date) |>
    reframe(
      median = quantile(predicted, 0.5),
      lower_50 = quantile(predicted, 0.25),
      upper_50 = quantile(predicted, 0.75),
      lower_90 = quantile(predicted, 0.05),
      upper_90 = quantile(predicted, 0.95)
    )

  # Add provisional and final case data
  vint_data <- vint_summary |>
    left_join(temp_ll, by = "date") |>
    left_join(final_ll, by = "date")

  # Limit nowcast data to eval period
  max_date <- max(vint_data$date, na.rm = TRUE)
  min_nowcast_date <- max_date - eval_period

  vint_data <- vint_data |>
    mutate(
      median = ifelse(date > min_nowcast_date, median, NA_real_),
      lower_50 = ifelse(date > min_nowcast_date, lower_50, NA_real_),
      upper_50 = ifelse(date > min_nowcast_date, upper_50, NA_real_),
      lower_90 = ifelse(date > min_nowcast_date, lower_90, NA_real_),
      upper_90 = ifelse(date > min_nowcast_date, upper_90, NA_real_)
    )

  vint_name <- paste0("Figure_1", letters[i], "_", this_vint)
  vints[[vint_name]] <- vint_data

  # Plot options with 50% and 90% PIs
  pis <- c(50, 90)

  for (pi_level in pis) {
    lower_var <- paste0("lower_", pi_level)
    upper_var <- paste0("upper_", pi_level)

    p <- vint_data |>
      ggplot(aes(x = date)) +
      geom_col(aes(y = confirm), fill = "black") +
      geom_col(aes(y = provisional_confirm), fill = "#635e5e") +
      geom_ribbon(
        aes(ymin = !!sym(lower_var), ymax = !!sym(upper_var)),
        fill = "#1b629c",
        alpha = 0.4
      ) +
      geom_line(aes(y = median), col = "#62c6df", linewidth = 2) +
      theme(legend.position = "bottom") +
      ylab("Count of rash onsets") +
      xlab("Date") +
      ggtitle(paste0("Vintage: ", this_vint, " PI: ", pi_level, "%"))

    ggsave(
      file.path(
        plots_out_folder,
        paste0(this_vint, "_PI_", pi_level, ".png")
      ),
      plot = p,
      width = 10,
      height = 6
    )
  }
}

writexl::write_xlsx(
  vints,
  file.path(
    data_out_folder,
    "nowcast_incidence_data.xlsx"
  )
)
