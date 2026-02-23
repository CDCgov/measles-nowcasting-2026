library(EpiNow2)
library(tidyverse)
library(yaml)
library(rstan)

# ============================================================================
# INPUTS AND CONFIGURATION
# ============================================================================
out_dir <- Sys.getenv("OUTDIR", unset = "test")
config <- read_yaml(file.path(out_dir, "config.yaml"))
data <- read_csv(file.path(out_dir, "rash_onset_counts.csv"))

# ============================================================================
# PRIORS AND OBSERVATION MODEL
# ============================================================================
rt_prior_mean <- config$rt_prior_mean
rt_prior_sd <- config$rt_prior_sd

obs_mean <- config$obs_mean
obs_sd <- config$obs_sd

# ============================================================================
# DELAY DISTRIBUTIONS AND TRUNCATION
# ============================================================================
gt <- read_rds(file.path(out_dir, "generation_interval.rds"))
incubation_period <- read_rds(file.path(out_dir, "incubation_period.rds"))

trunc_delay <- read_rds(file.path(out_dir, "reporting_delay.rds"))

epinow2_trunc <- trunc_opts(dist = trunc_delay)
epinow2_gt <- generation_time_opts(gt)
epinow2_delay <- delay_opts(incubation_period)


# ============================================================================
# STAN CONFIGURATION
# ============================================================================
stan_specs <- stan_opts(
  warmup = 5000,
  samples = config$samples,
  cores = config$cores,
  chains = 8,
  backend = "cmdstanr",
  seed = config$seed,
  control = list(
    adapt_delta = 0.99,
    max_treedepth = 12
  )
)


# ============================================================================
# ESTIMATE RT WITH A RANDOM WALK
# ============================================================================
fit_rw <- epinow(
  data,
  generation_time = epinow2_gt,
  delays = epinow2_delay,
  rt = rt_opts(
    LogNormal(
      mean = rt_prior_mean,
      sd = rt_prior_sd,
    ),
    rw = 1
  ),
  forecast = forecast_opts(horizon = 14),
  gp = NULL,
  obs = obs_opts(scale = Normal(mean = obs_mean, sd = obs_sd)),
  truncation = epinow2_trunc,
  stan = stan_specs,
  verbose = interactive()
)

# nolint start
# fit_rw <- tibble(summary(fit_rw, type = "parameters")) |> mutate(
#  model = "rw"
# )

# out <- bind_rows(fit_rw) |> pivot_wider(
#  names_from = model,
#  values_from = estimate
# )
# nolint end

# ============================================================================
# SAVE MODEL OUTPUT
# ============================================================================
write_rds(
  fit_rw,
  file.path(out_dir, "rt_fit_rw.rds")
)

# nolint start
# write_csv(
#  out,
#  file.path(out_dir, "rt_summary.csv")
# )
# nolint end
# ============================================================================
# SAVE DIAGNOSTIC PLOT
# ============================================================================
png(file.path(out_dir, "rt_fit_rw.png"),
  width = 800, height = 600
)
plot(fit_rw)
dev.off()
