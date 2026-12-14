**Part 1: Build a Serving output**

The final BigQuery Table output is title `tc_pct_growth`: this table contains summary statistics on the year over year percent growth of low-income units of two geographic areas. The first group is the Twin Cities (Minneapolis and St.Paul). The second group includes all other cities outside the main metro region. In the serving table, the key field is `pct_growth` this value is calculated by taking the average number of units from current year minus the previous year divided by the previous year. 

Audience: State and Local policy makers are the main audience of this serving table. In this table we specifically examine the comparison between low-income unit development within the Twin Cities and everywhere else. In addition to other findings of this project, this information can be used to identify cities where we can expect the most growth and also underserved areas using historical data.

![Serving Table](../docs\Images\p3.serving_table.png)

| Column | Description / Formula |
| :--- | :--- |
| **is_twin_cities** | Twin cities includes: East and West Saint Paul and Minneapolis |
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

*Extended build rule to serving:* 

Using the flag variables created in P2, we can count the rows where the most rule violations occur. The flag "is_first_appearance" may require additional human interpretation and thus will be the focus. Using the serving table, we can group by state and order by which state has the most subsequent versions. NY State has the largest amount of subsequent versions despite not having the largest amount of projects. This could reveal historical trends about low-income housing in heavily urban areas such as New York City. 

![Serving Rule Table](../docs\Images\p3.serving_rule_table.png)


**Part 3: Change one number and trace it**

In this section we will be updating a value to imitate ingesting bad data from the raw table level. Then we will trace the effects of the update to observe if and how the different layers of the pipeline will react. 

The selected row in raw that will be updated has HUD ID: MNB20210001. This project is named "Frogtown Crossroads", it is located in St.Paul, has a total of 40 low-income units and was placed in service in 2021. We will be increasing the number of low-income units of this project by 50 to a total of 90. 

The steps to reload the updated row are as follows:
1. Create copy raw table [Create or Replace](../sql/03_curate.sql#L123)
2. Update row in raw table copy [lihtc_raw_table_copy](../sql/03_curate.sql#L129)
3. Create curated staging copy [lihtc_curated_staging_copy](../sql/03_curate.sql#L135) to update curated table
4. Create complete curated copy [lihtc_curated_table_copy](../sql/03_curate.sql#L165) to update serving table 
5. Create fact table copy [fact_lihtc_copy](../sql/03_curate.sql#L274)
6. Create Serving table copy [tc_pct_growth_copy](../sql/03_curate.sql#L287)
7. Review changes to counts [SQL](../sql/03_curate.sql#L326)

| Row | table_name | original_li_units | copy_li_units | difference |
| :--- | :--- | :--- | :--- | :--- |
| 1 | lihtc_raw_table | 3,404,162 | 3,404,212 | +50 |
| 2 | lihtc_curated_staging | 3,404,162 | 3,404,212 | +50 |
| 3 | lihtc_curated_table (deduped) | 3,385,442 | 3,385,492 | +50 |
| 4 | fact_lihtc (MN) | 65,263 | 65,313 | +50 |
| 5 | tc_pct_growth (Twin Cities 2020–2024) | 0.7% | 1.5% | +0.8% |

Tracing the counts of low-income units we find that the raw data change updated the counts in each layer by the expected amount of 50. Most notibly, in the serving table, the percentage growth doubled to 1.5%. This value is constient with the 50 unit increase. The total low-income units for twin cities (2020-2024) before the update was 6031 and after was 6081. 

$$\frac{6081 - 5992}{5992} * 100 = 1.485$$
