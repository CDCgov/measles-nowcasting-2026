library(tidyverse)
library(ggplot2)
library(epidist) # see: https://github.com/epinowcast/epidist
library(tidybayes) # uses add_edpred_draws function
library(modelr) # uses data_grid function
library(EpiNow2)
library(yaml)
library(readxl)

# ============================================================================
# CONFIGURATION AND VALIDATION
# ============================================================================
out_dir <- Sys.getenv("OUTDIR", unset = "test")
config <- read_yaml(file.path(out_dir, "config.yaml"))

# Validate inputs
if (!config$reporting_delay_type %in% c("fit", "data", "manual")) {
  stop("config$reporting_delay_type must be 'fit', 'data', or 'manual'")
}

if (!config$state %in% c("TX", "NM", "SC")) {
  message(
    "Pipeline current designed for: TX, NM, or SC. Current state: ",
    config$state, ". User should ensure pipeline is
     set up correctly for this state."
  )
}

# Initialize delay_data
delay_data <- NULL

# ============================================================================
# TEXAS DATA PROCESSING
# ============================================================================
if (config$state == "TX") {
  cat("Processing Texas delay data...\n")

  # Load TX data only
  recent_tx_raw <- list.files(
    path = "input",
    pattern = paste0("CFA_Report_TX_Rep_", config$delay_dataset),
    full.names = TRUE
  )

  if (length(recent_tx_raw) != 1) {
    stop("Expected 1 TX dataset, found ", length(recent_tx_raw))
  }

  raw_tx <- read_xlsx(recent_tx_raw)

  if (length(recent_tx_raw) != 1) {
    stop("Expected 1 TX dataset, found ", length(recent_tx_raw))
  }

  raw_tx <- read_xlsx(recent_tx_raw)

  clean_tx <- raw_tx |>
    mutate(
      rash_date = as.Date(`Rash Onset Date`),
      cdc_entry_date = as.Date(`Date of Entry to CDC DB`)
    ) |>
    select(rash_date, cdc_entry_date) |>
    filter(rash_date >= config$start_date) |>
    mutate(state = "TX")

  delay_data <- clean_tx |>
    mutate(delay = as.numeric(cdc_entry_date - rash_date)) |>
    filter(
      cdc_entry_date < config$tx_date,
      cdc_entry_date >= config$start_date,
      delay >= 0, !is.na(delay)
    )

  # Only if specified in the config, correct index day for delays
  # This is intended to shorten median delays when delays are long and
  # there is evidence of index day misclassification
  if (config$correct_index_day) {
    delay_data <- delay_data |>
      mutate(delay = ifelse(delay == 1, 2, delay)) |>
      mutate(delay = delay - 1)
  }

  cat("Processed", nrow(delay_data), "TX delay observations\n")
}

# ============================================================================
# NEW MEXICO DATA PROCESSING
# ============================================================================
if (config$state == "NM") {
  cat("Processing New Mexico delay data...\n")

  # Load NM data only
  recent_nm_raw <- list.files(
    path = "input",
    pattern = paste0("CFA_Report_NM_Rep_", config$delay_dataset),
    full.names = TRUE
  )

  if (length(recent_nm_raw) != 1) {
    stop("Expected 1 NM dataset, found ", length(recent_nm_raw))
  }

  raw_nm <- read_xlsx(recent_nm_raw)

  clean_nm <- raw_nm |>
    mutate(
      rash_date = as.Date(`Rash Onset Date`),
      cdc_entry_date = as.Date(`Date of Entry to CDC DB`)
    ) |>
    select(rash_date, cdc_entry_date) |>
    filter(rash_date >= config$start_date) |>
    mutate(state = "NM")

  delay_data <- clean_nm |>
    mutate(delay = as.numeric(cdc_entry_date - rash_date)) |>
    filter(
      cdc_entry_date < config$nm_date,
      cdc_entry_date >= config$start_date,
      delay >= 0, !is.na(delay)
    )

  # Correcting index day for delays
  if (config$correct_index_day) {
    delay_data <- delay_data |>
      mutate(delay = ifelse(delay == 1, 2, delay)) |>
      mutate(delay = delay - 1)
  }

  cat("Processed", nrow(delay_data), "NM delay observations\n")
}

