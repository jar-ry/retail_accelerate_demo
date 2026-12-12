# The synthetic data

Every row in `data/` is synthetic. Baby Mart is a made-up specialty baby retailer with 60 stores across Australia and new stores opening in FY27 H1. Its fiscal year runs July to June, so FY27 H1 is July to December 2026. Brand and supplier names are real companies, used for illustration only: none of their sales, deliveries or terms here are real.

## What's in the files

`data/<SCHEMA>.<TABLE>.parquet`, one file per table, loaded by `sql/setup.sql` with `COPY INTO ... MATCH_BY_COLUMN_NAME`. About 515,000 rows in total. Every amount is in Australian dollars.

| Table | Rows | What it holds |
|---|---|---|
| `CURATED.FACT_TRANSACTION_LINES`, `DIM_DATE` | 500,000 and 730 | POS lines and the calendar: the actuals trading to date is measured on |
| `HEAD_OF_PLANNING.DIM_STORE`, `DIM_CALENDAR_WEEK` | 65 and 156 | The stores (trading and planned) and the 4-4-5 week calendar |
| `HEAD_OF_PLANNING.STORE_PLAN_DRIVER`, `STORE_PLAN_ACTUAL`, `STORE_PLAN_NEW_STORE`, `_MARGIN` | 360, 1,560, 16, 16 | The store plan's drivers, last year's actuals and the openings |
| `HEAD_OF_PLANNING.PLAN_APPROVAL`, `PLAN_APPROVAL_SNAPSHOT`, `PLAN_APPROVAL_AMENDMENT` | 1, 6,438, 1 | The board approval of 27 May 2026 and its frozen copy |
| `HEAD_OF_PLANNING.PLAN_CELL_OVERRIDE`, `PLAN_REASON_CODE`, `MEASURE_OWNERSHIP` | 15, 15, 199 | Edits since approval, the allowed reasons and who owns each measure |
| `HEAD_OF_PLANNING.FACT_MFP_PRODUCT_PLAN`, `RBU_MIX_TARGET` | 165 and 2 | The product plan by division and department, and the division mix target |
| `HEAD_OF_PLANNING.FACT_WSSI_WEEKLY`, `WSSI_PLANNED_INPUT`, `WSSI_ROW_MEASURE_MAP` | 870, 10, 140 | The weekly sales, stock and intake plan, and the planner inputs on it |
| `HEAD_OF_PLANNING.PLAN_SCENARIO`, `STORE_PLAN_SCENARIO_CELL`, `SANDBOX_PROPOSAL` | small | Sandboxes and the sandbox builder's proposals, as the recorded demo left them |
| `HEAD_OF_PLANNING.INSIGHT_*`, `PLANNING_SETTING`, `DATA_QUALITY_FINDING`, `DESIGN_DECISION` | small | Screen insights and their templates, settings, and the model's documented findings and decisions |
| `ANALYTICS.DIM_MERCH_HIERARCHY`, `FORECAST_REPLENISHMENT_SUPPLIER_DC` | 25 and 1,257 | The merchandise hierarchy and the supplier PO lines the sourcing attrition reads |

The agent run log ships empty and fills as you use the app.

## How it was made

Store sales actuals come from the synthetic tills. The store plan, the product plan, the weekly plan and the governance rows were generated in SQL, so the numbers are the same on every install and match the sample mode. Stock is modelled rather than taken from a stock feed, and every stock row says so in `STOCK_BASIS`.

## The planted stories

1. **The plan the board signed is already short.** The FY27 H1 plan was approved on 27 May 2026 at A$90.32M and +4.3% like-for-like with four openings. The latest estimate is A$88.14M, 2.4% short, and the business is trading 2.4% behind last year.
2. **QLD is weak by mix, not by performance.** QLD plans about 3.85% like-for-like, the lowest state, mostly because it has more of the regional standard stores that plan lower everywhere. VIC's average is dragged down by two stores with a recorded refurbishment and a cannibalisation.
3. **The product plan doesn't add up.** Bottom up, the hardgoods MFP is short of its share of the store plan, so Buying's committed range doesn't deliver the growth Planning signed.
4. **A locked number changed without sign-off.** Of the edits since approval, one fails the rules: S009's December like-for-like moved from 7.90% to 8.90% through a spreadsheet import, after lock, with no escalation.

The agents and insights should find each of these from the data alone. If you change the data, rerun the suggested questions and check the answers still hold.
