#----------------------------------------------------------#
#
#
#         The FVP bayesian pollen traits project
#
#                  Data processing
#                  - Czech taxa and plant heights
#
#                    Natálie Námešná
#
#                         2026
#
#----------------------------------------------------------#

#  Extract the plant taxa recorded in Czechia, all their height measurements
#    and the references to cite from VegVault 2.0.0, using vaultkeepr.
#
#  Czech taxon: recorded in a contemporary vegetation plot inside the border,
#    or with a plant height measured inside it. Fossil pollen is not included.
#  Heights: measured anywhere in the world, for every taxon name that VegVault
#    classifies to the same species. Nothing is filtered or aggregated.

#----------------------------------------------------------#
# 1. Set up -----
#----------------------------------------------------------#

source(
  here::here("R/00_Config_file.R")
)

base::dir.create(
  dir_processed,
  recursive = TRUE,
  showWarnings = FALSE
)

# vaultkeepr opens the database read-only (`RSQLite::SQLITE_RO`)
vault <-
  vaultkeepr::open_vault(
    path = path_vegvault
  )

# "Plant heigh" is the spelling used in VegVault
sel_trait_domain <- "Plant heigh"

data_border_edges <- prepare_border_edges(path_border)


#----------------------------------------------------------#
# 2. Build the selections -----
#----------------------------------------------------------#

# The pipes stay lazy: SQLite filters the large tables and only the results
#    are collected in section 3.

#--------------------------------------------------#
## 2.1. Datasets in Czechia -----
#--------------------------------------------------#

# The bounding box is filtered in SQL first, the exact border in R
vault_czechia <-
  vault |>
  vaultkeepr::get_datasets() |>
  vaultkeepr::select_dataset_by_type(
    sel_dataset_type = c("vegetation_plot", "traits")
  ) |>
  vaultkeepr::select_dataset_by_geo(
    long_lim = base::range(data_border_edges[["lon"]]),
    lat_lim = base::range(data_border_edges[["lat"]]),
    sel_dataset_type = c("vegetation_plot", "traits"),
    verbose = FALSE
  ) |>
  select_dataset_by_border(
    data_edges = data_border_edges
  )

#--------------------------------------------------#
## 2.2. Taxa in Czech vegetation plots -----
#--------------------------------------------------#

vault_plot_taxa <-
  vault_czechia |>
  vaultkeepr::select_dataset_by_type(
    sel_dataset_type = "vegetation_plot"
  ) |>
  vaultkeepr::get_samples() |>
  vaultkeepr::get_taxa(
    classify_to = "original"
  )

#--------------------------------------------------#
## 2.3. Heights measured in Czechia -----
#--------------------------------------------------#

vault_heights_czechia <-
  vault_czechia |>
  vaultkeepr::select_dataset_by_type(
    sel_dataset_type = "traits"
  ) |>
  vaultkeepr::get_samples() |>
  vaultkeepr::get_traits(
    classify_to = "original"
  ) |>
  vaultkeepr::select_traits_by_domain_name(
    sel_domain = sel_trait_domain
  )

#--------------------------------------------------#
## 2.4. Heights measured anywhere -----
#--------------------------------------------------#

# Narrowed to the Czech species in section 3.2
vault_heights_world <-
  vault |>
  vaultkeepr::get_datasets() |>
  vaultkeepr::select_dataset_by_type(
    sel_dataset_type = "traits"
  ) |>
  vaultkeepr::get_samples() |>
  vaultkeepr::get_traits(
    classify_to = "original"
  ) |>
  vaultkeepr::select_traits_by_domain_name(
    sel_domain = sel_trait_domain
  )


#----------------------------------------------------------#
# 3. Extract -----
#----------------------------------------------------------#

# References are extracted explicitly in section 3.4, so the reminder of
#    `extract_data()` is switched off.

#--------------------------------------------------#
## 3.1. Czech taxa -----
#--------------------------------------------------#

# A plot is one dataset, so plots are counted as distinct datasets
data_plot_taxa <-
  vault_plot_taxa |>
  vaultkeepr::extract_data(
    return_raw_data = TRUE,
    check_mandatory_references = FALSE
  ) |>
  dplyr::filter(!base::is.na(taxon_id)) |>
  dplyr::distinct(dataset_id, taxon_id) |>
  dplyr::count(taxon_id, name = "n_czech_plots")

data_heights_czechia <-
  vault_heights_czechia |>
  vaultkeepr::extract_data(
    return_raw_data = TRUE,
    check_mandatory_references = FALSE
  )

