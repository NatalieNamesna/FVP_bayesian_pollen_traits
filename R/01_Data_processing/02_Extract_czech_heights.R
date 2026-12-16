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
#    and the references to cite from VegVault 2.0.0.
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

# Read-only, so that the raw database cannot be changed. Temporary tables are
#    kept outside the file.
con_vegvault <-
  DBI::dbConnect(
    RSQLite::SQLite(),
    path_vegvault,
    flags = RSQLite::SQLITE_RO
  )


#----------------------------------------------------------#
# 2. Datasets in Czechia -----
#----------------------------------------------------------#

data_datasets <-
  DBI::dbGetQuery(
    con_vegvault,
    "
    SELECT dataset_id, dataset_type, coord_long, coord_lat
    FROM Datasets
    JOIN DatasetTypeID USING (dataset_type_id)
    WHERE dataset_type IN ('vegetation_plot', 'traits')
    "
  )

data_border_edges <- prepare_border_edges(path_border)

data_datasets_cz <-
  data_datasets |>
  prepare_points_in_border(
    data_edges = data_border_edges
  ) |>
  dplyr::select(dataset_id, dataset_type)

DBI::dbWriteTable(
  con_vegvault,
  name = "cz",
  value = data_datasets_cz,
  temporary = TRUE
)


#----------------------------------------------------------#
# 3. Select taxa and heights -----
#----------------------------------------------------------#

# SQL rather than dplyr: the tables have up to 12 million rows, and SQLite
#    selects from them without loading them into memory.
list_sql_tables <-
  base::list(
    # "Plant heigh" is the spelling used in VegVault
    height_traits = "
      CREATE TEMP TABLE height_traits AS
      SELECT trait_id, trait_name, trait_unit
      FROM Traits
      JOIN TraitsDomain USING (trait_domain_id)
      WHERE trait_domain_name = 'Plant heigh'
    ",
    plot_taxa = "
      CREATE TEMP TABLE plot_taxa AS
      SELECT taxon_id, COUNT(DISTINCT dataset_id) AS n_plots
      FROM cz
      JOIN DatasetSample USING (dataset_id)
      JOIN SampleTaxa USING (sample_id)
      WHERE dataset_type = 'vegetation_plot'
      GROUP BY taxon_id
    ",
    cz_taxa = "
      CREATE TEMP TABLE cz_taxa AS
      SELECT taxon_id FROM plot_taxa
      UNION
      SELECT taxon_id
      FROM cz
      JOIN TraitsValue USING (dataset_id)
      WHERE trait_id IN (SELECT trait_id FROM height_traits)
    ",
    cz_species = "
      CREATE TEMP TABLE cz_species AS
      SELECT DISTINCT taxon_species AS species_id
      FROM cz_taxa
      JOIN TaxonClassification USING (taxon_id)
      WHERE taxon_species IS NOT NULL
    ",
    heights = "
      CREATE TEMP TABLE heights AS
      SELECT
        s.species_id,
        v.*,
        (v.dataset_id IN (SELECT dataset_id FROM cz)) AS in_cz
      FROM cz_species s
      JOIN TaxonClassification c ON c.taxon_species = s.species_id
      JOIN TraitsValue v ON v.taxon_id = c.taxon_id
      WHERE v.trait_id IN (SELECT trait_id FROM height_traits)
    "
  )

purrr::walk(
  .x = list_sql_tables,
  .f = ~ DBI::dbExecute(con_vegvault, .x)
)

vec_height_unit <-
  DBI::dbGetQuery(
    con_vegvault,
    "SELECT DISTINCT trait_unit FROM height_traits"
  ) |>
  dplyr::pull(trait_unit)

if (
  !base::identical(vec_height_unit, "m")
) {
  cli::cli_abort(
    "Plant height must be in metres, found: {.val {vec_height_unit}}"
  )
}


#----------------------------------------------------------#
# 4. Extract -----
#----------------------------------------------------------#

#--------------------------------------------------#
## 4.1. Taxa -----
#--------------------------------------------------#

