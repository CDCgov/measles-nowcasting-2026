# script to clean SC LL data:
# load in, rename to SC measles LL_<date>.xlsx

library(dplyr)
library(readxl)
library(writexl)
library(tidyverse)


### input/CDC Measles SC LL__Updated_01132026.xlsx ###
raw_sc_011326 <- read_xlsx(
  file.path(
    "input",
    "CDC Measles SC LL__Updated_01132026.xlsx"
  ),
  sheet = 1
)

cleaned_sc_011326 <- raw_sc_011326 |>
  filter(!is.na(`Outbreak Name`))

write_xlsx(
  cleaned_sc_011326,
  file.path(
    "input",
    "SC measles LL_011326.xlsx"
  )
)
