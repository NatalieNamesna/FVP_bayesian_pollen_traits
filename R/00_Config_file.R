#----------------------------------------------------------#
#
#
#         The FVP bayesian pollen traits project
#
#                  Config file
#                  - shared settings
#
#                    Natálie Námešná
#
#                         2026
#
#----------------------------------------------------------#

#  Packages, paths, figure settings and functions shared by all scripts.

#----------------------------------------------------------#
# 1. Packages -----
#----------------------------------------------------------#

vec_packages_required <-
  c(
    "assertthat",
    "cli",
    "curl",
    "DBI",
    "digest",
    "dplyr",
    "ggplot2",
    "here",
    "jsonlite",
    "patchwork",
    "purrr",
    "readr",
    "RSQLite",
    "stringr",
    "tibble",
    "vaultkeepr"
  )

# Base R only, because purrr itself may be among the missing packages.
vec_packages_missing <-
  base::Filter(
    f = function(x) !base::requireNamespace(x, quietly = TRUE),
    x = vec_packages_required
  )

if (
  base::length(vec_packages_missing) > 0
) {
  # cli::cli_abort() itself needs cli and rlang, so fall back to base R when
  #    either fails to load.
  if (
    !base::requireNamespace("rlang", quietly = TRUE) ||
      "cli" %in% vec_packages_missing
  ) {
    base::stop(
      "Packages missing or failing to load: ",
      base::toString(vec_packages_missing),
      ". Run `renv::restore()`. If they are installed, check if Windows is ",
      "blocking them.",
      call. = FALSE
    )
  }

  cli::cli_abort(
    c(
      "Packages missing or failing to load: {.pkg {vec_packages_missing}}",
      "i" = "Run {.code renv::restore()}."
    )
  )
}

# Attached for its operators
library(patchwork)


#----------------------------------------------------------#
# 2. Paths -----
#----------------------------------------------------------#

dir_input <- here::here("Data/Input")
dir_processed <- here::here("Data/Processed")
dir_functions <- here::here("R/Functions")

path_vegvault <- here::here("Data/Input/VegVault_2.0.0.sqlite")
path_border <- here::here("Data/Input/czechia_gisco_2020_01m.geojson")

path_czech_taxa <- here::here("Data/Processed/czech_taxa.csv")
path_czech_heights <-
  here::here("Data/Processed/czech_plant_heights.csv.gz")
path_references <- here::here("Data/Processed/references.csv")


#----------------------------------------------------------#
# 3. Figures -----
#----------------------------------------------------------#

# Full page width in mm
fig_width <- 166
fig_dpi <- 300

# Starting value, adjust to the target journal
text_size <- 8

ggplot2::theme_set(
  ggplot2::theme_bw(
    base_size = text_size
  )
)


#----------------------------------------------------------#
# 4. Functions -----
#----------------------------------------------------------#

base::list.files(
  path = dir_functions,
  pattern = "\\.R$",
  full.names = TRUE
) |>
  purrr::walk(
    .f = ~ source(.x, encoding = "UTF-8")
  )
