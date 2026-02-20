library(EpiNow2)
library(tidyverse)
library(yaml)

# ============================================================================
# NOWCASTING A MEASLES OUTBREAK IN GERMANY IN 1861
# ============================================================================

# This script demonstrates how to use EpiNow2 to nowcast measles using using
# simulated data. The rash data is from a measles outbreak in Hagelloch,
# Germany in 1861, which is available at
# https://github.com/reconverse/outbreaks/tree/master

# ============================================================================
# CONFIGURATION AND LOAD GERMANY MEASLES DATA
# ============================================================================
config_path <- file.path("scripts", "example", "example_config.yaml")
cfg <- read_yaml(config_path)

set.seed(cfg$seed)
dir.create(cfg$output_dir, recursive = TRUE, showWarnings = FALSE)

# Load data (it has lots of interesting variables but we just select rash date)
load(url(cfg$data_url))
data_raw <- measles_hagelloch_1861 |>
  select(rash_date = date_of_rash)

# These models require a report date, which is not contained within this
# example dataset. For use on real data, you should have a reliable report
# date. For this example, we simulate report dates by adding a random delay to
# the rash date with a specified mean and standard deviation.
meanlog <- log(cfg$delay_mean_days) - 0.5 * cfg$delay_sdlog^2
delay_days <- rlnorm(nrow(data_raw), meanlog = meanlog, sdlog = cfg$delay_sdlog)
delay_days <- pmin(round(delay_days), cfg$delay_max_days)

# Here is the full example linelist:
linelist <- data_raw |>
  mutate(
    delay_days = delay_days,
    report_date = rash_date + delay_days
  ) |>
  select(-delay_days)

# =========================================================================
# BUILD FAKE LINELISTS (FOR DEMO PURPOSES)
# =========================================================================
# To demostrate nowcasting over the course of an outbreak,
# we build successive linelists that only include data up to certain cutoffs
# which are defined in the config
outbreak_start <- min(linelist$rash_date, na.rm = TRUE)

build_cutoff_linelists <- function(cutoff_days) {
  cutoff_date <- outbreak_start + cutoff_days
  cutoff_label <- format(cutoff_date, "%Y-%m-%d")
  linelist_path <- file.path(
    cfg$output_dir,
    paste0("linelist_cutoff_", cutoff_label, ".csv")
  )

  linelist_cutoff <- linelist |>
    filter(report_date <= (cutoff_date - 1)) |>
    arrange(rash_date)

  write.csv(linelist_cutoff, linelist_path, row.names = FALSE)

  linelist_path
}

# With real data, you would just have names of linelists here
# and would skip the step of "building" them
walk(cfg$cutoffs, build_cutoff_linelists)

# Plot data
colors <- c(
  scales::hue_pal()(length(cfg$cutoffs))
)

