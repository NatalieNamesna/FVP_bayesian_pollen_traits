# FVP_bayesian_pollen_traits

Bayesian probabilistic framework for linking contemporary plant functional traits to fossil pollen data, propagating trait and taxonomic uncertainty instead of relying on mean/median trait values per pollen type.

## Structure

| Path | Content |
| --- | --- |
| `R/00_Config_file.R` | Packages, paths, figure settings; sources the functions |
| `R/01_Data_processing/` | Scripts from `Data/Input` to `Data/Processed`; `Run_01.R` runs them all |
| `R/Functions/` | One function per file |
| `tests/` | `Run_tests.R` runs all tests; `testthat/` holds one test file per function |
| `Data/Input/` | Raw data, read-only |
| `Data/Processed/` | Written only by scripts |

## How to run

From the project root, in R:

```r
renv::restore()                          # once
source("R/01_Data_processing/Run_01.R")  # downloads 6.5 GB on the first run
source("tests/Run_tests.R")              # all tests of the functions
```

`02_Extract_czech_heights.R` queries VegVault with [vaultkeepr](https://ondrejmottl.github.io/vaultkeepr/) 0.2.0 (installed from GitHub, recorded in `renv.lock`). The database is opened read-only and nothing is written to it. vaultkeepr selects by bounding box only, so `R/Functions/select_dataset_by_border.R` narrows the selection to the exact border.

## Data

Accessed 2026-12-16.

- **VegVault 2.0.0**: <https://doi.org/10.48700/y3p8y-g8106>, CC BY 4.0. Cite this DOI, the data paper (<https://doi.org/10.1038/s41597-025-06176-1>) and the primary sources. The database is not in Git.
- **Border of Czechia**: Eurostat GISCO, countries 2020, 1:1 million, EPSG:4326.

| File in `Data/Processed/` | Content |
| --- | --- |
| `czech_taxa.csv` | One row per taxon name recorded in Czechia |
| `czech_plant_heights.csv.gz` | One row per height value |
| `references.csv` | References linked to the plots, samples, taxa, traits, data sources and sampling methods used, plus all that VegVault marks as mandatory (some concern climate, soil or pollen data not used here). `reference_source` lists the link levels; `Mandatory` marks VegVault's mandatory list |

### Definitions

- **Czech taxon**: recorded in a contemporary vegetation plot inside the border, or with a height measured inside it. Fossil pollen taxa are not included.
- **Heights**: in metres, measured anywhere in the world, for every name that VegVault classifies to the same species. Nothing is filtered or aggregated.
- `species` is VegVault's automatic classification; `measured_taxon_name` is the name in the source.
- `measured_in_czechia` is 1 only if the coordinates lie inside the border; records without coordinates get 0.
- `flag_nonpositive` is 1 for heights <= 0 m.
- `n_heights_species` counts heights of the whole species, so it repeats for synonyms. Taxa without a species classification have no heights attached.
