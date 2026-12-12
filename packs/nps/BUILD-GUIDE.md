# Build guide

How this pack is put together, how its numbers are defined, and how to make it your own with Cortex Code (CoCo). Commands, the object list and limitations are in the [README](README.md).

## 1. Outcome and users

An NPS analyst owns the voice of the customer for a retailer (here, Baby Mart's 60 stores). They need to answer, from one set of numbers:

| Question | Where it's answered | Decision |
|---|---|---|
| Is sentiment breaking anywhere this week? | Pulse | Whether to investigate |
| Where is it, and what are customers saying? | State map, Store 360 | Which state or store to look at |
| What's the operational cause? | NPS Investigator | Which team owns the fix |
| Which stores break next? | Risk radar | Where to act before customers complain |

## 2. Architecture

```mermaid
flowchart LR
  subgraph data [Synthetic data, data/*.parquet]
    voice[Surveys, reviews, care, social, replies]
    ops[Store supply status, PO lines, DIFOT, campaigns, competitor prices]
  end
  voice --> sentiment[SENTIMENT tables and views]
  ops --> analytics[ANALYTICS and CURATED tables]
  analytics --> sentiment
  sentiment --> sv[Semantic view SV_SENTIMENT_HEALTH]
  sentiment --> search[Cortex Search NPS_VOICE_SEARCH]
  sentiment --> procs[Procedures: NPS_ANALYSIS, NPS_EVIDENCE, TEST_NPS_CAUSE]
  sv --> agent[NPS_INVESTIGATOR_AGENT]
  search --> agent
  procs --> agent
  sentiment --> model[ML model STORE_SENTIMENT_RISK_MODEL]
  model --> score[SCORE_STORE_RISK]
  agent --> app[Next.js app]
  score --> app
  sentiment --> app
```

| Capability | Where it's used |
|---|---|
| Cortex Agents | The NPS Investigator sizes a move, locates it and tests causes |
| Cortex Analyst on a semantic view | Text-to-SQL over weekly NPS counts, themes and stores |
| Cortex Search | The agent reads what customers actually wrote |
| Stored procedures as agent tools | The exact split of an NPS change and every cause test are SQL: the numbers never come from the model |
| `SNOWFLAKE.ML.CLASSIFICATION` | The risk radar's model, trained by setup and scored by `SCORE_STORE_RISK` |
| Git repository object | `sql/setup.sql` loads `data/` straight from this repository |

**How the AI is kept honest.** A cause is only CONFIRMED when the tool's test passes (for a segment: it holds at least half the fall, fell at least 10 points more than the rest, is under 60% of the baseline responses, and the fall is at least 3 points). Every answer goes back through the app, which matches each figure against the tool results (`src/lib/ai/grounded.ts`) and marks any it can't match.

**Read only.** The investigator recommends; its actions name an owner team but change nothing.

## 3. KPIs

| KPI | Definition | Formula in the code | Source | Screen |
|---|---|---|---|---|
| NPS | Promoters minus detractors, as a share of survey responses | `100 × (promoters − detractors) / responses`, always from counts | `SENTIMENT.HEALTH_WEEKLY` | Pulse, map, Store 360 |
| Contribution to a change | Each segment's share of an NPS move | `100 × (P − D)_i / R`, window against the same baseline, so the parts add up to the change | `SENTIMENT.NPS_ANALYSIS` | NPS Investigator |
| Baseline | What the window is compared with | the four weeks before a one-week window, eight before a four-week one | `src/lib/sentiment/handlers.ts` | Pulse, map |
| Theme against baseline | How much more a theme is raised | mentions in the window over the baseline rate | `SENTIMENT.CUSTOMER_VOICE` | Pulse |
| Store NPS | One store's NPS | over four weeks (about three surveys a week per store); a single store needs 30 surveys before a test can confirm | `HEALTH_WEEKLY`, `TEST_NPS_CAUSE` | Store 360 |
| Sentiment break | A store-week with far more negative voice than usual | negative items ≥ max(4, 3 × the store's norm over weeks T−9 to T−2) | `SENTIMENT.RISK_FEATURES` | Risk radar |
| Risk band | How likely a store is to break | the model's probability, banded by rank with a floor (CRITICAL is the top 3% and at least 0.1) | `STORE_RISK_FORECAST` | Risk radar |

The planted stories are described in [data/README.md](data/README.md).

## 4. Build it with CoCo

| Phase | Prompt to CoCo | Done when |
|---|---|---|
| Understand | "Read this repository and explain how NPS, the change split and the cause tests are computed. Don't change anything." | You can name the procedure behind each verdict |
| Deploy as-is | "Run sql/setup.sql against my account, then start the app in Live mode with .env.local." | Pulse shows the NSW sentiment break |
| Map your data | "Using the worksheet in BUILD-GUIDE.md section 5, map my survey and review tables onto SENTIMENT.CUSTOMER_VOICE. Propose views, not copies." | `NPS_ANALYSIS` returns for one of your states |
| Add a cause | "Add a cause test for delivery delays from my carrier data to TEST_NPS_CAUSE, and tell the agent when to use it." | The WA question tests it |
| Adapt the screens | "Add a tile to Pulse for complaints per 1,000 transactions." | The tile shows and matches a query you trust |
| Govern | "Create a read-only role for store managers that can open Store 360 for their state only." | A second user sees only their stores |
| Validate | "Reconcile last month's national NPS with my survey platform's report." | The numbers agree within your rounding |

## 5. Map your data

| Pack table or column | What it means | Your source | Notes |
|---|---|---|---|
| `SENTIMENT.CUSTOMER_VOICE` (`EVENT_DATE`, `SOURCE`, `STORE_CODE`, `STATE`, `CATEGORY`, `BRAND_NAME`, `NPS_SCORE`, `NPS_CLASS`, `THEME`, `IS_NEGATIVE`, `VOICE_TEXT`) | One survey answer, review, care contact, social post or reply, already read for sentiment and theme | | Read new text with `AI_SENTIMENT` and `AI_CLASSIFY` |
| `SENTIMENT.HEALTH_WEEKLY` | Promoter, passive and detractor counts by week, store, category and tier | | Rebuild it from `CUSTOMER_VOICE`; never store NPS itself |
| `ANALYTICS.SUPPLY_POSITION` | Each store's supply status for a brand | | The stock test reads it |
| `ANALYTICS.FORECAST_REPLENISHMENT_SUPPLIER_DC`, `DT_SUPPLIER_DIFOT` | PO lines and supplier DIFOT | | The supplier and DC inbound tests read them |
| `ANALYTICS.CAMPAIGN` | The campaign calendar | | The campaign test checks what was promoted where |
| `CURATED.FACT_COMPETITOR_PRICING` | Competitor shelf prices | | The price test |

## 6. Validate

- Reconcile a month of national and state NPS with your survey platform.
- Read 20 comments in one theme and check the AI's theme and sentiment agree with you.
- Ask the investigator about a fall you already understand and read its tests: every verdict should hold up.
- Retrain the risk model on your data and compare its holdout AUC with the one shown; check last month's flagged stores against what happened.
- Before anyone acts on it, confirm every AI answer shows **figures verified**.
