# The synthetic data

Every row in `data/` is synthetic. Baby Mart is a made-up specialty baby retailer with 60 stores across Australia. Its merchandise plan has two divisions (baby consumables and baby hardgoods), five departments and 25 classes. Supplier names are real companies, used for illustration only: none of their orders, terms or figures here are real.

## What's in the files

`data/<SCHEMA>.<TABLE>.parquet`, one file per table, loaded by `sql/setup.sql` with `COPY INTO ... MATCH_BY_COLUMN_NAME`. About 142,000 rows in total. Every amount is in Australian dollars.

| Table | Rows | What it holds |
|---|---|---|
| `ANALYTICS.FACT_MFP_PLAN` | 39,936 | The monthly plan by class, department and division for F26 and F27: last year, budget, merchandise plan and forecast, for sales, units, margin, price and option counts |
| `ANALYTICS.FACT_MFP_WEEKLY` | 60,480 | The same plan by week, with actuals for the weeks traded; it sums to the monthly plan exactly |
| `ANALYTICS.FACT_OTB_POSITION` | 1,200 | Weekly stock, receipts, markdown, on-order and open-to-buy by class |
| `ANALYTICS.FACT_SUPPLIER_COMMITMENT` | 75 | Purchase orders by supplier and class, with ETA and slip |
| `ANALYTICS.DIM_PLAN_OPTION`, `FACT_OPTION_PERFORMANCE` | 2,266 and 27,192 | Options (SKUs) and their sales, GP and stock by half |
| `ANALYTICS.DIM_MERCH_HIERARCHY`, `DIM_FISCAL_PERIOD` | 25 and 96 | The hierarchy and the fiscal calendar (July to June, four weeks a period) |
| `ANALYTICS.PLANNING_SETTING`, `PLANNING_CLASS_TARGET` | 29 and 25 | Thresholds, solver assumptions and each class's target cover |
| `ANALYTICS.PLANNING_SCENARIO`, `_CELL`, `_OPTION`, `PLANNING_FORECAST_VERSION`, `_VALUE`, `PLANNING_CELL_AUDIT`, `PLANNING_ANNOTATION` | small | The scenarios, the approved forecast version, the audit trail and planner notes, as the recorded demo left them |
| `ANALYTICS.ASSESSMENT_TEMPLATE` | 1 | The "Monthly merchandise review" SOP and template the AI Assessment writes to |

The assessment runs, template history and agent run log ship empty and fill as you use the app.

## How it was made

SQL generators built the plan from fixed hashes of each class code, so the numbers are the same on every install and match the sample mode. Each class's selling price is its average price on Baby Mart's synthetic tills, so plan units read like real ones (a travel system sells for about A$1,435, a pack of crawler nappies for about A$27). The weekly plan, the open-to-buy and the options are derived from the monthly plan and reconcile to it; `VW_WEEKLY_RECONCILIATION` and `VW_OPTION_RECONCILIATION` return no rows when they do.

F27 H2 (July to December 2026) is trading in flight, with actuals to 17 August 2026. The plan horizon the pages report is F27 H1 (January to June 2027).

## The planted stories

1. **Hardgoods carry the shortfall; consumables trade ahead.** Against budget for F27 H1: Prams & Strollers −14.2%, Car Seats −11.1%, Clothing −8.0%; Nappies & Wipes +7.6%, Feeding +5.6%. The company is 4.0% behind (A$97.6M against A$101.6M).
2. **Prams & Strollers is a budget problem, not a trading one.** The gap (−A$2.60M) is about 14% in every class and month, 92% of it volume. The weeks already traded are 1.2% ahead of forecast and 13.2% behind budget: the budget was set above demand.
3. **Clothing is behind and losing margin.** Its POS margin is 5.0 points below budget (36.4% against 41.4%): the one department where sales and margin have to be explained together.
4. **Travel System is overbought on a planned decline.** It is being wound back (strategy D), yet stock keeps arriving: 17.1 weeks of cover with on-order against a 6.1-week target, and −A$1.73M open-to-buy. Double Stroller, Harness Booster and Outerwear are overbought too; Bottles, Crawler Nappies and Wipes are underbought.
5. **Late prams on top.** Bugaboo Australia has 9 delayed POs, about 20 days late on average, with A$8.0M committed, landing in the department that is already overbought.
6. **The near-miss.** Finding A$15K of extra GP for Single Stroller in H2 by price alone falls short (it tops out near A$13K under the price elasticity), while adding two options gets there but costs about A$20K of stock first.

The data also carries the decision the recorded demo made: cutting the bottom 25% of Travel System options (18 of 73) in H2, approved as forecast version 1.

The agents should find each of these from the data alone. If you change the data, rerun the suggested questions and check the answers still hold.
