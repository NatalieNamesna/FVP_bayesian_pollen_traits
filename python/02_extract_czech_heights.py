"""02_extract_czech_heights.py

Extract the plant taxa recorded in Czechia and all their height measurements
from VegVault 2.0.0. Run from the project root, after the download script:

    python python/02_extract_czech_heights.py

Needs only the Python standard library. The database is opened read-only.

Definitions
- Czech taxon: recorded in a contemporary vegetation plot inside the national
  border, or with a plant height measured inside it. Fossil pollen taxa are not
  included.
- Heights: all values of the trait domain "Plant heigh" (sic, unit m), measured
  anywhere in the world, of every taxon name that VegVault classifies to the
  same species as a Czech taxon.
- Nothing is filtered or aggregated. Values <= 0 m are kept and flagged.
"""

import csv
import gzip
import io
import json
import sqlite3
from pathlib import Path

RAW = Path("Data/Input")
OUT = Path("Data/Processed")
OUT.mkdir(parents=True, exist_ok=True)

con = sqlite3.connect(f"file:{(RAW / 'VegVault_2.0.0.sqlite').as_posix()}?mode=ro", uri=True)

# 1. Datasets inside Czechia --------------------------------------------------
geom = json.loads((RAW / "czechia_gisco_2020_01m.geojson").read_text("utf-8"))
geom = geom["features"][0]["geometry"]
polygons = [geom["coordinates"]] if geom["type"] == "Polygon" else geom["coordinates"]
rings = [ring for polygon in polygons for ring in polygon]


def in_czechia(lon, lat):
    """Even-odd (ray casting) point-in-polygon test."""
    inside = False
    for ring in rings:
        for (x1, y1), (x2, y2) in zip(ring, ring[1:]):
            if (y1 > lat) != (y2 > lat) and lon < (x2 - x1) * (lat - y1) / (y2 - y1) + x1:
                inside = not inside
    return inside


lons = [p[0] for r in rings for p in r]
lats = [p[1] for r in rings for p in r]
candidates = con.execute(
    """SELECT dataset_id, dataset_type, coord_long, coord_lat
       FROM Datasets JOIN DatasetTypeID USING (dataset_type_id)
       WHERE dataset_type IN ('vegetation_plot', 'traits')
         AND coord_long BETWEEN ? AND ? AND coord_lat BETWEEN ? AND ?""",
    (min(lons), max(lons), min(lats), max(lats)),
).fetchall()
con.execute("CREATE TEMP TABLE cz (dataset_id INTEGER PRIMARY KEY, dataset_type TEXT)")
con.executemany(
    "INSERT INTO cz VALUES (?, ?)",
    [(i, kind) for i, kind, lon, lat in candidates if in_czechia(lon, lat)],
)

# 2. Czech taxa ---------------------------------------------------------------
con.executescript(
    """
    CREATE TEMP TABLE height_traits AS
      SELECT trait_id, trait_name, trait_unit FROM Traits
      JOIN TraitsDomain USING (trait_domain_id)
      WHERE trait_domain_name = 'Plant heigh';

    CREATE TEMP TABLE plot_taxa AS
      SELECT taxon_id, COUNT(DISTINCT dataset_id) AS n_plots
      FROM cz JOIN DatasetSample USING (dataset_id) JOIN SampleTaxa USING (sample_id)
      WHERE dataset_type = 'vegetation_plot' GROUP BY taxon_id;

    CREATE TEMP TABLE cz_taxa AS
      SELECT taxon_id FROM plot_taxa
      UNION
      SELECT taxon_id FROM cz JOIN TraitsValue USING (dataset_id)
      WHERE trait_id IN (SELECT trait_id FROM height_traits);

    CREATE TEMP TABLE cz_species AS
      SELECT DISTINCT taxon_species AS species_id
      FROM cz_taxa JOIN TaxonClassification USING (taxon_id)
      WHERE taxon_species IS NOT NULL;

    -- 3. Heights of all names classified to these species
    CREATE TEMP TABLE heights AS
      SELECT s.species_id, v.*, (v.dataset_id IN (SELECT dataset_id FROM cz)) AS in_cz
      FROM cz_species s
      JOIN TaxonClassification c ON c.taxon_species = s.species_id
      JOIN TraitsValue v ON v.taxon_id = c.taxon_id
      WHERE v.trait_id IN (SELECT trait_id FROM height_traits);
    """
)

