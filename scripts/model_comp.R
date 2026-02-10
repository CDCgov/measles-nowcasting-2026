library(dplyr)
library(ggplot2)

vint <- "2026-02-06"

# load data
alt <- read.csv(here::here(
  "output",
  paste0("rt_analysis_", vint, "_data_SC"),
  paste0("alt_vintage_results_", vint, ".csv")
))

main <- read.csv(here::here(
  "output",
  paste0("rt_analysis_", vint, "_data_SC"),
  paste0("vintage_results_", vint, ".csv")
))

# combine datasets, filter out epinow2 forecasts (confim = NA)
alt <- alt |> mutate(type = "Agnostic")
main <- main |> mutate(type = "Measles-Specific (Main)")
shared_cols <- intersect(colnames(alt), colnames(main))

x <- bind_rows(
  alt |> select(all_of(shared_cols)),
  main |> select(all_of(shared_cols))
) |>
  mutate(date = as.Date(date), vintage_date = as.Date(vintage_date)) |>
  group_by(vintage_date) |>
  filter(!is.na(confirm), date <= vintage_date) |>
  ungroup()

# Plot comparison of mean case count estimates
lim_x <- x |>
  group_by(vintage_date, type) |>
  slice_tail(n = 21)

lim_x |>
  ggplot(aes(x = date, y = mean, color = type)) +
  geom_col(
    data = lim_x[lim_x$type == "Agnostic", ],
    aes(y = confirm, fill = "as of 2026-02-06"), color = "#3d3c3c", alpha = 0.8
  ) +
  geom_line(linewidth = 1.2) +
  facet_wrap(~vintage_date, scales = "free_x") +
  scale_fill_manual(name = "Observed Counts", values = c("#3d3c3c")) +
  scale_color_manual(
    name = "Nowcast Type",
    values = c(
      "Agnostic" = "#eb7108",
      "Measles-Specific (Main)" = "#0aa190"
    )
  ) +
  labs(
    #title = "Comparison of Mean Case Count Estimates",
    subtitle = "Last 21 days of each nowcast vintage shown",
    x = "Rash Onset Date",
    y = "Mean Case Count"
  ) +
  theme_minimal() +
  theme(
    legend.position = "bottom",
    axis.title = element_text(size = 14, face = "bold"),
    axis.text = element_text(size = 10),
    plot.title = element_text(size = 14, face = "bold"),
    strip.text = element_text(size = 12, face = "bold")
  )

ggsave(
  here::here(
    "output",
    paste0("rt_analysis_", vint, "_data_SC"),
    paste0("model_comparison_", vint, ".png")
  ),
  width = 10,
  height = 6
)

### Differences in Mean Case Count Estimates
lim_x |>
  mutate(diff = mean - confirm) |>
  ggplot(aes(x = date, y = diff, color = type, fill = type)) +
  geom_col() +
  facet_wrap(~vintage_date + type, scales = "free_x", ncol = 4) +
  theme_minimal() +
  labs(
    x = "",
    y = "Difference in Mean Case Count (Nowcast - Confirmed)",
  ) +
  theme(
    legend.position = "none",
    axis.title = element_text(size = 10, face = "bold"),
    axis.text = element_text(size = 10),
    plot.title = element_text(size = 14, face = "bold"),
    strip.text = element_text(size = 8, face = "bold")
  )

ggsave(
  here::here(
    "output",
    paste0("rt_analysis_", vint, "_data_SC"),
    paste0("model_comparison_diff_", vint, ".png")
  ),
  width = 10,
  height = 6
)
