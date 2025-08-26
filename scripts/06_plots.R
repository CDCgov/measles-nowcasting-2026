library(tidyverse)
library(yaml)

fit_type <- "manual"

# Read in nowcasts
nowcasts <- sort(list.files(
  "output",
  pattern = fit_type, # manual, fitted, or empirical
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
  nowcast <- read_rds(file.path(folder, "rt_fit_with_underreporting.rds"))
  linelist_used <- read.csv(file.path(folder, "rash_onset_counts.csv")) |>
    rename(confirm_temp = confirm) |>
    mutate(date = as.Date(date))
  vintage_results[[i]] <- summary(nowcast, output = "estimated_reported_cases") |> # nolint
    select(-type) |>
    mutate(vintage_date = vintage_date) |>
    left_join(linelist_used, by = "date")
}

# Synthesize into dataframe
vintage_results_df <- bind_rows(vintage_results) |>
  left_join(latest_linelist, by = "date") |>
  mutate(vintage_date = as.Date(vintage_date))

vintage_results_df |>
  filter(
    # vintage_date %in% as.Date(c(
    #   "2025-04-01", "2025-04-16",
    #   "2025-05-09", "2025-05-28", "2025-06-17"
    # )),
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
  facet_wrap(vintage_date ~ ., scales = "free_y") +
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
    paste0(fit_type, "_nowcast_vs_true_reported_cases.png")
  ),
  width = 10, height = 6
)

# Single plot of 8-06-2025 nowcast vs true reported cases
col1 <- "#20419a"
col2 <- "#f78f47"

vintage_results_df |>
  filter(
    vintage_date == as.Date("2025-03-18"),
  ) |>
  ggplot(aes(date)) +
  geom_ribbon(
    data = vintage_results_df |>
      filter(
        vintage_date == as.Date("2025-03-18"),
        date <= vintage_date,
      ),
    aes(
      ymin = lower_90,
      ymax = upper_90,
      fill = "90% credible interval of nowcast"
    ),
    linetype = 0, alpha = 0.4
  ) +
  geom_point(aes(y = confirm_temp, color = "Preliminary data"), size = 2) +
  geom_point(aes(
    y = confirm,
    shape = "Final data", color = "Final data"
  ), size = 2) +
  geom_line(
    data = vintage_results_df |>
      filter(
        vintage_date == as.Date("2025-03-18"),
        date <= vintage_date,
      ),
    aes(y = median, linetype = "Nowcasted cases by rash onset"),
    color = "#808080"
  ) +
  geom_vline(xintercept = as.Date("2025-03-18"), linetype = "dashed") +
  scale_color_manual(
    name = "Report data",
    values = c("Preliminary data" = col2, "Final data" = col1)
  ) +
  scale_shape_manual(
    name = "Report data", # Same name as color
    values = c("Final data" = 17)
  ) +
  scale_fill_manual(
    name = "",
    values = c("90% credible interval of nowcast" = "lightgrey")
  ) +
  scale_linetype_manual(
    name = "Nowcast",
    values = c("Nowcasted cases by rash onset" = "solid")
  ) +
  labs(
    x = "Date of rash onset",
    y = "Reported Cases",
  ) +
  theme_minimal() +
  theme(
    axis.title = element_text(size = 18),
    axis.text = element_text(size = 14),
    strip.text = element_text(size = 16),
    plot.title = element_text(size = 20, face = "bold"),
    plot.subtitle = element_text(size = 16),
    legend.text = element_text(size = 12)
  ) +
  guides(
    color = guide_legend(order = 1, override.aes = list(shape = c(17, 16))),
    shape = "none", # Hide shape legend since it's handled by color
    fill = guide_legend(order = 2),
    linetype = guide_legend(order = 2) # Same order as fill to group them
  )

# plot Rt
plot(nowcast)

# Delay distributions
latest_delay <- read_csv(paste0(latest, "/cleaned_linelists.csv"))

latest_delay |>
  mutate(delay = as.numeric(cdc_entry_date - rash_date)) |>
  ggplot(aes(x = delay)) +
  geom_histogram(binwidth = 1, fill = "#20419a", color = "#20419a") +
  labs(
    x = "Delay (days) between rash onset and entry to CDC database",
    y = "Count"
  ) +
  theme_minimal() +
  theme(
    axis.title = element_text(size = 18),
    axis.text = element_text(size = 14),
    strip.text = element_text(size = 16),
    plot.title = element_text(size = 20, face = "bold"),
    plot.subtitle = element_text(size = 16)
  )

# broken up by month of rash onset
latest_delay |>
  mutate(
    delay = as.numeric(cdc_entry_date - rash_date),
    rash_month = format(rash_date, "%B"),
    rash_month = factor(rash_month, levels = month.name)
  ) |>
  ggplot(aes(x = delay)) +
  geom_histogram(binwidth = 1, fill = "#20419a", color = "#20419a") +
  labs(
    x = "Delay (days) between rash onset and entry to CDC database",
    y = "Count"
  ) +
  facet_wrap(~rash_month) +
  theme_minimal() +
  theme(
    axis.title = element_text(size = 18),
    axis.text = element_text(size = 14),
    strip.text = element_text(size = 16),
    plot.title = element_text(size = 20, face = "bold"),
    plot.subtitle = element_text(size = 16)
  )

# Create summary table by month
delay_summary <- latest_delay |>
  mutate(
    delay = as.numeric(cdc_entry_date - rash_date),
    rash_month = format(rash_date, "%B"),
    rash_month = factor(rash_month, levels = month.name)
  ) |>
  filter(!is.na(delay)) |>
  group_by(rash_month) |>
  summarise(
    n = n(),
    mean_delay = round(mean(delay), 1),
    median_delay = round(median(delay), 1),
    q25 = round(quantile(delay, 0.25), 1),
    q75 = round(quantile(delay, 0.75), 1),
    iqr = round(q75 - q25, 1),
    .groups = "drop"
  ) |>
  mutate(
    iqr_range = paste0("(", q25, ", ", q75, ")")
  ) |>
  select(rash_month, n, mean_delay, median_delay, iqr_range, iqr)

# Add total row with overall statistics
delay_total <- latest_delay |>
  mutate(delay = as.numeric(cdc_entry_date - rash_date)) |>
  filter(!is.na(delay)) |>
  summarise(
    rash_month = "Total",
    n = n(),
    mean_delay = round(mean(delay), 1),
    median_delay = round(median(delay), 1),
    q25 = round(quantile(delay, 0.25), 1),
    q75 = round(quantile(delay, 0.75), 1),
    iqr = round(q75 - q25, 1)
  ) |>
  mutate(
    iqr_range = paste0("(", q25, ", ", q75, ")")
  ) |>
  select(rash_month, n, mean_delay, median_delay, iqr_range, iqr)

# Combine monthly summary with total
delay_summary_with_total <- bind_rows(delay_summary, delay_total)
print(delay_summary_with_total)