# ============================================================================
# SOUTH CAROLINA DATA PROCESSING
# ============================================================================
if (config$state == "SC") {
  cat("Processing South Carolina delay data...\n")

  # Load linelist from 01_clean_linelists.R
  clean_sc <- read_csv(file.path(out_dir, "cleaned_linelists.csv"))

  delay_data <- clean_sc |>
    mutate(
      cdc_entry_date = event_date,
      delay_negs = as.numeric(cdc_entry_date - rash_date),
      delay = ifelse(delay_negs < 0, NA, delay_negs)
    )

  # Raw delays plot (for SC)
  p2 <- delay_data |>
    ggplot(aes(x = delay_negs)) +
    geom_histogram(binwidth = 1, fill = "blue", color = "black") +
    labs(
      title = paste("Raw reporting delay -", config$state),
      x = "Delay between rash onset and event",
      y = "Frequency"
    ) +
    theme_minimal()

  ggsave(
    file.path(
      out_dir,
      paste0("reporting_delay_raw_", config$state, ".png")
    ),
    plot = p2, width = 7, height = 5
  )

  delay_data <- delay_data |>
    filter(!is.na(delay))

  # Correcting index day for delays
  if (config$correct_index_day) {
    delay_data <- delay_data |>
      mutate(delay = ifelse(delay == 1, 2, delay)) |>
      mutate(delay = delay - 1)
  }

  cat("Processed", nrow(delay_data), "SC delay observations\n")
}

# ============================================================================
# VALIDATION
# ============================================================================
if (is.null(delay_data) || nrow(delay_data) == 0) {
  stop("No delay data was processed for state: ", config$state)
}

# ============================================================================
# PLOTTING DELAY DISTRIBUTIONS
# ============================================================================
cat("Creating delay distribution plots...\n")

# Basic delay histogram
p1 <- delay_data |>
  ggplot(aes(x = delay)) +
  geom_histogram(binwidth = 1, fill = "blue", color = "black") +
  labs(
    title = paste("Reporting delay distribution -", config$state),
    x = "Delay between rash onset and reporting",
    y = "Frequency"
  ) +
  theme_minimal()

ggsave(
  file.path(
    out_dir,
    paste0("reporting_delay_", config$state, ".png")
  ),
  plot = p1, width = 7, height = 5
)

# State-specific temporal analysis (for TX and NM)
if (config$state %in% c("TX", "NM")) {
  # Before/after April 1st analysis
  a <- delay_data |>
    filter(cdc_entry_date < "2025-04-01") |>
    ggplot(aes(x = delay)) +
    geom_histogram(binwidth = 1, fill = "blue", color = "black") +
    labs(
      title = paste("DB entry before Apr 01, 2025 -", config$state),
      x = "Delay between rash onset and CDC DB Entry",
      y = "Frequency"
    ) +
    theme_minimal()

  b <- delay_data |>
    filter(cdc_entry_date >= "2025-04-01") |>
    ggplot(aes(x = delay)) +
    geom_histogram(binwidth = 1, fill = "blue", color = "black") +
    labs(
      title = paste("DB entry after Apr 01, 2025 -", config$state),
      x = "Delay rash onset + DB Entry",
      y = "Frequency"
    ) +
    theme_minimal()

  c <- delay_data |>
    filter(rash_date < "2025-04-01") |>
    ggplot(aes(x = delay)) +
    geom_histogram(binwidth = 1, fill = "blue", color = "black") +
    labs(
      title = paste("Rash onset before Apr 01, 2025 -", config$state),
      x = "Delay rash onset + DB Entry",
      y = "Frequency"
    ) +
    theme_minimal()

  d <- delay_data |>
    filter(rash_date >= "2025-04-01") |>
    ggplot(aes(x = delay)) +
    geom_histogram(binwidth = 1, fill = "blue", color = "black") +
    labs(
      title = paste("Rash onset after Apr 01, 2025 -", config$state),
      x = "Delay rash onset + DB Entry",
      y = "Frequency"
    ) +
    theme_minimal()

  delay_time <- gridExtra::grid.arrange(a, b, c, d)

  ggsave(
    file.path(
      out_dir,
      paste0("reporting_delay_temporal_", config$state, ".png")
    ),
    plot = delay_time, width = 10, height = 8
  )
}

# ============================================================================
# DELAY DISTRIBUTION FITTING
# ============================================================================
cat(
  "Fitting delay distribution using method:",
  config$reporting_delay_type, "\n"
)

