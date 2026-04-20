# ============================================================================
# ALTERNATE NOWCAST VALIDATION
# Compares alternate nowcast results against reported cases using vintage data.
# Not run as part of default pipeline.
# ============================================================================
library(yaml)
library(dplyr)
library(ggplot2)

out_dir <- Sys.getenv("OUTDIR", unset = "test")
config <- read_yaml(file.path(out_dir, "config.yaml"))

fit_type <- config$reporting_delay_type
state <- config$state
vint <- config$date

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
latest_linelist <- read.csv(
  file.path(
    latest_comparison,
    "rash_onset_counts.csv"
  )
)

latest_linelist <- latest_linelist |>
  mutate(cuml_confirm = cumsum(confirm))

# ============================================================================
# EXTRACT VINTAGE NOWCAST RESULTS
# ============================================================================
vintage_results <- list()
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

  vintage_results[[i]] <- read.csv(
    file.path(folder, paste0("cuml_alt_nowcast_", vintage_date, ".csv"))
  )
}

# ============================================================================
# SAVE VINTAGE RESULTS
# ============================================================================
vintage_results_df <- bind_rows(vintage_results) |>
  rename(date = rash_date) |>
  left_join(latest_linelist, by = "date") |>
  mutate(date = as.Date(.data$date))


write.csv(
  vintage_results_df,
  file.path(
    out_dir,
    paste0("alt_vintage_results_", vint, ".csv")
  ),
  row.names = FALSE
)

# ============================================================================
# PLOT: VINTAGE NOWCAST VS REPORTED CASES
# ============================================================================
vintage_results_df |>
  ggplot(aes(date)) +
  geom_col(aes(y = cases), color = "darkgrey") + # LL used for nowcast
  geom_point(aes(y = confirm), color = "black", shape = 19, size = 1.5) +
  geom_smooth(aes(y = mean), span = 0.1, color = "#f78f47", se = FALSE) +
  geom_vline(
    aes(xintercept = as.Date(vintage_date)),
    linetype = "dashed"
  ) +
  geom_ribbon(
    aes(
      ymin = low,
      ymax = high
    ),
    fill = "#f78f47",
    linetype = 0,
    alpha = 0.5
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
    paste0("alternate_nowcast_vs_true_reported_cases.png")
  ),
  width = 10,
  height = 6
)

# ============================================================================
# PLOT: CUMULATIVE NOWCAST VS REPORTED CASES
# ============================================================================
vintage_results_df |>
  ggplot(aes(date)) +
  geom_ribbon(
    aes(
      ymin = cuml_low,
      ymax = cuml_high,
      fill = vintage_date
    ),
    linetype = 0,
    alpha = 0.5
  ) +
  geom_line(aes(y = cuml_mean, col = vintage_date)) +
  geom_point(aes(y = cuml_confirm), color = "black", shape = 19, size = 1) +
  scale_x_date(date_labels = "%m/%d", date_breaks = "2 weeks") +
  labs(
    x = "Date",
    y = "Cumulative Reported Cases",
    color = "Report Date",
    fill = "Report Date"
  ) +
  theme_minimal() +
  theme(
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
    paste0("cuml_alternate_nowcast_vs_true_reported_cases.png")
  ),
  width = 10,
  height = 6
)
