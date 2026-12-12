# Build guide

How this pack is put together, how its numbers are defined, and how to make it your own with Cortex Code (CoCo). Commands, the object list and limitations are in the [README](README.md).

## 1. Outcome and users

A merchandise planner owns a retailer's merchandise financial plan (MFP) and open-to-buy (here, Baby Mart's two divisions, five departments and 25 classes). Before the next buys are locked they need to answer, from one set of numbers:

| Question | Where it's answered | Decision |
|---|---|---|
| Which departments and classes are off budget, and which are overbought? | Dashboard, MFP, Open-to-buy | Which gap to work first |
| Is the gap real trading, or was the budget wrong? | Plan Investigator | Chase the budget, or re-plan |
| What would a range cut, a price move or more options do to sales, GP and stock? | Scenario Builder, Sandbox | Which option to take to the trading meeting |
| What did we approve, and who changed what since? | Decisioning, Plan History & Audit | Sign the next forecast version |

## 2. Architecture

```mermaid
flowchart LR
  subgraph data [Synthetic data, data/*.parquet]
    plan[MFP by class, month and version]
    weekly[Weekly plan, OTB and supplier POs]
    opts[Options and their performance]
  end
  plan --> views[ANALYTICS views: VW_MFP_SUMMARY, VW_OTB_SUMMARY, VW_PLANNING_EXCEPTIONS]
  weekly --> views
  opts --> views
  views --> solvers[Procedures: GOAL_SEEK_GP, BUILD_RANGE_RATIONALISATION]
  views --> evidence[Procedures: PLAN_EVIDENCE, TEST_PLAN_HYPOTHESIS]
  solvers --> sandbox[Draft scenarios]
  evidence --> inv[PLAN_INVESTIGATOR_AGENT]
  solvers --> builder[PLAN_BUILDER_AGENT]
  views --> sv[MERCH_PLANNING_VIEW, MERCH_OPTION_SEARCH]
  sv --> merch[MERCH_PLANNING_AGENT]
  inv --> app[Next.js app]
  builder --> app
  merch --> app
  sandbox --> app
  app --> approve[APPROVE_SCENARIO: a new forecast version]
  approve --> views
```

| Capability | Where it's used |
|---|---|
| Cortex Agents | Three agents. The Plan Investigator tests why a node is off budget; the Scenario Builder runs the solvers and compares the drafts; the Merch Agent answers questions over the plan |
| Stored procedures as agent tools | Evidence, the hypothesis tests and both solvers are procedures: the numbers come from SQL, never from the model |
| Semantic view and Cortex Analyst | `MERCH_PLANNING_VIEW` answers the Merch Agent's questions |
| Cortex Search | `MERCH_OPTION_SEARCH` finds options by description for the agents |
| Cortex AI_COMPLETE | Planning Insights, the AI Assessment and each scenario's narrative, all written from computed figures only |
| `data_to_chart` | Each agent draws a chart of its own tool results |
| Git repository object | `sql/setup.sql` loads `data/` straight from this repository |

**How the AI is kept honest.** An agent can't invent an option: the solvers cost every option in SQL and write it as a DRAFT, and the agent copies the numbers. Every answer goes back through the app, which matches each figure it wrote against the tool results (`src/lib/ai/grounded.ts`) and marks any it can't match.

**Approval.** A scenario is a draft in a sandbox. Nothing changes the forecast until a planner approves one on the Decisioning tab, which writes a new forecast version with the settings in force frozen onto it.

## 3. KPIs

| KPI | Definition | Formula in the code | Source | Screen |
|---|---|---|---|---|
| Variance to budget | Forecast sales against budget | `(FC − BUD) / BUD` on F27 H1 sales | `ANALYTICS.VW_MFP_SUMMARY` | Dashboard, MFP |
| Like-for-like growth | Forecast against last year | `(FC − LY) / LY` | `VW_MFP_SUMMARY` | MFP |
| POS margin | Gross profit rate after markdown | `POS_GP_AMT / sales` | `VW_MFP_SUMMARY` | Dashboard, MFP |
| ASP and units | Average selling price and the units it implies | `ASP = sales / units`; each class's base price is its average price on the tills | `FACT_MFP_PLAN` | MFP |
| Weeks of cover | Stock and stock on order over forward sales | `(closing stock + on order) / average weekly forward sales` | `VW_OTB_SUMMARY` | Open-to-buy |
| Open-to-buy | Buying capacity left | `average weekly sales × target cover − (stock + on order)`; below zero is overbought | `VW_OTB_SUMMARY` | Open-to-buy |
| Buy status | Over- or under-bought | cover above `target × BUY_OVERBUY_MULT` (1.6) is OVERBUY, below `target × BUY_UNDERBUY_MULT` (0.6) is UNDERBUY | `VW_OTB_SUMMARY`, `PLANNING_SETTING` | Open-to-buy, Dashboard |
| Option productivity | How hard each option works | GP per option-week, ranked within its class into deciles | `VW_OPTION_PRODUCTIVITY` | Scenario Builder |
| Range cut impact | What dropping the weakest options does | the bottom N% lose their sales; `SCENARIO_DEMAND_TRANSFER_PCT` (35%) of their units move to the survivors at the survivors' price; their stock is released | `BUILD_RANGE_RATIONALISATION` | Sandbox |
| Goal seek | Two ways to find a GP target | 2a raises price on the top deciles under `SCENARIO_PRICE_ELASTICITY` (−1.4) and says if price alone can't reach it; 2b adds options at `SCENARIO_NEW_OPTION_RAMP` (0.75) with `SCENARIO_CANNIBALISATION_PCT` (20%) and costs the stock | `GOAL_SEEK_GP` | Sandbox |

