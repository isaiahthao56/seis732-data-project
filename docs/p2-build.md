**1. Establish the input and run ingestion**

The main analytical focus of this work is to identify patterns in the development in low-income housing projects over time. In this document, we will step though the process on importing and curating the raw data. The final result will be reproducable data ingestion steps and a curated table with sucessful acceptance checks.

The source of the Low-Income Housing Tax Credit dataset is a downloadable csv from the US Housing and Urban Development website. This website provides a portal to search and filter for specific fields. This project uses the complete LIHTC dataset CSV with updated to 2024. 

[LITCH Database Access](https://www.huduser.gov/lihtc/ "Dataset Portal Downloads")

An alternative data source is the big query LIHTC public dataset. This is a subset that contains rows up to 2017. This dataset can be queried from big query without any downloads. 

[Big Query Access](https://console.cloud.google.com/marketplace/product/housing-urban-development/lihtc-program?): `bigquery-public-data.sdoh_hud_housing.2017_lihtc_database_hud`

For this project the CSV file was uploaded into a bucket in Google Cloud. From there, Big Query is able to reference the CSV using it's URI. One signficant decision was to load the data with an all STRING data type schema. This avoids errors when Big Query auto-detect incorrectly parses data. One example is the `st2020` column that contains integers for the majority of rows except for "*" which is a placeholder equivalent to NULL. The columns that will be included will be type caseted druing this stage. This query uses OVERWRITE to replace all rows in the table with the CSV file. 

**Load Job**
Job ID and status: `seis-732-project-1:US.script_job_65be106b890b7b62464317404793110c_0`

Execution project and job location: `seis-732-project-1 US`

CSV source address and destination table: Google Cloud storage uris = `['gs://seis-732-lihtc-project-bucket/LIHTCPUB.csv']`

Target table: `seis-732-project-1.lihtc_2024_dataset.lihtc_raw_table`

Total number of rows in raw: `55,345` and `90` columns.

**2. Build Curated at the intended grain**

The first step in transforming the raw into curated table is type casting the necessary fields. Two examples are: `n_units` as `total_units` (INT64) and `yr_pis` to `year_placed_in_service` (INT64). The second step is to filter for valid and reasonable values. Key columns include `years_placed_in_service`, `state_code` and number of units. The curated table will only include years from 1987 to 2026. This excludes placeholder values such as 0 or 9999. Projects with less than 1 low-income unit will also be excluded. The final step in the curated is to implement history thorugh versioning. The field `is_first_appearance` and `project_version` will be added to the table to identify if distinct `HUD_IDs` actually represent repeated `project_names`. The SQL uses `PARTITION` to group rows with the same project name, state and city then gives them a rank based on `year_placed_in_service`. 

The current proposed fact table only contains rows of the first appearance of a project. In the table below, the number of rows slightly decreases in each stage.

| Table Name | Row Count |
| :--- | ---: |
| `lihtc_raw_table` | 55,345 |
| `lihtc_curated_table` | 51,168 |
| `fact_lihtc` | 49,877 |

The table below details rows with multiple versions. There are 1,291 rows that are subsequent versions (1,2, ect). There are a total of 504 distinct projects that have multiple versions. 

| Metric | Count |
| :--- | ---: |
| Total Curated Rows | 51,168 |
| Distinct HUD IDs | 51,168 |
| First Appearance Rows (`project_version = 1`) | 49,877 |
| Subsequent Version Rows (`project_version > 1`) | 1,291 |
| Projects with Multiple Versions | 504 |

The final curated table grain: One row represents the first appearance of a low-income project. The current curated table matches the grain because it only includes the first appearance of projects. In addition, it has been filtered to include rows that match the data time frame and have low-income units. 

Planned Measure trace from P1: In P1, we discussed the need for versioning to identify repeated projects with distinct HUD_IDs. We addressed this issue with versioning in the field `project_version`. This effectively grouped together projects with the same name, state and city into one project. One check that was used was analyzing the project with the most versions. The max number of versions was 37. This number should be alarming because the data spans 39 years thus it is unlikely a project was provided a tax credit 37 seperate times. The project name is "MORGAN'S MILL SUBDIVISION" and has 37 distinct HUD_IDs within the same year with slightly different street addresses: `3002 MORGANS MILL CT`, `3004 MORGANS MILL CT` ect. In context, it is likely that this single project development was made up of 37 subdivisions. This behavior matches the intended grain rules because the table treats the 37 rows as a single project despite occuring in the same year.

**3. Run and interpret two acceptance checks**


| Risk and affected result | Check code | Expected result and why | Observed result | Interpretation or action |
| :--- | :--- | :--- | :--- | :--- |
| **Grain & Version Grouping:** Duplicated `hud_id` values or distinct properties unintentionally grouped into versions of a single project in `fact_lihtc` | [6. CHECK FACT TABLE GRAIN](../sql/02_ingest.sql) | Each normalized `(project_name, city, state_code)` partition uniquely represents one distinct project with a single `hud_id`, preventing unintended fan-out or cross-city collisions | **0 rows** returned with duplicate `hud_id` values or colliding `(project_name, city, state_code)` partitions | The normalized combination of `project_name`, `city`, and `state_code` reliably defines the curated project grain without duplicate keys or cross-state collisions |
| **Sentinel Years & Audience Meaning:** Out-of-range or sentinel years (`8888`, `9999`) in `year_placed_in_service` and `year_allocated` create invalid years that cannot be aggregated | [7. CHECK AUDIENCE MEANING FIELD](../sql/02_ingest.sql) | Unplaced/invalid `yr_pis` records outside `1987–2026` are excluded, while out-of-range `yr_alloc` values (e.g., `9999`) are converted to `NULL` so valid housing units are preserved | **2,766 rows** with out of range `yr_pis` were excluded; **2,709** out-of-range `yr_alloc` values were transformed to `NULL`  | `fact_lihtc` reflects only valid placed-in-service properties (`1987–2026`), and `NULL` `year_allocated` values preserve physical unit counts without skewing aggregations or joins |

**4. Make the run reproducible and record the next step**

| SQL Code Stage: [SQL LINK](../sql/02_ingest.sql) | Description | Required tables/files |
| :--- | :--- | :--- |
| 1. IMPORT DATA | Load csv file into BigQuery using string schema | `'gs://seis-732-lihtc-project-bucket/LIHTCPUB.csv'` |
| 2. CREATE CURATED STAGING TABLE: TYPE CAST FIELDS | Create intermediate table to type cast important fields | `lihtc_raw_table` |
| 3. CREATE CURATED TABLE: FILTER FIELDS | Filter fields to business needs in addition to preserving history| `lihtc_curated_staging` |
| 4. CHECK CURATED TABLE ROW COUNTS | Observe row counts | `lihtc_curated_table` |
| 5. CREATE FACT TABLE | Match table to business grain in fact-dim model | `lihtc_curated_table` |
| 6. CHECK FACT TABLE GRAIN | Ensure no duplicates and uniqueness of rows | `fact_lihtc` |
| 7. CHECK AUDIENCE MEANING FIELD | Check that fields match the audience needs (valid values for aggregation) | `fact_lihtc` |

*Limitations:* One of the largest limitation of this stage is preserving which rows from the raw table are excluded. There are three rules that exclude an observation: invalid  HUD_ID, invalid yr_pis and no low-income units. The current build does not record which rows are "curated_ready". Future implementations could improve upon this process and record which and why rows are excluded.

*P3 - Next Steps:* The next step is to create a serving product that is built on the P2 tables. There are many fields that are interesting, `low_income_units` will likely be used as the main focus. An analysis can be conducted to answer how units have changed over time to meet demand and in response to critical events.

*AI Assistance:* AI was used to aid in writing more complex SQL code such as preserving history/versioning. In addition, AI was used to provide quick context behind abnormalities in the data. This includes information on "sentinal years" (9999) that occured in the data. 