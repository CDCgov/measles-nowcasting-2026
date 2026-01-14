library(EpiNow2)
library(tidyverse)
library(yaml)

##### read data and set priors #####
out_dir <- Sys.getenv("OUTDIR", unset = "test")
config <- read_yaml(file.path(out_dir, "config.yaml"))
data <- read_csv(file.path(out_dir, "rash_onset_counts.csv"))

rt_prior_mean <- config$rt_prior_mean
rt_prior_sd <- config$rt_prior_sd

# for models with underreporting
obs_mean <- config$obs_mean
obs_sd <- config$obs_sd

# delay distributions
gt <- read_rds(file.path(out_dir, "generation_interval.rds"))
incubation_period <- read_rds(file.path(out_dir, "incubation_period.rds"))

# reporting / truncation based on setup
trunc_delay <- read_rds(file.path(out_dir, "reporting_delay.rds"))

epinow2_trunc <- trunc_opts(dist = trunc_delay)
epinow2_gt <- generation_time_opts(gt)
epinow2_delay <- delay_opts(incubation_period)

##### Estimate Rt (no underreporting) #####
fit <- epinow(
  data,
  generation_time = epinow2_gt,
  delays = epinow2_delay,
  rt = rt_opts(LogNormal(mean = rt_prior_mean, sd = rt_prior_sd)),
  forecast = forecast_opts(horizon = 14),
  gp = gp_opts(),
  # # start with gp, then play with RW with higher prior on variance
  # RW will take longer,
  # katie suggests: gp_opts(LogNormal(mean = 7, sd = 7, max = 60)),
  obs = obs_opts(),
  truncation = epinow2_trunc,
  stan = stan_opts(
    cores = config$cores,
    chains = 4,
    seed = config$seed,
    control = list(
      adapt_delta = 0.99,
      max_treedepth = 12
    )
  ),
  verbose = interactive()
)
write_rds(
  fit,
  file.path(out_dir, "rt_fit_no_underreporting.rds")
)

png(file.path(out_dir, "rt_no_underreporting.png"),
  width = 800, height = 600
)
plot(fit)
dev.off()


##### Estimate Rt (with underreporting) #####
fit_underreporting <- epinow(
  data,
  generation_time = epinow2_gt,
  delays = epinow2_delay,
  rt = rt_opts(
    LogNormal(
      mean = config$rt_prior_mean,
      sd = config$rt_prior_sd
    ),
    future = "project"
  ),
  forecast = forecast_opts(horizon = 14),
  gp = gp_opts(),
  obs = obs_opts(scale = Normal(mean = obs_mean, sd = obs_sd)),
  truncation = epinow2_trunc,
  stan = stan_opts(
    cores = config$cores,
    samples = config$samples,
    chains = 4,
    seed = config$seed,
    control = list(
      adapt_delta = 0.99,
      max_treedepth = 12
    )
  ),
  verbose = interactive()
)

write_rds(
  fit_underreporting,
  file.path(out_dir, "rt_fit_with_underreporting.rds")
)

png(file.path(out_dir, "rt_with_underreporting.png"),
  width = 800, height = 600
)
plot(fit_underreporting)
dev.off()
