#' Run EpiNow2 nowcast for a cutoff linelist
#'
#' Fits an EpiNow2 model using a provisional linelist, returning
#' summary estimates and posterior samples for downstream validation.
#'
#' @param linelist_path Path to a provisional linelist CSV (e.g.,
#'   `provisional_linelist_YYYY-MM-DD.csv`).
#' @param cfg Configuration list containing model options and output paths.
#' @param gen_int_dist Generation time dist. from `generation_time_opts()`
#' @param inc_per_dist Incubation period distribution from `delay_opts()`.
#' @param reporting_delay Reporting delay distribution for truncation.
#' @param stan_specs Stan configuration from `stan_opts()`.
#' @param outbreak_start First rash onset date used to complete date sequence.
#' @param save_model_fits Logical; if `TRUE`, saves the model fit (.rds)
#'   and a plot (.png) to `cfg$output_dir`.
#'
#' @return A list with two elements:
#'
#'   - `summary`: A data frame of posterior summary estimates joined to
#'     provisional counts and cumulative summary statistics.
#'   - `samples`: A data frame of posterior samples for `reported_cases`.
#'
#' @export
run_nowcast <- function(
    linelist_path,
    cfg,
    gen_int_dist,
    inc_per_dist,
    reporting_delay,
    stan_specs,
    outbreak_start,
    save_model_fits = FALSE) {
  cutoff_label <- sub(
    "^provisional_linelist_(.*)\\.csv$", "\\1",
    basename(linelist_path)
  )
  cutoff_date <- as.Date(cutoff_label)
  if (is.na(cutoff_date)) {
    stop("Could not parse cutoff date from: ", linelist_path)
  }

  linelist_loaded <- read.csv(linelist_path) |>
    mutate(
      rash_date = as.Date(rash_date),
      report_date = as.Date(report_date)
    )

  observed_counts <- linelist_loaded |>
    count(rash_date, name = "confirm") |>
    complete(
      rash_date = seq(outbreak_start, cutoff_date, by = "day"),
      fill = list(confirm = 0)
    ) |>
    rename(date = rash_date) |>
    data.frame()

  fit <- epinow(
    observed_counts,
    generation_time = gen_int_dist,
    delays = inc_per_dist,
    rt = rt_opts(
      LogNormal(
        mean = cfg$rt_prior_mean,
        sd = cfg$rt_prior_sd
      ),
      rw = 1
    ),
    forecast = forecast_opts(horizon = 0),
    obs = obs_opts(scale = Normal(mean = cfg$obs_mean, sd = cfg$obs_sd)),
    truncation = reporting_delay,
    stan = stan_specs,
    verbose = interactive()
  )


  if (save_model_fits) {
    out_rds <- file.path(
      cfg$output_dir,
      paste0("epinow_fit_", cutoff_label, ".rds")
    )
    saveRDS(fit, out_rds)

    out_png <- file.path(
      cfg$output_dir,
      paste0("epinow_fit_", cutoff_label, ".png")
    )
    png(out_png, width = 800, height = 600)
    on.exit(dev.off(), add = TRUE)
    print(plot(fit))
  }

  # rename to merge data with final counts later
  observed_counts <- observed_counts |>
    rename(confirm_provisional = confirm) |>
    arrange(date) |>
    mutate(cumulative_provisional = cumsum(confirm_provisional))

  # Get summary of incidence nowcast for the vintage
  summary_tbl <- summary(
    fit,
    type = "parameters", params = "reported_cases"
  ) |>
    as_tibble() |>
    select(-type, -strat) |>
    left_join(observed_counts, by = "date")

  # Get cumulative nowcast results for the vintage
  samples <- fit |>
    get_samples() |>
    filter(
      variable == "reported_cases"
    ) |>
    mutate(vintage_date = !!cutoff_date)


  summary_tbl_cumulative <- samples |>
    group_by(sample) |>
    mutate(cuml_cases = cumsum(value)) |>
    ungroup() |>
    group_by(date) |>
    reframe(
      cuml_median = median(cuml_cases),
      cuml_lower_50 = quantile(cuml_cases, 0.25),
      cuml_upper_50 = quantile(cuml_cases, 0.75),
      cuml_lower_90 = quantile(cuml_cases, 0.05),
      cuml_upper_90 = quantile(cuml_cases, 0.95)
    ) |>
    mutate(vintage_date = !!cutoff_date)

  full_summary_table <- summary_tbl |>
    left_join(summary_tbl_cumulative, by = "date") |>
    mutate(vintage_date = cutoff_date)

  list(
    summary = full_summary_table,
    samples = samples
  )
}
