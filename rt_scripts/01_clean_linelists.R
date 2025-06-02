# nolint

library(dplyr)
library(readxl)
library(tidyverse)

# Save most recent linelists for delay dist. analysis
tx_date <- "2025-05-27"
nm_date <- "2025-05-27"
start_date <- as.Date("2025-01-27") # get rid of first week of data

raw_tx <- read_xlsx(file.path(
  "input", "raw_data",
  paste0("CFA_Report_TX_", tx_date, ".xlsx")
)) |>
  mutate(
    Age = as.numeric(Age),
    rash_date = as.Date(`Rash Onset Date`),
    public_health_date = as.Date(`Date of Report to Public Health`),
    cdc_entry_date = as.Date(`Date of Entry to CDC DB`)
  ) |>
  select(rash_date, cdc_entry_date) |>
  filter(rash_date >= start_date) |>
  mutate(state = "TX")

raw_nm <- read_xlsx(file.path(
  "input", "raw_data",
  paste0("CFA_Report_NM_", nm_date, ".xlsx")
)) |>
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
write.csv(raw_data, file.path("output", "cleaned_linelists.csv"),
  row.names = FALSE
)

# Save aggregated linelists for Rt model
dat <- raw_data |>
  dplyr::select(cdc_entry_date) |>
  mutate(confirm = 1)

cdc_report <- aggregate(confirm ~ cdc_entry_date,
  data = dat, FUN = sum
) |>
  rename(date = cdc_entry_date) |>
  complete(date = seq.Date(min(date),
    max(date),
    by = "day"
  ), fill = list(confirm = 0))

dat_ra <- raw_data |>
  dplyr::select(rash_date) |>
  mutate(confirm = 1)

rash_onset <- aggregate(confirm ~ rash_date,
  data = dat_ra, FUN = sum
) |>
  rename(date = rash_date) |>
  complete(date = seq.Date(min(date),
    max(date),
    by = "day"
  ), fill = list(confirm = 0))

write.csv(rash_onset, file.path("output", "rash_onset_counts.csv"),
  row.names = FALSE
)
write.csv(cdc_report, file.path("output", "cdc_entry_counts.csv"),
  row.names = FALSE
)
