# The synthetic data

Every row in `data/` is synthetic. Baby Mart is a made-up specialty baby retailer with 60 stores across Australia. The brand and supplier names are real companies, used for illustration only: none of their sales, margins, deliveries or negotiations here are real.

## What's in the files

`data/<SCHEMA>.<TABLE>.parquet`, one file per table, loaded by `sql/setup.sql` with `COPY INTO ... MATCH_BY_COLUMN_NAME`. About 596,000 rows and 10 MB in total. Every amount is in Australian dollars.

| Table | Rows | What it holds |
|---|---|---|
| `ANALYTICS.DT_SELLTHROUGH_WEEKLY` | 349,294 | Weekly sell-through by brand, class and store, FY2025 to 7 May 2026 |
| `ANALYTICS.DT_SUPPLIER_DIFOT` | 2,515 | Weekly DIFOT by brand: a brand-total row (class empty), and from FY2026 one row per class as well |
| `ANALYTICS.DT_PROMOTIONAL_EFFECTIVENESS` | 70,963 | Promotion results by promotion and product |
| `ANALYTICS.DT_COMPETITIVE_POSITION` | 19,384 | Competitor shelf prices by product and week |
| `ANALYTICS.DT_CUSTOMER_SEGMENT_PERFORMANCE`, `DT_CLV_BY_BRAND`, `DT_BRAND_SWITCHING` | 1,200, 25, 500 | Segment performance, customer lifetime value and brand switching |
| `ANALYTICS.DEMAND_OVERRIDE` | 4 | Planner overrides to forecast demand (the ontology's Demand Override term is bound to it) |
| `CURATED.DIM_CUSTOMER` | 150,000 | Customers, with segment, state and loyalty tier |
| `CURATED.DIM_PRODUCT`, `DIM_BRAND`, `DIM_SUPPLIER`, `DIM_PROMOTION` | 1,607, 25, 25, 500 | Products, brands, suppliers and promotions |

The agent run log ships empty. The ontology snapshot and the Cortex Sense context record aren't in `data/`: `CALL AI.BUILD_AGENT_CONTEXT()` builds them on your account.

## How it was made

Python generators with fixed seeds built the dimensions and the POS lines; SQL built the weekly aggregates. The files are a snapshot of that build, so the numbers are the same on every install, and they match the sample mode.

## The planted traps

1. **FY2026 is a part year.** Sales end on 7 May 2026. Compare FY2026 with all of FY2025 and every brand is down (Nuna -11.0%); compare the same weeks (27-52 and 1-18) and Nuna is up 2.9%, with 5 of the 25 brands growing.
2. **The DIFOT table double counts.** From FY2026, `DT_SUPPLIER_DIFOT` holds per-class rows beside each brand's weekly total. Summing every row counts Huggies' FY2026 orders as 8,822; the brand-total rows alone give 5,222 orders, at 93.7% DIFOT weighted by orders. FY2025 has brand totals only, so the trap only shows this year.
3. **The control.** Seven suppliers are below the 90% red-flag line in FY2026, Infasecure lowest at 82.3%. Any layer finds them, because the threshold is a plain filter.

The reference answers on the compare page are worked out from these tables in SQL. If you change the data, check them before you trust the column checks.
