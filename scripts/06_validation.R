library(tidyverse)
library(yaml)
lintr::lint_dir()
styler::style_dir()

# Read in nowcasts for validation
out_dir <- Sys.getenv("OUTDIR", unset = "test")
config <- read_yaml(file.path(out_dir, "config.yaml"))

fit_type <- config$reporting_delay_type
state <- config$state
vint <- config$date
analysis_date <- config$date


latest_missing_rash <- cleaned_linelists |>
  summarize(missing_rash = sum(is.na(rash_date))) |>
  as.numeric()

# create missing rash cases dataset if not created, read in if created
rash_file <- list.files(
  "output",
  pattern = "missing_rash_cases.csv", # manual, fitted, or empirical
  full.names = TRUE
)


if (!exists("output/missing_rash_cases.csv")) {
  # Run this to create missing rash dataframe
  missing_rash_cases <- data.frame(
    vintage_date = as.Date(c(
      "2025-12-19",
      "2025-12-23",
      "2026-01-06",
      "2026-01-13",
      "2026-01-16",
      "2026-01-23",
      "2026-01-27",
      "2026-01-30",
      "2026-02-03",
      "2026-02-06"
    )),
    missing_rash_cases = c(
      0, # report 12/19
      0, # report 12/23
      0, # report 1/6
      57, # report 1/13
      62, # report 1/16
      66, # report 1/23
      65, # report 1/27
      59, # report 1/30
      39, # report 02/03
      36 # report 02/06
    )
  )

  write_csv(missing_rash_cases, file = file.path(
    "output",
    "missing_rash_cases.csv"
  ))
} else {
  missing_rash_cases <- read_csv(file.path("output", "missing_rash_cases.csv"),
    col_types = cols(...1 = col_skip())
  )
}

if (analysis_date %in% missing_rash_cases$vintage_date == FALSE) {
  updated_rash <-
    data.frame(
      vintage_date = analysis_date,
      missing_rash_cases = latest_missing_rash,
      stringsAsFactors = FALSE # Prevent automatic factor conversion
    )
  missing_rash_cases <- rbind(missing_rash_cases, updated_rash)
} else {}

write.csv(missing_rash_cases, file = file.path(
  out_dir, "missing_rash_cases.csv"
))
write.csv(missing_rash_cases, file = file.path(
  "output", "missing_rash_cases.csv"
))


# Set of nowcasts to compare against
validation_set <- paste0(fit_type, "_", state)

nowcasts <- sort(list.files(
  "output",
  pattern = validation_set, # manual, fitted, or empirical
  full.names = TRUE
))

# Based on vint being validated: Get latest folder of data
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

# Loop over nowcast folders and extract results
vintage_results <- list()
missing_rash_results <- list() # Count of missing rash onsets for each vintage
for (i in seq_along(nowcasts)) {
  # Each folder has the specified config with parameters
  folder <- nowcasts[i]
  config <- read_yaml(file.path(folder, "config.yaml"))
  vintage_date <- config$date

  #  Exclude nowcasts and data later than validation date
  #  Enables validating the pipeline for earlier dates
  #   based on data from that timepoint
  if (vintage_date > vint) {
    print("skipping vintage later than validation date")
    next
  }

  print(paste0("Processing nowcast: ", folder))
  nowcast <- read_rds(file.path(folder, "rt_fit_rw.rds"))
  linelist_used <- read.csv(file.path(folder, "rash_onset_counts.csv")) |>
    rename(confirm_temp = confirm) |>
    mutate(date = as.Date(date))
  vintage_results[[i]] <- summary(nowcast, output = "estimated_reported_cases") |> # nolint
    select(-type) |>
    mutate(vintage_date = vintage_date) |>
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

# Bind and save vintage results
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

# Bind and save missing rash cases
missing_rash_cases <- bind_rows(missing_rash_results)

write.csv(
  missing_rash_cases,
  file.path(
    out_dir,
    "missing_rash_cases.csv"
  ),
  row.names = FALSE
)

# Basic vintage comparison plot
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
    linetype = 0, alpha = 0.2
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
  width = 10, height = 6
)
