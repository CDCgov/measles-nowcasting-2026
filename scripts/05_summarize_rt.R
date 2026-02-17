library(tidyverse)

out_dir <- Sys.getenv("OUTDIR", unset = "test")

fit_rw <- read_rds(
  file.path(out_dir, "rt_fit_rw.rds")
)
fit_rw <- tibble(summary(fit_rw)) |> mutate(
  model = "rw"
)

out <- bind_rows(fit_rw) |> pivot_wider(
  names_from = model,
  values_from = estimate
)

write_csv(
  out,
  file.path(out_dir, "rt_summary.csv")
)
