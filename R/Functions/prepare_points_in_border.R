#' @title Select the points inside a border
#' @description
#' Keeps the rows of a data frame whose coordinates lie inside a border.
#' @param data_source
#' A data frame with the numeric columns `coord_long` and `coord_lat`. Rows
#' without coordinates are dropped.
#' @param data_edges
#' A data frame of border segments from [prepare_border_edges()].
#' @return
#' The rows of `data_source` that lie inside the border.
#' @details
#' Even-odd rule: a point is inside if a ray from it to the east crosses the
#' border an odd number of times. Coordinates are treated as planar, which is
#' precise enough for a detailed border. `sf` is avoided as a dependency.
#' @export
prepare_points_in_border <- function(
    data_source,
    data_edges) {
  assertthat::assert_that(
    base::is.data.frame(data_source),
    base::all(
      c("coord_long", "coord_lat") %in% base::colnames(data_source)
    ),
    msg = "`data_source` must have columns `coord_long` and `coord_lat`."
  )
  assertthat::assert_that(
    base::is.data.frame(data_edges),
    base::all(
      c("lon", "lat", "lon_end", "lat_end") %in% base::colnames(data_edges)
    ),
    msg = "`data_edges` must come from `prepare_border_edges()`."
  )

  vec_lon <- data_edges[["lon"]]
  vec_lat <- data_edges[["lat"]]
  vec_lon_end <- data_edges[["lon_end"]]
  vec_lat_end <- data_edges[["lat_end"]]
  vec_slope <- (vec_lon_end - vec_lon) / (vec_lat_end - vec_lat)

  res_points <-
    data_source |>
    # The bounding box is a fast first pass over several 100,000 points
    dplyr::filter(
      dplyr::between(coord_long, base::min(vec_lon), base::max(vec_lon)),
      dplyr::between(coord_lat, base::min(vec_lat), base::max(vec_lat))
    ) |>
    dplyr::filter(
      purrr::map2_lgl(
        .x = coord_long,
        .y = coord_lat,
        .f = ~ base::sum(
          ((vec_lat > .y) != (vec_lat_end > .y)) &
            (.x < vec_slope * (.y - vec_lat) + vec_lon)
        ) %% 2 == 1
      )
    )

  return(res_points)
}
