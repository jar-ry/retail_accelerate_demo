# The synthetic data

Every row in `data/` is synthetic. Baby Mart is a made-up specialty baby retailer with 60 stores across Australia. The brand and supplier names are real companies, used for illustration only: none of their sales, margins, deliveries or negotiations here are real.

## What's in the files

`data/<SCHEMA>.<TABLE>.parquet`, one file per table, loaded by `sql/setup.sql` with `COPY INTO ... MATCH_BY_COLUMN_NAME`. About 2.2 million rows and 31 MB in total.

| Table | Rows | What it holds |
|---|---|---|
| `CURATED.FACT_TRANSACTION_LINES` | 500,000 | POS lines, 1 July 2024 to 7 May 2026 |
| `CURATED.DIM_CUSTOMER` | 150,000 | Customers, with segment, state and loyalty tier |
| `CURATED.DIM_PRODUCT` | 1,607 | Products across 25 brands and 5 categories |
| `CURATED.DIM_STORE`, `DIM_DATE`, `DIM_BRAND`, `DIM_SUPPLIER`, `DIM_DISTRIBUTOR`, `DIM_PROMOTION`, `DIM_CUSTOMER_SEGMENT` | small | Stores, the fiscal calendar (July to June) and reference data |
| `CURATED.FACT_INVENTORY` | 1.1 million | Store stock positions, April to May 2026 |
| `ANALYTICS.DT_SELLTHROUGH_WEEKLY` and other `DT_*` | 440,000 | Weekly aggregates over POS (sell-through, promotions, switching, competitor prices, segments, CLV, DIFOT) |
| `ANALYTICS.FORECAST_REPLENISHMENT_SUPPLIER_DC` | 1,258 | Purchase-order lines from suppliers to the distribution centres |
| `ANALYTICS.FORECAST_DEMAND_DAILY` | 14,160 | The forecasting system's daily demand, for the reported-vs-POS check |
| `ANALYTICS.DEMAND_OVERRIDE` | 4 | Manual uplifts planners entered into the demand feed |
| `ANALYTICS.NEGOTIATION_SETTING`, `ASSESSMENT_TEMPLATE` | small | The negotiation rules and the negotiation SOP |

Five tables ship empty and fill as you use the app: negotiation briefs and their asks, the history of rule changes and SOP versions, and the agent run log. (The sample mode shows briefs and runs recorded on the demo, so its Supplier Meeting history isn't empty.)

## How it was made

Python generators with fixed seeds (42 to 47) built the dimensions, the POS lines, inventory and competitor prices. SQL then built the aggregates, the purchase orders with realistic delivery behaviour, and the planted stories below. The files are a snapshot of that build, so the numbers are the same on every install, and they match the sample mode.

The POS window ends 7 May 2026, and the supply clock is 11 June 2026. The app reads both as fixed dates.

## The planted stories

1. **Huggies is down, and it's not the market.** Huggies' last 28 days are −4.5% on last year while its category is roughly flat. The decline is volume, not price, and it's concentrated in guest (non-loyalty) shoppers, down 18.2% against +3.7% for everyone else. Supply and competitor price are ruled out.
2. **The Crawler Nappies spike never sold.** Four planner overrides (`DOV-26-0415` to `DOV-26-0418`, ×1.35 rising to ×2.2, weeks 15 to 18) were entered for an expected TV campaign. They passed their 30 April review date and are still active. The demand feed shows +73.9% while the tills show +3.7%.
3. **The supplier's DIFOT miss is mostly ours.** Kimberly-Clark ANZ's DIFOT since 6 April is 85.3% against a 96% target, but 75.2% of the missed units were on lines ordered against the inflated feed or as rush orders. The brief offers that as a give, not a complaint.
4. **Bugaboo is down; Mountain Buggy is growing.** Two more brands for the investigator to explain, in the Prams & Strollers category.

The Brand Investigator should find each of these from the data alone. If you change the data, rerun the suggested questions and check the "What was tested" tables still hold.