Every threshold and solver assumption is a row in `ANALYTICS.PLANNING_SETTING`, editable on the Settings page. The planted stories are described in [data/README.md](data/README.md).

## 4. Build it with CoCo

| Phase | Prompt to CoCo | Done when |
|---|---|---|
| Understand | "Read this repository and explain how GOAL_SEEK_GP and BUILD_RANGE_RATIONALISATION cost their options. Don't change anything." | You can name the table and setting behind each number on a scenario |
| Deploy as-is | "Run sql/setup.sql against my account, then start the app in Live mode with .env.local." | The dashboard shows Prams & Strollers 14.2% behind budget |
| Map your data | "Using the worksheet in BUILD-GUIDE.md section 5, map my MFP, OTB and option tables onto ANALYTICS. Propose views, not copies." | `PLAN_EVIDENCE` returns for one of your departments |
| Adapt the rules | "Set the overbuy band and price elasticity in PLANNING_SETTING to my values, then rerun one goal seek and compare." | The buy status and the options move by the rule you changed |
| Adapt the screens | "Add a column to the Open-to-buy class table for the latest PO's ETA, from my PO view." | The column shows and matches a query you trust |
| Govern | "Create a role for planners that can build scenarios but not approve them, and one for leads that can." | Only the lead role can call APPROVE_SCENARIO |
| Validate | "Reconcile F27 H1 sales and open-to-buy for two departments with my planning system." | The numbers agree within your rounding |

## 5. Map your data

| Pack table or column | What it means | Your source | Notes |
|---|---|---|---|
| `ANALYTICS.DIM_MERCH_HIERARCHY` (`RBU`, `DEPARTMENT`, `CLASS`, `CLASS_CODE`, `LFL_STRATEGY`) | The merchandise hierarchy; `RBU` is the division | | `LFL_STRATEGY` D marks a planned decline |
| `ANALYTICS.DIM_FISCAL_PERIOD` | Fiscal periods and weeks, with which are actuals | | |
| `ANALYTICS.FACT_MFP_PLAN` (`VERSION` LY, BUD, MRCH, FC; `METRIC`; `METRIC_VALUE`) | The monthly plan, long format | | Money metrics are AUD; units, counts and rates share the column |
| `ANALYTICS.FACT_MFP_WEEKLY` | The weekly plan the grid edits, with actuals | | Must sum to the monthly plan |
| `ANALYTICS.FACT_OTB_POSITION` | Weekly stock, receipts, markdown and on-order by class | | Cover and open-to-buy come from here |
| `ANALYTICS.FACT_SUPPLIER_COMMITMENT` | Purchase orders with ETA and slip | | Late POs feed the exceptions |
| `ANALYTICS.DIM_PLAN_OPTION`, `FACT_OPTION_PERFORMANCE` | Options (SKUs) and their sales, GP and stock | | Productivity and both solvers read these |
| `ANALYTICS.PLANNING_SETTING`, `PLANNING_CLASS_TARGET` | Thresholds, solver assumptions and each class's target cover | | Edit these, not the procedures |

## 6. Validate

- Reconcile F27 H1 sales, margin and open-to-buy for two departments with the planning system you already trust.
- Check `VW_WEEKLY_RECONCILIATION` and `VW_OPTION_RECONCILIATION` return no rows after you map your data: the weekly plan and the options must add up to the monthly plan.
- Run one goal seek, change one assumption in `PLANNING_SETTING`, run it again and check both options moved as expected.
- Approve a draft, check a new forecast version appears in Plan History with its settings, and that the approved figures match the draft.
- Before anyone acts on it, confirm every AI answer shows **figures verified**.
