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

Planned Measure trace from P1: In P1, we discussed the need for versioning to identify repeated projects with distinct HUD_IDs. We addressed this issue with versioning in the field `project_version`. This effectively grouped together projects with the same name, state and city into one project. One check that was used was analyzing the project with the most versions. The max number of versions was 37. This number should be alarming because the data spans 39 years thus it is unlikely a project was provided a tax credit 37 seperate times. The project name is "MORGAN'S MILL SUBDIVISION" and has 37 distinct HUD_IDs within the same year with slightly different street addresses: `3002 MORGANS MILL CT`, `3004 MORGANS MILL CT` ect. In context, it is likely that this single project development was made up of 37 subdivisions. This behavior matches the intended grain because the table treats the 37 rows as a single project despite occuring in the same year.