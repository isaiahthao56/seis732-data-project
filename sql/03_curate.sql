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

SELECT
  area_type AS Area_Type,
  COUNT(*) AS Total_Projects,
  COUNTIF(NOT is_first_appearance) AS NOT_first_Appearance,
  ROUND(
    SAFE_DIVIDE(COUNTIF(NOT is_first_appearance), COUNT(*)) * 100,
    2
  ) AS pct_not_first_appearance
FROM `seis-732-project-1.lihtc_2024_dataset.lihtc_curated_table`
GROUP BY area_type;

-- Part 3: Tracing an update
--  a. Selecting a noticable and signficant row to update

select * from `seis-732-project-1.lihtc_2024_dataset.lihtc_raw_table`
where proj_cty = "SAINT PAUL"
  AND yr_pis = "2021";

-- Selected row HUD ID: MNB20210001 - "FROGTOWN CROSSROADS" li_units = 40 (before)

-- Counts of low-income units in each pipeline layer - Run before and after update to observe changes
SELECT 'lihtc_raw_table' AS table_name, SUM(SAFE_CAST(li_units AS INT64)) AS total_li_units
FROM `seis-732-project-1.lihtc_2024_dataset.lihtc_raw_table`
UNION ALL
SELECT 'lihtc_curated_staging' AS table_name, SUM(low_income_units) AS total_li_units
FROM `seis-732-project-1.lihtc_2024_dataset.lihtc_curated_staging`
UNION ALL
SELECT 'lihtc_curated_table' AS table_name, SUM(low_income_units) AS total_li_units
FROM `seis-732-project-1.lihtc_2024_dataset.lihtc_curated_table`
UNION ALL
SELECT 'fact_lihtc' AS table_name, SUM(low_income_units) AS total_li_units
FROM `seis-732-project-1.lihtc_2024_dataset.fact_lihtc`
UNION ALL
SELECT 'tc_pct_growth' AS table_name, pct_growth_avg_annual
FROM `seis-732-project-1.lihtc_2024_dataset.tc_pct_growth`
WHERE area_type = "Twin Cities" AND five_year_period = "2020–2024";

--update old

UPDATE `seis-732-project-1.lihtc_2024_dataset.lihtc_raw_table`
SET li_units = "40", n_units = "40"
WHERE hud_id = 'MNB20210001';

--update new

UPDATE `seis-732-project-1.lihtc_2024_dataset.lihtc_raw_table`
SET li_units = "90", n_units = "90"
WHERE hud_id = 'MNB20210001';