# 01_download_vegvault.R
# Download VegVault 2.0.0 (SQLite, 6.5 GB) and the outline of Czechia to data/raw,
# and verify the database against its published SHA-256 checksum.
#
# Source : https://ondrejmottl.github.io/VegVault/website/database_content.html
# Data   : https://doi.org/10.48700/y3p8y-g8106 (version 2.0.0, CC BY 4.0)
# Paper  : https://doi.org/10.1038/s41597-025-06176-1
#
# Run from the project root. The download resumes if it is interrupted.
# Files in data/raw are read-only inputs: never edit them by hand.

dir_raw <- file.path("data", "raw")
dir.create(dir_raw, recursive = TRUE, showWarnings = FALSE)

# VegVault ---------------------------------------------------------------------
url_db <- paste0(
  "https://datarepo.eosc.cz/api/records/y3p8y-g8106/files/",
  "VegVault_2.0.0.sqlite/content"
)
path_db <- file.path(dir_raw, "VegVault_2.0.0.sqlite")
size_db <- 6509383680
sha256_db <- "559577c774b8cae272e711b9be6d24ad8376b3d5445390976460f1dd25b1b398"

if (!file.exists(path_db) || file.size(path_db) < size_db) {
  res <- curl::multi_download(url_db, path_db, resume = TRUE, progress = FALSE)
  if (!isTRUE(res$success)) stop("VegVault download failed, run again to resume")
}

stopifnot(
  "Unexpected file size" = file.size(path_db) == size_db,
  "SHA-256 mismatch" =
    digest::digest(path_db, algo = "sha256", file = TRUE) == sha256_db
)
message("VegVault 2.0.0: size and SHA-256 verified")

# Outline of Czechia -----------------------------------------------------------
# VegVault stores coordinates but no country. Eurostat GISCO, 1:1 million, 2020.
url_cz <- paste0(
  "https://gisco-services.ec.europa.eu/distribution/v2/countries/distribution/",
  "CZ-region-01m-4326-2020.geojson"
)
path_cz <- file.path(dir_raw, "czechia_gisco_2020_01m.geojson")
if (!file.exists(path_cz)) curl::curl_download(url_cz, path_cz)
message("Outline of Czechia: ", path_cz)
