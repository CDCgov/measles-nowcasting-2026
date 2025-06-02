library(EpiNow2)
library(tidyverse)
library(yaml)

##### read data and set priors #####
config <- read_yaml(file.path("input", "config.yaml"))

data <- read_csv(file.path("output", "cdc_entry_counts.csv"))

rt_prior_mean <- config$rt_prior_mean
rt_prior_sd <- config$rt_prior_sd

# for models with underreporting
obs_mean <- config$obs_mean
obs_sd <- config$obs_sd

# delay distributions
gt <- read_rds(file.path("output", "generation_interval.rds"))
incubation_period <- read_rds(file.path("output", "incubation_period.rds"))
combined_delays <- read_rds(file.path("output", "combined_delays.rds"))

epinow2_gt <- generation_time_opts(gt)
epinow2_delay <- delay_opts(combined_delays)

##### Estimate Rt (no underreporting) #####
fit <- epinow(
  data,
  generation_time = epinow2_gt,
  delays = epinow2_delay,
  rt = rt_opts(LogNormal(mean = rt_prior_mean, sd = rt_prior_sd)),
  forecast = forecast_opts(horizon = 14),
  gp = gp_opts(),
  obs = obs_opts(),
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
  file.path("output", "rt_fit_no_underreporting.rds")
)

png(file.path("output", "rt_no_underreporting.png"),
  width = 800, height = 600
)
plot(fit)
dev.off()


##### Estimate Rt (with underreporting) #####
fit_underreporting <- epinow(
  data,
  generation_time = epinow2_gt,
  delays = epinow2_delay,
  rt = rt_opts(LogNormal(mean = config$rt_prior_mean, sd = config$rt_prior_sd)),
  forecast = forecast_opts(horizon = 14),
  gp = gp_opts(),
  obs = obs_opts(scale = Normal(mean = obs_mean, sd = obs_sd)),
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
  fit_underreporting,
  file.path("output", "rt_fit_with_underreporting.rds")
)

png(file.path("output", "rt_with_underreporting.png"),
  width = 800, height = 600
)
plot(fit_underreporting)
dev.off()
