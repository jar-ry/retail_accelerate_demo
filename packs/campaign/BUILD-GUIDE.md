# Build guide

How this pack is put together, how its numbers are defined, and how to make it your own with Cortex Code (CoCo). Commands, the object list and limitations are in the [README](README.md).

## 1. Outcome and users

A campaign manager runs CRM campaigns for a retailer's loyalty members (here, Baby Mart's). They need to answer, from one set of numbers:

| Question | Where it's answered | Decision |
|---|---|---|
| Which campaigns are working, against a holdout? | Overview, Performance | Where to spend the rest of the budget |
| Why is this one not working? | Campaign Investigator | Pause, suppress or retarget |
| Who should the next one go to, and is it worth an offer? | Campaign Builder | The audience, the offer and the dates |
| What should we run next? | Ideas | Which idea to accept |
| What did we learn? | Learnings | What the next campaign reuses |

## 2. Architecture

```mermaid
flowchart LR
  subgraph data [Synthetic data, data/*.parquet]
    cust[Customers, features, contact history]
    cmp[Campaigns, audiences, events, offers]
    voice[Replies, reviews, surveys]
  end
  cust --> campaign[CAMPAIGN tables and views]
  cmp --> campaign
  voice --> campaign
  campaign --> sv[Semantic views: results, signals, voice]
  campaign --> search[Cortex Search CMP_VOICE_SEARCH]
  campaign --> procs[Procedures: SIZE_AUDIENCE, CHECK_CAMPAIGN_GUARDRAILS, ESTIMATE_LIFT, CREATE_CAMPAIGN_DRAFT, CAMPAIGN_EVIDENCE, TEST_HYPOTHESIS]
  sv --> builder[CAMPAIGN_BUILDER_AGENT]
  procs --> builder
  sv --> inv[CAMPAIGN_INVESTIGATOR_AGENT]
  search --> inv
  procs --> inv
  builder --> app[Next.js app]
  inv --> app
  campaign --> app
  app --> sim[SIMULATE_CAMPAIGN]
  sim --> campaign
```

| Capability | Where it's used |
|---|---|
| Cortex Agents | Two agents. The builder sizes and checks a campaign (and writes ideas in ideas mode); the investigator tests why a campaign under-performs |
| Cortex Analyst on semantic views | Text-to-SQL over campaign results, customer signals and customer voice |
| Cortex Search | The investigator reads what members actually said in replies, reviews and surveys |
| Stored procedures as agent tools | Audience sizing, guardrails, the lift estimate and the hypothesis tests are SQL: the numbers never come from the model |
| `AI_SENTIMENT`, `AI_CLASSIFY` | Read every reply, review and survey for sentiment and theme when the data was built; `ENRICH_VOICE` reads new replies the same way |
| Git repository object | `sql/setup.sql` loads `data/` straight from this repository |

**How the AI is kept honest.** The app re-computes every number on an idea card and checks every figure in an agent answer against the tool results (`src/lib/ai/grounded.ts`), and marks any it can't match. Learnings are templated from the holdout results, not written by a model.

**Approval.** The builder saves a draft. Nothing goes to members until a person locks the audience and approves the campaign, and even then the pack simulates the sends rather than making them.

## 3. KPIs

| KPI | Definition | Formula in the code | Source | Screen |
|---|---|---|---|---|
| Lift | Treated conversion rate minus the holdout's, in points | `(conv_t / n_t − conv_h / n_h) × 100`; 95% interval from the normal approximation to a difference of two proportions | `CAMPAIGN.AUDIENCE_MEMBER`, `CAMPAIGN_EVENT` (`src/lib/campaign/stats.ts`) | Overview, Performance |
| Significant | The interval excludes zero | `lo > 0 or hi < 0` | same | Performance |
| Incremental conversions | Conversions the campaign caused | `treated members × lift` | same | Overview, Performance |
| Uplift quadrant | How a kind of member responds | from past campaigns' cell lift, shrunk towards the pooled lift by holdout size: lift ≥ 1.0 pt `PERSUADABLE`, ≤ −0.5 pt `SLEEPING_DOG`, else holdout rate ≥ 8% `SURE_THING`, else `LOST_CAUSE` | `stats.ts`, `measure.ts` | Builder, Audiences |
| Stock conflict | Treated members whose home store is short of the promoted brand | count of treated, unsuppressed members at stores with `SUPPLY_POSITION.STATUS = 'SHORT'` | `CAMPAIGN.AUDIENCE_MEMBER`, `SUPPLY_POSITION` | Overview alerts, Investigator |
| Monitoring alerts | When a live campaign needs attention | unsubscribes > 0.8%, complaints > 0.2%, bounces > 3% of sends, negative replies > 35% (10 or more replies), spend 15 pts ahead of time, no lift after 7 days | `CAMPAIGN.CMP_SETTING` | Overview, Performance |

