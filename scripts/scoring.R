library(scoringutils)
# get most recent EpiNow2 version to use get_predictions function for scoring
# ppm only has EpiNow2 version 1.7
# but get_predictions was added in 1.8 so need to use "latest"
install.packages("EpiNow2", repos = "https://packagemanager.posit.co/cran/__linux__/jammy/latest")
library(EpiNow2)

# This script will calculate scoring metrics for nowcasts of rash onset counts

# per Bosse et al. (2023), we will use the following metrics to
# evaluate nowcasts (using log-transformed case counts and nowcasts):
# - CRPS (Continuous Ranked Probability Score)
# - Prediction Interval (PI) coverage

# NOTE: use log(x+1) transformation to handle zero counts

# LL to use as a "truth" for WIS and CRPS calculations across nowcast vintages
truth_vint <- "2026-02-17"

library(yaml)

# Get output directory from environment variable
out_dir <- Sys.getenv("OUTDIR")

if (is.na(out_dir) || out_dir == "") {
  cat("OUTDIR environment variable is not set.\n")
  cat("Generating out_dir variable from config file under inputs/ instead.\n")
  config <- read_yaml(file.path("input", "config.yaml"))
  out_dir <- paste0(
    "output/rt_analysis_",
    config$date, "_",
    config$reporting_delay_type, "_",
    config$state
  )
}

full_path <- here(out_dir)

# Set of nowcasts to compare against
fit_type <- config$reporting_delay_type
state <- config$state
vint <- config$date
analysis_date <- config$date

validation_set <- paste0(fit_type, "_", state)

nowcasts <- sort(list.files(
  "output",
  pattern = validation_set, # manual, fitted, or empirical
  full.names = TRUE
))


# extract estimates from nowcasts
nowcast <- readRDS("output//rt_analysis_2026-02-17_data_SC//rt_fit_rw.rds")
x <- EpiNow2::get_predictions(nowcast, format = "sample")
