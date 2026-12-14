-- Part 1: Seving Tables 
--  a. Percent growth in cities in MN
WITH city_metrics AS (
  SELECT
    city,
    COUNT(hud_id) AS total_projects,
    SUM(low_income_units) AS all_time_li_units,
    -- Historic baseline: everything placed in service prior to 2020
    SUM(CASE WHEN year_placed_in_service < 2020 THEN low_income_units ELSE 0 END) AS historic_units_pre_2020,
    -- Post-covid, recent 5-year 
    SUM(CASE WHEN year_placed_in_service >= 2020 THEN low_income_units ELSE 0 END) AS recent_units_post_2020
  FROM `seis-732-project-1.lihtc_2024_dataset.fact_lihtc`
  WHERE city IS NOT NULL
    AND year_placed_in_service IS NOT NULL
  GROUP BY 1
)
SELECT
  city,
  total_projects,
  historic_units_pre_2020,
  recent_units_post_2020,
  all_time_li_units,
  -- Percentage expansion over the city's entire pre-2020
  ROUND(SAFE_DIVIDE(recent_units_post_2020, historic_units_pre_2020) * 100, 1) AS pct_growth_post_pre,
  -- Portion of the city's all-time LIHTC units built post-2020
  ROUND(SAFE_DIVIDE(recent_units_post_2020, all_time_li_units) * 100, 1) AS portion_recent_growth 
FROM city_metrics
WHERE all_time_li_units > 0
ORDER BY recent_units_post_2020 DESC
LIMIT 20;

--  b. Percent growth of low-income units by 5 year periods of Twin Cities VS Outside Twin Cities areas.
CREATE OR REPLACE TABLE `seis-732-project-1.lihtc_2024_dataset.tc_pct_growth` AS
WITH era_stats AS (
  SELECT
    area_type,
    CONCAT(
      CAST(FLOOR(year_placed_in_service / 5) * 5 AS STRING),
      '–',
      CAST(FLOOR(year_placed_in_service / 5) * 5 + 4 AS STRING)
    ) AS five_year_period,
    COUNT(DISTINCT year_placed_in_service) AS years_in_period,
    SUM(low_income_units) AS total_units,
    ROUND(
      SAFE_DIVIDE(
        SUM(low_income_units),
        COUNT(DISTINCT year_placed_in_service)
      ),
      1
    ) AS avg_units_per_year
  FROM `seis-732-project-1.lihtc_2024_dataset.fact_lihtc`
  GROUP BY area_type, five_year_period
)
SELECT
  area_type,
  five_year_period,
  years_in_period,
  total_units,
  avg_units_per_year,
  ROUND(
    SAFE_DIVIDE(
      avg_units_per_year - LAG(avg_units_per_year) OVER (PARTITION BY area_type ORDER BY five_year_period),
      LAG(avg_units_per_year) OVER (PARTITION BY area_type ORDER BY five_year_period)
    ) * 100,
    1
  ) AS pct_growth_avg_annual
FROM era_stats
ORDER BY area_type, five_year_period;

| Row | table_name | original_li_units | copy_li_units | difference |
| :--- | :--- | :--- | :--- | :--- |
| 1 | lihtc_raw_table | 3,404,162 | 3,404,212 | +50 |
| 2 | lihtc_curated_staging | 3,404,162 | 3,404,212 | +50 |
| 3 | lihtc_curated_table (deduped) | 3,385,442 | 3,385,492 | +50 |
| 4 | fact_lihtc (MN) | 65,263 | 65,313 | +50 |
| 5 | tc_pct_growth (Twin Cities 2020–2024) | 0.7% | 1.5% | +0.8% |
-- Part 2: Checking one value
--  a. Calculating pct growth for Twin cities 2020-2024 by hand. Actual value of 0.7 in serving table.

SELECT SUM(low_income_units)
FROM `seis-732-project-1.lihtc_2024_dataset.fact_lihtc` 
WHERE area_type = "Twin Cities"
  AND year_placed_in_service BETWEEN 2015 AND 2019
