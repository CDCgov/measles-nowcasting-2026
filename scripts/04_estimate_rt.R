library(EpiNow2)
library(tidyverse)
library(yaml)
library(rstan)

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


#### Stan specifications ####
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

##### Estimate Rt (with GP) #####
fit_gp <- epinow(
  data,
  generation_time = epinow2_gt,
  delays = epinow2_delay,
  rt = rt_opts(
    LogNormal(
      mean = config$rt_prior_mean,
      sd = config$rt_prior_sd
    )
  ),
  forecast = forecast_opts(horizon = 14),
  gp = gp_opts(
    ls = LogNormal(
      mean = 7,
      sd = 7,
      max = 60
    )
  ),
  obs = obs_opts(scale = Normal(mean = obs_mean, sd = obs_sd)),
  truncation = epinow2_trunc,
  stan = stan_specs,
  verbose = interactive()
)

write_rds(
  fit_gp,
  file.path(out_dir, "rt_fit_gp.rds")
)

png(file.path(out_dir, "rt_fit_gp.png"),
  width = 800, height = 600
)
plot(fit_gp)
dev.off()


##### Estimate Rt (with RW) #####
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

write_rds(
  fit_rw,
  file.path(out_dir, "rt_fit_rw.rds")
)

png(file.path(out_dir, "rt_fit_rw.png"),
  width = 800, height = 600
)
plot(fit_rw)
dev.off()