linelist |>
  count(rash_date, name = "confirm") |>
  ggplot(aes(rash_date, confirm)) +
  geom_col() +
  geom_vline(
    xintercept = (outbreak_start + cfg$cutoffs),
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
# REPORTING DELAY DISTRIBUTION
# =========================================================================
all_delays <- 1:9
tab <- table(factor(delay_days, levels = all_delays))
pmf <- as.numeric(tab) / sum(tab)

reporting_delay <- trunc_opts(dist = NonParametric(pmf))

# ============================================================================
# MODEL OPTIONS
# ============================================================================
gen_int <- EpiNow2::Gamma(
  # shape controls dispersion; higher shape means less variance.
  # rate is derived from the desired mode: mode = (shape - 1) / rate.
  shape = cfg$gt_shape,
  rate = (cfg$gt_shape - 1) / cfg$gt_mode, max = cfg$gt_max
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
  warmup = 10000,
  samples = 10000,
  cores = 8,
  chains = 8,
  backend = cfg$backend,
  init = 0.1,
  seed = cfg$seed,
  control = list(
    adapt_delta = 0.97,
    max_treedepth = 12
  )
)

# =========================================================================
# RUN MODEL FOR EACH LINELIST
# =========================================================================
run_nowcast <- function(linelist_path) {
  cutoff_label <- sub(
    "^linelist_cutoff_(.*)\\.csv$", "\\1",
    basename(linelist_path)
  )
  cutoff_date <- as.Date(cutoff_label)
  if (is.na(cutoff_date)) {
    stop("Could not parse cutoff date from: ", linelist_path)
  }

  linelist_loaded <- read.csv(linelist_path) |>
    mutate(
      rash_date = as.Date(rash_date),
      report_date = as.Date(report_date)
    )

  observed <- linelist_loaded |>
    count(rash_date, name = "confirm") |>
    complete(
      rash_date = seq(outbreak_start, cutoff_date, by = "day"),
      fill = list(confirm = 0)
    ) |>
    rename(date = rash_date) |>
    data.frame()


  fit <- epinow(
    observed,
    generation_time = gen_int_dist,
    delays = inc_per_dist,
    rt = rt_opts(
      LogNormal(
        mean = 1.0,
        sd = 1.5
      ),
      rw = 1
    ),
    forecast = forecast_opts(horizon = 0),
    obs = obs_opts(scale = Normal(mean = cfg$obs_mean, sd = cfg$obs_sd)),
    truncation = reporting_delay,
    stan = stan_specs,
    verbose = interactive()
  )

  out_rds <- file.path(
    cfg$output_dir,
    paste0("epinow_cutoff_", cutoff_label, ".rds")
  )
  write_rds(fit, out_rds)


  out_png <- file.path(
    cfg$output_dir,
    paste0("epinow_cutoff_", cutoff_label, ".png")
  )
  png(out_png, width = 800, height = 600)
  on.exit(dev.off(), add = TRUE)
  print(plot(fit))

  linelist_used <- linelist_loaded |>
    count(rash_date, name = "confirm_temp") |>
    rename(date = rash_date) |>
    mutate(date = as.Date(date))

  summary(
    fit,
    output = "estimated_reported_cases"
  ) |>
    select(-type) |>
    mutate(vintage_date = cutoff_date) |>
    left_join(linelist_used, by = "date")
}

linelist_paths <- list.files(
  cfg$output_dir,
  pattern = "linelist_cutoff_.*\\.csv",
  full.names = TRUE
)

# Run nowcast on each linelist. Heads up, this takes ~5-10 mins.
vintage_results <- map(linelist_paths, run_nowcast)

# =========================================================================
# EXTRACT VINTAGE NOWCAST RESULTS
# =========================================================================
latest_linelist <- linelist |>
  count(rash_date, name = "confirm") |>
  rename(date = rash_date)

vintage_results_df <- bind_rows(vintage_results) |>
  left_join(latest_linelist, by = "date") |>
  mutate(vintage_date = as.Date(vintage_date))

plotting_cumulative <- vintage_results_df |>
  group_by(vintage_date) |>
  mutate(
    confirm_temp = ifelse(
      is.na(confirm_temp) & date <= vintage_date,
      0,
      confirm_temp
    ),
    confirm = ifelse(is.na(confirm) & date <= vintage_date, 0, confirm),
    cumulative_cases = cumsum(confirm_temp),
    cumulative_nowcast_mean = cumsum(mean),
    cumulative_nowcast_median = cumsum(median),
    cumulative_lower = cumsum(lower_50),
    cumulative_upper = cumsum(upper_50),
    cumulative_cases_latest = cumsum(confirm)
  ) |>
  ungroup()

most_recent_data <- plotting_cumulative |>
  filter(vintage_date == max(vintage_date)) |>
  select(date,
    most_recent_cumulative_cases = cumulative_cases
  )

plotting_dates <- vintage_results_df |>
  expand(date, vintage_date) |>
  arrange(vintage_date) |>
  full_join(most_recent_data, by = "date") |>
  group_by(vintage_date) |>
  filter(date > vintage_date - 30 & date < vintage_date + 21) ## set plot window

plotting_dates |>
  left_join(plotting_cumulative, by = c("date", "vintage_date")) |>
  ggplot() +
  geom_line(
    aes(
      x = date,
      y = most_recent_cumulative_cases
    ),
    linewidth = 0.5
  ) +
  geom_line(
    aes(
      x = date,
      y = cumulative_cases,
      color = factor(vintage_date)
    ),
    linewidth = .7
  ) +
  geom_line(
    aes(
      x = date,
      y = cumulative_nowcast_mean,
      color = factor(vintage_date)
    ),
    linetype = "dashed",
    linewidth = .7
  ) +
  geom_ribbon(
    aes(
      x = date,
      ymin = cumulative_lower,
      ymax = cumulative_upper,
      fill = factor(vintage_date)
    ),
    alpha = 0.15
  ) +
  scale_color_manual(values = colors) +
  scale_fill_manual(values = colors) +
  facet_wrap(~vintage_date,
    scales = "free_x"
  ) +
  ggthemes::theme_clean(base_size = 18) +
  labs(
    title = "Hagelloch Germany Measles Outbreak (1861-62)",
    subtitle = "Nowcasts (dashed) with 50% range vs final data (black)",
    color = "Vintage Date",
    fill = "Vintage Date",
    x = "Date of rash onset",
    y = "Cumulative cases with rash onset"
  )
