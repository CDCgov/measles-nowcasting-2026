# series of tests for rt_opts with different configurations
# local testing, not part of pipeline
###################
library(EpiNow2)
library(yaml)
library(tidyverse)

dir.create(file.path("output", "SC_test"))

##### read data and set priors #####
dir <- "output/rt_analysis_2026-01-16_data_SC"
config <- read_yaml(file.path(dir, "config.yaml"))
data <- read_csv(file.path(dir, "rash_onset_counts.csv"))
rt_prior_mean <- config$rt_prior_mean
rt_prior_sd <- config$rt_prior_sd
obs_mean <- config$obs_mean
obs_sd <- config$obs_sd
gt <- read_rds(file.path(dir, "generation_interval.rds"))
incubation_period <- read_rds(file.path(dir, "incubation_period.rds"))
trunc_delay <- read_rds(file.path(dir, "reporting_delay.rds"))
epinow2_trunc <- trunc_opts(dist = trunc_delay)
epinow2_gt <- generation_time_opts(gt)
epinow2_delay <- delay_opts(incubation_period)

stan_specs <- stan_opts(
  warmup = 10000,
  samples = 5000,
  cores = config$cores,
  chains = 8,
  backend = "cmdstanr",
  seed = config$seed,
  control = list(
    adapt_delta = 0.99,
    max_treedepth = 12
  )
)

##### Estimate Rt (gp_default specs)
fit_gp <- epinow(
  data,
  generation_time = epinow2_gt,
  delays = epinow2_delay,
  rt = rt_opts(
    LogNormal(
      mean = rt_prior_mean,
      sd = rt_prior_sd,
    )
  ),
  forecast = forecast_opts(horizon = 14),
  gp = gp_opts(),
  obs = obs_opts(scale = Normal(mean = obs_mean, sd = obs_sd)),
  truncation = epinow2_trunc,
  stan = stan_specs,
  verbose = interactive()
)

saveRDS(
  fit_gp,
  file.path("output", "SC_test", "rt_fit_gp_default.rds")
)

