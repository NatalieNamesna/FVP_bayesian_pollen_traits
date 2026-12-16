#----------------------------------------------------------#
#
#
#         The FVP bayesian pollen traits project
#
#                  Data processing
#                  - download VegVault
#
#                    Natálie Námešná
#
#                         2026
#
#----------------------------------------------------------#

#  Download VegVault 2.0.0 (SQLite, 6.5 GB) and the border of Czechia, and
#    verify the database against its published SHA-256 checksum.
#  Files already present are not downloaded again.
#
#  Database: https://doi.org/10.48700/y3p8y-g8106 (CC BY 4.0)
#  Data paper: https://doi.org/10.1038/s41597-025-06176-1

#----------------------------------------------------------#
# 1. Set up -----
#----------------------------------------------------------#

source(
  here::here("R/00_Config_file.R")
)

url_vegvault <-
  stringr::str_c(
    "https://datarepo.eosc.cz/api/records/y3p8y-g8106/files/",
    "VegVault_2.0.0.sqlite/content"
  )

# Size and checksum as published with the record (checked 2026-12-16)
n_bytes_vegvault <- 6509383680
sha256_vegvault <-
  "559577c774b8cae272e711b9be6d24ad8376b3d5445390976460f1dd25b1b398"

# VegVault stores coordinates but no country, so a border is needed.
#    Eurostat GISCO, countries 2020, 1:1 million.
url_border <-
  stringr::str_c(
    "https://gisco-services.ec.europa.eu/distribution/v2/countries/",
    "distribution/CZ-region-01m-4326-2020.geojson"
  )

base::dir.create(
  dir_input,
  recursive = TRUE,
  showWarnings = FALSE
)


#----------------------------------------------------------#
# 2. VegVault -----
#----------------------------------------------------------#

flag_vegvault_complete <-
  base::file.exists(path_vegvault) &&
  base::file.size(path_vegvault) == n_bytes_vegvault

if (
  !flag_vegvault_complete
) {
  # `resume` continues an interrupted download
  res_download <-
    curl::multi_download(
      urls = url_vegvault,
      destfiles = path_vegvault,
      resume = TRUE
    )

  if (
    !base::isTRUE(res_download[["success"]])
  ) {
    cli::cli_abort("Download failed. Run the script again to resume it.")
  }
}

sha256_downloaded <-
  digest::digest(
    path_vegvault,
    algo = "sha256",
    file = TRUE
  )

if (
  sha256_downloaded != sha256_vegvault
) {
  cli::cli_abort("SHA-256 of {.file {path_vegvault}} does not match.")
}

cli::cli_alert_success("VegVault 2.0.0: SHA-256 verified")


#----------------------------------------------------------#
# 3. Border of Czechia -----
#----------------------------------------------------------#

if (
  !base::file.exists(path_border)
) {
  curl::curl_download(
    url = url_border,
    destfile = path_border
  )
}
