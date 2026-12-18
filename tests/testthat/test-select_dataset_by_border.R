# A square border from 0 to 10 in both coordinates
data_edges_square <-
  tibble::tibble(
    lon = c(0, 10, 10, 0),
    lat = c(0, 0, 10, 10),
    lon_end = c(10, 10, 0, 0),
    lat_end = c(0, 10, 10, 0)
  )

# A minimal vault_pipe as made by vaultkeepr::get_datasets(), on an
#    in-memory database
build_test_vault <- function(data_datasets) {
  con_test <-
    DBI::dbConnect(
      RSQLite::SQLite(),
      ":memory:"
    )

  DBI::dbWriteTable(
    con_test,
    name = "Datasets",
    value = data_datasets
  )

  res_vault <-
    base::structure(
      base::list(
        data = dplyr::tbl(con_test, "Datasets"),
        db_con = con_test
      ),
      class = c("list", "vault_pipe")
    )

  return(res_vault)
}

data_datasets_test <-
  tibble::tibble(
    dataset_id = 1:4,
    coord_long = c(5, 15, 2, NA),
    coord_lat = c(5, 5, 8, 5)
  )

testthat::test_that("keeps only the datasets inside the border", {
  vault_test <- build_test_vault(data_datasets_test)
  withr::defer(DBI::dbDisconnect(vault_test[["db_con"]]))

  res_vault <-
    select_dataset_by_border(
      con = vault_test,
      data_edges = data_edges_square
    )

  testthat::expect_equal(
    res_vault[["data"]] |>
      dplyr::collect() |>
      dplyr::pull(dataset_id) |>
      base::sort(),
    c(1L, 3L)
  )
})

testthat::test_that("returns a lazy vault_pipe on the same connection", {
  vault_test <- build_test_vault(data_datasets_test)
  withr::defer(DBI::dbDisconnect(vault_test[["db_con"]]))

  res_vault <-
    select_dataset_by_border(
      con = vault_test,
      data_edges = data_edges_square
    )

  testthat::expect_s3_class(res_vault, "vault_pipe")
  testthat::expect_s3_class(res_vault[["data"]], "tbl_sql")
  testthat::expect_identical(
    res_vault[["db_con"]],
    vault_test[["db_con"]]
  )
})

testthat::test_that("writes no table to the database", {
  vault_test <- build_test_vault(data_datasets_test)
  withr::defer(DBI::dbDisconnect(vault_test[["db_con"]]))

  vec_tables_before <-
    DBI::dbGetQuery(
      vault_test[["db_con"]],
      "SELECT name FROM sqlite_master UNION ALL
      SELECT name FROM sqlite_temp_master"
    )

  select_dataset_by_border(
    con = vault_test,
    data_edges = data_edges_square
  ) |>
    purrr::pluck("data") |>
    dplyr::collect()

  vec_tables_after <-
    DBI::dbGetQuery(
      vault_test[["db_con"]],
      "SELECT name FROM sqlite_master UNION ALL
      SELECT name FROM sqlite_temp_master"
    )

  testthat::expect_identical(vec_tables_after, vec_tables_before)
})

testthat::test_that("aborts when no dataset lies inside the border", {
  vault_test <-
    build_test_vault(
      tibble::tibble(
        dataset_id = 1L,
        coord_long = 20,
        coord_lat = 20
      )
    )
  withr::defer(DBI::dbDisconnect(vault_test[["db_con"]]))

  testthat::expect_error(
    select_dataset_by_border(
      con = vault_test,
      data_edges = data_edges_square
    ),
    regexp = "No dataset"
  )
})

testthat::test_that("aborts on an input that is not a vault_pipe", {
  testthat::expect_error(
    select_dataset_by_border(
      con = data_datasets_test,
      data_edges = data_edges_square
    ),
    regexp = "must be a `vault_pipe`"
  )
})

testthat::test_that("aborts on a pipe without dataset coordinates", {
  vault_test <-
    build_test_vault(
      tibble::tibble(dataset_id = 1L)
    )
  withr::defer(DBI::dbDisconnect(vault_test[["db_con"]]))

  testthat::expect_error(
    select_dataset_by_border(
      con = vault_test,
      data_edges = data_edges_square
    ),
    regexp = "must contain datasets"
  )
})
