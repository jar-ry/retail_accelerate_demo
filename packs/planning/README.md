# Merchandise Planning: Budget Gaps to Costed Scenarios

Help a merchandise planner find out whether a department is really behind or the budget was wrong, then cost the fixes (a range cut, a price move, more options) in a sandbox and approve one as a versioned forecast.

**[See the landing page](https://jar-ry.github.io/sfguide-merch-plan-scenarios/)** · **[Try it in your browser](https://jar-ry.github.io/sfguide-merch-plan-scenarios/try/)** (sample data, no account)

![The Plan Investigator's root cause for Prams & Strollers: a uniform, volume-led gap with the traded weeks on forecast](docs/images/pln-02-investigate.png)

> An illustrative example on synthetic data, not a production solution and not official Snowflake software. Brand and supplier names are used for illustration and belong to their owners; every plan, sales, stock and margin figure is synthetic and describes no real company.

## What's inside

| Screen | What you do there | Snowflake behind it |
|---|---|---|
| Dashboard | The F27 H1 plan against budget, the buy position and the exceptions, each with an "Investigate why" | SQL views over the merchandise financial plan (MFP) and open-to-buy |
| MFP by hierarchy | Drill from division to department to class, by month, on sales, margin, price and range | Views over `ANALYTICS.FACT_MFP_PLAN` |
| Weekly grid | Edit a class's weekly forecast; every change is audited | `FACT_MFP_WEEKLY`, a cell audit and a write procedure |
| Plan Investigator | Ask why a department or class is behind budget; get the cause and what was ruled out | A Cortex Agent with procedure tools over the plan, the buy and supplier POs |
| Scenario Builder | Ask for GP or a range cut; get costed options with guardrails, written as drafts | A Cortex Agent over the goal-seek and range-rationalisation solvers |
| Sandbox and Decisioning | Compare drafts on sales, GP, GP rate and stock; approve one as the next forecast version | Stored procedures; versioned forecast tables |
| Open-to-buy | Stock, on-order, cover against target and buying capacity by department and class | Views over weekly OTB positions |
| Supplier Commitments | Purchase orders by supplier, with the late ones | `ANALYTICS.FACT_SUPPLIER_COMMITMENT` |
| Planning Insights, AI Assessment, Merch Agent | A written read of the plan, a monthly review to your SOP, and text-to-SQL questions | Cortex AI_COMPLETE, a semantic view and Cortex Search |
| Plan History & Audit | Every approved version and every cell change, with who and why | Version and audit tables |

Every AI answer is checked: the app compares each figure in it with the tool results and shows **figures verified** or the ones it couldn't match.

## Prerequisites

- A Snowflake account with Cortex Agents, and `claude-sonnet-4-6` served in your region (or cross-region inference allowed; see the comment in `sql/setup.sql`).
- `ACCOUNTADMIN` once, for the role, warehouse and Git integration in step 1 of `sql/setup.sql`. Everything else runs as the pack's own role.
- For the app: Node.js 20 or later.
- Tested with Snowflake (December 2026), Next.js 14.2 and Node 22.

## Quick start (sample mode, no account)

```bash
git clone https://github.com/jar-ry/sfguide-merch-plan-scenarios.git
cd sfguide-merch-plan-scenarios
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
   SNOWFLAKE_ROLE=SFGUIDE_MERCH_PLAN_ROLE
   SNOWFLAKE_WAREHOUSE=SFGUIDE_MERCH_PLAN_WH
   # Recommended: a programmatic access token, so agent answers stream with live progress.
   SNOWFLAKE_TOKEN=<programmatic access token>
   ```

   Without `SNOWFLAKE_TOKEN` the app signs in through your browser (SSO), and agent answers arrive in one piece when the run ends.
3. `npm run dev`, then pick **Live** in the sidebar.

The Scenario Builder and the Prompt tab write DRAFT scenarios; approving one writes a new forecast version, and grid edits change the forecast. To go back to the shipped data, run `sql/cleanup.sql` and `sql/setup.sql` again.

The hosted example on GitHub Pages is always in sample mode.

## Objects created

| Object | Name |
|---|---|
| Role | `SFGUIDE_MERCH_PLAN_ROLE`, granted to the user who runs setup |
| Warehouse | `SFGUIDE_MERCH_PLAN_WH`, XSMALL, auto-suspend 60 s |
| API integration | `SFGUIDE_MERCH_PLAN_GIT` (Git over HTTPS, `https://github.com/jar-ry/` only) |
| Database | `SFGUIDE_MERCH_PLAN`, with schemas `ANALYTICS`, `AI`, `APP` |
| Tables | 23, loaded from `data/*.parquet` (about 142,000 rows) |
| Views and a function | 15 views, `PLANNING_SETTING_NUM()` |
| Procedures | 19: the scenario solvers, approval and audit, the agents' evidence and tests, insights and the assessment |
| Semantic view and search | `ANALYTICS.MERCH_PLANNING_VIEW`, `ANALYTICS.MERCH_OPTION_SEARCH` |
| Cortex Agents | `AI.PLAN_INVESTIGATOR_AGENT`, `AI.PLAN_BUILDER_AGENT`, `AI.MERCH_PLANNING_AGENT` |
| Git repository and stage | `APP.REPO`, `APP.DATA` |

[`sql/cleanup.sql`](sql/cleanup.sql) drops all of it.

## Expected cost and time

- **Setup:** about 5 minutes on an XSMALL warehouse, plus a small serverless file copy and the Cortex Search service's first build.
- **Running:** pages run short queries on the XSMALL warehouse, which suspends after 60 seconds idle. Each agent run is a Cortex AI call billed by tokens and takes 30–120 seconds. The Cortex Search service refreshes on a target lag and uses a little warehouse time while it does. Check `SNOWFLAKE.ACCOUNT_USAGE.CORTEX_FUNCTIONS_USAGE_HISTORY` after a session to see what yours cost.

## Known limitations

- The plan is a fixed snapshot: F27 H2 (July to December 2026) is trading in flight with actuals to 17 August 2026, and the plan horizon is F27 H1 (January to June 2027). Dates in the app are relative to those, not to today.
- Every plan, open-to-buy and option figure is generated; each class's selling price is its average on the synthetic tills, so units read like the tills.
- The solvers' assumptions (price elasticity, demand transfer, new-option ramp, cannibalisation) are settings in `ANALYTICS.PLANNING_SETTING`, not fitted models.
- The AI Assessment covers the merchandise plan only; the full demo's category and vendor sections are left out of this pack.
- Live mode runs the app on your machine; this pack doesn't deploy it into Snowflake.
- In sample mode only the suggested questions have recorded answers, and nothing you write is saved.
- Agent wording varies run to run; the figures come from the tools and are checked.

## Customize with Cortex Code

- "Explain how GOAL_SEEK_GP builds its two options, and which tables and settings each number comes from. Don't change anything."
- "Map my merchandise financial plan and open-to-buy tables onto this pack's ANALYTICS tables as views, and propose a validation plan first."
- "Change the price elasticity and demand transfer in PLANNING_SETTING to my values, rerun the Single Stroller goal seek and show me what moved."

For the full walkthrough, see [BUILD-GUIDE.md](BUILD-GUIDE.md).

## How it works

- The solvers compute, the agents explain, a person approves. Goal seek and range rationalisation run in SQL and write DRAFT scenarios; only an approval writes a forecast version.
- The Plan Investigator tests every candidate cause (class, month, price against volume, the budget against what has traded, planned decline, late suppliers, the buy, margin) before it names one.
- The app checks every figure an AI answer writes against the tool results before showing it.

More in [BUILD-GUIDE.md](BUILD-GUIDE.md).

## License and disclaimer

Apache 2.0; see [LICENSE](LICENSE) and [LEGAL.md](LEGAL.md). This is an illustrative example, not an official Snowflake product, and it is not supported by Snowflake Support. Running it in your account uses Snowflake credits and storage that you pay for. AI output can be wrong; check it before you rely on it.

Owner: Jarry Chen ([@jar-ry](https://github.com/jar-ry)) · Last reviewed: December 2026
