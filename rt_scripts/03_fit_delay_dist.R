library(tidyverse)
library(ggplot2)
library(epidist) # see: https://github.com/epinowcast/epidist
library(tidybayes) # uses add_edpred_draws function
library(modelr) # uses data_grid function
library(EpiNow2)
library(yaml)
library(readxl)

##### Load recent linelist to filter from #####
config <- read_yaml(file.path("input", "config.yaml"))

if (!config$reporting_delay_type %in% c("fit", "data", "manual")) {
  stop("config$reporting_delay_type must be one of 'fit', 'data', or 'manual'")
}

recent_tx_raw <- list.files(
  path = "input",
  pattern = paste0("CFA_Report_TX_Rep_", config$delay_dataset),
  full.names = TRUE
)
recent_nm_raw <- list.files(
  path = "input",
  pattern = paste0("CFA_Report_NM_Rep_", config$delay_dataset),
  full.names = TRUE
)
raw_tx <- read_xlsx(recent_tx_raw)
raw_nm <- read_xlsx(recent_nm_raw)

clean_tx <- raw_tx |>
  mutate(
    rash_date = as.Date(`Rash Onset Date`),
    cdc_entry_date = as.Date(`Date of Entry to CDC DB`)
  ) |>
  select(rash_date, cdc_entry_date) |>
  filter(rash_date >= config$start_date) |>
  mutate(state = "TX")

clean_nm <- raw_nm |>
  mutate(
    rash_date = as.Date(`Rash Onset Date`),
    cdc_entry_date = as.Date(`Date of Entry to CDC DB`)
  ) |>
  select(rash_date, cdc_entry_date) |>
  filter(rash_date >= config$start_date) |>
  mutate(state = "NM")

delay_data <- bind_rows(clean_nm, clean_tx) |>
  mutate(delay = as.numeric(cdc_entry_date - rash_date)) |>
  filter(
    cdc_entry_date < config$tx_date,
    cdc_entry_date >= config$start_date,
    delay >= 0, !is.na(delay)
  )

#### Correcting index day for delays ####
if (config$correct_index_day) {
  delay_data <- delay_data |>
    mutate(delay = ifelse(delay == 1, 2, delay)) |>
    mutate(delay = delay - 1)
}

#### Plot delays ####
p1 <- delay_data |>
  ggplot(aes(x = delay)) +
  geom_histogram(binwidth = 1, fill = "blue", color = "black") +
  labs(
    title = "Reporting delay, all data ",
    x = "Delay between rash onset and CDC DB Entry", y = "Frequency"
  ) +
  theme_minimal()

p2 <- delay_data |>
  filter(state == "NM") |>
  ggplot(aes(x = delay)) +
  geom_histogram(binwidth = 1, fill = "blue", color = "black") +
  labs(
    title = "Reporting delay, NM",
    x = "Delay between rash onset and CDC DB Entry", y = "Frequency"
  ) +
  theme_minimal()

p3 <- delay_data |>
  filter(state == "TX") |>
  ggplot(aes(x = delay)) +
  geom_histogram(binwidth = 1, fill = "blue", color = "black") +
  labs(
    title = "Reporting delay, TX ",
    x = "Delay between rash onset and CDC DB Entry", y = "Frequency"
  ) +
  theme_minimal()

delay_hists <- gridExtra::grid.arrange(p1, p2, p3, ncol = 2)
ggsave(file.path("output", "reporting_delay_histogram.png"),
  plot = delay_hists, width = 7, height = 5
)

a <- delay_data |>
  filter(cdc_entry_date < "2025-04-01") |>
  ggplot(aes(x = delay)) +
  geom_histogram(binwidth = 1, fill = "blue", color = "black") +
  labs(
    title = "DB entry before Apr 01, 2025 ",
    x = "Delay between rash onset and CDC DB Entry", y = "Frequency"
  ) +
  theme_minimal()

b <- delay_data |>
  filter(cdc_entry_date > "2025-04-01") |>
  ggplot(aes(x = delay)) +
  geom_histogram(binwidth = 1, fill = "blue", color = "black") +
  labs(
    title = "DB entry after Apr 01, 2025",
    x = "Delay rash onset + DB Entry", y = "Frequency"
  ) +
  theme_minimal()

c <- delay_data |>
  filter(rash_date < "2025-04-01") |>
  ggplot(aes(x = delay)) +
  geom_histogram(binwidth = 1, fill = "blue", color = "black") +
  labs(
    title = "Rash onset before Apr 01, 2025 ",
    x = "Delay rash onset + DB Entry", y = "Frequency"
  ) +
  theme_minimal()

