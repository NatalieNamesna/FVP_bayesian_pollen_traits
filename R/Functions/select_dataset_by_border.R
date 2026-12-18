#' @title Select the VegVault datasets inside a border
#' @description
#' Keeps the datasets of a `vaultkeepr` pipe whose coordinates lie inside a
#' border. The pipe stays lazy, so it can continue with
#' [vaultkeepr::get_samples()] and the other `vaultkeepr` functions.
#' @param con
#' A `vault_pipe` from [vaultkeepr::get_datasets()], best already narrowed to
#' the border's bounding box with [vaultkeepr::select_dataset_by_geo()].
#' @param data_edges
#' A data frame of border segments from [prepare_border_edges()].
#' @return
#' A `vault_pipe` with only the datasets inside the border.
#' @details
#' `vaultkeepr` 0.2.0 selects by bounding box only. This function collects
#' the coordinates of the datasets in the pipe, tests them with
#' [prepare_points_in_border()] and filters the pipe by `dataset_id`. The IDs
#' are written into the SQL query, so nothing is written to the database.
#' Datasets without coordinates are dropped.
#' @seealso [prepare_points_in_border()]
#' @export
select_dataset_by_border <- function(
  con,
  data_edges
) {
  assertthat::assert_that    (
    base::inherits(con,     "vault_pipe"),
    msg = "`con` must be a `vault_pipe` from `vaultkeepr`."
  )
  assertthat::assert_that(
    base::all(
      c("dataset_id", "coord_long", "coord_lat") %in%
        base::colnames(con[["data"]])
    ),
    msg = "`con` must contain datasets. Use `vaultkeepr::get_datasets()` first."
  )

  vec_dataset_id_inside <-
    con[["data"]] |>
    dplyr::distinct(dataset_id, coord_long, coord_lat) |>
    dplyr::collect() |>
    prepare_points_in_border(
      data_edges = data_edges
    ) |>
    dplyr::pull(dataset_id) |>
    base::unique()

  if (
    base::length(vec_dataset_id_inside) == 0
  ) {
    cli::cli_abort(
      "No dataset of the pipe lies inside the border."
    )
  }

  res_con <- con
  res_con[["data"]] <-
    con[["data"]] |>
    dplyr::filter(dataset_id %in% !!vec_dataset_id_inside)

  return(res_con)
}
