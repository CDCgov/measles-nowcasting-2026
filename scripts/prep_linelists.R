# ============================================================================
# PREP LINE LISTS
# Load raw line lists, apply needed cleaning, and save standardized files.
# This script is an outline, external users should fill in with their data.
# ============================================================================

library(dplyr)
library(readxl)
library(writexl)
library(tidyverse)

# ============================================================================
# <date> LINELIST
# ============================================================================
raw_date1 <- read_xlsx(
  file.path(
    "input",
    "file name 1.xlsx"
  ),
  sheet = 1
)

cleaned_date1 <- raw_date1
# apply filters, transform variables as needed

write_xlsx(
  cleaned_date1,
  file.path(
    "input",
    "<state> measles LL_<date1>.xlsx"
  )
)

# ============================================================================
# <date> LINE LIST
# ============================================================================
raw_date2 <- read_xlsx(
  file.path(
    "input",
    "<file name 2>.xlsx"
  ),
  sheet = 1
)

cleaned_date2 <- raw_date2
# apply filters, transform variables as needed

write_xlsx(
  cleaned_date2,
  file.path(
    "input",
    "<state> measles LL_<date2>.xlsx"
  )
)