##### Estimate Rt (GP specs suggested by Katie) #####
fit_gp_7 <- epinow(
  data,
  generation_time = epinow2_gt,
  delays = epinow2_delay,
  rt = rt_opts(
    LogNormal(
      mean = rt_prior_mean,
      sd = rt_prior_sd,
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

saveRDS(
  fit_gp_7,
  file.path("output", "SC_test", "rt_fit_gp_ls7.rds")
)

##### Estimate Rt (GP specs shorter temporal correlation in Rt) #####
fit_gp_2 <- epinow(
  data,
  generation_time = epinow2_gt,
  delays = epinow2_delay,
  rt = rt_opts(
    LogNormal(
      mean = rt_prior_mean,
      sd = rt_prior_sd,
    )
  ),
  forecast = forecast_opts(horizon = 14),
  gp = gp_opts(
    ls = LogNormal(
      mean = 2,
      sd = 7,
      max = 21
    )
  ),
  obs = obs_opts(scale = Normal(mean = obs_mean, sd = obs_sd)),
  truncation = epinow2_trunc,
  stan = stan_specs,
  verbose = interactive()
)

saveRDS(
  fit_gp_2,
  file.path("output", "SC_test", "rt_fit_gp_ls2.rds")
)


##### Estimate Rt (RW specs) #####
# took like 5 mins
fit_rw_7 <- epinow(
  data,
  generation_time = epinow2_gt,
  delays = epinow2_delay,
  rt = rt_opts(
    LogNormal(
      mean = rt_prior_mean,
      sd = rt_prior_sd,
    ),
    rw = 7
  ),
  forecast = forecast_opts(horizon = 14),
  gp = NULL,
  obs = obs_opts(scale = Normal(mean = obs_mean, sd = obs_sd)),
  truncation = epinow2_trunc,
  stan = stan_specs,
  verbose = interactive()
)

saveRDS(
  fit_rw_7,
  file.path("output", "SC_test", "rt_fit_rw_7.rds")
)

fit_rw_1 <- epinow(
  data,
  generation_time = epinow2_gt,
  delays = epinow2_delay,
  rt = rt_opts(
    LogNormal(
      mean = rt_prior_mean,
      sd = rt_prior_sd,
    ),
    rw = 1,
    future = "project" # this is questionable
  ),
  forecast = forecast_opts(horizon = 14),
  gp = NULL,
  obs = obs_opts(scale = Normal(mean = obs_mean, sd = obs_sd)),
  truncation = epinow2_trunc,
  stan = stan_specs,
  verbose = interactive()
)

saveRDS(
  fit_rw_1,
  file.path("output", "SC_test", "rt_fit_rw_1.rds")
)



### adding in missing rash onsets ###
library(readxl)
library(tidyverse)

raw_ll <- read_xlsx("input/CDC Measles SC LL__Updated_01162026.xlsx")

clean_ll <- raw_ll |>
  filter(`Outbreak Name` == "25-074") |>
  select(
    rash_date = `Rash Onset Date`,
    event_date = `Event Date`
  ) |>
  mutate(
    rash_date = as.Date(rash_date),
    event_date = as.Date(event_date),
    pseudo_delay = sample(2:4, n(), replace = TRUE),
    rash_date = if_else(is.na(rash_date),
      as.Date(event_date) - pseudo_delay,
      as.Date(rash_date)
    )
  ) |>
  select(-pseudo_delay) |>
  mutate(confirm = 1)

pseudo_data <- aggregate(confirm ~ rash_date, data = clean_ll, FUN = sum) |>
  rename(date = rash_date) |>
  complete(
    date = seq.Date(min(date), max(date), by = "day"),
    fill = list(confirm = 0)
  )


##### With pseudo rash onsets: Estimate Rt (RW specs) #####
# took like 5 mins
fit_rw_1_pseudo <- epinow(
  pseudo_data,
  generation_time = epinow2_gt,
  delays = epinow2_delay,
  rt = rt_opts(
    LogNormal(
      mean = rt_prior_mean,
      sd = rt_prior_sd,
    ),
    rw = 1,
    future = "project" # this is questionable
  ),
  forecast = forecast_opts(horizon = 14),
  gp = NULL,
  obs = obs_opts(scale = Normal(mean = obs_mean, sd = obs_sd)),
  truncation = epinow2_trunc,
  stan = stan_specs,
  verbose = interactive()
)

saveRDS(
  fit_rw_1_pseudo,
  file.path("output", "SC_test", "rt_fit_rw_1_pseudo.rds")
)


##### Extract Rt estimates and compare #####
get_r_estimates <- function(fit, method_name) {
  fit$estimates$summarised |>
    filter(variable == "R") |>
    select(date, median, lower_90, upper_90) |>
    mutate(method = method_name)
}

rt_estimates <- bind_rows(
  get_r_estimates(fit_gp, "gp_default"),
  get_r_estimates(fit_gp_7, "gp_ls7"),
  get_r_estimates(fit_gp_2, "gp_ls2"),
  get_r_estimates(fit_rw_7, "rw_7"),
  get_r_estimates(fit_rw_1, "rw_1")
)

rt_comp <- rt_estimates |>
  ggplot(aes(x = date, y = median, color = method, fill = method)) +
  geom_ribbon(aes(ymin = lower_90, ymax = upper_90), alpha = 0.2, color = NA) +
  geom_line() +
  geom_vline(xintercept = as.Date("2026-01-16"), linetype = "dashed") +
  facet_grid(~method) +
  scale_x_date(
    date_labels = "%m/%d",
    date_breaks = "4 weeks",
  ) +
  labs(
    y = "Estimated Rt",
    x = "Date"
  ) +
  theme_minimal()

ggsave(file.path("output", "SC_test", "rt_comp.png"),
  plot = rt_comp, width = 7, height = 5
)



### plot comparing missing rash onset to not
rt_estimates_pseudo <- bind_rows(
  get_r_estimates(fit_rw_1, "rw_1"),
  get_r_estimates(fit_rw_1_pseudo, "rw_1_with_pseudo")
)

rt_pseudo <- rt_estimates_pseudo |>
  ggplot(aes(x = date, y = median, color = method, fill = method)) +
  geom_ribbon(aes(ymin = lower_90, ymax = upper_90), alpha = 0.2, color = NA) +
  geom_line() +
  geom_vline(xintercept = as.Date("2026-01-16"), linetype = "dashed") +
  facet_grid(~method) +
  scale_x_date(
    date_labels = "%m/%d",
    date_breaks = "4 weeks",
  ) +
  labs(
    y = "Estimated Rt",
    x = "Date"
  ) +
  theme_minimal()

ggsave(file.path("output", "SC_test", "rt_pseudo.png"),
  plot = rt_pseudo, width = 7, height = 5
)
