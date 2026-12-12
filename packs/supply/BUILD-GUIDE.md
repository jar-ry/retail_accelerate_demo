# Build guide

How this pack is put together, how its numbers are defined, and how to make it your own with Cortex Code (CoCo). Commands, the object list and limitations are in the [README](README.md).

## 1. Outcome and users

A supply chain planner keeps a retailer's shelves stocked (here, Baby Mart's 60 stores and five distribution centres). Each morning they need to answer, from one set of numbers:

| Question | Where it's answered | Decision |
|---|---|---|
| Which brands are about to run out, and where? | Dashboard, Alerts | Which shortage to work first |
| What's the fastest way back to cover, and what does each way cost? | Stockout Recovery | Which option to approve |
| Is the supplier missing deliveries, or are we ordering badly? | DIFOT Investigator | Claim a credit, or fix our own orders |
| Where did a bad order come from? | Customer Demand | Which override or forecast to correct |

## 2. Architecture

```mermaid
flowchart LR
  subgraph data [Synthetic data, data/*.parquet]
    pos[POS lines, products, stores]
    po[PO lines, DC and store stock, alerts, overrides]
  end
  pos --> curated[CURATED tables]
  po --> analytics[ANALYTICS tables and views]
  curated --> analytics
  analytics --> recProcs[Procedures: STOCKOUT_EVIDENCE, BUILD_RECOVERY_PLAN]
  analytics --> difotProcs[Procedures: DIFOT_EVIDENCE, TEST_DIFOT_HYPOTHESIS]
  recProcs --> recAgent[SUPPLY_RECOVERY_AGENT]
  difotProcs --> difotAgent[SUPPLIER_DIFOT_AGENT]
  recAgent --> app[Next.js app]
  difotAgent --> app
  analytics --> app
  app --> approve[APPROVE_RECOVERY, RESET_RECOVERY_DEMO]
  approve --> analytics
```

| Capability | Where it's used |
|---|---|
| Cortex Agents | Two agents. Stockout Recovery explains a costed plan; the DIFOT Investigator tests why a supplier misses and who caused it |
| Stored procedures as agent tools | The evidence, the recovery solver and the DIFOT tests are JavaScript procedures: the numbers come from SQL, never from the model |
| `data_to_chart` | Each agent draws one chart of its own tool results |
| A procedure as the approval step | `ANALYTICS.APPROVE_RECOVERY` books the transfer and the PO and updates store supply status; only a person calls it |
| Git repository object | `sql/setup.sql` loads `data/` straight from this repository |

**How the AI is kept honest.** The recovery agent can't invent an option: `AI.BUILD_RECOVERY_PLAN` costs every option and picks the recommendation in SQL, and the agent copies the numbers. Every answer goes back through the app, which matches each figure it wrote against the tool results (`src/lib/ai/grounded.ts`) and marks any it can't match.

**Approval.** A plan is saved as a draft. It changes nothing until a planner presses Approve on the Stockout Recovery page; **Reset demo** undoes every approval.

## 3. KPIs

| KPI | Definition | Formula in the code | Source | Screen |
|---|---|---|---|---|
| Weeks of cover | Stock in the region over its weekly sales | `(DC stock + store stock) / weekly units`; weekly units are the POS average over the 8 weeks to 7 May 2026 | `ANALYTICS.DC_STOCK_POSITION`, `STORE_STOCK_POSITION`, POS | Stockout Recovery |
| Lost sales per week | Sales the out-of-stock stores can't make | `weekly units at the stores that are out × average selling price` | `AI.STOCKOUT_EVIDENCE` | Stockout Recovery |
| Stockout days | Days until stock lands | first stock date − supply clock; doing nothing is `order frequency + lead time + 1` days | `AI.BUILD_RECOVERY_PLAN` | Stockout Recovery |
| Supplier fill rate | Units delivered over units ordered | `SUM(delivered) / SUM(ordered)` on PO lines delivered since 1 May, against before | `ANALYTICS.FORECAST_REPLENISHMENT_SUPPLIER_DC` | Stockout Recovery, Alerts |
| DIFOT | PO lines delivered in full and on time | share of lines with `IS_DIFOT = IS_ON_TIME AND IS_IN_FULL`; target 96% | `ANALYTICS.DT_SUPPLIER_DIFOT`, PO lines | DIFOT, DIFOT Investigator |
| Who owns a miss | Share of missed units that are ours | missed units on lines sized on a planner override or rushed, over all missed units; 50% or more is `BABY_MART`, 20% or less is `SUPPLIER`, between is `SHARED` | `AI.DIFOT_ANALYSIS` | DIFOT Investigator |
| Recommended option | The plan the solver picks | feasible, restores the target cover, lasts until supply the region can count on; then earliest first stock, then lowest transfer cost | `AI.BUILD_RECOVERY_PLAN` | Stockout Recovery |

