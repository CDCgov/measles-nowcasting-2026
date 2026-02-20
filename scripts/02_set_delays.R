library(EpiNow2)
library(tidyverse)
library(yaml)

# ============================================================================
# INPUTS AND CONFIGURATION
# ============================================================================
out_dir <- Sys.getenv("OUTDIR", unset = "test")
config <- read_yaml(file.path(out_dir, "config.yaml"))

# ============================================================================
# GENERATION INTERVAL
# ============================================================================
mode <- config$gt_mode
shape <- config$gt_shape
rate <- (shape - 1) / mode
days <- config$gt_days[1]:config$gt_days[2]

gt <- EpiNow2::Gamma(shape = shape, rate = rate, max = 30)
write_rds(gt, file.path(out_dir, "generation_interval.rds"))

# ============================================================================
# INCUBATION PERIOD
# ============================================================================
mode <- config$inc_mode
shape <- config$inc_shape
rate <- (shape - 1) / mode
days <- config$inc_days[1]:config$inc_days[2]

incubation_period <- EpiNow2::Gamma(shape = shape, rate = rate, max = 30)
write_rds(incubation_period, file.path(out_dir, "incubation_period.rds"))
