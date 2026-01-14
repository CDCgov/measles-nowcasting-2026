library(tidyverse)
library(yaml)
library(EpiEstim)

# if not running from makefile, set OUTDIR to folder where model output is saved
out_dir <- Sys.getenv("OUTDIR", unset = "test")
config <- read_yaml(file.path(out_dir, "config.yaml"))
vint <- config$date

### SETUP for epiestim:
mode <- 12
days <- 0:29
shape <- 8
rate <- (shape - 1) / mode
gamma_pdf <- dgamma(days, shape = shape, rate = rate)

### Read in cleaned linelist data from output dir
counts_data <- read_csv(file.path(out_dir, "rash_onset_counts.csv")) |>
  select(rash_date = date, I = confirm)

### Read in nowcasts
vintage_results_df <- read_csv(file.path(
  out_dir,
  paste0("vintage_results_", vint, ".csv")
))

### Run EpiEstim on raw data
res <- estimate_R(counts_data$I,
  method = "non_parametric_si",
  config = make_config(list(
    si_distr = gamma_pdf,
    t_start = seq(2, nrow(counts_data) - 6),
    t_end = seq(8, nrow(counts_data))
  ))
)


### Run EpiEstim on nowcast data
nowcasts <- vintage_results_df |>
  filter(
    vintage_date == as.Date(vint)
  ) |>
  select(date, I = median, confirm)

res_nowcast <- estimate_R(nowcasts$I,
  method = "non_parametric_si",
  config = make_config(list(
    si_distr = gamma_pdf,
    t_start = seq(2, nrow(nowcasts) - 6),
    t_end = seq(8, nrow(nowcasts))
  ))
)

# extract Rt estimates
r_raw <- data.frame(
  date = res$R$t_start,
  R = res$R$`Mean(R)`,
  data = "raw"
)
r_nowcast <- data.frame(
  date = res_nowcast$R$t_start,
  R = res_nowcast$R$`Mean(R)`,
  data = "nowcast"
)

r_combined <- bind_rows(r_raw, r_nowcast)

dates_df <- counts_data |>
  select(rash_date) |>
  mutate(date = row_number())

r_combined <- r_combined |>
  left_join(dates_df, by = "date") |>
  select(actual_date = rash_date, R, data)

r_combined |>
  ggplot(aes(
    x = actual_date, y = R,
    color = factor(data,
      levels = c("raw", "nowcast"),
      labels = c("Raw data", "Nowcasted data")
    )
  )) +
  geom_line() +
  geom_hline(yintercept = 1, linetype = "dashed") +
  scale_x_date(
    date_labels = "%m/%d",
    date_breaks = "1 week"
  ) +
  labs(
    x = "Date",
    y = expression(R[t]), color = ""
  ) +
  theme_minimal() +
  theme(
    axis.text.x = element_text(angle = 45, hjust = 1)
  )

ggsave(
  file.path(
    out_dir,
    paste0("epiestim_rt_nowcast_data.png")
  ),
  width = 10, height = 6
)
