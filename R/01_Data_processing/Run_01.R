#----------------------------------------------------------#
#
#
#         The FVP bayesian pollen traits project
#
#                  Data processing
#                  - run all scripts
#
#                    Natálie Námešná
#
#                         2026
#
#----------------------------------------------------------#

#  Run all data processing scripts in order, each in its own environment.

source(
  here::here("R/00_Config_file.R")
)

base::list.files(
  path = here::here("R/01_Data_processing"),
  pattern = "^\\d{2}_.*\\.R$",
  full.names = TRUE
) |>
  purrr::walk(
    .f = ~ source(
      .x,
      local = base::new.env(),
      encoding = "UTF-8"
    )
  )
