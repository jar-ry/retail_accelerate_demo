# Supply Chain: Stockout Recovery & Supplier DIFOT

Help a supply chain planner get a short brand back on shelf: see where stock is running out and why, cost each way back to cover, approve one, and find out whether a supplier's delivery misses are really theirs.

**[See the landing page](https://jar-ry.github.io/sfguide-stockout-recovery/)** · **[Try it in your browser](https://jar-ry.github.io/sfguide-stockout-recovery/try/)** (sample data, no account)

![The Stockout Recovery agent costs three ways back to cover against doing nothing, and recommends one](docs/images/sup-03-recovery.png)

> An illustrative example on synthetic data, not a production solution and not official Snowflake software. Brand and company names are used for illustration and belong to their owners; every sales, stock and delivery figure is synthetic and describes no real company.

## What's inside

| Screen | What you do there | Snowflake behind it |
|---|---|---|
| Replenishment dashboard | Weeks of cover by brand across the network, critical and overstocked brands first | SQL over stock, purchase orders and POS |
| Alerts | The critical stock alerts, each with its cause | SQL over the alert and PO tables |
| Stockout Recovery | Ask for a brand back on shelf; get a transfer, a PO and both, costed against doing nothing; approve one | A Cortex Agent with procedure tools that compute every option; an approval procedure |
| DIFOT Investigator | Ask which suppliers miss the delivery target, and whether each miss is theirs or yours | A Cortex Agent that tests causes with procedures over PO lines |
| Customer Demand | Reported demand against the tills, by brand, SKU and store, with any planner override named | SQL over the demand feed, overrides and POS |
| DC operations and planning | Capacity, inbound, outbound, workforce, lead times and overtrading | SQL over DC and PO tables |

Every AI answer is checked: the app compares each figure in it with the tool results and shows **figures verified** or the ones it couldn't match.

## Prerequisites

- A Snowflake account with Cortex Agents, and `claude-sonnet-4-6` served in your region (or cross-region inference allowed; see the comment in `sql/setup.sql`).
- `ACCOUNTADMIN` once, for the role, warehouse and Git integration in step 1 of `sql/setup.sql`. Everything else runs as the pack's own role.
- For the app: Node.js 20 or later.
- Tested with Snowflake (December 2026), Next.js 14.2 and Node 22.

## Quick start (sample mode, no account)

```bash
git clone https://github.com/jar-ry/sfguide-stockout-recovery.git
cd sfguide-stockout-recovery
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
   SNOWFLAKE_ROLE=SFGUIDE_STOCKOUT_RECOVERY_ROLE
   SNOWFLAKE_WAREHOUSE=SFGUIDE_STOCKOUT_RECOVERY_WH
   # Recommended: a programmatic access token, so agent answers stream with live progress.
   SNOWFLAKE_TOKEN=<programmatic access token>
   ```

   Without `SNOWFLAKE_TOKEN` the app signs in through your browser (SSO), and agent answers arrive in one piece when the run ends.
3. `npm run dev`, then pick **Live** in the sidebar.

Approving a recovery changes the data (it books the transfer and the PO and moves the stores from SHORT to LOW). **Reset demo** on the Stockout Recovery page undoes every approval.

The hosted example on GitHub Pages is always in sample mode.

## Objects created

| Object | Name |
|---|---|
| Role | `SFGUIDE_STOCKOUT_RECOVERY_ROLE`, granted to the user who runs setup |
| Warehouse | `SFGUIDE_STOCKOUT_RECOVERY_WH`, XSMALL, auto-suspend 60 s |
| API integration | `SFGUIDE_STOCKOUT_RECOVERY_GIT` (Git over HTTPS, `https://github.com/jar-ry/` only) |
| Database | `SFGUIDE_STOCKOUT_RECOVERY`, with schemas `CURATED`, `ANALYTICS`, `AI`, `APP` |
| Tables | 31, loaded from `data/*.parquet` (about 2.1 million rows) |
| Views and a function | 2 views, `SUPPLY_AS_OF()` |
| Procedures | 7: stockout evidence, the recovery solver, approve and reset, and the DIFOT evidence and tests |
| Cortex Agents | `AI.SUPPLY_RECOVERY_AGENT`, `AI.SUPPLIER_DIFOT_AGENT` |
| Git repository and stage | `APP.REPO`, `APP.DATA` |

[`sql/cleanup.sql`](sql/cleanup.sql) drops all of it.

## Expected cost and time

- **Setup:** about 5 minutes on an XSMALL warehouse, plus a small serverless file copy.
- **Running:** pages run short queries on the XSMALL warehouse, which suspends after 60 seconds idle. Each agent run is a Cortex AI call billed by tokens and takes 30–90 seconds. Check `SNOWFLAKE.ACCOUNT_USAGE.CORTEX_FUNCTIONS_USAGE_HISTORY` after a session to see what yours cost.

## Known limitations

- The data is a fixed snapshot: POS ends 7 May 2026 and the supply clock is 11 June 2026. Dates in the app are relative to those, not to today.
- Store and DC stock positions are modelled from the stock alerts; demand (POS), prices, costs, lead times and supplier fill rates are synthetic rows.
- Transfer cost, the source DC's cover floor and the expedite premium are stated assumptions in `ANALYTICS.SUPPLY_SETTING`, not a rate card.
- The aggregate tables (`DT_*`) are loaded as plain tables, so they don't refresh. On your own data, make them dynamic tables.
- Live mode runs the app on your machine; this pack doesn't deploy it into Snowflake.
- In sample mode only the suggested questions have recorded answers, and nothing you approve is saved.
- Agent wording varies run to run; the figures come from the tools and are checked.

## Customize with Cortex Code

- "Explain how the Stockout Recovery solver costs each option, and which tables each number comes from. Don't change anything."
- "Map my DC stock, store stock and purchase-order tables onto this pack's ANALYTICS tables as views, and propose a validation plan first."
- "Replace the transfer cost and cover floor in SUPPLY_SETTING with my rate card, then rebuild a recovery plan and show me what changed."

For the full walkthrough, see [BUILD-GUIDE.md](BUILD-GUIDE.md).

## How it works

- The solver computes, the agent explains, a person approves. `AI.BUILD_RECOVERY_PLAN` costs every option in SQL and writes a draft; the agent can't approve it.
- The DIFOT Investigator attributes each missed line: to the supplier, or to Baby Mart when the order was sized on a planner override or was a rush order.
- The app checks every figure an AI answer writes against the tool results before showing it.

More in [BUILD-GUIDE.md](BUILD-GUIDE.md).

## License and disclaimer

Apache 2.0; see [LICENSE](LICENSE) and [LEGAL.md](LEGAL.md). This is an illustrative example, not an official Snowflake product, and it is not supported by Snowflake Support. Running it in your account uses Snowflake credits and storage that you pay for. AI output can be wrong; check it before you rely on it.

Owner: Jarry Chen ([@jar-ry](https://github.com/jar-ry)) · Last reviewed: December 2026
