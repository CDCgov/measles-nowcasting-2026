library(tidyverse)

fit <- read_rds(
  file.path("output", "rt_fit_no_underreporting.rds")
)
fit_underreporting <- read_rds(
  file.path("output", "rt_fit_with_underreporting.rds")
)

fit <- tibble(summary(fit)) |> mutate(
  model = "no_underreporting"
)

fit_underreporting <- tibble(summary(fit_underreporting)) |> mutate(
  model = "underreporting"
)

out <- bind_rows(fit, fit_underreporting) |> pivot_wider(
  names_from = model,
  values_from = estimate
)

write_csv(
  out,
  file.path("output", "rt_summary.csv")
)
