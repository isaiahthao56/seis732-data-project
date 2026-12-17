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

-- 2.Create curated staging table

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
  
  -- Allocation amount
  SAFE_CAST(allocamt AS INT64) AS allocation_amount,

FROM
  `seis-732-project-1.lihtc_2024_dataset.lihtc_raw_table`;

-- Create complete curated table ---
CREATE OR REPLACE TABLE `seis-732-project-1.lihtc_2024_dataset.lihtc_curated_table`
AS
WITH normalized AS (
  SELECT
    *,
    REGEXP_REPLACE(
      REGEXP_REPLACE(UPPER(TRIM(city)), r'^ST\.?\s+', 'SAINT '),
      r'^STPAUL$',
      'SAINT PAUL'
    ) AS norm_city,
    UPPER(TRIM(project_name)) AS norm_project_name
  FROM
    `seis-732-project-1.lihtc_2024_dataset.lihtc_curated_staging`
)
SELECT
  -- Project Identification & Location
  hud_id,
  project_name,
  street_address,
  norm_city AS city,
  state_code,
  zip_code,
  latitude,
  longitude,

  -- Unit Counts & Bedroom Mix (summed across repeated project rows)
  SUM(COALESCE(total_units, 0)) OVER (
    PARTITION BY norm_project_name, norm_city, state_code, year_placed_in_service 
  ) AS total_units,
  SUM(COALESCE(low_income_units, 0)) OVER (
    PARTITION BY norm_project_name, norm_city, state_code, year_placed_in_service 
  ) AS low_income_units,
  SUM(COALESCE(units_0br, 0)) OVER (
    PARTITION BY norm_project_name, norm_city, state_code, year_placed_in_service 
  ) AS units_0br,
  SUM(COALESCE(units_1br, 0)) OVER (
    PARTITION BY norm_project_name, norm_city, state_code, year_placed_in_service 
  ) AS units_1br,
  SUM(COALESCE(units_2br, 0)) OVER (
    PARTITION BY norm_project_name, norm_city, state_code, year_placed_in_service 
  ) AS units_2br,
  SUM(COALESCE(units_3br, 0)) OVER (
    PARTITION BY norm_project_name, norm_city, state_code, year_placed_in_service 
  ) AS units_3br,
  SUM(COALESCE(units_4br, 0)) OVER (
    PARTITION BY norm_project_name, norm_city, state_code, year_placed_in_service 
  ) AS units_4br,
      SUM(allocation_amount) OVER (
  PARTITION BY norm_project_name, norm_city, state_code, year_placed_in_service
  ) AS allocation_amount,

  -- Metro & Timeline
  year_placed_in_service,
  year_allocated,

  -- Flag: TRUE if hud_id is present and unique, FALSE if NULL or repeated
  CASE
    WHEN hud_id IS NOT NULL
         AND TRIM(hud_id) != ''
         AND COUNT(*) OVER (PARTITION BY UPPER(TRIM(hud_id))) = 1 THEN TRUE
    ELSE FALSE
  END AS flag_valid_hud_id,

  -- Flag: TRUE if year_allocated is within valid LIHTC range (or NULL), FALSE if out of range
  CASE
    WHEN year_placed_in_service IS NULL
         OR (year_placed_in_service BETWEEN 1986 AND 2026) THEN TRUE
    ELSE FALSE
  END AS flag_valid_year_placed_in_service,

  -- Flag: TRUE if summed low_income_units does not exceed summed total_units
  CASE
    WHEN SUM(COALESCE(low_income_units, 0)) OVER (PARTITION BY norm_project_name, norm_city, state_code)
         <= SUM(COALESCE(total_units, 0)) OVER (PARTITION BY norm_project_name, norm_city, state_code) THEN TRUE
    ELSE FALSE
  END AS flag_valid_li_units,

  -- Distinguish Twin Cities from rest of cities
  CASE
    WHEN norm_city = 'MINNEAPOLIS'
      OR REGEXP_CONTAINS(norm_city, r'^((WEST|EAST)\s+)?S(T\.?|AINT)\s*PAUL$')
      THEN 'Twin Cities'
    ELSE 'Outside Twin Cities'
  END AS is_twin_cities,

  -- Sequential version number (1 = first appearance, 2 = second, etc.)
  ROW_NUMBER() OVER (
    PARTITION BY norm_project_name, norm_city, state_code
    ORDER BY year_placed_in_service ASC NULLS LAST, hud_id ASC
  ) AS project_version,

  -- Total number of times this project name appears in the city & state
  COUNT(*) OVER (
    PARTITION BY norm_project_name, norm_city, state_code
  ) AS total_versions,

  -- Boolean flags for easy filtering downstream
  ROW_NUMBER() OVER (
    PARTITION BY norm_project_name, norm_city, state_code
    ORDER BY year_placed_in_service ASC NULLS LAST, hud_id ASC
  ) = 1 AS is_first_appearance,

  ROW_NUMBER() OVER (
    PARTITION BY norm_project_name, norm_city, state_code
    ORDER BY year_placed_in_service DESC NULLS LAST, hud_id DESC
  ) = 1 AS is_latest_appearance
