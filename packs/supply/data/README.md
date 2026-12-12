# The synthetic data

Every row in `data/` is synthetic. Baby Mart is a made-up specialty baby retailer with 60 stores across Australia and a distribution centre in each mainland state. The brand and supplier names are real companies, used for illustration only: none of their sales, stock, deliveries or terms here are real.

## What's in the files

`data/<SCHEMA>.<TABLE>.parquet`, one file per table, loaded by `sql/setup.sql` with `COPY INTO ... MATCH_BY_COLUMN_NAME`. About 2.1 million rows and 30 MB in total.

| Table | Rows | What it holds |
|---|---|---|
| `CURATED.FACT_TRANSACTION_LINES` | 500,000 | POS lines, 1 July 2024 to 7 May 2026: the demand every cover figure uses |
| `CURATED.FACT_INVENTORY` | 1.1 million | Store stock by day, April to May 2026 |
| `CURATED.DIM_PRODUCT`, `DIM_BRAND`, `DIM_STORE`, `DIM_DATE`, `DIM_DISTRIBUTOR`, `DIM_CUSTOMER`, `DIM_PROMOTION` | small to 150,000 | Products across 25 brands, stores, the fiscal calendar (July to June), supplier terms and reference data |
| `ANALYTICS.FORECAST_REPLENISHMENT_SUPPLIER_DC` | 1,257 | Purchase-order lines from suppliers to the DCs, with delivery dates and units |
| `ANALYTICS.FORECAST_REPLENISHMENT_DC_STORE` | 1,806 | DC-to-store replenishment |
| `ANALYTICS.DT_SUPPLIER_DIFOT` | 2,515 | Weekly DIFOT by supplier, brand and class |
| `ANALYTICS.DT_SELLTHROUGH_WEEKLY` | 349,294 | Weekly sell-through by product and store |
| `ANALYTICS.FORECAST_DEMAND_DAILY`, `DEMAND_OVERRIDE` | 14,160 and 4 | The forecasting system's demand and the planner overrides in it |
| `ANALYTICS.DC_STOCK_POSITION`, `STORE_STOCK_POSITION`, `SUPPLY_POSITION` | 150, 1,800, 360 | Modelled stock by DC and store, and each store's supply status by brand |
| `ANALYTICS.STOCK_ALERTS`, `BRAND_*` and `SKU_*` tables | small | Alerts, weekly brand and SKU stock, supply profiles |
| `ANALYTICS.DC_WORKFORCE`, `SUPPLY_SETTING` | small | DC staffing, and the solver's stated assumptions |

The recovery plan, option, store and transfer tables, and the agent run log, ship empty and fill as you use the app.

## How it was made

Python generators with fixed seeds built the dimensions, the POS lines and inventory. SQL then built the purchase orders with realistic delivery behaviour, the modelled stock positions and the planted stories below. The files are a snapshot of that build, so the numbers are the same on every install, and they match the sample mode.

The POS window ends 7 May 2026, and the supply clock is 11 June 2026. The app reads both as fixed dates.

## The planted stories

1. **Rascal + Friends is out in NSW.** Rascal & Co has short-shipped NSW Crawler Nappies since 1 May, and the NSW DC has none to send. Most NSW stores are out of stock. Other DCs have cover to spare, but the supplier's fill rate is under 90%, so a transfer alone doesn't last: the solver recommends a transfer from VIC now and a PO to sustain it.
2. **Uppababy, Huggies and Bonds Baby are critically low too; Bugaboo is overstocked.** The dashboard's morning picture: four brands critical, and Bugaboo at 18 weeks of cover.
3. **Rascal & Co's DIFOT misses are theirs; Kimberly-Clark's are ours.** Rascal & Co's DIFOT falls week on week from April. Most of Kimberly-Clark ANZ's missed Huggies Crawler Nappies units sit on orders Baby Mart sized on an inflated demand feed or rushed, so the investigator attributes them to Baby Mart.
4. **The inflated feed is four planner overrides.** Huggies Crawler Nappies has four manual uplifts for an expected supplier TV campaign, past their review date and still active. Customer Demand names the planner and the dates.

The agents should find each of these from the data alone. If you change the data, rerun the suggested questions and check the answers still hold.
