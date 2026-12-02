--1.IMPORT DATA--

LOAD DATA OVERWRITE `seis-732-project-1.lihtc_2024_dataset.lihtc_raw_table`
(
  hud_id STRING,
  project STRING,
  proj_add STRING,
  proj_cty STRING,
  proj_st STRING,
  proj_zip STRING,
  state_id STRING,
  latitude STRING,
  longitude STRING,
  place1990 STRING,
  place2000 STRING,
  place2010 STRING,
  place2020 STRING,
  fips1990 STRING,
  fips2000 STRING,
  fips2010 STRING,
  fips2020 STRING,
  st2020 STRING,
  cnty2020 STRING,
  trct2020 STRING,
  scattered_site_cd STRING,
  resyndication_cd STRING,
  allocamt STRING,
  n_units STRING,
  li_units STRING,
  n_0br STRING,
  n_1br STRING,
  n_2br STRING,
  n_3br STRING,
  n_4br STRING,
  aff_period STRING,
  aff_yrs STRING,
  inc_ceil STRING,
  low_ceil STRING,
  ceilunit STRING,
  yr_pis STRING,
  yr_alloc STRING,
  non_prof STRING,
  basis STRING,
  bond STRING,
  mff_ra STRING,
  fmha_514 STRING,
  fmha_515 STRING,
  fmha_538 STRING,
  home STRING,
  home_amt STRING,
  tcap STRING,
  tcap_amt STRING,
  cdbg STRING,
  cdbg_amt STRING,
  htf STRING,
  htf_amt STRING,
  fha STRING,
  hopevi STRING,
  hpvi_amt STRING,
  tcep STRING,
  tcep_amt STRING,
  rad STRING,
  qozf STRING,
  qozf_amt STRING,
  rentassist STRING,
  trgt_pop STRING,
  trgt_fam STRING,
  trgt_eld STRING,
  trgt_dis STRING,
  trgt_hml STRING,
  trgt_oth STRING,
  trgt_spc STRING,
  type STRING,
  credit STRING,
  n_unitsr STRING,
  li_unitr STRING,
  metro STRING,
  dda STRING,
  qct STRING,
  nonprog STRING,
  nlm_reason STRING,
  nlm_spc STRING,
  datanote STRING,
  record_stat STRING
)
FROM FILES (
  format = 'CSV',
  uris = ['gs://seis-732-lihtc-project-bucket/LIHTCPUB.csv'],
  skip_leading_rows = 1,
  max_bad_records = 0
);

--2.CREATE CURATED STAGING TABLE: TYPE CAST FIELDS

CREATE OR REPLACE TABLE `seis-732-project-1.lihtc_2024_dataset.lihtc_curated_staging`
AS
SELECT
  -- Project Identification & Location
  TRIM(hud_id) AS hud_id,
  TRIM(project) AS project_name,
  TRIM(proj_add) AS street_address,
  TRIM(proj_cty) AS city,
  UPPER(TRIM(proj_st)) AS state_code,
  TRIM(proj_zip) AS zip_code,
  SAFE_CAST(latitude AS FLOAT64) AS latitude,
  SAFE_CAST(longitude AS FLOAT64) AS longitude,
  --  TRIM(fips2020) AS census_tract_2020,
  -- Unit Counts & Bedroom Mix
  SAFE_CAST(n_units AS INT64) AS total_units,
  SAFE_CAST(li_units AS INT64) AS low_income_units,
  SAFE_CAST(n_0br AS INT64) AS units_0br,
  SAFE_CAST(n_1br AS INT64) AS units_1br,
  SAFE_CAST(n_2br AS INT64) AS units_2br,
  SAFE_CAST(n_3br AS INT64) AS units_3br,
  SAFE_CAST(n_4br AS INT64) AS units_4br,

  -- Key Dates & Timeline
  SAFE_CAST(yr_pis AS INT64) AS year_placed_in_service,
  SAFE_CAST(yr_alloc AS INT64) AS year_allocated,
FROM
  `seis-732-project-1.lihtc_2024_dataset.lihtc_raw_table`
WHERE
  hud_id IS NOT NULL;



--3.CREATE CURATED TABLE: FILTER FIELDS

CREATE OR REPLACE TABLE `seis-732-project-1.lihtc_2024_dataset.lihtc_curated_table`
AS
SELECT
  * EXCEPT(year_allocated),
  -- Convert any out-of-range or sentinel year (e.g., 8888, 9999) to NULL
  CASE
    WHEN year_allocated BETWEEN 1986 AND 2026 THEN year_allocated
    ELSE NULL
  END AS year_allocated,

  -- Sequential version number (1 = first appearance, 2 = second, etc.)
  ROW_NUMBER()
    OVER (
      PARTITION BY UPPER(TRIM(project_name)), UPPER(TRIM(city)), state_code
      ORDER BY year_placed_in_service ASC NULLS LAST, hud_id ASC
    ) AS project_version,

  -- Total number of times this project name appears in the city & state
  COUNT(*)
    OVER (
      PARTITION BY UPPER(TRIM(project_name)), UPPER(TRIM(city)), state_code
    ) AS total_versions,

  -- Boolean flags for easy filtering downstream
  ROW_NUMBER()
    OVER (
      PARTITION BY UPPER(TRIM(project_name)), UPPER(TRIM(city)), state_code
      ORDER BY year_placed_in_service ASC NULLS LAST, hud_id ASC
    )
    = 1 AS is_first_appearance,
  ROW_NUMBER()
    OVER (
      PARTITION BY UPPER(TRIM(project_name)), UPPER(TRIM(city)), state_code
      ORDER BY year_placed_in_service DESC NULLS LAST, hud_id DESC
    )
    = 1 AS is_latest_appearance
