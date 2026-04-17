# Script to re-run all nowcasts
# Use when core scripts (01-05) have been modified
# but config file inputs for each nowcast have not

library(yaml)

# Get fit type and state from master yaml
config <- read_yaml(file.path("input", "config.yaml"))
fit_type <- config$reporting_delay_type
state <- config$state

# Get relevant nowcast folder names
nowcast_pattern <- paste0(fit_type, "_", state)
nowcast_folders <- sort(list.files(
  "output",
  pattern = nowcast_pattern,
  full.names = TRUE
))

# Loop through each nowcast folder and
# re-run core scripts

for (this_folder in nowcast_folders) {
  # Set environment variable for child scripts
  Sys.setenv(OUTDIR = this_folder)
  cat("Re-running core scripts for", this_folder, "\n")

  core_scripts <- c(
    "01_clean_linelists.R",
    "02_set_delays.R",
    "03_fit_delay_dist.R",
    "04_estimate_rt.R",
    "05_validation.R"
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
}
