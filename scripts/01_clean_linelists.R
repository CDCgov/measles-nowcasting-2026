library(yaml)
library(dplyr)
library(readxl)
library(tidyverse)

# make directory
out_dir <- Sys.getenv("OUTDIR", unset = "test")
if (!dir.exists(out_dir)) {
  dir.create(out_dir, recursive = TRUE)
}

# add yaml to OUTDIR
config <- read_yaml(file.path("input", "config.yaml"))
write_yaml(config, file.path(out_dir, "config.yaml"))

# Read configuration
state <- config$state
ll_file_name <- config$linelist_file_name

# Validate state input
if (!state %in% c("TX", "NM", "SC")) {
  stop("State must be one of: TX, NM, or SC. Current state: ", state)
}

# Initialize variables
raw_data <- NULL

# ============================================================================
# TEXAS DATA PROCESSING
# ============================================================================
if (state == "TX") {
  tx_date <- config$date
  start_date <- config$start_date # get rid of first week of data (TX only)

  # Find TX dataset
  tx_dataset <- list.files(
    path = "input",
    pattern = paste0(ll_file_name, tx_date),
    full.names = TRUE
  )

  if (length(tx_dataset) != 1) {
    stop("Expected 1 TX dataset, found ", length(tx_dataset))
  }

  # Read and clean TX data
  raw_tx <- read_xlsx(tx_dataset)

  if ("Date of Entry to CDC DB" %in% names(raw_tx)) {
    clean_tx <- raw_tx |>
      mutate(
        rash_date = as.Date(`Rash Onset Date`),
        cdc_entry_date = as.Date(`Date of Entry to CDC DB`)
      ) |>
      select(rash_date, cdc_entry_date) |>
      filter(rash_date >= start_date) |>
      mutate(state = "TX", confirm = 1)
  } else {
    clean_tx <- raw_tx |>
      mutate(rash_date = as.Date(`Rash Onset Date`)) |>
      select(rash_date) |>
      filter(rash_date >= start_date) |>
      mutate(state = "TX", confirm = 1)
  }

  raw_data <- clean_tx
}

# ============================================================================
# NEW MEXICO DATA PROCESSING
# ============================================================================
if (state == "NM") {
  nm_date <- config$date
  start_date <- config$start_date

  # Check if NM data is available (no data before 4/8)
  if (as.Date(nm_date) < as.Date("2025-04-08")) {
    stop("No NM data available before 2025-04-08")
  }

  # Find NM dataset
  nm_dataset <- list.files(
    path = "input",
    pattern = paste0(ll_file_name, nm_date),
    full.names = TRUE
  )

  if (length(nm_dataset) != 1) {
    stop("Expected 1 NM dataset, found ", length(nm_dataset))
  }

  # Read and clean NM data
  raw_nm <- read_xlsx(nm_dataset)

  # Handle potential column name variations
  if ("Rash Onset Date_d" %in% names(raw_nm)) {
    raw_nm <- raw_nm |> rename(`Rash Onset Date` = `Rash Onset Date_d`)
  }

  # Read and clean TX data
  raw_tx <- read_xlsx(tx_dataset)

  if ("Date of Entry to CDC DB" %in% names(raw_tx)) {
    clean_tx <- raw_tx |>
      mutate(
        rash_date = as.Date(`Rash Onset Date`),
        cdc_entry_date = as.Date(`Date of Entry to CDC DB`)
      ) |>
      select(rash_date, cdc_entry_date) |>
      filter(rash_date >= start_date) |>
      mutate(state = "TX", confirm = 1)
  } else {
    clean_nm <- raw_nm |>
      mutate(rash_date = as.Date(`Rash Onset Date`)) |>
      select(rash_date) |>
      filter(rash_date >= start_date) |>
      mutate(state = "TX", confirm = 1)
  }

  raw_data <- clean_tx

  # clean NM data
  if (as.Date(nm_date) >= as.Date("2025-04-08")) { # no data before 4/8
    nm_dataset <- list.files(
      path = "input",
      pattern = paste0("CFA_Report_NM_Rep_", tx_date),
      full.names = TRUE
    )
    if (length(nm_dataset) == 1) {
      raw_nm <- read_xlsx(nm_dataset)
    } else {
      stop("No unique NM dataset found for the specified date.")
    }
    # Clean linelists and save
    if ("Rash Onset Date_d" %in% names(raw_nm)) {
      raw_nm <- raw_nm |> rename(`Rash Onset Date` = `Rash Onset Date_d`)
    }

    if ("Date of Entry to CDC DB" %in% names(raw_nm)) {
      clean_nm <- raw_nm |>
        mutate(
          rash_date = as.Date(`Rash Onset Date`),
          cdc_entry_date = as.Date(`Date of Entry to CDC DB`)
        ) |>
        select(rash_date, cdc_entry_date) |>
        filter(rash_date >= start_date) |>
        mutate(state = "NM", confirm = 1)
    } else {
      clean_nm <- raw_nm |>
        mutate(
          rash_date = as.Date(`Rash Onset Date`),
        ) |>
        select(rash_date) |>
        filter(rash_date >= start_date) |>
        mutate(state = "NM", confirm = 1)
    }
    raw_data <- bind_rows(clean_nm, clean_tx)
  }

  raw_data <- clean_nm
}


