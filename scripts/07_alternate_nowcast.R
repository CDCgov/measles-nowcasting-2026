# Load libraries --------------------------------------------------------

## If you don't have the diseasenowcasting package installed
## uncomment, rm nolint comments, and run the lines below:
## remotes::install_github("RodrigoZepeda/diseasenowcasting", #nolint
##  dependencies = c("Imports", "Suggests") #nolint
## ) #nolint
library(diseasenowcasting)
library(dplyr)
library(yaml)
library(ggplot2)

# Options -----------------------------------------------------------------
# Get working directory from environment variable set in either
# 00_run_scripts.R or Makefile
out_dir <- Sys.getenv("OUTDIR", unset = "test")
config <- read_yaml(file.path(out_dir, "config.yaml"))
vint <- config$date
mode <- config$alt_nowcast_mode

# Load lineline data cleaned in 01_clean_linelists.R
# If file doesn't exist, source 01_clean_linelists.R to create it
ll_path <- file.path(out_dir, "cleaned_linelists.csv")
if (!file.exists(ll_path)) {
  source(file.path("scripts", "01_clean_linelists.R"))
}

if (file.exists(ll_path)) {
  cat("Loading cleaned linelist data...\n")
  tryCatch(
    {
      dat <- read.csv(file.path(out_dir, "cleaned_linelists.csv"))
      cat("Cleaned linelist data loaded successfully from:", out_dir, "\n")
    },
    error = function(e) {
      cat("ERROR loading cleaned linelist data:", e$message, "\n")
      quit(status = 1)
    }
  )
} else {
  cat("Cleaned linelist data file not found:", ll_path, "\n")
  cat("Running 01_clean_linelists.R to create it...\n")
  source(file.path("scripts", "01_clean_linelists.R"))
  # Try again
  tryCatch(
    {
      dat <- read.csv(file.path(out_dir, "cleaned_linelists.csv"))
      cat("Cleaned linelist data loaded successfully from:", out_dir, "\n")
    },
    error = function(e) {
      cat(
        "ERROR loading cleaned LL data after re-running cleaning script:",
        e$message, "\n"
      )
      quit(status = 1)
    }
  )
}

# Prep Data
## Ensure no negative delays: assume if negative, delay = 0
## (diseasenowcasting package does not allow negative delays)
## dates need to be date format
## both dates need to exist
dat <- dat |>
  filter(!is.na(rash_date) & !is.na(event_date)) |>
  mutate(rash_date = as.Date(rash_date)) |>
  mutate(event_date = as.Date(event_date)) |>
  mutate(event_date = as.Date(ifelse(
    event_date < rash_date, rash_date, event_date
  )))

# Run the nowcast models for measles data ---------------------------------

ncast_method <- switch(mode,
  "testing" = "variational",
  "full" = "sampling",
  stop("Invalid alt_nowcast_mode in config.yaml")
)

cat("Beginning nowcast with method: ", ncast_method, "\n")

ncast <- nowcast(dat,
  true_date = "rash_date",
  report_date = "event_date",
  cores = config$cores,
  seed = config$seed,
  method = ncast_method
)

saveRDS(
  ncast,
  file.path(out_dir, paste0("alt_nowcast.rds"))
)

# Plot using default plotting function for pkg ----------------
plot(ncast, datesbrakes = "1 week")
ggsave(file.path(out_dir, paste0("alt_nowcast_plot_", vint, ".png")),
  width = 8, height = 5
)

# Create cumulative nowcast summary & add LL -----------------------
rashes <- read.csv(file.path(out_dir, "rash_onset_counts.csv"))
cuml_rashes <- rashes |>
  mutate(rash_date = as.Date(.data$date)) |>
  rename(cases = confirm) |>
  arrange(rash_date) |>
  mutate(cuml_cases = cumsum(cases)) |>
  select(rash_date, cuml_cases, cases)

cuml_ncast <- ncast |>
  summary() |>
  select(rash_date, mean, `5%`, `95%`) |>
  arrange(rash_date) |>
  mutate(cuml_mean = cumsum(.data$mean)) |>
  mutate(cuml_low = cumsum(.data$`5%`)) |>
  mutate(cuml_high = cumsum(.data$`95%`)) |>
  rename(low = `5%`, high = `95%`) |>
  mutate(vintage_date = vint) |>
  left_join(cuml_rashes, by = c("rash_date"))

# Save cumulative nowcast summary
write.csv(cuml_ncast,
  file.path(out_dir, paste0("cuml_alt_nowcast_", vint, ".csv")),
  row.names = FALSE
)