FROM
  normalized;

  
-- Querying Curated Table ---
SELECT
  (SELECT COUNT(*) FROM `seis-732-project-1.lihtc_2024_dataset.lihtc_raw_table`)
    AS raw_rows,
  COUNT(*) AS curated_rows,
  COUNT(DISTINCT hud_id) AS unique_hud_ids,
  COUNT(DISTINCT CONCAT(UPPER(TRIM(project_name)), '|', state_code))
    AS unique_state_projects
FROM
  `seis-732-project-1.lihtc_2024_dataset.lihtc_curated_table`;

SELECT
  hud_id,
  project_name,
  city,
  state_code,
  year_placed_in_service,
  total_units,
  project_version,
  total_versions,
  is_first_appearance,
  is_latest_appearance,
  allocation_amount
FROM
  `seis-732-project-1.lihtc_2024_dataset.lihtc_curated_table`
WHERE
  total_versions > 1
ORDER BY
  UPPER(TRIM(project_name)),
  project_version
LIMIT 25;

-- 3.Creating fact table

CREATE OR REPLACE TABLE `seis-732-project-1.lihtc_2024_dataset.fact_lihtc`
AS
SELECT *
FROM
  `seis-732-project-1.lihtc_2024_dataset.lihtc_curated_table`
WHERE
  is_first_appearance = TRUE
  AND state_code = 'MN'
  AND flag_valid_li_units = TRUE
  AND flag_valid_hud_id = TRUE
  AND flag_valid_year_placed_in_service = TRUE;


-- Row counts

SELECT
  COUNT(*) AS total_fact_rows,
  COUNT(
    DISTINCT
      CONCAT(
        UPPER(TRIM(project_name)), '|', UPPER(TRIM(city)), '|', state_code))
    AS unique_city_state_projects,
  COUNT(DISTINCT hud_id) AS unique_hud_ids
FROM
  `seis-732-project-1.lihtc_2024_dataset.fact_lihtc`;

---- total row counts for each table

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

-- Counts of rows that were filtered out 

SELECT COUNT(*)
FROM `seis-732-project-1.lihtc_2024_dataset.lihtc_raw_table`
WHERE proj_st = "MN";

SELECT
  COUNT(*) AS total_mn_curated_rows,
  COUNTIF(is_first_appearance) AS mn_first_appearance,
  COUNTIF(NOT flag_valid_hud_id) AS failed_hud_id,
  COUNTIF(NOT flag_valid_year_placed_in_service) AS failed_year_placed_in_service,
  COUNTIF(NOT flag_valid_li_units) AS failed_li_units,
  COUNTIF(
    is_first_appearance
    AND flag_valid_hud_id
    AND flag_valid_year_placed_in_service
    AND flag_valid_li_units
  ) AS final_fact_rows
FROM `seis-732-project-1.lihtc_2024_dataset.lihtc_curated_table`
WHERE state_code = 'MN';

-- distinct vs versions of projects
SELECT *
FROM `seis-732-project-1.lihtc_2024_dataset.lihtc_curated_table`
WHERE NOT is_first_appearance
  -- Optional: filter to Minnesota only
  -- AND state_code = 'MN'
ORDER BY
  UPPER(TRIM(project_name)),
  city,
  project_version ASC;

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

-- max versions -- In this example, we find a project that has 37 versions, 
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

-- Viewing the project in raw layer; each row has one unit

SELECT project, proj_st, proj_cty, yr_pis, n_units, li_units
FROM `seis-732-project-1.lihtc_2024_dataset.lihtc_raw_table`
WHERE project = "MORGAN'S MILL SUBDIVISION"
ORDER BY yr_pis;

-- Summing the total counts of low-income units, we find the true totals for the projects by the year

SELECT project, proj_st, proj_cty, yr_pis, SUM(SAFE_CAST(n_units AS INT64)), SUM(SAFE_CAST(li_units AS INT64)) 
FROM `seis-732-project-1.lihtc_2024_dataset.lihtc_raw_table`
WHERE project = "MORGAN'S MILL SUBDIVISION"
GROUP BY project, proj_st, proj_cty, yr_pis
ORDER BY yr_pis;

-- acceptance checks 

SELECT *
FROM `seis-732-project-1.lihtc_2024_dataset.lihtc_curated_table`
WHERE flag_valid_year_placed_in_service IS FALSE
  AND state_code = "MN";

SELECT *
FROM `seis-732-project-1.lihtc_2024_dataset.lihtc_curated_table`
WHERE is_first_appearance IS FALSE
  AND state_code = "MN";

SELECT *
FROM `seis-732-project-1.lihtc_2024_dataset.lihtc_raw_table`
WHERE project = "VISTA VIEW TOWNHOMES";

SELECT *
FROM `seis-732-project-1.lihtc_2024_dataset.lihtc_curated_table`
WHERE flag_valid_li_units IS FALSE
  AND state_code = "MN";