# ============================================================================
# SOUTH CAROLINA DATA PROCESSING
# ============================================================================
if (state == "SC") {
  sc_date <- config$date
  sc_date_char <- format(as.Date(sc_date), "%m%d%y")

  # Find SC dataset
  sc_dataset <- list.files(
    path = "input",
    pattern = paste0(ll_file_name, sc_date_char),
    full.names = TRUE
  )

  if (length(sc_dataset) != 1) {
    stop("Expected 1 SC dataset, found ", length(sc_dataset))
  }

  # Read and clean SC data
  raw_sc <- read_xlsx(sc_dataset)

  # Debug date column formats
  cat("SC data loaded successfully\n")
  cat("Sample Rash Onset Date values:\n")
  print(head(raw_sc$`Rash Onset Date`))
  cat("Sample Event Date values:\n")
  print(head(raw_sc$`Event Date`))


  if ("Household ID" %in% colnames(raw_sc)) {
    ### Household analysis for SC specifically ###
    # Histogram of cases per household
    raw_sc |>
      filter(`Household ID` != "N/A") |>
      group_by(`Household ID`) |>
      summarise(
        cases_per_household = n(),
        .groups = "drop"
      ) |>
      ggplot(aes(x = cases_per_household)) +
      geom_histogram(
        bins = 10,
        fill = "blue",
        color = "white",
      ) +
      labs(
        x = "Number of Cases per Household",
        y = "Number of Households",
      ) +
      scale_y_continuous(
        breaks = scales::pretty_breaks(n = 10),
        labels = scales::number_format(accuracy = 1)
      ) +
      theme_minimal() +
      theme(
        plot.title = element_text(size = 14, face = "bold"),
        plot.subtitle = element_text(size = 12),
        axis.title = element_text(size = 12),
        axis.text = element_text(size = 10)
      )

    ggsave(
      file.path(
        out_dir,
        "cases_per_household_histogram.png"
      ),
      width = 8, height = 6
    )

    # Print summary statistics
    hh_summary <- raw_sc |>
      filter(`Household ID` != "N/A") |>
      group_by(`Household ID`) |>
      summarise(cases_per_household = n(), .groups = "drop") |>
      summary(cases_per_household)

    # cases per household over time
    raw_sc |>
      filter(`Household ID` != "N/A") |>
      group_by(`Household ID`) |>
      summarise(
        cases_per_household = n(),
        first_rash_onset = min(as.Date(`Rash Onset Date`), na.rm = TRUE),
        .groups = "drop"
      ) |>
      ggplot(aes(x = first_rash_onset, y = cases_per_household)) +
      geom_point(size = 2, color = "darkblue", alpha = 0.7) +
      labs(
        x = "Date of First Rash Onset in Household",
        y = "Cases per Household",
      ) +
      scale_y_continuous(
        breaks = scales::pretty_breaks(n = 8),
        labels = scales::number_format(accuracy = 1)
      ) +
      scale_x_date(date_labels = "%m/%d", date_breaks = "1 week") +
      theme_minimal() +
      theme(
        axis.title = element_text(size = 12),
        axis.text = element_text(size = 10),
      )

    ggsave(
      file.path(
        out_dir,
        "cases_per_household_over_time.png"
      ),
      width = 10, height = 6
    )
  }


  clean_sc <- raw_sc |>
    mutate(
      rash_date = as.Date(`Rash Onset Date`, tryFormats = c("%m/%d/%Y")),
      event_date = as.Date(`Event Date`, tryFormats = c("%m/%d/%Y"))
    ) |>
    select(rash_date, event_date) |>
    mutate(state = "SC", confirm = 1)

  raw_data <- clean_sc
}

# ============================================================================
# VALIDATION AND OUTPUT
# ============================================================================

# Validate that data was processed
if (is.null(raw_data) || nrow(raw_data) == 0) {
  stop("No data was processed for state: ", state)
}

cat("Processed", nrow(raw_data), "records for state:", state, "\n")

# Output cleaned linelists
write.csv(raw_data,
  file.path(out_dir, "cleaned_linelists.csv"),
  row.names = FALSE
)

# Aggregate linelists for Rt model
rash_onset <- aggregate(confirm ~ rash_date, data = raw_data, FUN = sum) |>
  rename(date = rash_date) |>
  complete(
    date = seq.Date(min(date), max(date), by = "day"),
    fill = list(confirm = 0)
  )

write.csv(rash_onset,
  file.path(out_dir, "rash_onset_counts.csv"),
  row.names = FALSE
)

# Create and save plot
linelist_plot <- rash_onset |>
  ggplot(aes(date, confirm)) +
  geom_col() +
  labs(y = "Cases", x = "Rash onset date") +
  scale_x_date(date_labels = "%m/%d", date_breaks = "2 weeks") +
  scale_y_continuous(
    breaks = scales::pretty_breaks(n = 10),
    labels = scales::number_format(accuracy = 1)
  ) +
  theme_minimal()

ggsave(file.path(out_dir, "linelist_plot.png"),
  plot = linelist_plot, width = 7, height = 5
)

cat("Script completed successfully\n")
