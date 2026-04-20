#' Prepare cutoff-specific linelists for the example demo
#'
#' Build and save linelists up to a series of cutoff dates based on
#'
#' the example outbreak data. This is intended for the Germany 1861 demo
#' and assumes the input already contains `rash_date` and `report_date`.
#'
#' @param linelist A data frame with `rash_date` and `report_date` columns.
#' @param cutoffs Integer vector of cutoff days relative to the outbreak start.
#' @param save_dir Directory where cutoff linelists are written.
#' @param sample_prop Proportion to sample from the last week of report dates.
#'
#' @return Character vector of cutoff linelist file paths.
#' @export
prepare_example_linelists <- function(
  linelist,
  cutoffs,
  save_dir,
  sample_prop = 0.5
) {
  if (!all(c("rash_date", "report_date") %in% names(linelist))) {
    stop("linelist must contain rash_date and report_date columns")
  }

  outbreak_start <- min(linelist$rash_date, na.rm = TRUE)

  build_cutoff_linelists <- function(cutoff_days) {
    cutoff_date <- outbreak_start + cutoff_days
    cutoff_label <- format(cutoff_date, "%Y-%m-%d")
    linelist_path <- file.path(
      save_dir,
      paste0("provisional_linelist_", cutoff_label, ".csv")
    )

    linelist_cutoff <- linelist |>
      dplyr::filter(report_date <= (cutoff_date - 1)) |>
      dplyr::arrange(rash_date)

    # Sample fewer cases leading up to cutoff
    last_week_start <- cutoff_date - 7
    early_reports <- linelist_cutoff |>
      dplyr::filter(report_date <= last_week_start)
    late_reports <- linelist_cutoff |>
      dplyr::filter(report_date > last_week_start)

    if (nrow(late_reports) > 0 && sample_prop < 1) {
      late_reports <- dplyr::sample_frac(late_reports, sample_prop)
    }

    linelist_cutoff <- dplyr::bind_rows(early_reports, late_reports) |>
      dplyr::arrange(rash_date)

    utils::write.csv(linelist_cutoff, linelist_path, row.names = FALSE)

    linelist_path
  }

  vapply(cutoffs, build_cutoff_linelists, character(1))
}
