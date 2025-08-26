library(yaml)
library(dplyr)
library(readxl)
library(tidyverse)

# Save most recent linelists for delay dist. analysis
config <- read_yaml(file.path("input", "config.yaml"))
tx_date <- config$tx_date
nm_date <- config$nm_date
start_date <- config$start_date # get rid of first week of data

# Find the dataset corresponding to the config
tx_dataset <- list.files(
  path = "input",
  pattern = paste0("CFA_Report_TX_Rep_", tx_date),
  full.names = TRUE
)
nm_dataset <- list.files(
  path = "input",
  pattern = paste0("CFA_Report_NM_Rep_", nm_date),
  full.names = TRUE
)
if (length(tx_dataset) > 0) {
  raw_tx <- read_xlsx(tx_dataset)
} else {
  stop("No unique TX dataset found for the specified date.")
}

# Clean texas data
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
    mutate(
      rash_date = as.Date(`Rash Onset Date`),
    ) |>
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

write.csv(raw_data,
  file.path("output", "cleaned_linelists.csv"),
  row.names = FALSE
)

### Aggregate linelists for Rt model
rash_onset <- aggregate(confirm ~ rash_date, data = raw_data, FUN = sum) |>
  rename(date = rash_date) |>
  complete(
    date = seq.Date(min(date), max(date), by = "day"),
    fill = list(confirm = 0)
  )

write.csv(rash_onset,
  file.path("output", "rash_onset_counts.csv"),
  row.names = FALSE
)

### Save plot
linelist_plot <- rash_onset |>
  ggplot(aes(date, confirm)) +
  geom_col() +
  labs(y = "Cases", x = "Rash onset date") +
  theme_minimal()

ggsave(file.path("output", "linelist_plot.png"),
  plot = linelist_plot, width = 7, height = 5
)
