#!/usr/bin/env Rscript

library(rmarkdown)
library(here)
library(yaml)

# ============================================================================
# OUTPUT DIRECTORY AND CONFIGURATION
# ============================================================================
# Makefile runs: get output directory from environment variable.
out_dir <- Sys.getenv("OUTDIR")
if (!is.na(out_dir) && out_dir != "") {
  config <- read_yaml(file.path(out_dir, "config.yaml"))
}

# For local runs: create out_dir on the fly based on config file.
if (is.na(out_dir) || out_dir == "") {
  cat("OUTDIR environment variable is not set.\n")
  cat("Generating out_dir variable from config file under inputs/ instead.\n")
  config <- read_yaml(file.path("input", "config.yaml"))
  out_dir <- paste0(
    "output/rt_analysis_",
    config$date,
    "_",
    config$reporting_delay_type,
    "_",
    config$state
  )
}

full_path <- here(out_dir)

# ============================================================================
# RENDER SC REPORT
# ============================================================================
report_path <- file.path("scripts", "report_sc.Rmd")

if (file.exists(report_path)) {
  cat("Rendering SC report...\n")
  tryCatch(
    {
      render(
        report_path,
        output_file = paste0("report_sc_", config$date, ".html"),
        knit_root_dir = full_path,
        output_dir = full_path,
        quiet = TRUE
      )
      cat("SC report rendered successfully to:", out_dir, "\n")
    },
    error = function(e) {
      cat("ERROR rendering report:", e$message, "\n")
      quit(status = 1)
    }
  )
} else {
  cat("Report file not found:", report_path, "\n")
  quit(status = 1)
}
