# Load libraries --------------------------------------------------------

## If you don't have the diseasenowcasting package installed
## uncomment, rm nolint comments, and run the lines below:
## remotes::install_github("RodrigoZepeda/diseasenowcasting", #nolint
##  dependencies = c("Imports", "Suggests") #nolint
## ) #nolint
library(diseasenowcasting)
library(dplyr)
library(yaml)
library(readxl)
library(ggplot2)

# Options -----------------------------------------------------------------
save_nowcast <- TRUE
save_plot_for_report <- TRUE

# Read in config file, get date params -----------------------------------
proj_folder <- "diseasenowcasting"
config <- read_yaml(file.path(proj_folder, "dfconfig.yaml"))
file_name_start <- config$file_name_start
date_1 <- config$date_1
date_2 <- config$date_2
file_1 <- paste0(file_name_start, date_1, ".xlsx")
file_2 <- paste0(file_name_start, date_2, ".xlsx")

# Read in the measles linelist data -------------------------------------
## Assunes there are two LLs
## Both are nowcasted and plotted w/ obs case data from most recent LL

files <- list.files(file.path("input"))
if (!(file_1 %in% files || file_2 %in% files)) {
  stop(paste("File(s)", file_1, "and/or", file_2, "not found in input folder"))
}

ll1 <- read_xlsx(file.path("input", file_1))
ll2 <- read_xlsx(file.path("input", file_2))

# Clean data -------------------------------------------------------------
## Create onset_day and report_day vars, ensure report_day >= onset_day
ll1 <- ll1 |>
  mutate(
    onset_day = as.Date(`Rash Onset Date`),
    report_day_raw = as.Date(`Event Date`)
  ) |>
  mutate(report_day = as.Date(ifelse(
    report_day_raw < onset_day, onset_day, report_day_raw
  )))

ll2 <- ll2 |>
  mutate(
    onset_day = as.Date(`Rash Onset Date`),
    report_day_raw = as.Date(`Event Date`)
  ) |>
  mutate(report_day = as.Date(ifelse(
    report_day_raw < onset_day, onset_day, report_day_raw
  )))

# Run the nowcast models for measles data ---------------------------------
ncast1 <- nowcast(ll1,
  true_date = "onset_day",
  report_date = "report_day",
  refresh = 0
)

ncast2 <- nowcast(
  ll2,
  true_date = "onset_day",
  report_date = "report_day",
  refresh = 0
)

if (save_nowcast) {
  saveRDS(
    ncast1,
    file.path(proj_folder, paste0("measles_nowcast_", date_1, ".rds"))
  )
  saveRDS(
    ncast2,
    file.path(proj_folder, paste0("measles_nowcast_", date_2, ".rds"))
  )
}

# Create cumulative nowcast summaries for both vintages -----------------------
cuml_ncast1 <- ncast1 |>
  summary() |>
  select(onset_day, mean, `5%`, `95%`) |>
  arrange(onset_day) |>
  mutate(mean = cumsum(.data$mean)) |>
  mutate(`5%` = cumsum(.data$`5%`)) |>
  mutate(`95%` = cumsum(.data$`95%`)) |>
  rename(low = `5%`, high = `95%`) |>
  mutate(`Vintage Date` = date_1)

cuml_ncast2 <- ncast2 |>
  summary() |>
  select(onset_day, mean, `5%`, `95%`) |>
  arrange(onset_day) |>
  mutate(mean = cumsum(.data$mean)) |>
  mutate(`5%` = cumsum(.data$`5%`)) |>
  mutate(`95%` = cumsum(.data$`95%`)) |>
  rename(low = `5%`, high = `95%`) |>
  mutate(`Vintage Date` = date_2)

cuml <- rbind(cuml_ncast1, cuml_ncast2)

# Observed cumulative cases from most recent linelist (ll2) --------------------
obs <- ll2 |>
  select(onset_day) |>
  arrange(onset_day) |>
  group_by(onset_day) |>
  summarise(cases = n()) |>
  mutate(cases = tidyr::replace_na(cases, 0)) |>
  mutate(cases = cumsum(cases))

# Plot the cumulative nowcast results along with observed data ----------------
cols <- c("#185584", "#f78f47") # "#068482", CFA blue, orange, green

cuml |>
  ggplot(aes(x = onset_day, col = `Vintage Date`)) +
  geom_line(
    data = obs, aes(x = onset_day, y = cases),
    col = "#4a4646", linewidth = 1
  ) +
  geom_ribbon(aes(ymin = low, ymax = high, fill = `Vintage Date`),
    linetype = 0, alpha = 0.2
  ) +
  geom_line(aes(y = mean, col = `Vintage Date`), linewidth = 1) +
  labs(y = "Cumulative Reported Cases", x = "Rash Onset Date") +
  theme_minimal() +
  scale_color_manual(values = cols) +
  scale_fill_manual(values = cols) +
  scale_x_date(date_labels = "%m/%d", date_breaks = "2 weeks") +
  theme(
    axis.title = element_text(size = 18),
    axis.text = element_text(size = 14),
    legend.title = element_text(size = 16),
    legend.text = element_text(size = 14),
    axis.text.x = element_text(angle = 45, hjust = 1)
  )

ggsave(file.path(proj_folder, paste0("measles_nowcast_", date_2, ".png")),
  width = 8, height = 5
)