GROUP BY area_type;

SELECT SUM(low_income_units)
FROM `seis-732-project-1.lihtc_2024_dataset.fact_lihtc` 
WHERE area_type = "Twin Cities"
  AND year_placed_in_service BETWEEN 2020 AND 2024
GROUP BY area_type;

-- Result: (6031 - 5992)/5992 = 0.0065 rounded to a percent of 0.7 validates the table

--  b. Extending a rule from curated to serving: Number of rows that were excluded because they're not the first appearance by area_type.
-- part 2. Recalculate growth 
SELECT
  state_code,
  COUNT(*) AS total_rows,
  COUNTIF(NOT is_first_appearance) AS subsequent_version_rows,
  COUNTIF(NOT flag_valid_hud_id) AS failed_hud_id_rows,
  COUNTIF(NOT flag_valid_li_units) AS failed_li_units_rows,
  COUNTIF(NOT flag_valid_year_placed_in_service) AS failed_year_rows
FROM `seis-732-project-1.lihtc_2024_dataset.lihtc_curated_table`
GROUP BY state_code
ORDER BY subsequent_version_rows DESC
LIMIT 10;

-- Part 3: Tracing an update
-- Total row counts before re-run:

SELECT 'lihtc_raw_table' AS table_name, COUNT(*) AS row_count FROM `seis-732-project-1.lihtc_2024_dataset.lihtc_raw_table`
UNION ALL
SELECT 'lihtc_curated_staging' AS table_name, COUNT(*) AS row_count FROM `seis-732-project-1.lihtc_2024_dataset.lihtc_curated_staging`
UNION ALL
SELECT 'lihtc_curated_table' AS table_name, COUNT(*) AS row_count FROM `seis-732-project-1.lihtc_2024_dataset.lihtc_curated_table`
UNION ALL
SELECT 'fact_lihtc' AS table_name, COUNT(*) AS row_count FROM `seis-732-project-1.lihtc_2024_dataset.fact_lihtc`
UNION ALL
SELECT 'tc_pct_growth' AS table_name, COUNT(*) AS row_count FROM `seis-732-project-1.lihtc_2024_dataset.tc_pct_growth`
WHERE is_twin_cities = "Twin Cities" AND five_year_period = "2020–2024";


select * from `seis-732-project-1.lihtc_2024_dataset.lihtc_raw_table`
where proj_cty = "SAINT PAUL"
  AND yr_pis = "2021";

-- select HUD ID MNB20210001: "FROGTOWN CROSSROADS" li_units = 40 (before)


-- 1. Create copy table

CREATE OR REPLACE TABLE `seis-732-project-1.lihtc_2024_dataset.lihtc_raw_table_copy` AS
SELECT *
FROM `seis-732-project-1.lihtc_2024_dataset.lihtc_raw_table`;

-- 2. Update row

UPDATE `seis-732-project-1.lihtc_2024_dataset.lihtc_raw_table_copy`
SET li_units = "90", n_units = "90"
WHERE hud_id = 'MNB20210001';

-- 3. create curated table on copy

CREATE OR REPLACE TABLE `seis-732-project-1.lihtc_2024_dataset.lihtc_curated_staging_copy`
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
  `seis-732-project-1.lihtc_2024_dataset.lihtc_raw_table_copy`;

-- 4. Create curated table ---
CREATE OR REPLACE TABLE `seis-732-project-1.lihtc_2024_dataset.lihtc_curated_table_copy`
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
    `seis-732-project-1.lihtc_2024_dataset.lihtc_curated_staging_copy`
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

--5. Create Fact table

CREATE OR REPLACE TABLE `seis-732-project-1.lihtc_2024_dataset.fact_lihtc_copy`
AS
SELECT *
FROM
  `seis-732-project-1.lihtc_2024_dataset.lihtc_curated_table_copy`
WHERE
  is_first_appearance = TRUE
  AND state_code = 'MN'
  AND flag_valid_li_units = TRUE
  AND flag_valid_hud_id = TRUE
  AND flag_valid_year_placed_in_service = TRUE;