Assumptions the solver states in every answer (transfer cost per unit, the source DC's cover floor, the expedite premium) are in `ANALYTICS.SUPPLY_SETTING`. The planted stories are described in [data/README.md](data/README.md).

## 4. Build it with CoCo

| Phase | Prompt to CoCo | Done when |
|---|---|---|
| Understand | "Read this repository and explain how the Stockout Recovery solver builds and ranks its options. Don't change anything." | You can name the table behind each number on the recovery card |
| Deploy as-is | "Run sql/setup.sql against my account, then start the app in Live mode with .env.local." | The Rascal + Friends alert shows on the Alerts page |
| Map your data | "Using the worksheet in BUILD-GUIDE.md section 5, map my DC stock, store stock and PO tables onto ANALYTICS. Propose views, not copies." | `STOCKOUT_EVIDENCE` returns for one of your brands |
| Adapt the rules | "Set the transfer cost and the source DC cover floor in SUPPLY_SETTING to my values, then rebuild a recovery plan and compare." | The options' costs move by the rule you changed |
| Adapt the screens | "Add a column to the Alerts page for days since the last delivery, from my PO view." | The column shows and matches a query you trust |
| Govern | "Create a role for planners that can run the agents but not approve recoveries, and one for leads that can." | Only the lead role can call APPROVE_RECOVERY |
| Validate | "Reconcile weeks of cover for three brands with my inventory report for the same day." | The numbers agree within your rounding |

## 5. Map your data

| Pack table or column | What it means | Your source | Notes |
|---|---|---|---|
| `CURATED.FACT_TRANSACTION_LINES` (`DATE_KEY`, `QUANTITY`, `NET_REVENUE`, `PRODUCT_KEY`, `STORE_KEY`) | One sold line | | Demand is what the tills sold |
| `ANALYTICS.FORECAST_REPLENISHMENT_SUPPLIER_DC` (`PO_NUMBER`, `BRAND_NAME`, `SKU_CLASS`, `DC_STATE`, `ORDERED_UNITS`, `DELIVERED_UNITS`, `EXPECTED_DELIVERY_DATE`, `ACTUAL_DELIVERY_DATE`, `IS_ON_TIME`, `IS_IN_FULL`, `IS_DIFOT`, `IS_RUSH_ORDER`) | PO lines from supplier to DC | | Fill rate, DIFOT and attribution come from here |
| `ANALYTICS.DC_STOCK_POSITION`, `STORE_STOCK_POSITION` | Stock on hand by DC and store | | Modelled here; use your stock ledger |
| `ANALYTICS.SUPPLY_POSITION` | Each store's supply status for a brand: SHORT, LOW, OVER or OK | | Approving a recovery moves stores from SHORT to LOW |
| `ANALYTICS.STOCK_ALERTS` | Stock alerts with severity and cause | | The Alerts page and the dashboard read it |
| `ANALYTICS.DEMAND_OVERRIDE` (`BRAND_NAME`, `CLASS`, `FISCAL_WEEK`, `FACTOR`, `ENTERED_BY`, `REVIEW_BY`, `STATUS`) | Manual uplifts in the demand feed | | Orders sized on these count as ours in DIFOT |
| `CURATED.DIM_DISTRIBUTOR` (`SUPPLIER_NAME`, `STD_LEAD_TIME_DAYS`, `IS_3PL_VIABLE`, `ESTIMATED_3PL_DAYS`) | Supplier terms | | Lead time drives "do nothing" |
| `ANALYTICS.SUPPLY_SETTING` | The solver's assumptions | | Edit these, not the procedure |

## 6. Validate

- Reconcile weeks of cover for a few brands, and one DC's stock, with an inventory report you already trust.
- Pick one supplier and check its DIFOT against your scorecard for the same weeks, then read a few lines the investigator calls "ours".
- Build a recovery plan, change one assumption in `SUPPLY_SETTING`, rebuild it and check every option moved as expected.
- Approve an option, check the stores moved from SHORT to LOW and the transfer and PO were booked, then press **Reset demo**.
- Before anyone acts on it, confirm every AI answer shows **figures verified**.
