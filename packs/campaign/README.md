# Campaign & CRM: Ideas to Measured Lift

Help a campaign manager find out why a live campaign isn't working, build the next one from real customers with the guardrails checked, and measure every campaign against a holdout so it only claims the sales it caused.

**[See the landing page](https://jar-ry.github.io/sfguide-campaign-lift/)** · **[Try it in your browser](https://jar-ry.github.io/sfguide-campaign-lift/try/)** (sample data, no account)

![The Campaign Investigator finds a live campaign sending members to stores that are out of stock](docs/images/cmp-02-investigate.png)

> An illustrative example on synthetic data, not a production solution and not official Snowflake software. Brand and company names are used for illustration and belong to their owners; every customer, sale and response here is synthetic and describes no real company or person.

## What's inside

| Screen | What you do there | Snowflake behind it |
|---|---|---|
| Overview | Every campaign's lift against its randomised holdout, and what needs attention | SQL over campaign events, audiences and the holdout |
| Performance and the Campaign Investigator | Open a campaign, then ask why it's under-performing and watch each cause get tested | A Cortex Agent with procedure tools, Cortex Analyst on semantic views, Cortex Search over customer replies |
| Campaign Builder | Describe a campaign; get an audience sized from real customers, the guardrails, an estimated lift and an offer; save a draft | A Cortex Agent whose tools size audiences, check guardrails and estimate lift in SQL |
| Ideas | Ideas generated from customer signals, each re-sized and guardrail-checked before it reaches the board | The Campaign Builder agent in ideas mode, with the app re-computing every number |
| Audiences, Studio, Offers | The locked audiences, content and channel plans, and the offer library | Snowflake tables; customer voice read by `AI_SENTIMENT` and `AI_CLASSIFY` |
| Learnings | What measured campaigns taught you, from treated-vs-holdout numbers | Templated from the holdout results, not written by a model |

Every AI answer is checked: the app compares each figure in it with the tool results and shows **figures verified** or the ones it couldn't match.

## Prerequisites

- A Snowflake account with Cortex Agents, Cortex Search and Cortex AI, and `claude-sonnet-4-6` served in your region (or cross-region inference allowed; see the comment in `sql/setup.sql`).
- `ACCOUNTADMIN` once, for the role, warehouse and Git integration in step 1 of `sql/setup.sql`. Everything else runs as the pack's own role.
- For the app: Node.js 20 or later.
- Tested with Snowflake (December 2026), Next.js 14.2 and Node 22.

## Quick start (sample mode, no account)

```bash
git clone https://github.com/jar-ry/sfguide-campaign-lift.git
cd sfguide-campaign-lift
npm ci
npm run dev
```

Open http://localhost:3000. With no Snowflake connection configured, the app starts in **Sample** mode: every page reads recorded responses in `samples/`, and AI answers are recorded runs labelled **Sample AI response**. Only the suggested questions have recorded answers.

## Run it live

1. In a Snowsight worksheet, run [`sql/setup.sql`](sql/setup.sql) top to bottom. It loads the data from this repository through a Git repository object; there is nothing to upload.
2. Copy `.env.example` to `.env.local` and fill in:

   ```bash
   SNOWFLAKE_ACCOUNT=<your account identifier, e.g. MYORG-MYACCOUNT>
   SNOWFLAKE_USER=<your user>
   SNOWFLAKE_ROLE=SFGUIDE_CAMPAIGN_LIFT_ROLE
   SNOWFLAKE_WAREHOUSE=SFGUIDE_CAMPAIGN_LIFT_WH
   # Recommended: a programmatic access token, so agent answers stream with live progress.
   SNOWFLAKE_TOKEN=<programmatic access token>
   ```

   Without `SNOWFLAKE_TOKEN` the app signs in through your browser (SSO), and agent answers arrive in one piece when the run ends.
3. `npm run dev`, then pick **Live** in the sidebar.

The hosted example on GitHub Pages is always in sample mode.

## Objects created

| Object | Name |
|---|---|
| Role | `SFGUIDE_CAMPAIGN_LIFT_ROLE`, granted to the user who runs setup |
| Warehouse | `SFGUIDE_CAMPAIGN_LIFT_WH`, XSMALL, auto-suspend 60 s |
| API integration | `SFGUIDE_CAMPAIGN_LIFT_GIT` (Git over HTTPS, `https://github.com/jar-ry/` only) |
| Database | `SFGUIDE_CAMPAIGN_LIFT`, with schemas `CURATED`, `ANALYTICS`, `CAMPAIGN`, `APP` |
| Tables | 33, loaded from `data/*.parquet` (about 1.2 million rows) |
| Views and functions | 5 views, 6 functions (the demo clock, campaign tracking, relevance and recency rules) |
| Procedures | 9: audience sizing, guardrails, lift estimate, drafts, the investigator's evidence and tests, and the campaign simulator |
| Semantic views | `CAMPAIGN.SV_CAMPAIGN_RESULTS`, `SV_CUSTOMER_SIGNALS`, `SV_CUSTOMER_VOICE` |
| Cortex Search | `CAMPAIGN.CMP_VOICE_SEARCH`, over customer replies, reviews and surveys |
| Cortex Agents | `CAMPAIGN.CAMPAIGN_BUILDER_AGENT`, `CAMPAIGN.CAMPAIGN_INVESTIGATOR_AGENT` |
| Git repository and stage | `APP.REPO`, `APP.DATA` |

[`sql/cleanup.sql`](sql/cleanup.sql) drops all of it.

## Expected cost and time

- **Setup:** about 5 minutes on an XSMALL warehouse, plus a small serverless file copy and the search service's first index.
- **Running:** pages run short queries on the XSMALL warehouse, which suspends after 60 seconds idle. Each agent run is a Cortex AI call billed by tokens and takes 30–90 seconds. The search service refreshes daily and bills for the warehouse time and its serving. Check `SNOWFLAKE.ACCOUNT_USAGE.CORTEX_FUNCTIONS_USAGE_HISTORY` after a session to see what yours cost.

## Known limitations

- The data is a fixed snapshot: the campaign clock is 7 May 2026. Dates in the app are relative to it, not to today.
- Customers, contacts, responses and replies are synthetic; replies were read by Cortex AI when the data was built, and that reading ships with the data.
- A campaign you launch is simulated (`CAMPAIGN.SIMULATE_CAMPAIGN`) from a response model, not sent to anyone.
- Live mode runs the app on your machine; this pack doesn't deploy it into Snowflake, and it sends no messages.
- In sample mode only the suggested questions have recorded answers, and nothing you save is kept.
- Agent wording varies run to run; the figures come from the tools and are checked.

## Customize with Cortex Code

- "Explain how a campaign's lift is measured against its holdout, and which tables each number on the Performance page comes from. Don't change anything."
- "Map my customer, contact-history and response tables onto the CAMPAIGN schema as views, and propose a validation plan first."
- "Add a guardrail that blocks any audience with more than 10% of members contacted in the last 7 days, then rebuild a campaign and show me what changed."

For the full walkthrough, see [BUILD-GUIDE.md](BUILD-GUIDE.md).

## How it works

- Every campaign has a randomised holdout, and lift is treated against holdout, so a campaign can't claim sales that would have happened anyway.
- The builder's agent proposes; its tools size the audience, check the guardrails (stock shortfalls, brand sentiment, overlapping campaigns, contact fatigue, ideas already rejected) and estimate the lift in SQL. A draft changes nothing until a person approves it.
- The investigator tests causes against the data, one dimension at a time: stock at members' home stores, price complaints, channel, state, recency, segment, child stage, loyalty, need and persuadability.
- The app checks every figure an AI answer writes against the tool results before showing it.

More in [BUILD-GUIDE.md](BUILD-GUIDE.md).

## License and disclaimer

Apache 2.0; see [LICENSE](LICENSE) and [LEGAL.md](LEGAL.md). This is an illustrative example, not an official Snowflake product, and it is not supported by Snowflake Support. Running it in your account uses Snowflake credits and storage that you pay for. AI output can be wrong; check it before you rely on it.

Owner: Jarry Chen ([@jar-ry](https://github.com/jar-ry)) · Last reviewed: December 2026