if (config$reporting_delay_type == "fit") {
  cat("Fitting parametric distribution with epidist...\n")

  # Prepare data for epidist
  epidist_ll <- delay_data |>
    filter(!is.na(rash_date)) |>
    mutate(
      sdate_lwr = as.Date(cdc_entry_date),
      pdate_lwr = as.Date(rash_date),
      sdate_upr = as.Date(cdc_entry_date) + config$sdate_upr,
      pdate_upr = as.Date(rash_date) + config$pdate_upr
    ) |>
    as_epidist_linelist_data()

  # Create models
  marginal <- as_epidist_marginal_model(epidist_ll, obs_time_threshold = 1)
  latent <- as_epidist_latent_model(epidist_ll)
  naive <- as_epidist_naive_model(epidist_ll)

  # Fit epidist model
  fit <- epidist(
    data = marginal,
    formula = mu ~ 1,
    family = lognormal(),
    algorithm = "sampling",
    chains = 2,
    cores = config$cores,
    refresh = ifelse(interactive(), 250, 0),
    seed = config$seed,
  )

  write_rds(fit, file.path(
    out_dir,
    paste0("epidist_fit_", config$state, ".rds")
  ))

  # Helper functions
  add_marginal_dummy_vars <- function(data) {
    mutate(
      data,
      relative_obs_time = NA,
      pwindow = NA,
      delay_upr = NA,
      swindow = NA
    )
  }

  add_marginal_pmf_vars <- function(data) {
    mutate(
      data,
      relative_obs_time = Inf,
      pwindow = 1,
      swindow = 1,
      delay_upr = NA
    )
  }

  # Create expectation plots
  expectation_draws <- marginal |>
    modelr::data_grid(NA) |>
    add_marginal_dummy_vars() |>
    tidybayes::add_epred_draws(fit, dpar = TRUE)

  epred_figure <- expectation_draws |>
    ggplot(aes(x = .epred)) +
    stat_halfeye() +
    labs(
      x = "Delay (days)",
      y = "Density",
      title = paste("Fitted delay distribution -", config$state)
    ) +
    theme_minimal()

  ggsave(
    file.path(
      out_dir,
      paste0("reporting_delay_range_", config$state, ".png")
    ),
    epred_figure,
    width = 7, height = 5
  )

  # Create PMF plots
  draws_pmf <- marginal |>
    add_marginal_pmf_vars() |>
    add_predicted_draws(fit, ndraws = 1000)

  pmf_figure <- ggplot(draws_pmf, aes(x = .prediction)) +
    geom_bar(aes(y = after_stat(count / sum(count)))) +
    labs(
      x = "Delay (days)",
      y = "Probability",
      title = paste("Fitted delay PMF -", config$state)
    ) +
    scale_x_continuous(limits = c(0, 60)) +
    theme_minimal()

  ggsave(
    file.path(
      out_dir,
      paste0("reporting_delay_pmf_", config$state, ".png")
    ),
    pmf_figure,
    width = 7, height = 5
  )

  # Extract parameters and save delay distribution
  delays <- delay_data$delay[!is.na(delay_data$delay)]

  # Bootstrapped fit
  out_b <- bootstrapped_dist_fit(delays,
    samples = 2000, bootstraps = 10,
    dist = "lognormal"
  )

  # Standard fit
  out <- dist_fit(
    values = delays,
    samples = 2000,
    dist = "lognormal"
  )

  # Get epidist parameters
  fit_sum <- summary(fit)$fixed

  # Create delay distribution objects
  reporting_delay_epidist <- LogNormal(
    meanlog = Normal(fit_sum[1, 1], fit_sum[1, 2]),
    sdlog = Normal(fit_sum[2, 1], fit_sum[2, 2]),
    max = 80
  )

  # Save parameter estimates
  reporting_delay_estimates <- tibble(
    state = config$state,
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
      fit_sum[2, 2]
    )
  )

  write_csv(
    reporting_delay_estimates,
    file.path(
      out_dir,
      paste0("reporting_delay_estimates_", config$state, ".csv")
    )
  )

  write_rds(
    reporting_delay_epidist,
    file.path(out_dir, paste0("reporting_delay_", config$state, ".rds"))
  )
} else if (config$reporting_delay_type == "data") {
  cat("Using empirical delay distribution...\n")

  delays <- delay_data$delay[!is.na(delay_data$delay)]
  all_delays <- 1:60

  # Tabulate with all possible delays
  tab <- table(factor(delays, levels = all_delays))
  pmf <- as.numeric(tab) / sum(tab)

  reporting_delay_empirical <- trunc_opts(dist = NonParametric(pmf))

  write_rds(
    reporting_delay_empirical,
    file.path(out_dir, paste0("reporting_delay.rds"))
  )
} else if (config$reporting_delay_type == "manual") {
  cat("Using manually specified delay distribution...\n")

  reporting_delay_manual <- trunc_opts(
    dist = NonParametric(config$report_delay_manual)
  )

  write_rds(
    reporting_delay_manual,
    file.path(out_dir, paste0("reporting_delay_", config$state, ".rds"))
  )
}

cat(
  "Delay distribution analysis completed for",
  config$state, "\n"
)
