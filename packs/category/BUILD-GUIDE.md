# Build guide

How this pack is put together, how its numbers are defined, and how to make it your own with Cortex Code (CoCo). Commands, the object list and limitations are in the [README](README.md).

## 1. Outcome and users

A category manager runs a set of brands for a retailer (here, Baby Mart's Nappies & Wipes). Before a supplier meeting they need to know three things, from one set of numbers:

| Question | Where it's answered | Decision |
|---|---|---|
| Which brand is dragging the category? | Dashboard, category page | Which brand to dig into |
| Why is it down, and is the demand feed telling the truth? | Brand page, Category Agent | What to fix, and what not to cite |
| What do we ask the supplier for, and where do we walk away? | Supplier Meeting | The asks, the gives, the stance |

The head of department sets how the team negotiates: a written SOP and a set of negotiation rules in Settings. The battlecard and the brief follow both.

## 2. Architecture

```mermaid
flowchart LR
  subgraph data [Synthetic data, data/*.parquet]
    pos[POS lines, products, customers, promotions]
    supply[PO lines, DIFOT, demand feed and overrides]
  end
  pos --> curated[CURATED tables]
  supply --> analytics[ANALYTICS tables and views]
  curated --> analytics
  analytics --> sv[Semantic view CATEGORY_INTELLIGENCE_VIEW]
  analytics --> procs[Procedures: BRAND_EVIDENCE, TEST_BRAND_HYPOTHESIS, NEGOTIATION_EVIDENCE, BUILD_NEGOTIATION_BRIEF]
  sv --> catAgent[CATEGORY_MANAGER_AGENT]
  procs --> brandAgent[BRAND_INVESTIGATOR_AGENT]
  procs --> briefAgent[NEGOTIATION_BRIEF_AGENT]
  procs --> battle[GENERATE_BATTLECARD with AI_COMPLETE]
  settings[SOP and negotiation rules tables] --> battle
  settings --> briefAgent
  catAgent --> app[Next.js app]
  brandAgent --> app
  briefAgent --> app
  battle --> app
  analytics --> app
```

| Capability | Where it's used |
|---|---|
| Cortex Agents | Three agents. The Category Manager agent answers look-ups; the Brand Investigator tests causes; the Negotiation Brief agent sizes asks and writes a draft |
| Cortex Analyst on a semantic view | The Category Manager agent's text-to-SQL tool, over `CATEGORY_INTELLIGENCE_VIEW` |
| Stored procedures as agent tools | The investigator's evidence and hypothesis tests, and the brief's sizing, are JavaScript procedures: the numbers come from SQL, never from the model |
| `AI_COMPLETE` (claude-sonnet-4-6) | The battlecard's arguments, written to an SOP stored in a table and versioned |
| Git repository object | `sql/setup.sql` loads `data/` straight from this repository |

**How the AI is kept honest.** Every agent and battlecard answer goes back through the app, which extracts each figure it wrote and matches it against the tool results (`src/lib/ai/grounded.ts`). A figure that doesn't match is shown as unverified. The brief agent can't invent an ask: `BUILD_NEGOTIATION_BRIEF` computes the opening, target and walk-away from the evidence and the rules, and the agent only explains them.

**Approval.** Nothing an agent writes is final. A brief is saved as a draft and only becomes approved when a person presses Approve (`ANALYTICS.APPROVE_NEGOTIATION_BRIEF`).

## 3. KPIs

| KPI | Definition | Formula in the code | Source | Screen | On the synthetic data |
|---|---|---|---|---|---|
| Revenue growth | Last 28 days against the same days last year | `(rev − rev_ly) / rev_ly` over POS to 7 May 2026 | `CURATED.FACT_TRANSACTION_LINES` | Dashboard, brand | Huggies −4.5%; category −0.9% |
| Gross margin | Total margin over total revenue | `SUM(MARGIN_AMOUNT) / SUM(NET_REVENUE)` | `FACT_TRANSACTION_LINES` | Brand, meeting | Huggies 37.6% FY2026 to date vs 38.8% for the category |
| Category share | Brand revenue over category revenue | `rev / category_rev`, change in points against last year | `FACT_TRANSACTION_LINES` | Brand | 36.0%, down 1.4 pts |
| Rate of sale | Units per store per week | `units / stores / 4` (28 days) | `FACT_TRANSACTION_LINES` | Brand | 13.2 |
| DIFOT | Orders delivered in full, on time | `SUM(DIFOT_PCT × ORDERS_TOTAL) / SUM(ORDERS_TOTAL)`; for the supplier, PO lines since 6 April | `ANALYTICS.DT_SUPPLIER_DIFOT`, `FORECAST_REPLENISHMENT_SUPPLIER_DC` | Brand, meeting | Kimberly-Clark 85.3% against a 96% target |
| Misses that are ours | Missed units on lines ordered against an override or a rush | `missed_units_ours / missed_units` | `AI.DIFOT_ANALYSIS` | Meeting | 75.2% |
| Reported demand vs POS | Demand feed against tills, same weeks | weekly reported units vs POS units, FY2026 weeks 15–18 against the 8 weeks before | `ANALYTICS.V_DEMAND_ROLLUP`, `DEMAND_OVERRIDE` | Brand, agent | +73.9% vs +3.7% for Crawler Nappies (story 2) |
| Margin-gap ask | Cash to close the margin gap for a year | `revenue_ytd × annualise_factor × gap_pts / 100` | `AI.NEGOTIATION_EVIDENCE` | Meeting | AUD 11,840 opening |
| Target and walk-away | How much of the opening ask to keep | `opening × TARGET_SHARE_<stance>`; walk away below `opening × WALK_AWAY_SHARE` | `ANALYTICS.NEGOTIATION_SETTING` | Meeting, Settings | Balanced: 60% (AUD 7,104), walk away below 25% (AUD 2,960) |

The planted stories are described in [data/README.md](data/README.md).

## 4. Build it with CoCo

| Phase | Prompt to CoCo | Done when |
|---|---|---|
| Understand | "Read this repository and explain how the brand page, the Brand Investigator and the Supplier Meeting get their numbers. Don't change anything." | You can name the procedure behind each screen |
| Deploy as-is | "Run sql/setup.sql against my account, then start the app in Live mode with .env.local." | The dashboard shows Revenue (L28D) $12.64M |
| Map your data | "Using the worksheet in BUILD-GUIDE.md section 5, map my POS, product and PO tables onto CURATED and ANALYTICS. Propose views, not copies." | `NEGOTIATION_EVIDENCE` returns for one of your brands |
| Adapt the rules | "Change the negotiation rules and the SOP to match how my team negotiates, then rebuild a brief for one brand and compare." | The brief's asks move by the rule you changed |
| Adapt the screens | "Add a KPI to the brand page for my weeks-of-cover target, reading from my inventory view." | The tile shows and matches a query you trust |
| Govern | "Create a least-privilege role for category managers that can read the views and run the agents but not edit Settings." | A second user can use the app but can't save a rule |
| Validate | "Reconcile the dashboard's revenue and margin with my finance report for the same 28 days." | The numbers agree within your rounding |

## 5. Map your data

| Pack table or column | What it means | Your source | Notes |
|---|---|---|---|
| `CURATED.FACT_TRANSACTION_LINES` (`DATE_KEY`, `NET_REVENUE`, `MARGIN_AMOUNT`, `QUANTITY`, `DISCOUNT_AMOUNT`, `PRODUCT_KEY`, `STORE_KEY`, `CUSTOMER_KEY`, `PROMOTION_KEY`) | One sold line | | Net of discount; margin in currency; `DATE_KEY` joins `DIM_DATE` |
| `CURATED.DIM_PRODUCT` (`BRAND_KEY`, `SUPPLIER_KEY`, `CATEGORY`, `CLASS`) | Product hierarchy | | Category and class drive every peer comparison |
| `CURATED.DIM_CUSTOMER` (`SEGMENT_KEY`, `LOYALTY_TIER`, `STATE`) | Who bought | | The investigator's segment test needs a guest vs member split |
| `ANALYTICS.FORECAST_REPLENISHMENT_SUPPLIER_DC` (`ORDER_DATE`, `EXPECTED_DELIVERY_DATE`, `ACTUAL_DELIVERY_DATE`, `ORDERED_UNITS`, `DELIVERED_UNITS`, `IS_ON_TIME`, `IS_IN_FULL`, `IS_DIFOT`, `IS_RUSH_ORDER`) | PO lines from supplier to DC | | DIFOT and the "ours vs theirs" split come from here |
| `ANALYTICS.DEMAND_OVERRIDE` (`OVERRIDE_ID`, `BRAND_NAME`, `CLASS`, `FISCAL_WEEK`, `FACTOR`, `ENTERED_BY`, `REVIEW_BY`, `STATUS`) | Manual uplifts in the demand feed | | The spike story depends on it |
| `ANALYTICS.DT_COMPETITIVE_POSITION` (`AVG_PRICE_GAP_PCT`) | Shelf price gap to competitors by product and week | | Used for the price argument and the competitor test |
| `ANALYTICS.NEGOTIATION_SETTING` | The negotiation rules | | Edit in Settings, not here |

## 6. Validate

- Reconcile the dashboard's 28-day revenue and margin, and one brand's FY-to-date sales, with a report you already trust.
- Pick one supplier and check DIFOT against your scorecard for the same weeks, and look at a few lines the app calls "ours".
- Change a negotiation rule (for example, Balanced target 60% to 50%), rebuild the brief, and check every ask moved by that share.
- Ask the Brand Investigator about a brand you know well and read its "What was tested" table: every verdict should hold up.
- Before anyone uses it for a real meeting, confirm every AI answer shows **figures verified**.
