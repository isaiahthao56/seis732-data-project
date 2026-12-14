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

The first step in transforming the raw into curated table is type casting the necessary fields. Two examples are: `n_units` as `total_units` (INT64) and `yr_pis` to `year_placed_in_service` (INT64). This step creates an intermediate table `curated_staging`.The second step in this build is to identify invalid values using flag columns. The flag columns will mark which rows fail which validity rule. There are three data quality rules for the serving table:

1. `flag_ valid_hud_id`: Not Null or repeated
2. `flag_valid_year_placed_in_service`: Date must be in range from 1986 to 2026. (This also excludes placeholder values such as 9999)
3. `flag_valid_li_units`: The number of low-income units must be less than or equal to total number of units.

In addition to these rules, versioning will be added to identify if a row is actually a new project. In the data, there are rows with distinct HUD_IDs that represent a resyndication of a project. Resyndication is a renewal of the tax credit for an existing project. These projects do not represent an increase in new physical low-income units and thus will not be included to match the grain.The field `is_first_appearance` and `project_version` will be added to the table to identify if distinct `HUD_IDs` actually represent repeated `project_names`. The SQL uses `PARTITION` to group rows with the same `project name`, `state`, `city` and `year_placed_in_service` then gives them a rank based on `year_placed_in_service`. 

Another occurence that misrepresents unique rows is that one project can be broken up into multiple rows as sub-projects. To match the grain of this build, we will use the sum of the quantatative columns of sub-projects. For example: the project named "MORGAN'S MILL SUBDIVISION" matches to 37 different rows with matching state and city. Each row only contains one low-income unit for a given year. We can infer that if these sub-projects occur in the same year, they are part of the same project. These rows occur over year 1989 and 1990. We can then SUM the units by year to find the total value for a project on a given year. In 1989, the total number of units is 20 and in 1990, the total is 17. The value of 20 units from 1989 is then used as the `first_appearance` unit value in the curated table.

[SQL](../sql/02_ingest.sql#L376)

The table below shows row counts throughout the build. Notice that the first three tables preserve row counts. In the curated table, rows are flagged to match the grain. Then in the fact table, flagged rows are filtered out and the state is narrowed down to Minnesota. 

| Table Name | Row Count |
| :--- | ---: |
| `lihtc_raw_table` | 55,345 |
| `lihtc_curated_staging` | 55,345 |
|`lihtc_curated_table` | 55,345 |
| `fact_lihtc` | 1140 |

The final curated table grain: One row represents the first appearance of a low-income project in Minnesota. The current curated table matches the grain because it only includes the first appearance of projects. In addition, it has been filtered to include rows that match the data time frame and have low-income units. 

Planned Measure trace from P1: In P1, we discussed the need for versioning to identify repeated projects with distinct HUD_IDs. We addressed this issue with versioning in the field `project_version`. This effectively grouped together projects with the same name, state, city and year into one project.



**3. Run and interpret two acceptance checks**

| MN Curated Count | First Appearance | Failed HUD ID | Failed Year | Failed Low-income units | Final Fact Count |
|---|---|---|---|---|---|
| 1,144 | 1,142 | 0 | 1 | 2 | 1,139 |



Failed Year: The single project that failed this rule has the value `9999` in `year_placed_in_service`. This shows that the check sucessfully filtered out placeholder years. 

Not First Appearance: There are a total of 2 rows that are not the `first appearance` of a project. One of them is named "VISTA VIEW TOWNHOMES", it has 2 total versions- 2 rows in the raw table (MNA19990110 and MNA20160010). The first appearance occurs in 1999 while the second occurs in 2016. Both of the rows have the same values; 32 total units and 31 low-income units. The gap between the years is 16 which is close to the typical 15-year tax credit period. The later occurence is likely a resyndication of the original project. 

Failed Low-Income: There are two rows that are excluded for this flag. These two rows have total unit counts greater than the low-income counts. This gives reason to believe that these rows are untrust worthy and inaccurate. One of the projects is "OAK MANOR TOWNHOMES" it has 29 total units and 31 low-income units. In addition the row values are inconsistent; it has 30 2-bedroom units and 10 4-bedroom units. 


**4. Make the run reproducible and record the next step**

| SQL Code Stage: | Description | Required tables/files |
| :--- | :--- | :--- |
| 1. [IMPORT DATA](../sql/02_ingest.sql#L1) | Load csv file into BigQuery using string schema | `'gs://seis-732-lihtc-project-bucket/LIHTCPUB.csv'` |
| 2. [CREATE CURATED STAGING TABLE](../sql/02_ingest.sql#L93) | Create intermediate table to type cast important fields | `lihtc_raw_table` |
| 3. [CREATE CURATED TABLE](../sql/02_ingest.sql#L123) | Create flags to mark valid and business reasonable values in addition to preserving history| `lihtc_curated_staging` |
| 4. [CREATE FACT TABLE](../sql/02_ingest.sql#L162) | Match table to business grain in fact-dim model | `lihtc_curated_table` |
| 5. [CHECK TABLE ROW COUNTS](../sql/02_ingest.sql#L290) | Observe row counts | `raw, curated, fact` |
| 6. [CHECK FACT TABLE GRAIN](../sql/02_ingest.sql#L304)| Ensure no duplicates and uniqueness of rows | `fact_lihtc` |
| 7. [CHECK AUDIENCE MEANING FIELD](../sql/02_ingest.sql#L391) | Check that fields match the audience needs (valid values for aggregation) | `fact_lihtc` |

*Limitations:* The column "is_first appearance has improved over the build, however, it is not perfect. Future improvements could treat this flag column as a sign to manually review rows in this column. The example in above in Part 3 followed the grain rule and was correctly identified as possbily a resyndicate version. However, there are other rows where it may be more appropiate to include despite not being the first appearance. 

*P3 - Next Steps:* The next step is to create a serving product that is built on the P2 tables. There are many fields that are interesting, `low_income_units` will likely be used as the main focus. An analysis can be conducted to answer how units have changed over time to meet demand and in response to critical events.

*AI Assistance:* AI was used to aid in writing more complex SQL code such as preserving history/versioning. In addition, AI was used to provide quick context behind abnormalities in the data. This includes information on "sentinal years" (9999) that occured in the data. 