-- 6. create serving table:
CREATE OR REPLACE TABLE `seis-732-project-1.lihtc_2024_dataset.tc_pct_growth_copy` AS
WITH era_stats AS (
  SELECT
    is_twin_cities,
    CONCAT(
      CAST(FLOOR(year_placed_in_service / 5) * 5 AS STRING),
      '–',
      CAST(FLOOR(year_placed_in_service / 5) * 5 + 4 AS STRING)
    ) AS five_year_period,
    COUNT(DISTINCT year_placed_in_service) AS years_in_period,
    SUM(low_income_units) AS total_units,
    ROUND(
      SAFE_DIVIDE(
        SUM(low_income_units),
        COUNT(DISTINCT year_placed_in_service)
      ),
      1
    ) AS avg_units_per_year
  FROM `seis-732-project-1.lihtc_2024_dataset.fact_lihtc_copy`
  GROUP BY is_twin_cities, five_year_period
)
SELECT
  is_twin_cities,
  five_year_period,
  years_in_period,
  total_units,
  avg_units_per_year,
  ROUND(
    SAFE_DIVIDE(
      avg_units_per_year - LAG(avg_units_per_year) OVER (PARTITION BY is_twin_cities ORDER BY five_year_period),
      LAG(avg_units_per_year) OVER (PARTITION BY is_twin_cities ORDER BY five_year_period)
    ) * 100,
    1
  ) AS pct_growth_avg_annual
FROM era_stats
ORDER BY is_twin_cities, five_year_period;


--7. Check unit counts across all pipeline layers (before vs. after +50 test)


SELECT * FROM `seis-732-project-1.lihtc_2024_dataset.tc_pct_growth_copy`;

SELECT * FROM `seis-732-project-1.lihtc_2024_dataset.tc_pct_growth`;

SELECT
  'lihtc_raw_table' AS table_name,
  (SELECT SUM(SAFE_CAST(li_units AS INT64)) FROM `seis-732-project-1.lihtc_2024_dataset.lihtc_raw_table`) AS original_li_units,
  (SELECT SUM(SAFE_CAST(li_units AS INT64)) FROM `seis-732-project-1.lihtc_2024_dataset.lihtc_raw_table_copy`) AS copy_li_units
UNION ALL
SELECT
  'lihtc_curated_staging' AS table_name,
  (SELECT SUM(low_income_units) FROM `seis-732-project-1.lihtc_2024_dataset.lihtc_curated_staging`),
  (SELECT SUM(low_income_units) FROM `seis-732-project-1.lihtc_2024_dataset.lihtc_curated_staging_copy`)
UNION ALL
SELECT
  'lihtc_curated_table (deduped)' AS table_name,
  (SELECT SUM(low_income_units) FROM `seis-732-project-1.lihtc_2024_dataset.lihtc_curated_table` WHERE is_first_appearance = TRUE),
  (SELECT SUM(low_income_units) FROM `seis-732-project-1.lihtc_2024_dataset.lihtc_curated_table_copy` WHERE is_first_appearance = TRUE)
UNION ALL
SELECT
  'fact_lihtc (MN)' AS table_name,
  (SELECT SUM(low_income_units) FROM `seis-732-project-1.lihtc_2024_dataset.fact_lihtc`),
  (SELECT SUM(low_income_units) FROM `seis-732-project-1.lihtc_2024_dataset.fact_lihtc_copy`);

SELECT
  'tc_pct_growth (Twin Cities 2020-2024 units)' AS table_name,
  (SELECT pct_growth_avg_annual FROM `seis-732-project-1.lihtc_2024_dataset.tc_pct_growth` WHERE is_twin_cities = 'Twin Cities' AND five_year_period = '2020–2024'),
  (SELECT pct_growth_avg_annual FROM `seis-732-project-1.lihtc_2024_dataset.tc_pct_growth_copy` WHERE is_twin_cities = 'Twin Cities' AND five_year_period = '2020–2024');
