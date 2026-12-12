# Head of Planning: Reconcile, Stress-Test and Sign Off the Plan

Help a head of planning own the number: tie the store plan, the product plan (MFP) and the weekly trading plan (WSSI) together, find out where the plan is soft and why, try a fix in a sandbox, and prove every change to the locked plan has an owner.

**[See the landing page](https://jar-ry.github.io/sfguide-plan-sign-off/)** · **[Try it in your browser](https://jar-ry.github.io/sfguide-plan-sign-off/try/)** (sample data, no account)

![The Planning Investigator separates store mix from rate: QLD plans weaker mostly because of which stores it has](docs/images/hop-03-investigate.png)

> An illustrative example on synthetic data, not a production solution and not official Snowflake software. Brand and supplier names are used for illustration and belong to their owners; every plan, sales and stock figure is synthetic and describes no real company.

## What's inside

| Screen | What you do there | Snowflake behind it |
|---|---|---|
| Overview | The locked plan against the approved baseline, trading to date, the latest estimate, and an AI read of the screen | Views over the planning model; Cortex AI_COMPLETE with every figure checked |
| Store plan | Each store's like-for-like by state, region and format, with recorded reasons, new stores and sandboxes | Store plan tables and weekly phasing views |
| MFP | The product plan by division and department, and whether it adds up to the store plan | `VW_MFP_IDENTITY`, `VW_PLANNING_CHAIN` |
| WSSI | The weekly sales, stock and intake plan, with the latest estimate and planner inputs | `VW_WSSI_GRAIN`, `VW_WSSI_EXTENDED` |
| Range review (TPR) | The range funnel and how credible the committed range is | `VW_RANGE_FUNNEL`, `VW_RANGE_CREDIBILITY` |
| Planning Investigator | Ask why a state, region or the MFP is weak; get mix against rate and what was ruled out | A Cortex Agent with procedure tools over the store plan and the MFP chain |
| Sandbox builder | Ask "what if"; get costed sandbox options with guardrails, and open one | A Cortex Agent over a sandbox engine procedure |
| Approve & lock | The approved baseline, the live plan and every edit since, with its owner, reason and compliance | Approval snapshot, override and amendment tables |
| Ownership and Settings | Who owns each measure, the assumptions, and the AI insight templates | Ownership registry and settings tables |

Every AI answer is checked: the app compares each figure in it with the tool results and shows **figures verified** or the ones it couldn't match.

## Prerequisites

- A Snowflake account with Cortex Agents, and `claude-sonnet-4-6` served in your region (or cross-region inference allowed; see the comment in `sql/setup.sql`).
- `ACCOUNTADMIN` once, for the role, warehouse and Git integration in step 1 of `sql/setup.sql`. Everything else runs as the pack's own role.
- For the app: Node.js 20 or later.
- Tested with Snowflake (December 2026), Next.js 14.2 and Node 22.

## Quick start (sample mode, no account)

```bash
git clone https://github.com/jar-ry/sfguide-plan-sign-off.git
cd sfguide-plan-sign-off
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
   SNOWFLAKE_ROLE=SFGUIDE_PLAN_SIGN_OFF_ROLE
   SNOWFLAKE_WAREHOUSE=SFGUIDE_PLAN_SIGN_OFF_WH
   # Recommended: a programmatic access token, so agent answers stream with live progress.
   SNOWFLAKE_TOKEN=<programmatic access token>
   ```

   Without `SNOWFLAKE_TOKEN` the app signs in through your browser (SSO), and agent answers arrive in one piece when the run ends.
3. `npm run dev`, then pick **Live** in the sidebar.

Edits, sandboxes, comments and approvals write to the data, each in one transaction with its audit row. To go back to the shipped data, run `sql/cleanup.sql` and `sql/setup.sql` again.

The hosted example on GitHub Pages is always in sample mode.

## Objects created

| Object | Name |
|---|---|
| Role | `SFGUIDE_PLAN_SIGN_OFF_ROLE`, granted to the user who runs setup |
| Warehouse | `SFGUIDE_PLAN_SIGN_OFF_WH`, XSMALL, auto-suspend 60 s |
| API integration | `SFGUIDE_PLAN_SIGN_OFF_GIT` (Git over HTTPS, `https://github.com/jar-ry/` only) |
| Database | `SFGUIDE_PLAN_SIGN_OFF`, with schemas `CURATED`, `ANALYTICS`, `HEAD_OF_PLANNING`, `APP` |
| Tables | 45, loaded from `data/*.parquet` (about 515,000 rows) |
| Views | 22, the planning model's identities, phasing, reconciliations and compliance |
| Procedures | 8: the agents' evidence and tests, the sandbox engine, and opening a sandbox |
| Cortex Agents | `HEAD_OF_PLANNING.HOP_INVESTIGATOR_AGENT`, `HEAD_OF_PLANNING.HOP_SANDBOX_AGENT` |
| Git repository and stage | `APP.REPO`, `APP.DATA` |

[`sql/cleanup.sql`](sql/cleanup.sql) drops all of it.

## Expected cost and time

- **Setup:** about 5 minutes on an XSMALL warehouse, plus a small serverless file copy.
- **Running:** pages run short queries on the XSMALL warehouse, which suspends after 60 seconds idle. Each agent run or screen insight is a Cortex AI call billed by tokens; agent runs take 30–120 seconds. Check `SNOWFLAKE.ACCOUNT_USAGE.CORTEX_FUNCTIONS_USAGE_HISTORY` after a session to see what yours cost.

## Known limitations

- The data is a fixed snapshot. The plan half is FY27 H1 (July to December 2026, Baby Mart's fiscal year runs July to June), approved on 27 May 2026; POS actuals run to early May 2026. Dates in the app are relative to those, not to today.
- Sales actuals come from the synthetic tills; stock is modelled, and every row says so (`STOCK_BASIS`).
- The store openings, the post-lock edits and the WSSI planner inputs are seeded examples.
- Live mode runs the app on your machine; this pack doesn't deploy it into Snowflake.
- In sample mode only the suggested questions have recorded answers, and nothing you change is saved.
- Agent wording varies run to run; the figures come from the tools and are checked.

## Customize with Cortex Code

- "Explain how VW_PLANNING_CHAIN ties the store plan to the MFP and the WSSI, and which tables each number comes from. Don't change anything."
- "Map my store plan, MFP and weekly trading plan onto this pack's HEAD_OF_PLANNING tables as views, and propose a validation plan first."
- "Add a rule to the post-lock compliance check: any edit above one point of like-for-like needs escalation. Show me which edits it flags."

For the full walkthrough, see [BUILD-GUIDE.md](BUILD-GUIDE.md).

## How it works

- One model, three plans. The store plan, the MFP and the WSSI are views over the same tables, so they tie by construction, and the reconciliation views show any gap.
- The investigator separates mix from rate: it tests whether a weak state has weaker stores, or just more of the store types that plan lower everywhere.
- The sandbox engine costs each option in SQL against the approved plan, with guardrails; opening one creates a sandbox and leaves the live plan alone.
- The app checks every figure an AI answer or screen insight writes against the data before showing it.

More in [BUILD-GUIDE.md](BUILD-GUIDE.md).

## License and disclaimer

Apache 2.0; see [LICENSE](LICENSE) and [LEGAL.md](LEGAL.md). This is an illustrative example, not an official Snowflake product, and it is not supported by Snowflake Support. Running it in your account uses Snowflake credits and storage that you pay for. AI output can be wrong; check it before you rely on it.

Owner: Jarry Chen ([@jar-ry](https://github.com/jar-ry)) · Last reviewed: December 2026