The planted stories are described in [data/README.md](data/README.md).

## 4. Build it with CoCo

| Phase | Prompt to CoCo | Done when |
|---|---|---|
| Understand | "Read this repository and explain how lift, the alerts and the uplift quadrants are computed. Don't change anything." | You can name the table behind each number on the Performance page |
| Deploy as-is | "Run sql/setup.sql against my account, then start the app in Live mode with .env.local." | camp-001 shows its stock-conflict alert on the Overview |
| Map your data | "Using the worksheet in BUILD-GUIDE.md section 5, map my customers, contact history and conversions onto the CAMPAIGN schema. Propose views, not copies." | `SIZE_AUDIENCE` returns for one of your segments |
| Adapt the rules | "Change the alert thresholds in CMP_SETTING to my deliverability limits and show which campaigns' alerts change." | The alerts move by the rule you changed |
| Adapt the screens | "Add revenue per treated member to the Performance page, from my order table." | The figure shows and matches a query you trust |
| Govern | "Create a role that can build drafts and run the agents but not approve or launch a campaign." | A second user can build but not launch |
| Validate | "Reconcile one measured campaign's treated and holdout conversion rates with my campaign report." | The rates agree within your rounding |

## 5. Map your data

| Pack table or column | What it means | Your source | Notes |
|---|---|---|---|
| `CAMPAIGN.CUSTOMER_FEATURES` | One row per member: tier, state, home store, child stage, recency, spend, category shares, RFM, what they're due to buy next | | Audiences are filtered on these columns |
| `CAMPAIGN.CUSTOMER_CONTACT` | One row per member: email, SMS and push consent, preferred channel, whether they can be contacted | | Audiences drop members who can't be contacted on the channel |
| `CAMPAIGN.CUSTOMER_SIGNALS` | Life stage, value, affinity, consent and last NPS answer, with no customer key | | What the builder's analyst counts audiences on |
| `CAMPAIGN.CAMPAIGN`, `AUDIENCE`, `AUDIENCE_MEMBER` (`GROUP_CODE` = `TREATED` or `HOLDOUT`) | Campaigns and their randomised holdouts | | Lift needs a holdout drawn at random from the same audience |
| `CAMPAIGN.CAMPAIGN_EVENT` | Sends, opens, clicks, conversions, unsubscribes, complaints, bounces, replies | | Conversions count for both groups, from purchases, not clicks |
| `CAMPAIGN.VOICE_ITEM`, `VOICE_TEXT`, `VOICE_ENRICHMENT` | Replies, reviews and surveys, and the AI's reading of each | | Re-run `ENRICH_VOICE` on new text |
| `CAMPAIGN.SUPPLY_POSITION` | Each store's supply status for a brand | | The stock guardrail and the stock-conflict alert read it |
| `CAMPAIGN.OFFER`, `CHANNEL` | The offer library and channel costs | | The builder only picks offers from here |
| `CAMPAIGN.CMP_SETTING` | Alert thresholds and the demo clock | | Edit these, not the code |

## 6. Validate

- Reconcile one measured campaign's treated and holdout conversion rates with a campaign report you already trust.
- Check that a holdout is a random draw: compare treated and holdout members on tier, state and recency.
- Build a campaign for a brand that is short somewhere and check the stock guardrail blocks or cautions it.
- Ask the investigator about a campaign you know well and read its tests: every verdict should hold up.
- Before anyone acts on it, confirm every AI answer shows **figures verified**.
