#!/usr/bin/env Rscript

library(rmarkdown)
library(here)
library(yaml)

# ============================================================================
# OUTPUT DIRECTORY AND CONFIGURATION
# ============================================================================
# Get output directory from environment variable.
out_dir <- Sys.getenv("OUTDIR")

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
  # Set environment variable for child scripts
  Sys.setenv(OUTDIR = out_dir)
}

# ============================================================================
# SET RENDERING PATH
# ============================================================================
# Set full path for markdown rendering.
full_path <- here(out_dir)

# ============================================================================
# RUN ALTERNATE NOWCAST SCRIPTS
# ============================================================================
cat("Running alternate nowcast script...\n")
alt_scripts <- c(
  "06_alternate_nowcast.R",
  "07_alternate_validation.R"
)
for (i in alt_scripts) {
  script_path <- file.path("scripts", i)

  if (file.exists(script_path)) {
    cat("  Running:", i, "\n")
    tryCatch(
      {
        source(script_path)
      },
      error = function(e) {
        cat("  ERROR in", i, ":", e$message, "\n")
        cat("  Continuing with pipeline...\n")
      }
    )
  } else {
    cat("  WARNING: Alternate nowcast script not found:", i, "\n")
  }
}


# ============================================================================
# RENDER SC SUPPLEMENT REPORT
# ============================================================================
report_path <- file.path("scripts", "report_sc_supplement.Rmd")

if (file.exists(report_path)) {
  cat("Rendering SC Supplement report...\n")
  tryCatch(
    {
      render(
        report_path,
        knit_root_dir = full_path,
        output_dir = full_path,
        quiet = TRUE
      )
      cat("SC Supplement report rendered successfully to:", out_dir, "\n")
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
