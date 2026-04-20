library(measlesnowcast) # See readme for installation instructions
library(EpiNow2)
library(tidyverse)
library(yaml)
library(ggthemes)
library(scoringutils)

# ============================================================================
# NOWCASTING A MEASLES OUTBREAK IN GERMANY IN 1861
# ============================================================================

# This script demonstrates a pipeline using EpiNow2 to nowcast measles using
# outbreak data from a measles outbreak in Hagelloch, Germany in 1861.
# See get_linelists.R for how we prepared the linelists used here.

# Note: this is a demonstration of the modeling pipeline and is not intended to
# be a rigorous analysis of the Hagelloch outbreak. For example, we use
# simulated report dates and a simple non-parametric delay distribution for
# demonstration purposes. For real data, you should have a reliable report date
# and carefully consider the appropriate delay distribution for your context.

# ============================================================================
# LOAD GERMANY MEASLES DATA
# ============================================================================
config_path <- file.path("input", "example_config.yaml")
cfg <- read_yaml(config_path)

set.seed(cfg$seed)
dir.create(cfg$output_dir, recursive = TRUE, showWarnings = FALSE)

# Load pre-built linelists and final linelist
linelist <- read.csv(
  file.path("input", "final_germany_linelist.csv")
) |>
  mutate(
    rash_date = as.Date(rash_date),
    report_date = as.Date(report_date)
  )

linelist |>
  mutate(reporting_delay = as.integer(report_date - rash_date)) |>
  ggplot(aes(reporting_delay)) +
  geom_histogram(binwidth = 1) +
  labs(
    x = "Reporting delay (from rash onset to report, days)",
    y = "Number of cases"
  ) +
  theme_minimal(base_size = 18)

outbreak_start <- min(linelist$rash_date, na.rm = TRUE)

linelist_paths <- sort(list.files(
  "input",
  pattern = "^provisional_linelist_.*\\.csv$",
  full.names = TRUE
))

# Ensure linelists contain complete dates
final_counts <- linelist |>
  count(rash_date, name = "confirm") |>
  rename(date = rash_date) |>
  complete(
    date = seq(outbreak_start, max(linelist$report_date), by = "day"),
    fill = list(confirm = 0)
  ) |>
  mutate(cumulative_confirm = cumsum(confirm))

# Plot outbreak curve with cutoff dates
colors <- scales::hue_pal()(length(cfg$cutoffs))

linelist |>
  count(rash_date, name = "confirm") |>
  ggplot(aes(rash_date, confirm)) +
  geom_col() +
  geom_vline(
    xintercept = outbreak_start + cfg$cutoffs,
    linetype = "dashed",
    color = colors,
    lwd = 1.5
  ) +
  labs(
    x = "Date of rash onset",
    y = "Number of cases"
  ) +
  theme_minimal(base_size = 18)


# =========================================================================
# FIT REPORTING DELAY DISTRIBUTION
# =========================================================================
# For real data, consider the appropriate maximum delay for your context.
all_delays <- seq_len(cfg$delay_max_days)
delay_days <- as.integer(linelist$report_date - linelist$rash_date)
tab <- table(factor(delay_days, levels = all_delays))
pmf <- as.numeric(tab) / sum(tab)

reporting_delay <- trunc_opts(
  dist = NonParametric(pmf, max = cfg$delay_max_days)
)

# ============================================================================
# MODEL OPTIONS
# ============================================================================
gen_int <- EpiNow2::Gamma(
  # shape controls dispersion; higher shape means less variance.
  # rate is derived from the desired mode: mode = (shape - 1) / rate.
  shape = cfg$gt_shape,
  rate = (cfg$gt_shape - 1) / cfg$gt_mode,
  max = cfg$gt_max
)
inc_per <- EpiNow2::Gamma(
  # max sets the upper support (days) for the distribution.
  shape = cfg$inc_shape,
  rate = (cfg$inc_shape - 1) / cfg$inc_mode,
  max = cfg$inc_max
)

gen_int_dist <- generation_time_opts(gen_int)
inc_per_dist <- delay_opts(inc_per)

stan_specs <- stan_opts(
  warmup = cfg$warmup,
  samples = cfg$samples,
  cores = cfg$cores, # 4 cores (adjust based on your machine)
  chains = cfg$chains,
  backend = cfg$backend,
  init = 0.1,
  seed = cfg$seed,
  control = list(
    adapt_delta = 0.97,
    max_treedepth = 12
  )
)