FROM
  `seis-732-project-1.lihtc_2024_dataset.lihtc_curated_staging`
WHERE
  -- 1. Valid Project ID & exclude leaked CSV header rows
  hud_id IS NOT NULL
  AND UPPER(TRIM(hud_id)) != 'HUD_ID'

  -- 2. Valid Placed-in-Service Year (drops NULLs and 8888/9999 sentinel codes)
  AND year_placed_in_service BETWEEN 1987 AND 2026

  -- 3. Valid Unit Counts (must have at least 1 unit; low-income units cannot exceed total)
  AND total_units > 0
  AND low_income_units >= 0
  AND low_income_units <= total_units;

--4.CHECK CURATED TABLE ROW COUNTS
SELECT
  (SELECT COUNT(*) FROM `seis-732-project-1.lihtc_2024_dataset.lihtc_raw_table`)
    AS raw_rows,
  COUNT(*) AS curated_rows,
  COUNT(DISTINCT hud_id) AS unique_hud_ids,
  COUNT(DISTINCT CONCAT(UPPER(TRIM(project_name)), '|', state_code))
    AS unique_state_projects
FROM
  `seis-732-project-1.lihtc_2024_dataset.lihtc_curated_table`;

--5.CREATE FACT TABLE
CREATE OR REPLACE TABLE `seis-732-project-1.lihtc_2024_dataset.fact_lihtc`
AS
SELECT *
FROM
  `seis-732-project-1.lihtc_2024_dataset.lihtc_curated_table`
WHERE
  is_first_appearance = TRUE;

--6.CHECK FACT TABLE GRAIN

SELECT
  hud_id,
  COUNT(*) AS duplicate_count
FROM
  `seis-732-project-1.lihtc_2024_dataset.fact_lihtc`
GROUP BY
  hud_id
HAVING
  COUNT(*) > 1
ORDER BY
  duplicate_count DESC;

--7.CHECK AUDIENCE MEANING FIELD

SELECT
  year_allocated,
  year_placed_in_service,
  COUNT(*) AS row_count
FROM
  `seis-732-project-1.lihtc_2024_dataset.fact_lihtc`
WHERE
  (year_allocated IS NOT NULL AND year_allocated NOT BETWEEN 1986 AND 2026)
  OR (
    year_placed_in_service IS NOT NULL
    AND year_placed_in_service NOT BETWEEN 1986 AND 2026)
GROUP BY
  1, 2
ORDER BY
  row_count DESC;

    -- VERIFY ROW COUNTS IN RAW 

SELECT
  COUNT(*) AS total_raw_rows,
  COUNTIF(hud_id IS NULL OR UPPER(TRIM(hud_id)) = 'HUD_ID') AS invalid_hud_id,
  COUNTIF(
    SAFE_CAST(yr_pis AS INT64) IS NULL
    OR SAFE_CAST(yr_pis AS INT64) NOT BETWEEN 1987 AND 2026
  ) AS invalid_or_unplaced_pis_year,
  COUNTIF(
    SAFE_CAST(yr_alloc AS INT64) IS NULL
    OR SAFE_CAST(yr_alloc AS INT64) NOT BETWEEN 1987 AND 2026
  ) AS invalid_yr_alloc,
  COUNTIF(
    SAFE_CAST(n_units AS INT64) IS NULL
    OR SAFE_CAST(n_units AS INT64) <= 0
    OR SAFE_CAST(li_units AS INT64) IS NULL
    OR SAFE_CAST(li_units AS INT64) < 0
    OR SAFE_CAST(li_units AS INT64) > SAFE_CAST(n_units AS INT64)
  ) AS invalid_unit_counts
FROM
  `seis-732-project-1.lihtc_2024_dataset.lihtc_raw_table`;

--TOTAL ROW COUNTS
SELECT 'lihtc_raw_table' AS table_name, COUNT(*) AS row_count
FROM `seis-732-project-1.lihtc_2024_dataset.lihtc_raw_table`
UNION ALL
SELECT 'lihtc_curated_staging', COUNT(*)
FROM `seis-732-project-1.lihtc_2024_dataset.lihtc_curated_staging`
UNION ALL
SELECT 'lihtc_curated_table', COUNT(*)
FROM `seis-732-project-1.lihtc_2024_dataset.lihtc_curated_table`
UNION ALL
SELECT 'fact_lihtc', COUNT(*)
FROM `seis-732-project-1.lihtc_2024_dataset.fact_lihtc`;

--VERSIONING COUNTS (INVESTIGATING MAX)

SELECT
  COUNT(*) AS total_curated_rows,
  COUNT(DISTINCT hud_id) AS distinct_hud_ids,
  COUNTIF(project_version = 1) AS first_appearance_rows,
  COUNTIF(project_version > 1) AS subsequent_version_rows,
  COUNT(
    DISTINCT
      IF(
        total_versions > 1,
        CONCAT(
          UPPER(TRIM(project_name)), '|', UPPER(TRIM(city)), '|', state_code),
        NULL)) AS projects_with_multiple_versions
FROM
  `seis-732-project-1.lihtc_2024_dataset.lihtc_curated_table`;

SELECT
  MAX(total_versions) AS max_versions
FROM
  `seis-732-project-1.lihtc_2024_dataset.lihtc_curated_table`;

SELECT
  hud_id,
  project_name,
  street_address,
  city,
  state_code,
  zip_code,
  year_allocated,
  year_placed_in_service,
  total_units,
  low_income_units,
  project_version,
  total_versions
    street_address
FROM
  `seis-732-project-1.lihtc_2024_dataset.lihtc_curated_table`
WHERE
  total_versions = (
    SELECT MAX(total_versions)
    FROM `seis-732-project-1.lihtc_2024_dataset.lihtc_curated_table`
  )
ORDER BY
  project_version ASC;