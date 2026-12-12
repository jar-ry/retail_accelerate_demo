# The synthetic data

Every row in `data/` is synthetic. Baby Mart is a made-up specialty baby retailer with 60 stores across Australia. The customers and their comments are invented; the brand and supplier names are real companies, used for illustration only: none of their sales, deliveries or customers here are real.

## What's in the files

`data/<SCHEMA>.<TABLE>.parquet`, one file per table, loaded by `sql/setup.sql` with `COPY INTO ... MATCH_BY_COLUMN_NAME`. About 81,000 rows and 2 MB in total.

| Table | Rows | What it holds |
|---|---|---|
| `SENTIMENT.CUSTOMER_VOICE` | 29,194 | Surveys, reviews, care contacts, social posts and campaign replies, July 2025 to 7 May 2026, each with Cortex AI's sentiment and theme |
| `SENTIMENT.HEALTH_WEEKLY` | 21,492 | Promoter, passive and detractor counts by week, store, category and tier group |
| `SENTIMENT.STORE_RISK_FORECAST`, `RISK_MODEL_*` | 360 and small | The risk radar's scores for the six weeks after the voice clock, and the model's holdout metrics and feature importance |
| `ANALYTICS.SUPPLY_POSITION`, `STOCK_ALERTS` | 360, 8 | Each store's supply status by brand, and the stock alerts behind it |
| `ANALYTICS.FORECAST_REPLENISHMENT_SUPPLIER_DC`, `DT_SUPPLIER_DIFOT` | 1,257, 2,515 | PO lines and weekly supplier DIFOT, for the supplier and DC inbound tests |
| `ANALYTICS.CAMPAIGN`, `CMP_SETTING`, `VOICE_TEXT` | 10, 12, 3,609 | The campaign calendar, the voice clock, and the comment texts |
| `CURATED.DIM_STORE`, `DIM_PRODUCT`, `DIM_BRAND`, `DIM_DATE`, `DIM_DISTRIBUTOR`, `FACT_COMPETITOR_PRICING` | small to 19,400 | Stores, products, the fiscal calendar, suppliers and competitor prices |

The agent run log ships empty and fills as you use the app.

## How it was made

Python generators with fixed seeds built the stores, products and customers. Customer voice was generated from templates over real purchases, stores and dates, so each comment is about something the customer bought, where and when they bought it; Cortex AI (`AI_SENTIMENT`, `AI_CLASSIFY`) then read every comment for sentiment and theme. SQL built the weekly counts and the operational data the cause tests read. The files are a snapshot of that build, so the numbers are the same on every install, and they match the sample mode.

The voice clock is 7 May 2026; the week of 4 May is partial, so the last complete week is 27 April. The app reads both as fixed dates.

## The planted stories

1. **NSW from 20 April.** NSW NPS falls about 25 points. Nappies & Wipes is almost 80% of the fall, out-of-stock complaints jump, and Rascal + Friends is short in 12 of 15 NSW stores: DC-wide, not one store. The supplier's DIFOT has been falling, and a live loyalty campaign has been sending members to those stores. The investigator should land on stock at High confidence.
2. **National, February to April.** The fall sits with Gold and Platinum members, and their complaints are about price, while the competitor price gap barely moved.
3. **WA delivery.** WA customers complain about delivery from March, but DC inbound doesn't show a problem: a voice-only signal, which the investigator should call inconclusive rather than confirm.
4. **The app outage.** A burst of complaints in the week of 9 March.
5. **The next break.** Uppababy is short across SA, and customers haven't complained yet; the risk radar flags SA stores.

The agent should find each of these from the data alone. If you change the data, rerun the suggested questions and check the answers still hold.
