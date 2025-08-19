library(tidyverse)
library(yaml)

# Read in nowcasts
nowcasts <- sort(list.files(
  "output",
  pattern = "manual|fitted|empirical",
  full.names = TRUE
))
latest <- nowcasts[length(nowcasts)]
latest_linelist <- read_csv(paste0(latest, "/rash_onset_counts.csv"))

vintage_results <- list()
for (i in seq_along(nowcasts)) {
  folder <- nowcasts[i]
  print(paste0("Processing nowcast: ", folder))
  config <- read_yaml(file.path(folder, "config.yaml"))
  vintage_date <- config$tx_date
  fit_type <- config$reporting_delay_type
  nowcast <- read_rds(file.path(folder, "rt_fit_with_underreporting.rds"))
  linelist_used <- read.csv(file.path(folder, "rash_onset_counts.csv")) |>
    rename(confirm_temp = confirm) |>
    mutate(date = as.Date(date))
  vintage_results[[i]] <- summary(nowcast, output = "estimated_reported_cases") |> # nolint
    select(-type) |>
    mutate(
      vintage_date = vintage_date,
      fit_type = fit_type
    ) |>
    left_join(linelist_used, by = "date")
}

# Synthesize into dataframe
vintage_results_df <- bind_rows(vintage_results) |>
  left_join(latest_linelist, by = "date") |>
  mutate(vintage_date = as.Date(vintage_date))

vintage_results_df |>
  filter(
    vintage_date %in% as.Date(c(
      "2025-03-18", "2025-04-08", "2025-04-16",
      "2025-05-09", "2025-05-28", "2025-06-17"
    )),
    date < vintage_date
  ) |>
  ggplot(aes(date)) +
  geom_point(aes(y = confirm_temp), color = "darkgrey", size = 1.5) +
  geom_smooth(aes(y = confirm_temp), color = "darkgrey", se = FALSE) +
  geom_point(aes(y = confirm), shape = 3, color = "black", size = 1.5) +
  geom_smooth(aes(y = confirm), color = "black", se = FALSE) +
  geom_smooth(aes(y = median), color = "#f78f47", se = FALSE) +
  geom_ribbon(
    aes(
      ymin = lower_90,
      ymax = upper_90
    ),
    fill = "#f78f47",
    linetype = 0, alpha = 0.2
  ) +
  facet_grid(vintage_date ~ fit_type, scales = "free_y") +
  labs(
    x = "Date",
    y = "Reported Cases",
  ) +
  theme_minimal() +
  theme(
    legend.position = "none",
    axis.title = element_text(size = 18),
    axis.text = element_text(size = 14),
    strip.text = element_text(size = 16),
    plot.title = element_text(size = 20, face = "bold"),
    plot.subtitle = element_text(size = 16)
  )

ggsave(
  file.path(
    "output",
    "validation",
    "empirical_nowcast_vs_true_reported_cases.png"
  ),
  width = 12, height = 12
)