vec_taxon_id_czechia <-
  c(
    data_plot_taxa[["taxon_id"]],
    data_heights_czechia[["taxon_id"]]
  ) |>
  stats::na.omit() |>
  base::unique()

# VegVault's automatic classification, with the names of each level. Each
#    call reruns its pipe in SQLite, and the trait pipes scan the whole
#    TraitsValue table, so it is called only twice: for the plot taxa, and
#    for every taxon with a height anywhere. The latter includes the taxa
#    measured in Czechia and all names of the Czech species (section 3.2).
data_classification <-
  base::list(
    vault_plot_taxa,
    vault_heights_world
  ) |>
  purrr::map(
    .f = ~ vaultkeepr::get_classification_table(.x)
  ) |>
  purrr::list_rbind() |>
  # Taxa both in plots and with heights appear in both tables
  dplyr::distinct()

data_classification_czechia <-
  data_classification |>
  dplyr::filter(taxon_id %in% vec_taxon_id_czechia)

vec_taxon_id_unclassified <-
  base::setdiff(
    vec_taxon_id_czechia,
    data_classification_czechia[["taxon_id"]]
  )

# get_classification_table() keeps only taxa with a classification, so a
#    missing taxon would otherwise drop out of the taxa table unnoticed.
if (
  base::length(vec_taxon_id_unclassified) > 0
) {
  cli::cli_abort(
    "Czech taxa without a classification: {.val {vec_taxon_id_unclassified}}"
  )
}

if (
  base::anyDuplicated(data_classification_czechia[["taxon_id"]]) > 0
) {
  cli::cli_abort(
    "Some Czech taxa have more than one classification."
  )
}

vec_species_id_czechia <-
  data_classification_czechia[["taxon_species"]] |>
  stats::na.omit() |>
  base::unique()

#--------------------------------------------------#
## 3.2. Heights of the Czech species -----
#--------------------------------------------------#

# Every taxon name that VegVault classifies to a Czech species. Names
#    without heights (from the plots) select nothing in select_taxa_by_id().
data_classification_heights <-
  data_classification |>
  dplyr::filter(taxon_species %in% vec_species_id_czechia)

data_heights_raw <-
  vault_heights_world |>
  vaultkeepr::select_taxa_by_id(
    sel_id = data_classification_heights[["taxon_id"]]
  ) |>
  vaultkeepr::extract_data(
    return_raw_data = TRUE,
    check_mandatory_references = FALSE
  )

vec_height_unit <-
  data_heights_raw[["trait_unit"]] |>
  base::unique()

if (
  !base::identical(vec_height_unit, "m")
) {
  cli::cli_abort(
    "Plant height must be in metres, found: {.val {vec_height_unit}}"
  )
}

vec_trait_domain <-
  data_heights_raw[["trait_domain_name"]] |>
  base::unique()

if (
  !base::identical(vec_trait_domain, sel_trait_domain)
) {
  cli::cli_abort(
    "Unexpected trait domains: {.val {vec_trait_domain}}"
  )
}

#--------------------------------------------------#
## 3.3. Names of the data sources -----
#--------------------------------------------------#

# The raw output of extract_data() keeps only IDs, and its readable output is
#    packed one row per dataset, so the two small lookup tables are read
#    directly (read-only connection, SELECT only).
data_source_types <-
  dplyr::tbl(vault[["db_con"]], "DatasetSourceTypeID") |>
  dplyr::select(data_source_type_id, dataset_source_type) |>
  dplyr::collect()

data_sources <-
  dplyr::tbl(vault[["db_con"]], "DatasetSourcesID") |>
  dplyr::select(data_source_id, data_source_desc) |>
  dplyr::collect()

#--------------------------------------------------#
## 3.4. References -----
#--------------------------------------------------#

# All references linked to the plots, samples, taxa, traits, data sources and
#    sampling methods used, mandatory or not.
data_references_linked <-
  base::list(
    vault_plot_taxa,
    vaultkeepr::select_taxa_by_id(
      vault_heights_world,
      sel_id = data_classification_heights[["taxon_id"]]
    )
  ) |>
  purrr::map(
    .f = ~ vaultkeepr::get_references(.x, verbose = FALSE)
  ) |>
  purrr::list_rbind()

