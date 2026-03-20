library(measlesnowcast) # See readme for installation instructions
library(tidyverse)
library(yaml)

# =========================================================================
# BUILD MEASLES OUTBREAK LINELISTS (FOR DEMO PURPOSES)
# =========================================================================
config_path <- file.path("input", "example_config.yaml")
cfg <- read_yaml(config_path)

set.seed(cfg$seed)
dir.create(cfg$output_dir, recursive = TRUE, showWarnings = FALSE)

# Load data (it has lots of interesting variables but we just select rash date)
load(url(cfg$data_url))
data_raw <- measles_hagelloch_1861 |>
  select(rash_date = date_of_rash)

# Simulate report dates by adding a random delay to the rash date
meanlog <- log(cfg$delay_mean_days) - 0.5 * cfg$delay_sdlog^2
delay_days <- rlnorm(nrow(data_raw), meanlog = meanlog, sdlog = cfg$delay_sdlog)
delay_days <- pmin(round(delay_days), cfg$delay_max_days)

linelist <- data_raw |>
  mutate(
    delay_days = delay_days,
    report_date = rash_date + delay_days
  ) |>
  select(-delay_days)

write.csv(
  linelist,
  file.path("input", "final_germany_linelist.csv"),
  row.names = FALSE
)

outbreak_start <- min(linelist$rash_date, na.rm = TRUE)

# write cutoff-specific linelists (change cutoffs here or in the config)
measlesnowcast::prepare_example_linelists(
  linelist = linelist,
  cutoffs = cfg$cutoffs,
  sample_prop = cfg$sample_prop,
  save_dir = "input"
)