# =========================================================================
# RUN MODEL AND EXTRACT DATA
# =========================================================================
# Run nowcast on each linelist. Heads up, this takes a few minutes.
# Console messages appear with low case counts and long reporting delays
# but the model will still run and give reasonable estimates.
# For real data, you should carefully consider the appropriate delay
# distributions and sampling settings for your context.
# See https://epiforecasts.io/EpiNow2/stan/topics.html for more
# on model diagnostics and troubleshooting.
vintage_results <- map(
  linelist_paths,
  ~ run_nowcast(
    linelist_path = .x,
    cfg = cfg,
    gen_int_dist = gen_int_dist,
    inc_per_dist = inc_per_dist,
    reporting_delay = reporting_delay,
    stan_specs = stan_specs,
    outbreak_start = outbreak_start,
    save_model_fits = TRUE
  )
)


# Extract data
vintage_results_df <- bind_rows(lapply(vintage_results, `[[`, "summary")) |>
  left_join(final_counts, by = "date") |>
  mutate(vintage_date = as.Date(vintage_date)) |>
  select(
    vintage_date,
    date,
    confirm_provisional,
    cumulative_provisional,
    confirm,
    cumulative_confirm,
    cuml_median,
    cuml_lower_50,
    cuml_upper_50
  )

# =========================================================================
# VALIDATION PLOT
# =========================================================================
vintage_results_df |>
  mutate(vintage_date = as.factor(vintage_date)) |>
  ggplot(aes(date)) +
  geom_ribbon(
    aes(
      ymin = cuml_lower_90,
      ymax = cuml_upper_90,
      fill = vintage_date
    ),
    alpha = 0.2
  ) +
  geom_ribbon(
    aes(
      ymin = cuml_lower_50,
      ymax = cuml_upper_50,
      fill = vintage_date
    ),
    alpha = 0.3
  ) +
  geom_line(aes(y = cumulative_confirm)) +
  geom_line(aes(y = cumulative_provisional, color = vintage_date)) +
  geom_line(aes(y = cuml_median, color = vintage_date), linetype = "dashed") +
  scale_color_manual(values = colors) +
  scale_fill_manual(values = colors) +
  facet_wrap(~vintage_date) +
  labs(
    x = "Date of rash onset",
    y = "Cumulative cases"
  ) +
  theme_minimal(base_size = 18) +
  theme(
    legend.position = "none",
    axis.text.x = element_text(angle = 45, hjust = 1)
  )


# =========================================================================
# GENERATE SCORING TABLE
# =========================================================================
all_samples <- bind_rows(lapply(vintage_results, `[[`, "samples")) |>
  filter(type == "estimate based on partial data") |>
  left_join(final_counts, by = "date") |>
  select(-strat)

obj <- as_forecast_sample(
  all_samples,
  forecast_unit = c("vintage_date", "date"),
  observed = "confirm",
  predicted = "value",
  sample_id = "sample"
) |>
  transform_forecasts(fun = log_shift, offset = 1, append = TRUE)

obj_quant <- obj |> as_forecast_quantile()

## Score forecasts using scoringutils
ncast_scored_log <- score(obj) |>
  filter(scale == "log") |>
  summarize_scores(by = "vintage_date")

ncast_scored_natural <- score(obj) |>
  filter(scale == "natural") |>
  summarize_scores(by = "vintage_date")

ncast_scored_quant <- score(obj_quant) |>
  filter(scale == "log") |>
  summarize_scores(by = "vintage_date")

# provisional counts and nowcast summaries for scoring table
nowcast_summary_table <- vintage_results_df |>
  filter(date == vintage_date) |>
  mutate(
    nowcast = paste0(
      cuml_median,
      " (",
      cuml_lower_50,
      "-",
      cuml_upper_50,
      ")"
    )
  )

# nowcast + metrics summary table
summary <- tibble(
  vintage_date = ncast_scored_log$vintage_date,
  ncast = nowcast_summary_table$nowcast,
  prov_cases = nowcast_summary_table$cumulative_provisional,
  cases = nowcast_summary_table$cumulative_confirm,
  crps = round(ncast_scored_log$crps, 3),
  wis = round(ncast_scored_quant$wis, 3),
  coverage_50 = round(ncast_scored_quant$interval_coverage_50, 3),
  coverage_90 = round(ncast_scored_quant$interval_coverage_90, 3),
  ae_median = round(ncast_scored_natural$ae_median, 1)
)

write_csv(summary, file.path(cfg$output_dir, "scores_summary.csv"))
