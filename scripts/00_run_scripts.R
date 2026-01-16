#!/usr/bin/env Rscript
# nolint start: line_length_linter, object_name_linter, cyclocomp_linter
# filepath: /home/yub1/GitHub/measles-model-2025/scripts/00_run_scripts.R
#
# Alternative to run makefile functionality
# Runs the complete analysis pipeline based on config.yaml settings

library(yaml)
library(here)

# ============================================================================
# SETUP AND CONFIGURATION
# ============================================================================

# Read configuration
cat("Reading configuration...\n")
config <- read_yaml(file.path("input", "config.yaml"))

DATE <- config$date
DELAY_TYPE <- config$reporting_delay_type
STATE <- config$state
OUTDIR <- paste0("output/rt_analysis_", DATE, "_", DELAY_TYPE, "_", STATE)
RUN_ALT_NOWCAST <- config$run_alt_nowcast

cat("Configuration:\n")
cat("  DATE:", DATE, "\n")
cat("  DELAY_TYPE:", DELAY_TYPE, "\n")
cat("  STATE:", STATE, "\n")
cat("  OUTDIR:", OUTDIR, "\n\n")
cat("  RUN_ALT_NOWCAST:", RUN_ALT_NOWCAST, "\n\n")

# ============================================================================
# PREPARE OUTPUT DIRECTORY
# ============================================================================

cat("Preparing output directory:", OUTDIR, "\n")
if (!dir.exists(OUTDIR)) {
  dir.create(OUTDIR, recursive = TRUE)
}

# Copy config to output directory
file.copy(
  file.path("input", "config.yaml"),
  file.path(OUTDIR, "config.yaml"),
  overwrite = TRUE
)

# Set environment variable for child scripts
Sys.setenv(OUTDIR = OUTDIR)

# ============================================================================
# RUN CORE ANALYSIS SCRIPTS
# ============================================================================

core_scripts <- c(
  "01_clean_linelists.R",
  "02_set_delays.R",
  "03_fit_delay_dist.R",
  "04_estimate_rt.R",
  "05_summarize_rt.R",
  "06_validation.R"
)

cat("Running core analysis scripts...\n")
for (script in core_scripts) {
  script_path <- file.path("scripts", script)

  if (file.exists(script_path)) {
    cat("  Running:", script, "\n")
    tryCatch(
      {
        source(script_path)
      },
      error = function(e) {
        cat("  ERROR in", script, ":", e$message, "\n")
        stop("Pipeline failed at script: ", script)
      }
    )
  } else {
    cat("  WARNING: Script not found:", script, "\n")
  }
}

# ============================================================================
# RUN STATE-SPECIFIC SCRIPTS
# ============================================================================

cat("Running state-specific scripts for", STATE, "...\n")

if (STATE == "SC") {
  cat("  Running South Carolina specific scripts...\n")

  sc_scripts <- c(
    "epiestim_SC.R",
    "render_sc_report.R" # Add this line
  )

  for (script in sc_scripts) {
    script_path <- file.path("scripts", script)

    if (file.exists(script_path)) {
      cat("    Running:", script, "\n")
      tryCatch(
        {
          source(script_path)
        },
        error = function(e) {
          cat("    ERROR in", script, ":", e$message, "\n")
          cat("    Continuing with pipeline...\n")
        }
      )
    } else {
      cat("    WARNING: SC script not found:", script, "\n")
    }
  }
} else if (STATE == "TX") {
  cat("  Running Texas specific scripts...\n")
  # Add TX-specific scripts here when available
} else if (STATE == "NM") {
  cat("  Running New Mexico specific scripts...\n")
  # Add NM-specific scripts here when available
} else {
  cat("  No state-specific scripts for", STATE, "\n")
}

# ============================================================================
# RUN ALTERNATE NOWCAST (disease-agnostic method, OPTIONAL)
# ============================================================================
if (RUN_ALT_NOWCAST) {
  cat("Running alternate nowcast script...\n")
  alt_scripts <- c(
    "07_alternate_nowcast.R",
    "08_alternate_validation.R"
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
}

# ============================================================================
# MOVE OUTPUT FILES (OPTIONAL)
# ============================================================================

# ============================================================================
# COMPLETION MESSAGE
# ============================================================================

cat("\n" + paste(rep("=", 60), collapse = ""), "\n")
cat("PIPELINE COMPLETED SUCCESSFULLY\n")
cat("Results saved to:", OUTDIR, "\n")
cat("Analysis date:", DATE, "\n")
cat("State:", STATE, "\n")
cat("Delay type:", DELAY_TYPE, "\n")
cat(paste(rep("=", 60), collapse = ""), "\n\n")

# nolint end
