#----------------------------------------------------------#
#
#
#         The FVP bayesian pollen traits project
#
#                       Tests
#                  - run all tests
#
#                    Natálie Námešná
#
#                         2026
#
#----------------------------------------------------------#

#  Run every test in tests/testthat/. `setup.R` there sources the config
#    file, so the tests see the project's functions. Stops with an error if
#    any test fails.

testthat::test_dir(
  path = here::here("tests/testthat"),
  # One row per test file and a final line with the counts of failed,
  #    skipped and passed tests
  reporter = "progress",
  stop_on_failure = TRUE
)