d <- delay_data |>
  filter(rash_date > "2025-04-01") |>
  ggplot(aes(x = delay)) +
  geom_histogram(binwidth = 1, fill = "blue", color = "black") +
  labs(
    title = "Rash onset after Apr 01, 2025",
    x = "Delay rash onset + DB Entry", y = "Frequency"
  ) +
  theme_minimal()

delay_time <- gridExtra::grid.arrange(a, b, c, d)

ggsave(file.path("output", "reporting_delay_temporal_histogram.png"),
  plot = delay_time, width = 7, height = 5
)

#### set delay depending on config specifcation ####
if (config$reporting_delay_type == "fit") {
  message("Used reporting delay distribution fit with epidist")
  ##### Epidist fitting #####
  epidist_ll <- delay_data |>
    filter(is.na(rash_date) == FALSE) |>
    mutate(sdate_lwr = as.Date(cdc_entry_date)) |>
    mutate(pdate_lwr = as.Date(rash_date)) |>
    mutate(
      sdate_upr = as.Date(cdc_entry_date) + config$sdate_upr
    ) |>
    mutate(
      pdate_upr = as.Date(rash_date) + config$pdate_upr
    ) |>
    as_epidist_linelist_data()

  # truncation of recent data?
  marginal <- as_epidist_marginal_model(epidist_ll, obs_time_threshold = 1)
  latent <- as_epidist_latent_model(epidist_ll)
  naive <- as_epidist_naive_model(epidist_ll)

  # fit epidist
  fit <- epidist(
    data = marginal,
    formula = mu ~ 1,
    family = lognormal(),
    algorithm = "sampling",
    chains = 2,
    cores = config$cores,
    refresh = ifelse(interactive(), 250, 0),
    seed = 1,
  )
  write_rds(fit, file.path("output", "epidist_fit.rds"))

  add_marginal_dummy_vars <- function(data) {
    mutate(
      data,
      relative_obs_time = NA,
      pwindow = NA,
      delay_upr = NA,
      swindow = NA
    )
  }

  expectation_draws <- marginal |>
    modelr::data_grid(NA) |>
    add_marginal_dummy_vars() |>
    tidybayes::add_epred_draws(fit, dpar = TRUE)

  epred_base_figure <- expectation_draws |>
    ggplot(aes(x = .epred)) +
    stat_halfeye() +
    labs(x = "", y = "", title = "Intercept-only") +
    theme_minimal()

  ggsave(file.path("output", "reporting_delay_range.png"), epred_base_figure)

  add_marginal_pmf_vars <- function(data) {
    mutate(
      data,
      relative_obs_time = Inf,
      pwindow = 1,
      swindow = 1,
      delay_upr = NA
    )
  }

  draws_pmf <- marginal |>
    add_marginal_pmf_vars() |>
    add_predicted_draws(fit, ndraws = 1000)

  pmf_base_figure <- ggplot(draws_pmf, aes(x = .prediction)) +
    geom_bar(aes(y = after_stat(count / sum(count)))) +
    labs(x = "", y = "", title = "Intercept-only") +
    scale_x_continuous(limits = c(0, 60)) +
    theme_minimal()

  ggsave(file.path("output", "reporting_delay_pmf.png"), pmf_base_figure)

  ##### Epidist fitting by state #####
  fit_state <- epidist(
    data = marginal,
    formula = bf(mu ~ 1 + state, sigma ~ 1 + state),
    family = lognormal(),
    algorithm = "sampling",
    chains = 2,
    cores = config$cores,
    refresh = ifelse(interactive(), 250, 0),
    seed = config$seed,
  )

  write_rds(fit_state, file.path("output", "epidist_fit_state.rds"))

  expectation_draws_state <- marginal |>
    modelr::data_grid(state) |>
    add_marginal_dummy_vars() |>
    add_epred_draws(fit_state, dpar = TRUE)

  epred_state_figure <- expectation_draws_state |>
    ggplot(aes(x = .epred, y = state)) +
    stat_halfeye() +
    labs(x = "", y = "", title = "State-stratified") +
    theme_minimal()

  ggsave(
    file.path("output", "reporting_delay_range_state.png"),
    epred_state_figure
  )

  draws_state_pmf <- marginal |>
    modelr::data_grid(state) |>
    add_marginal_pmf_vars() |>
    add_predicted_draws(fit_state, ndraws = 1000)

  pmf_state_figure <- draws_state_pmf |>
    ggplot(aes(x = .prediction)) +
    geom_bar(aes(y = after_stat(
      count / ave(count, PANEL, FUN = sum)
    ))) +
    labs(x = "", y = "", title = "state-stratified") +
    facet_grid(. ~ state) +
    scale_x_continuous(limits = c(0, 60)) +
    theme_minimal()

  ggsave(file.path("output", "reporting_delay_pmf_state.png"), pmf_state_figure) # nolint

  ##### Extracting onset to reporting delay distribution parameters - #####
  # comparing distributions esimated using different methods
  delays <- delay_data$delay[is.na(delay_data$delay) == FALSE]

  # version 1: using inbuilt function to bootstrap estimate
  out_b <- bootstrapped_dist_fit(delays,
    samples = 2000, bootstraps = 10,
    dist = "lognormal"
  )


  # version 2: using inbuilt function to estimate
  out <- dist_fit(
    values = delays,
    samples = 2000,
    dist = "lognormal"
  )

  # using reporting delay from bootstrapped dist
  reporting_delay_bdist_fit <- LogNormal(
    meanlog = Normal(
      out_b[[1]]$meanlog$parameters$mean,
      out_b[[1]]$meanlog$parameters$sd
    ),
    sdlog = Normal(
      out_b[[1]]$sdlog$parameters$mean,
      out_b[[1]]$sdlog$parameters$sd
    ),
    max = 80
  )

  # using reporting delay from dist_fit
  reporting_delay_dist_fit <- LogNormal(
    meanlog = Normal(
      mean(out@sim$samples[[2]]$mu),
      sd(out@sim$samples[[2]]$mu)
    ),
    sdlog = Normal(
      mean(out@sim$samples[[2]]$sigma),
      sd(out@sim$samples[[2]]$sigma)
    ),
    max = 80
  )

  # look at epidist parameters
  fit_sum <- summary(fit)$fixed

  # epi dist posteriors of parameters
  reporting_delay_epidist <- LogNormal(
    meanlog = Normal(fit_sum[1, 1], fit_sum[1, 2]),
    sdlog = Normal(fit_sum[2, 1], fit_sum[2, 2]),
    max = 80
  )


  # save estimates to table
  reporting_delay_estimates <- tibble(
    method = c("bootstrapped_dist_fit", "dist_fit", "epidist"),
    meanlog = c(
      out_b[[1]]$meanlog$parameters$mean,
      mean(out@sim$samples[[2]]$mu),
      fit_sum[1, 1]
    ),
    meanlog_sd = c(
      out_b[[1]]$meanlog$parameters$sd,
      sd(out@sim$samples[[2]]$mu),
      fit_sum[1, 2]
    ),
    sdlog = c(
      out_b[[1]]$sdlog$parameters$mean,
      mean(out@sim$samples[[2]]$sigma),
      fit_sum[2, 1]
    ),
    sdlog_sd = c(
      out_b[[1]]$sdlog$parameters$sd,
      sd(out@sim$samples[[2]]$sigma),
      fit_sum[2, 2] # need to figure out the negative val
    )
  )
  write_csv(
    reporting_delay_estimates,
    file.path("output", "reporting_delay_estimates.csv")
  )

  # incubation + reporting delay = combined delay
  incubation_period <- read_rds(file.path("output", "incubation_period.rds"))
  write_rds(
    reporting_delay_dist_fit,
    file.path("output", "reporting_delay_epidist.rds")
  )
} else if (config$reporting_delay_type == "data") {
  message("Used empirical reporting delay distribution")

  delays <- delay_data$delay
  all_delays <- 1:60

  # Tabulate with all possible delays
  tab <- table(factor(delays, levels = all_delays))
  pmf <- as.numeric(tab) / sum(tab)

  reporting_delay_dist_empirical <- trunc_opts(dist = NonParametric(pmf)) # nolint

  write_rds(
    reporting_delay_dist_empirical,
    file.path("output", "reporting_delay_empirical.rds")
  )
} else if (config$reporting_delay_type == "manual") {
  message("Used manually specified reporting delay distribution")
  reporting_delay_dist_manual <- trunc_opts(dist = NonParametric(config$report_delay_manual)) # nolint

  write_rds(
    reporting_delay_dist_manual,
    file.path("output", "reporting_delay_manual.rds")
  )
} else {
  stop("config$reporting_delay_type must be one of 'fit', 'data', or 'manual'")
}
