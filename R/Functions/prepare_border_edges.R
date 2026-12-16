#' @title Prepare the edges of a border
#' @description
#' Reads the first feature of a GeoJSON file and returns the line segments of
#' all its rings.
#' @param path_geojson
#' Character. Path to a GeoJSON file with a Polygon or MultiPolygon.
#' @return
#' A tibble with one row per segment and the columns `lon`, `lat`, `lon_end`
#' and `lat_end`.
#' @seealso [prepare_points_in_border()]
#' @export
prepare_border_edges <- function(path_geojson) {
  assertthat::assert_that(
    assertthat::is.string(path_geojson),
    base::file.exists(path_geojson),
    msg = "`path_geojson` must be the path to an existing file."
  )

  list_geometry <-
    jsonlite::read_json(path_geojson) |>
    purrr::pluck("features", 1, "geometry")

  assertthat::assert_that(
    list_geometry[["type"]] %in% c("Polygon", "MultiPolygon"),
    msg = "The geometry must be a Polygon or a MultiPolygon."
  )

  list_rings <- list_geometry[["coordinates"]]

  # A MultiPolygon has one more level: polygons, then rings
  if (
    list_geometry[["type"]] == "MultiPolygon"
  ) {
    list_rings <- purrr::list_flatten(list_rings)
  }

  res_edges <-
    list_rings |>
    purrr::map(
      .f = ~ tibble::tibble(
        lon = purrr::map_dbl(.x, 1),
        lat = purrr::map_dbl(.x, 2)
      ) |>
        dplyr::mutate(
          lon_end = dplyr::lead(lon),
          lat_end = dplyr::lead(lat)
        ) |>
        # Rings are closed, so the last point only ends the last segment
        dplyr::filter(!base::is.na(lon_end))
    ) |>
    purrr::list_rbind()

  return(res_edges)
}
