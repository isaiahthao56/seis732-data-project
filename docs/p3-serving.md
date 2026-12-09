**Part 1: Build a Serving output**

The final BigQuery Table output is title `tc_pct_growth`: this table contains summary statistics on the year over year percent growth of low-income units of two geographic areas. The first group is the Twin Cities (Minneapolis and St.Paul). The second group includes all other cities outside the main metro region. In the serving table, the key field is `pct_growth` this value is calculated by taking the average number of units from current year minus the previous year divided by the previous year. 

Audience: State and Local policy makers are the main audience of this serving table. In this table we specifically examine the comparison between low-income unit development within the Twin Cities and everywhere else. In addition to other findings of this project, this information can be used to identify cities where we can expect the most growth and also underserved areas using historical data.

| Column | Description / Formula |
| :--- | :--- |
| **area_type** | Outside Twin Cities or Twin Cities |
| **five_year_period** | 5-year buckets (1985–1989 to 2020–2024) |
| **years_in_period** | Number of years in period (max 5) |
| **total_units** | Total new units during the period |
| **avg_units_per_year** | $\frac{\text{Number of Units}}{\text{Years}}$ |
| **pct_growth_avg_annual** | $\frac{\text{Current} - \text{Previous}}{\text{Previous}} \times 100$ |

[Serving Table Curation SQL](../sql/03_curate.sql#L32)

**Part 2: Check one number**
The first step in checking the validity of the serving table is to select one important number. From the curated table we have selected the percent growth of the Twin Cities from years 2020-2024 of `0.7`. In order to calculate this number from the serving table, we must calculate the sum of total low-income units from the previous period of 2015-2019 for rows with the label "Twin Cities". Next we take the sum of low-income units for the current period of years 2020-2024. Finally, we use the **pct_growth_avg_annual** formula above to verify the values:

$$\frac{6031 - 5992}{5992} * 100 = 0.65$$

In the serving table, the value reported was 0.7 and the value calculated by hand was 0.65. Rounding to the tenths, we get the same value. 

*Extended build rule to serving:* One column that was used during the raw to curated pipeline was the `is_first_appearance` column. This column was created to maintain consistency in the dupplicated projects by only selecting the first appearance of a duplicated project. This decision was made to capture the grain of only including *new* low-income projects. Below is a table that contains the percentage of rows in the data that are NOT the first appearance. These rows were excluded from the fact and serving table. Grouping by area type, we find that Rural areas within the US have the lowest percentage of rows excluded with urban and suburban have a similar value. 

| Row | Area_Type | Total_Projects | NOT_first_Appearance | pct_not_first_appearance |
| :--- | :--- | :--- | :--- | :--- |
| 1 | Rural | 1933 | 31 | 1.6 |
| 2 | Suburban | 5604 | 166 | 2.96 |
| 3 | Urban | 43623 | 1094 | 2.51 |
| 4 | Unknown | 8 | 0 | 0.0 |

[First Appearance Rule Table SQL](../sql/03_curate.sql#L70)

**Part 3: Change one number and trace it**

In this section we will be updating a value to imitate ingesting bad data from the raw table level. Then we will trace the effects of the update to observe if and how the different layers of the pipeline will react. 

The selected row in raw that will be updated has HUD ID: MNB20210001. This project is named "Frogtown Crossroads", it is located in St.Paul, has a total of 40 low-income units and was placed in service in 2021. We will be increasing the number of low-income units of this project by 50 to a total of 90. 

| Row | table_name | updated_lli | total_li_units | difference |
| :--- | :--- | :--- | :--- | :--- |
| 1 | lihtc_raw_table | 3404212 | 3404162 | +50 |
| 2 | lihtc_curated_staging | 3404212 | 3404162 | +50 |
| 3 | lihtc_curated_table | 3249824 | 3249774 | +50 |
| 4 | fact_lihtc | 65344 | 65294 | +50 |
| 5 | tc_pct_growth (Twin Cities 2020-2024)| 0.7% | 1.5% | +0.8% |

The steps to reload the updated row are as follows:
1. Record inital counts [SQL](../sql/03_curate.sql#L100)
2. Update row in raw table [`lihtc_raw_table`](../sql/03_curate.sql#L134)
3. Run entirety of [02_ingest_SQL](../sql/02_ingest.sql) to update curated table
4. Run [Create Serving Table](../sql/03_curate_SQL.sql) to update serving table 
5. Review any changes to counts [SQL](../sql/03_curate.sql#L100)

Tracing the counts of low-income units we find that the raw data change updated the counts in each layer by the expected amount of 50. Most notibly, in the serving table, the percentage growth doubled to 1.5%. This value is constient with the 50 unit increase. The total low-income units for twin cities (2020-2024) before the update was 6031 and after was 6081. 

$$\frac{6081 - 5992}{5992} * 100 = 1.485$$



**Limitations**: In this example, the HUD_ID that was updated was a first appearance project. Inserting a new row to update previously existing project may not always be included in the curated and serving tables. First appearances are defined by the earliest year allocated of unqiue composite keys: name, state and city. In the current pipeline the only way to implement a type 1 correction is to update rows of first appearance or update the curated table then re-load the serving and fact. Nonetheless, this pipeline appropiately matches the needs of this business process because LIHTC is updated annually. 