data_czech_taxa <-
  DBI::dbGetQuery(
    con_vegvault,
    "
    SELECT
      t.taxon_id,
      t.taxon_name,
      sp.taxon_name AS species,
      ge.taxon_name AS genus,
      fa.taxon_name AS family,
      COALESCE(p.n_plots, 0) AS n_czech_plots,
      COALESCE(h.n, 0) AS n_heights_species,
      COALESCE(h.n_cz, 0) AS n_heights_species_in_czechia
    FROM cz_taxa
    JOIN Taxa t USING (taxon_id)
    LEFT JOIN plot_taxa p ON p.taxon_id = t.taxon_id
    LEFT JOIN TaxonClassification c ON c.taxon_id = t.taxon_id
    LEFT JOIN Taxa sp ON sp.taxon_id = c.taxon_species
    LEFT JOIN Taxa ge ON ge.taxon_id = c.taxon_genus
    LEFT JOIN Taxa fa ON fa.taxon_id = c.taxon_family
    LEFT JOIN (
      SELECT species_id, COUNT(*) AS n, SUM(in_cz) AS n_cz
      FROM heights
      GROUP BY species_id
    ) h ON h.species_id = c.taxon_species
    ORDER BY t.taxon_name, t.taxon_id
    "
  )

#--------------------------------------------------#
## 4.2. Heights -----
#--------------------------------------------------#

# Heights <= 0 m are impossible, but excluding them is the researcher's
#    decision, so they are kept and flagged.
data_czech_heights <-
  DBI::dbGetQuery(
    con_vegvault,
    "
    SELECT
      sp.taxon_name AS species,
      t.taxon_name AS measured_taxon_name,
      h.trait_value AS height_m,
      (h.trait_value <= 0) AS flag_nonpositive,
      ht.trait_name,
      st.dataset_source_type AS source_database,
      src.data_source_desc AS source_dataset,
      d.coord_long,
      d.coord_lat,
      h.in_cz AS measured_in_czechia,
      h.dataset_id,
      h.sample_id,
      h.taxon_id
    FROM heights h
    JOIN height_traits ht USING (trait_id)
    JOIN Taxa sp ON sp.taxon_id = h.species_id
    JOIN Taxa t ON t.taxon_id = h.taxon_id
    JOIN Datasets d ON d.dataset_id = h.dataset_id
    JOIN DatasetSourceTypeID st
      ON st.data_source_type_id = d.data_source_type_id
    LEFT JOIN DatasetSourcesID src
      ON src.data_source_id = d.data_source_id
    ORDER BY
      species, measured_taxon_name, h.dataset_id, h.sample_id, height_m
    "
  )

#--------------------------------------------------#
## 4.3. References -----
#--------------------------------------------------#

# VegVault attaches references at five levels. Those marked as mandatory are
#    always included.
data_references <-
  DBI::dbGetQuery(
    con_vegvault,
    "
    WITH used AS (
      SELECT DISTINCT dataset_id FROM heights
      UNION
      SELECT dataset_id FROM cz WHERE dataset_type = 'vegetation_plot'
    ),
    used_samples AS (
      SELECT sample_id FROM heights
      UNION
      SELECT sample_id FROM DatasetSample JOIN used USING (dataset_id)
    ),
    ids AS (
      SELECT reference_id
      FROM DatasetReferences
      JOIN used USING (dataset_id)
      UNION
      SELECT reference_id
      FROM SampleReference
      JOIN used_samples USING (sample_id)
      UNION
      SELECT r.reference_id
      FROM DatasetSourcesReference r
      JOIN Datasets USING (data_source_id)
      JOIN used USING (dataset_id)
      UNION
      SELECT r.reference_id
      FROM DatasetSourceTypeReference r
      JOIN Datasets USING (data_source_type_id)
      JOIN used USING (dataset_id)
      UNION
      SELECT r.reference_id
      FROM SamplingMethodReference r
      JOIN Datasets USING (sampling_method_id)
      JOIN used USING (dataset_id)
      UNION
      SELECT reference_id FROM \"References\" WHERE mandatory = 1
    )
    SELECT reference_id, mandatory, reference_detail
    FROM \"References\"
    JOIN ids USING (reference_id)
    ORDER BY mandatory DESC, reference_detail
    "
  )

DBI::dbDisconnect(con_vegvault)


#----------------------------------------------------------#
# 5. Save -----
#----------------------------------------------------------#

base::list(
  data_czech_taxa,
  data_czech_heights,
  data_references
) |>
  purrr::walk2(
    .y = c(path_czech_taxa, path_czech_heights, path_references),
    .f = ~ readr::write_csv(.x, file = .y, na = "")
  )

cli::cli_alert_success(
  "Saved {base::nrow(data_czech_taxa)} taxa,
  {base::nrow(data_czech_heights)} heights and
  {base::nrow(data_references)} references"
)
