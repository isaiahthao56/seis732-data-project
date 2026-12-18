**Longitudinal Analysis of Low-Income Housing Development in MN**

Author: Isaiah Thao

**Description:** The purpose of this project is to analyze the development and characteristics of low-income units in Minnesota. The end product identifies trends in key cities and features that may be used to explain growth. In addition, information from this project can be used to plan future development’s locations and specifications. This information is curated to serve the intended audience of housing developers and state-level legislators. 

**Data Source:** 
The dataset is sourced from the US Department of Housing of Urban Development. The original CSV contains rows covering all 50 states and data collection began in 1986. The most recent data includes projects placed in service in 2024. The dataset is updated on an annual basis, properties placed in service in 2025 will be collected in 2026 and available in 2027. One row represents a single project defined by the unique identifier “HUD_ID”. Other important columns include “year_placed_in_service”, “low-income_units” , “1_bedroom_units”, in addition to geographic and reference fields. 
[Data Portal](https://www.huduser.gov/lihtc/)

**Data Pipeline Overview:** This project follows a data warehouse pipeline structure.

**[0. Feasibility](docs/p0-feasibility.md)** Before analysis, it is important to investigate the feasibility and risks of the project and run a quick source profile. 

**[1. Plan](docs/p1-plan.md)** In this stage we establish a clear question and matching grain. Then, define a model and build outline. 

**[2. Build](docs/p2-build.md)** With our complete outline, we can begin constructing a durable curation process. The first step involves ingesting the data in it’s raw and complete form. From there, we augment that data and filter fields to fit our business needs. 

**[3. Curate Serving](docs/p3-serving.md)** With our cleaned data, we begin creating a final serving table in addition to running data quality checks. 

**[4. Data Product](docs/p4-data_product.md)** Finally, we create a Dashboard and visualizations to communicate our findings. 

**Conclusion:** In conclusion this project identified patterns and trends such as:
1.	key cities such as Roseville have experienced significant growth post-covid
2.	The Twin Cities region has the largest existing number of projects and continues to grow.
3.	Newer unit developments trend towards a higher allocation amount and larger bedroom units. 

**Limitations:** This project is limited by the data quality, specifically inaccuracies and missing data within historical rows. There are numerous columns that contain mostly NULL values in addition to rows with unreported values. This means that this project does not capture the full dataset of LIHTC projects. 

**AI Usage Acknowledgement:** Google Gemini AI was used in SQL code drafting. AI outputs were checked for accuracy through manual checks. This includes ensuring row counts were valid and tracing rows. 
	