# Every reference that VegVault marks as mandatory is added, even if not
#    linked to the data used, so that e.g. the VegVault data paper is never
#    missed. Some of them concern climate, soil or pollen data not used here.
data_references_mandatory <-
  dplyr::tbl(vault[["db_con"]], "References") |>
  dplyr::filter(mandatory == 1) |>
  dplyr::select(reference = reference_detail) |>
  dplyr::collect() |>
  dplyr::mutate(
    reference_source = "Mandatory",
    mandatory = TRUE
  )

data_references_raw <-
  dplyr::bind_rows(
    data_references_linked,
    data_references_mandatory
  )

DBI::dbDisconnect(vault[["db_con"]])


#----------------------------------------------------------#
# 4. Prepare tables -----
#----------------------------------------------------------#

#--------------------------------------------------#
## 4.1. Heights -----
#--------------------------------------------------#

vec_dataset_id_czechia <-
  data_heights_czechia[["dataset_id"]] |>
  base::unique()

# Heights <= 0 m are impossible, but excluding them is the researcher's
#    decision, so they are kept and flagged.
data_czech_heights <-
  data_heights_raw |>
  # Every height must have a classification; classified names without
  #    heights are dropped
  dplyr::inner_join(
    data_classification_heights |>
      dplyr::select(taxon_id, taxon_name, taxon_species, species_name),
    by = dplyr::join_by(taxon_id),
    relationship = "many-to-one",
    unmatched = c("error", "drop")
  ) |>
  dplyr::left_join(
    data_source_types,
    by = dplyr::join_by(data_source_type_id),
    relationship = "many-to-one"
  ) |>
  dplyr::left_join(
    data_sources,
    by = dplyr::join_by(data_source_id),
    relationship = "many-to-one"
  ) |>
  dplyr::transmute(
    species_id = taxon_species,
    species = species_name,
    measured_taxon_name = taxon_name,
    height_m = trait_value,
    flag_nonpositive = base::as.integer(trait_value <= 0),
    trait_name,
    source_database = dataset_source_type,
    source_dataset = data_source_desc,
    coord_long,
    coord_lat,
    measured_in_czechia = base::as.integer(
      dataset_id %in% vec_dataset_id_czechia
    ),
    dataset_id,
    sample_id,
    taxon_id
  ) |>
  dplyr::arrange(
    species, measured_taxon_name, dataset_id, sample_id, height_m
  )

#--------------------------------------------------#
## 4.2. Taxa -----
#--------------------------------------------------#

data_heights_per_species <-
  data_czech_heights |>
  dplyr::summarise(
    n_heights_species = dplyr::n(),
    n_heights_species_in_czechia = base::sum(measured_in_czechia),
    .by = species_id
  )

data_czech_taxa <-
  data_classification_czechia |>
  dplyr::left_join(
    data_plot_taxa,
    by = dplyr::join_by(taxon_id),
    relationship = "one-to-one"
  ) |>
  dplyr::left_join(
    data_heights_per_species,
    by = dplyr::join_by(taxon_species == species_id),
    relationship = "many-to-one"
  ) |>
  dplyr::transmute(
    taxon_id,
    taxon_name,
    species = species_name,
    genus = genus_name,
    family = family_name,
    n_czech_plots = dplyr::coalesce(n_czech_plots, 0L),
    n_heights_species = dplyr::coalesce(n_heights_species, 0L),
    n_heights_species_in_czechia = dplyr::coalesce(
      n_heights_species_in_czechia, 0L
    )
  ) |>
  dplyr::arrange(taxon_name, taxon_id)

data_czech_heights_out <-
  data_czech_heights |>
  dplyr::select(-species_id)

#--------------------------------------------------#
## 4.3. References -----
#--------------------------------------------------#

# One row per reference, with every level it is linked to. "Mandatory" marks
#    the references taken from VegVault's mandatory list.
data_references <-
  data_references_raw |>
  dplyr::summarise(
    mandatory = base::any(mandatory),
    reference_source = reference_source |>
      base::unique() |>
      base::sort() |>
      stringr::str_c(collapse = "; "),
    .by = reference
  ) |>
  dplyr::arrange(dplyr::desc(mandatory), reference)


#----------------------------------------------------------#
# 5. Save -----
#----------------------------------------------------------#

base::list(
  data_czech_taxa,
  data_czech_heights_out,
  data_references
) |>
  purrr::walk2(
    .y = c(path_czech_taxa, path_czech_heights, path_references),
    .f = ~ readr::write_csv(.x, file = .y, na = "")
  )

cli::cli_alert_success(
  "Saved {base::nrow(data_czech_taxa)} taxa,
  {base::nrow(data_czech_heights_out)} heights and
  {base::nrow(data_references)} references"
)
