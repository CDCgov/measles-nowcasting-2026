# nolint
library(yaml)
library(dplyr)
library(readxl)
library(tidyverse)

# Save most recent linelists for delay dist. analysis
config <- read_yaml(file.path("input", "config.yaml"))
tx_date <- config$tx_date
nm_date <- config$nm_date
start_date <- config$start_date # get rid of first week of data

# If Texas LL file isn't already in correct format, simplify file name
if (list.files(
  path = "input",
  pattern = paste0("TX_Rep_", tx_date),
  full.names = TRUE
)
!= file.path("input", paste0("CFA_Report_TX_Rep_", tx_date, ".xlsx"))) {
  old_filename_tx <- list.files(
    path = "input/",
    pattern = paste0("TX_Rep_", tx_date),
    full.names = TRUE
  )
  new_filename_tx <- paste0(gsub("_LL.*", "", x = old_filename_tx), ".xlsx")

  # Rename the file
  if (file.rename(old_filename_tx, new_filename_tx)) {
    message("File renamed successfully!")
  } else {
    message("Failed to rename the file. Please check the file path.")
  }
} else {
  message("already have correct filename")
}

# format Texas data
raw_tx <- read_xlsx(file.path("input", paste0("CFA_Report_TX_Rep_", tx_date, ".xlsx"))) |>
  mutate(
    Age = as.numeric(Age),
    rash_date = as.Date(`Rash Onset Date`),
    public_health_date = as.Date(`Date of Report to Public Health`),
    cdc_entry_date = as.Date(`Date of Entry to CDC DB`)
  ) |>
  select(rash_date, cdc_entry_date) |>
  filter(rash_date >= start_date) |>
  mutate(state = "TX")


# If New Mexico LL file isn't already in correct format, simplify file name
if (list.files(
  path = "input",
  pattern = paste0("NM_Rep_", nm_date),
  full.names = TRUE
)
!= file.path("input", paste0("CFA_Report_NM_Rep_", nm_date, ".xlsx"))) {
  old_filename_nm <- list.files(
    path = "input/",
    pattern = paste0("NM_Rep_", nm_date),
    full.names = TRUE
  )
  new_filename_nm <- paste0(gsub("_LL.*", "", x = old_filename_nm), ".xlsx")

  # Rename the file
  if (file.rename(old_filename_nm, new_filename_nm)) {
    message("File renamed successfully!")
  } else {
    message("Failed to rename the file. Please check the file path.")
  }
} else {
}

# Reformat NM data and merge with Texas
raw_nm <- read_xlsx(file.path("input", paste0("CFA_Report_NM_Rep_", nm_date, ".xlsx"))) |>
  mutate(
    Age = as.numeric(Age),
    rash_date = as.Date(`Rash Onset Date`),
    public_health_date = as.Date(`Date of Report to Public Health`),
    cdc_entry_date = as.Date(`Date of Entry to CDC DB`)
  ) |>
  select(rash_date, cdc_entry_date) |>
  filter(rash_date >= start_date) |>
  mutate(state = "NM")

raw_data <- bind_rows(raw_nm, raw_tx)
write.csv(raw_data,
  file.path("output", "cleaned_linelists.csv"),
  row.names = FALSE
)

linelist_plot <- raw_data |>
  group_by(rash_date, state) |>
  count() |>
  ggplot(aes(rash_date, n)) +
  geom_col() +
  facet_grid(factor(state, levels = c("TX", "NM")) ~ ., scales = "free_y") +
  labs(y = "Number of cases", x = "Rash onset date") +
  theme_minimal()

ggsave(file.path("output", "linelist_plot.png"),
  plot = linelist_plot, width = 7, height = 5
)

# Save aggregated linelists for Rt model
dat <- raw_data |>
  dplyr::select(cdc_entry_date) |>
  mutate(confirm = 1)

cdc_report <- aggregate(confirm ~ cdc_entry_date, data = dat, FUN = sum) |>
  rename(date = cdc_entry_date) |>
  complete(
    date = seq.Date(min(date), max(date), by = "day"),
    fill = list(confirm = 0)
  )

dat_ra <- raw_data |>
  dplyr::select(rash_date) |>
  mutate(confirm = 1)

rash_onset <- aggregate(confirm ~ rash_date, data = dat_ra, FUN = sum) |>
  rename(date = rash_date) |>
  complete(
    date = seq.Date(min(date), max(date), by = "day"),
    fill = list(confirm = 0)
  )

write.csv(rash_onset,
  file.path("output", "rash_onset_counts.csv"),
  row.names = FALSE
)
write.csv(cdc_report,
  file.path("output", "cdc_entry_counts.csv"),
  row.names = FALSE
)