TAXA = """
    SELECT t.taxon_id, t.taxon_name, sp.taxon_name AS species, ge.taxon_name AS genus,
           fa.taxon_name AS family, COALESCE(p.n_plots, 0) AS n_czech_plots,
           COALESCE(h.n, 0) AS n_heights_species,
           COALESCE(h.n_cz, 0) AS n_heights_species_in_czechia
    FROM cz_taxa JOIN Taxa t USING (taxon_id)
    LEFT JOIN plot_taxa p ON p.taxon_id = t.taxon_id
    LEFT JOIN TaxonClassification c ON c.taxon_id = t.taxon_id
    LEFT JOIN Taxa sp ON sp.taxon_id = c.taxon_species
    LEFT JOIN Taxa ge ON ge.taxon_id = c.taxon_genus
    LEFT JOIN Taxa fa ON fa.taxon_id = c.taxon_family
    LEFT JOIN (SELECT species_id, COUNT(*) AS n, SUM(in_cz) AS n_cz
               FROM heights GROUP BY species_id) h ON h.species_id = c.taxon_species
    ORDER BY t.taxon_name, t.taxon_id"""

HEIGHTS = """
    SELECT sp.taxon_name AS species, t.taxon_name AS measured_taxon_name,
           h.trait_value AS height_m, (h.trait_value <= 0) AS flag_nonpositive,
           ht.trait_name, st.dataset_source_type AS source_database,
           src.data_source_desc AS source_dataset, d.coord_long, d.coord_lat,
           h.in_cz AS measured_in_czechia, h.dataset_id, h.sample_id, h.taxon_id
    FROM heights h
    JOIN height_traits ht USING (trait_id)
    JOIN Taxa sp ON sp.taxon_id = h.species_id
    JOIN Taxa t ON t.taxon_id = h.taxon_id
    JOIN Datasets d ON d.dataset_id = h.dataset_id
    JOIN DatasetSourceTypeID st ON st.data_source_type_id = d.data_source_type_id
    LEFT JOIN DatasetSourcesID src ON src.data_source_id = d.data_source_id
    ORDER BY species, measured_taxon_name, h.dataset_id, h.sample_id, height_m"""

# 4. References attached at every level to the plots and heights used
REFERENCES = """
    WITH used AS (SELECT DISTINCT dataset_id FROM heights
                  UNION SELECT dataset_id FROM cz WHERE dataset_type = 'vegetation_plot'),
    used_samples AS (SELECT sample_id FROM heights
                     UNION SELECT sample_id FROM DatasetSample JOIN used USING (dataset_id)),
    ids AS (
      SELECT reference_id FROM DatasetReferences JOIN used USING (dataset_id)
      UNION SELECT reference_id FROM SampleReference JOIN used_samples USING (sample_id)
      UNION SELECT r.reference_id FROM DatasetSourcesReference r
            JOIN Datasets USING (data_source_id) JOIN used USING (dataset_id)
      UNION SELECT r.reference_id FROM DatasetSourceTypeReference r
            JOIN Datasets USING (data_source_type_id) JOIN used USING (dataset_id)
      UNION SELECT r.reference_id FROM SamplingMethodReference r
            JOIN Datasets USING (sampling_method_id) JOIN used USING (dataset_id)
      UNION SELECT reference_id FROM "References" WHERE mandatory = 1)
    SELECT reference_id, mandatory, reference_detail
    FROM "References" JOIN ids USING (reference_id)
    ORDER BY mandatory DESC, reference_detail"""


def export(sql, path):
    """Write a query to CSV (UTF-8, missing values empty); gzip if path ends in .gz."""
    cur = con.execute(sql)
    if path.suffix == ".gz":
        # fixed mtime and no file name, so that reruns give identical files
        raw = open(path, "wb")
        stream = gzip.GzipFile(filename="", fileobj=raw, mode="wb", mtime=0)
    else:
        raw = None
        stream = open(path, "wb")
    n = 0
    with io.TextIOWrapper(stream, encoding="utf-8", newline="") as f:
        writer = csv.writer(f, lineterminator="\n")
        writer.writerow([c[0] for c in cur.description])
        for row in cur:
            writer.writerow(row)
            n += 1
    if raw:
        raw.close()
    print(f"{path}: {n} rows")


units = con.execute("SELECT DISTINCT trait_unit FROM height_traits").fetchall()
assert units == [("m",)], f"Unexpected height unit: {units}"

export(TAXA, OUT / "czech_taxa.csv")
export(HEIGHTS, OUT / "czech_plant_heights.csv.gz")
export(REFERENCES, OUT / "references.csv")
con.close()
