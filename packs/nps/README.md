# Customer Sentiment Health: NPS Root Cause

Help an NPS analyst see where customer sentiment is breaking, explain why with the operational data behind it, and find the stores likely to break next.

**[See the landing page](https://jar-ry.github.io/sfguide-customer-sentiment-health/)** · **[Try it in your browser](https://jar-ry.github.io/sfguide-customer-sentiment-health/try/)** (sample data, no account)

![The NPS Investigator splits the NSW fall exactly and tests each operational cause](docs/images/nps-03-investigate.png)

> An illustrative example on synthetic data, not a production solution and not official Snowflake software. Brand and company names are used for illustration and belong to their owners; every survey, review and comment here is synthetic and describes no real company or person.

## What's inside

| Screen | What you do there | Snowflake behind it |
|---|---|---|
| Pulse | National NPS for the week, the themes customers raise against their baseline, and any sentiment break | SQL over voice already read by Cortex AI |
| State map | Where NPS is falling, and each state's top theme | SQL over weekly NPS counts |
| NPS Investigator | Ask why NPS moved; watch the fall get split exactly and each operational cause get tested | A Cortex Agent with procedure tools, Cortex Analyst on a semantic view and Cortex Search over the comments |
| Store 360 | One store's NPS, themes, supply status and verbatims | SQL over voice, supply status and stores |
| Risk radar | The stores most likely to have a sentiment break in the next six weeks, with the drivers | A Snowflake ML classification model trained in your account |

Every AI answer is checked: the app compares each figure in it with the tool results and shows **figures verified** or the ones it couldn't match.

## Prerequisites

- A Snowflake account with Cortex Agents, Cortex Search and Snowflake ML functions, and `claude-sonnet-4-6` served in your region (or cross-region inference allowed; see the comment in `sql/setup.sql`).
- `ACCOUNTADMIN` once, for the role, warehouse and Git integration in step 1 of `sql/setup.sql`. Everything else runs as the pack's own role.
- For the app: Node.js 20 or later.
- Tested with Snowflake (December 2026), Next.js 14.2 and Node 22.

## Quick start (sample mode, no account)

```bash
git clone https://github.com/jar-ry/sfguide-customer-sentiment-health.git
cd sfguide-customer-sentiment-health
npm ci
npm run dev
```

Open http://localhost:3000. With no Snowflake connection configured, the app starts in **Sample** mode: every page reads recorded responses in `samples/`, and AI answers are recorded runs labelled **Sample AI response**. Only the suggested questions have recorded answers.

## Run it live

1. In a Snowsight worksheet, run [`sql/setup.sql`](sql/setup.sql) top to bottom. It loads the data from this repository through a Git repository object, and trains the risk model (about two minutes).
2. Copy `.env.example` to `.env.local` and fill in:

   ```bash
   SNOWFLAKE_ACCOUNT=<your account identifier, e.g. MYORG-MYACCOUNT>
   SNOWFLAKE_USER=<your user>
   SNOWFLAKE_ROLE=SFGUIDE_CUSTOMER_SENTIMENT_ROLE
   SNOWFLAKE_WAREHOUSE=SFGUIDE_CUSTOMER_SENTIMENT_WH
   # Recommended: a programmatic access token, so agent answers stream with live progress.
   SNOWFLAKE_TOKEN=<programmatic access token>
   ```

   Without `SNOWFLAKE_TOKEN` the app signs in through your browser (SSO), and agent answers arrive in one piece when the run ends.
3. `npm run dev`, then pick **Live** in the sidebar.

The hosted example on GitHub Pages is always in sample mode.

## Objects created

| Object | Name |
|---|---|
| Role | `SFGUIDE_CUSTOMER_SENTIMENT_ROLE`, granted to the user who runs setup |
| Warehouse | `SFGUIDE_CUSTOMER_SENTIMENT_WH`, XSMALL, auto-suspend 60 s |
| API integration | `SFGUIDE_CUSTOMER_SENTIMENT_GIT` (Git over HTTPS, `https://github.com/jar-ry/` only) |
| Database | `SFGUIDE_CUSTOMER_SENTIMENT`, with schemas `CURATED`, `ANALYTICS`, `SENTIMENT`, `APP` |
| Tables | 22, loaded from `data/*.parquet` (about 81,000 rows) |
| Views and functions | 7 views, 2 functions (the voice clock) |
| Procedures | 4: the NPS split, the evidence, the cause tests, and the risk scoring |
| Semantic view | `SENTIMENT.SV_SENTIMENT_HEALTH` |
| Cortex Search | `SENTIMENT.NPS_VOICE_SEARCH`, over the comments |
| ML model | `SENTIMENT.STORE_SENTIMENT_RISK_MODEL` (`SNOWFLAKE.ML.CLASSIFICATION`), trained by setup |
| Cortex Agent | `SENTIMENT.NPS_INVESTIGATOR_AGENT` |
| Git repository and stage | `APP.REPO`, `APP.DATA` |

[`sql/cleanup.sql`](sql/cleanup.sql) drops all of it.

## Expected cost and time

- **Setup:** about 6 minutes on an XSMALL warehouse, most of it training the risk model, plus a small serverless file copy and the search service's first index.
- **Running:** pages run short queries on the XSMALL warehouse, which suspends after 60 seconds idle. Each agent run is a Cortex AI call billed by tokens and takes 30–90 seconds. The search service refreshes daily and bills for the warehouse time and its serving. Check `SNOWFLAKE.ACCOUNT_USAGE.CORTEX_FUNCTIONS_USAGE_HISTORY` after a session to see what yours cost.

## Known limitations

- The data is a fixed snapshot: the voice clock is 7 May 2026, and the week of 4 May is partial. Dates in the app are relative to that, not to today.
- The comments are synthetic, built on real purchases, stores and dates; Cortex AI's reading of them ships with the data.
- Store supply status is modelled from stock alerts.
- The risk model is retrained in your account, so its probabilities can differ slightly from the sample's; the bands are ranks, which is why they stay stable. The holdout metrics shown are from the demo's training run until you rescore.
- Live mode runs the app on your machine; this pack doesn't deploy it into Snowflake.
- In sample mode only the suggested questions have recorded answers.
- Agent wording varies run to run; the figures come from the tools and are checked.

## Customize with Cortex Code

- "Explain how NPS is computed here and how the investigator splits a change between segments. Don't change anything."
- "Map my survey, review and care-contact tables onto SENTIMENT.CUSTOMER_VOICE as a view, and propose a validation plan first."
- "Add a cause test for delivery delays using my carrier scan data, then rerun the WA question and compare."

For the full walkthrough, see [BUILD-GUIDE.md](BUILD-GUIDE.md).

## How it works

- NPS is always rebuilt from promoter and detractor counts, never averaged, so every split adds up to the change.
- The investigator sizes the move, finds where it is, then tests each operational cause against the data: stores short of a brand, a campaign promoting what stores can't sell, the supplier, DC inbound, competitor prices, the website and product quality.
- The risk radar is a gradient-boosted classifier trained on store-weeks that broke before; it scores the six weeks after the voice clock from live supply status.
- The app checks every figure an AI answer writes against the tool results before showing it.

More in [BUILD-GUIDE.md](BUILD-GUIDE.md).

## License and disclaimer

Apache 2.0; see [LICENSE](LICENSE) and [LEGAL.md](LEGAL.md). This is an illustrative example, not an official Snowflake product, and it is not supported by Snowflake Support. Running it in your account uses Snowflake credits and storage that you pay for. AI output can be wrong; check it before you rely on it.

Owner: Jarry Chen ([@jar-ry](https://github.com/jar-ry)) · Last reviewed: December 2026
