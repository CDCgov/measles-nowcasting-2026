library(tidyverse)
library(yaml)
library(EpiNow2)

# ============================================================================
# LOAD INPUTS AND CONFIGURATION
# ============================================================================
out_dir <- Sys.getenv("OUTDIR", unset = "test")
config <- read_yaml(file.path(out_dir, "config.yaml"))

fit_type <- config$reporting_delay_type
state <- config$state
vint <- config$date
analysis_date <- config$date

# ============================================================================
# IDENTIFY NOWCASTS TO COMPARE
# ============================================================================
validation_set <- paste0(fit_type, "_", state)

nowcasts <- sort(list.files(
  "output",
  pattern = validation_set, # manual, fitted, or empirical
  full.names = TRUE
))

# ============================================================================
# LOAD LATEST LINE LIST FOR VALIDATION DATE
# ============================================================================
latest_comparison <- file.path(
  "output",
  paste0("rt_analysis_", vint, "_", validation_set)
)
latest_linelist <- read_csv(
  file.path(
    latest_comparison,
    "rash_onset_counts.csv"
  )
)

# ============================================================================
# EXTRACT VINTAGE NOWCAST RESULTS
# ============================================================================
## Incidence results based on summary of posterior distribution
vintage_results <- list()
## Cumulative results based on full posterior distribution
vintage_results_cuml <- list()
## Count of missing rash onsets for each vintage
missing_rash_results <- list()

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

  # Read cleaned linelist for this vintage
  linelist_used <- read.csv(file.path(folder, "rash_onset_counts.csv")) |>
    rename(confirm_temp = confirm) |>
    mutate(date = as.Date(date))

  # Get summary of incidence nowcast for the vintage
  vintage_results[[i]] <- summary(
    nowcast,
    type = "parameters",
    params = "reported_cases"
  ) |> # nolint
    as_tibble() |>
    select(-type, -strat) |>
    mutate(vintage_date = vintage_date) |>
    left_join(linelist_used, by = "date")

  # Get cumulative nowcast results for the vintage
  vintage_results_cuml[[i]] <- nowcast |>
    get_samples() |>
    filter(variable == "reported_cases", type != "forecast") |>
    group_by(sample) |>
    mutate(cuml_cases = cumsum(value)) |>
    ungroup() |>
    group_by(date) |>
    reframe(
      cuml_median = median(cuml_cases),
      cuml_lower_50 = quantile(cuml_cases, 0.25),
      cuml_upper_50 = quantile(cuml_cases, 0.75)
    ) |>
    mutate(vintage_date = !!vintage_date) |>
    left_join(linelist_used, by = "date")

  # Read cleaned linelist for this vintage and count missing rash onsets
  cleaned_linelist_vintage <- read_csv(
    file.path(folder, "cleaned_linelists.csv"),
    show_col_types = FALSE
  )
  missing_rash_count <- cleaned_linelist_vintage |>
    summarize(missing_rash = sum(is.na(rash_date))) |>
    pull(missing_rash)

  missing_rash_results[[i]] <- data.frame(
    vintage_date = as.Date(vintage_date),
    missing_rash_cases = missing_rash_count
  )
}

# ============================================================================
# SAVE VINTAGE RESULTS (INCIDENCE AND CUMULATIVE)
# ============================================================================
vintage_results_df <- bind_rows(vintage_results) |>
  left_join(latest_linelist, by = "date") |>
  mutate(vintage_date = as.Date(vintage_date))

write.csv(
  vintage_results_df,
  file.path(
    out_dir,
    paste0("vintage_results_", vint, ".csv")
  ),
  row.names = FALSE
)

vintage_results_cuml_df <- bind_rows(vintage_results_cuml) |>
  left_join(latest_linelist, by = "date") |>
  mutate(vintage_date = as.Date(vintage_date))

write.csv(
  vintage_results_cuml_df,
  file.path(
    out_dir,
    paste0("vintage_results_cuml_", vint, ".csv")
  ),
  row.names = FALSE
)

# ============================================================================
# SAVE MISSING RASH COUNTS
# ============================================================================
missing_rash_cases <- bind_rows(missing_rash_results)

write.csv(
  missing_rash_cases,
  file.path(
    out_dir,
    "missing_rash_cases.csv"
  ),
  row.names = FALSE
)

# ============================================================================
# PLOT: NOWCAST VS REPORTED CASES
# ============================================================================
vintage_results_df |>
  ggplot(aes(date)) +
  geom_col(aes(y = confirm_temp), color = "darkgrey") +
  geom_point(aes(y = confirm), color = "black", shape = 19, size = 1.5) +
  geom_smooth(aes(y = mean), span = 0.1, color = "#f78f47", se = FALSE) +
  geom_vline(
    aes(xintercept = as.Date(vintage_date)),
    linetype = "dashed"
  ) +
  geom_ribbon(
    aes(
      ymin = lower_50,
      ymax = upper_50
    ),
    fill = "#f78f47",
    linetype = 0,
    alpha = 0.2
  ) +
  facet_wrap(vintage_date ~ .) +
  scale_x_date(date_labels = "%m/%d", date_breaks = "2 weeks") +
  labs(
    x = "Date",
    y = "Reported Cases",
  ) +
  theme_minimal() +
  theme(
    legend.position = "none",
    axis.text.x = element_text(angle = 45, hjust = 1),
    axis.title = element_text(size = 18),
    axis.text = element_text(size = 14),
    strip.text = element_text(size = 16),
    plot.title = element_text(size = 20, face = "bold"),
    plot.subtitle = element_text(size = 16)
  )

ggsave(
  file.path(
    out_dir,
    paste0(fit_type, "_nowcast_vs_true_reported_cases.png")
  ),
  width = 10,
  height = 6
)
