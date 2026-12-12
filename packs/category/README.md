# Category Performance & Supplier Negotiation

Help a category manager find out why a brand is slipping, spot demand that never sold, and walk into the supplier meeting with asks sized from evidence and written the way their head of department negotiates.

**[See the landing page](https://jar-ry.github.io/sfguide-supplier-negotiation-prep/)** · **[Try it in your browser](https://jar-ry.github.io/sfguide-supplier-negotiation-prep/try/)** (sample data, no account)

![The Brand Investigator traces a demand spike to four planner overrides, with every figure checked](docs/images/cat-03-spike.png)

> An illustrative example on synthetic data, not a production solution and not official Snowflake software. Brand and company names are used for illustration and belong to their owners; every sales, margin and delivery figure is synthetic and describes no real company.

## What's inside

| Screen | What you do there | Snowflake behind it |
|---|---|---|
| Dashboard and category pages | See every brand by growth and margin, then drill into your category | SQL over POS tables (28 days against the same days last year) |
| Brand page | One brand's KPIs, peers, classes, and a warning when reported demand disagrees with the tills | SQL over POS, DIFOT and the demand feed |
| Category Agent | Ask for a figure, or ask *why* a brand moved and watch each cause get tested | Cortex Agents: Cortex Analyst on a semantic view, procedure tools, `data_to_chart` |
| Supplier Meeting | Facts, the battlecard's arguments, a brief sized at the stance you pick, then approve | `AI_COMPLETE` (claude-sonnet-4-6) written to a stored SOP; a Cortex Agent that sizes asks with a procedure |
| Settings | The head of department's SOP and the negotiation rules, versioned with who changed what | Snowflake tables and stored procedures |
| Meeting pack | A printable page for the meeting | The same evidence and brief |

Every AI answer is checked: the app compares each figure in it with the tool results and shows **figures verified** or the ones it couldn't match.

## Prerequisites

- A Snowflake account with Cortex Agents and Cortex AI, and `claude-sonnet-4-6` served in your region (or cross-region inference allowed; see the comment in `sql/setup.sql`).
- `ACCOUNTADMIN` once, for the role, warehouse and Git integration in step 1 of `sql/setup.sql`. Everything else runs as the pack's own role.
- For the app: Node.js 20 or later.
- Tested with Snowflake (December 2026), Next.js 14.2 and Node 22.

## Quick start (sample mode, no account)

```bash
git clone https://github.com/jar-ry/sfguide-supplier-negotiation-prep.git
cd sfguide-supplier-negotiation-prep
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
   SNOWFLAKE_ROLE=SFGUIDE_SUPPLIER_NEGOTIATION_ROLE
   SNOWFLAKE_WAREHOUSE=SFGUIDE_SUPPLIER_NEGOTIATION_WH
   # Recommended: a programmatic access token, so agent answers stream with live progress.
   SNOWFLAKE_TOKEN=<programmatic access token>
   ```

   Without `SNOWFLAKE_TOKEN` the app signs in through your browser (SSO), and agent answers arrive in one piece when the run ends.
3. `npm run dev`, then pick **Live** in the sidebar.

The hosted example on GitHub Pages is always in sample mode.

## Objects created

| Object | Name |
|---|---|
| Role | `SFGUIDE_SUPPLIER_NEGOTIATION_ROLE`, granted to the user who runs setup |
| Warehouse | `SFGUIDE_SUPPLIER_NEGOTIATION_WH`, XSMALL, auto-suspend 60 s |
| API integration | `SFGUIDE_SUPPLIER_NEGOTIATION_GIT` (Git over HTTPS, `https://github.com/jar-ry/` only) |
| Database | `SFGUIDE_SUPPLIER_NEGOTIATION`, with schemas `CURATED`, `ANALYTICS`, `AI`, `APP` |
| Tables | 32, loaded from `data/*.parquet` (about 2.2 million rows) |
| Views and a function | 2 views, `SUPPLY_AS_OF()` |
| Procedures | 10, for the evidence, battlecard, brief and settings |
| Semantic view | `ANALYTICS.CATEGORY_INTELLIGENCE_VIEW` |
| Cortex Agents | `AI.CATEGORY_MANAGER_AGENT`, `AI.BRAND_INVESTIGATOR_AGENT`, `AI.NEGOTIATION_BRIEF_AGENT` |
| Git repository and stage | `APP.REPO`, `APP.DATA` |

[`sql/cleanup.sql`](sql/cleanup.sql) drops all of it.

## Expected cost and time

- **Setup:** about 5 minutes. On our test account it used about 80 seconds of XSMALL warehouse time (roughly 0.02 credits) plus a small serverless file copy.
- **Running:** pages run short queries on the XSMALL warehouse, which suspends after 60 seconds idle. Each battlecard or agent run is a Cortex AI call billed by tokens; an agent investigation runs 30–90 seconds. Check `SNOWFLAKE.ACCOUNT_USAGE.CORTEX_FUNCTIONS_USAGE_HISTORY` after a session to see what yours cost.

## Known limitations

- The data is a fixed snapshot: POS ends 7 May 2026 and the supply clock is 11 June 2026. Dates in the app are relative to those, not to today.
- Store stock positions are modelled; sales, margin, promotions and purchase-order lines are synthetic rows.
- The aggregate tables (`DT_*`) are loaded as plain tables, so they don't refresh. On your own data, make them dynamic tables.
- Live mode runs the app on your machine; this pack doesn't deploy it into Snowflake.
- In sample mode only the suggested questions have recorded answers, and nothing you approve or edit is saved.
- Agent wording varies run to run; the figures come from the tools and are checked.

## Customize with Cortex Code

- "Explain this pack's data model: which tables feed the brand page, the battlecard and the negotiation brief. Map it to my schema without changing any objects."
- "Replace the synthetic POS and purchase-order tables with my development tables. Propose a least-privilege role and a validation plan first."
- "Rewrite the Supplier negotiation prep SOP and the negotiation rules for my category, then rebuild one brief and show me what changed."

For the full walkthrough, see [BUILD-GUIDE.md](BUILD-GUIDE.md).

## How it works

- Every page reads the same POS tables, so the dashboard, the brand page and the meeting facts agree.
- The Brand Investigator is a Cortex Agent with procedure tools: it tests market, price and volume, timing, states, classes, segments, supply and competitor price, and keeps a verdict for each.
- The battlecard and the brief read one evidence procedure (`AI.NEGOTIATION_EVIDENCE`); the brief's asks are sized by rules in a table, not by the model.
- The app checks every figure an AI answer writes against the tool results before showing it.

More in [BUILD-GUIDE.md](BUILD-GUIDE.md).

## License and disclaimer

Apache 2.0; see [LICENSE](LICENSE) and [LEGAL.md](LEGAL.md). This is an illustrative example, not an official Snowflake product, and it is not supported by Snowflake Support. Running it in your account uses Snowflake credits and storage that you pay for. AI output can be wrong; check it before you rely on it.

Owner: Jarry Chen ([@jar-ry](https://github.com/jar-ry)) · Last reviewed: December 2026
