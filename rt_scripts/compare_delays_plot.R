library(tidyverse)
library(yaml)
library(EpiNow2)

# Read in nowcasts
nowcasts <- sort(list.files(
  "output",
  pattern = "manual|fitted|empirical",
  full.names = TRUE
))

delay_list <- list()
for (i in seq_along(nowcasts)) {
  folder <- nowcasts[i]
  print(paste0("Processing data: ", folder))
  config <- read_yaml(file.path(folder, "config.yaml"))
  vintage_date <- config$tx_date
  fit_type <- config$reporting_delay_type
  delay_file <- list.files(
    folder,
    pattern = "^reporting_delay_.*\\.rds$",
    full.names = TRUE
  )
  delay <- read_rds(delay_file)
  if (fit_type == "data") {
    delay_pdf <- delay$pmf
  } else if (fit_type == "fit") {
    meanlog <- delay$parameters$meanlog$parameters$mean
    sdlog <- delay$parameters$sdlog$parameters$mean
    delay_pdf <- dlnorm(1:60, meanlog = meanlog, sdlog = sdlog)
    delay_pdf <- delay_pdf / sum(delay_pdf) # normalize
  } else if (fit_type == "manual") {
    delay_pdf <- config$report_delay_manual
  } else {
    stop("fit type must be one of 'fit', 'data', or 'manual'")
  }
  delay_info <- data.frame(
    day = seq_along(delay_pdf),
    pdf = delay_pdf,
    vintage_date = vintage_date,
    fit_type = fit_type
  )
  delay_list[[i]] <- delay_info
}

# Synthesize into dataframe
delay_df <- bind_rows(delay_list)

delay_df |>
  filter(
    vintage_date %in% as.Date(c(
      "2025-03-18", "2025-04-08", "2025-04-16",
      "2025-05-09", "2025-05-28", "2025-06-17"
    ))
  ) |>
  ggplot(aes(day, pdf, color = fit_type)) +
  geom_point() +
  geom_line() +
  facet_grid(vintage_date ~ .) +
  labs(
    x = "Delay (days)",
    y = "Probability",
    color = "Fit Type",
  ) +
  theme_minimal() +
  theme(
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
    "delays_comparison.png"
  ),
  width = 12, height = 12
)

delay_df |>
  filter(
    vintage_date %in% as.Date(c(
      "2025-03-18"
    ))
  ) |>
  ggplot(aes(day, pdf, color = fit_type)) +
  geom_point() +
  geom_line() +
  labs(
    x = "Delay (days)",
    y = "Probability",
    color = "Fit Type",
  ) +
  theme_minimal() +
  theme(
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
    "delays_3_18.png"
  ),
  width = 12, height = 12
)
