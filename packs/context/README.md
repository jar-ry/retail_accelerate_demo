# Category Manager Agent (Agent Context)

Ask a category manager's agent the same question three times, over the same semantic view, with three levels of context: nothing, Baby Mart's Business Ontology, and the ontology plus Cortex Sense. See side by side what each layer changes, check every answer against the one worked out from the base tables, and open up exactly what each agent was given.

**[See the landing page](https://jar-ry.github.io/sfguide-category-agent-context/)** · **[Try it in your browser](https://jar-ry.github.io/sfguide-category-agent-context/try/)** (sample data, no account)

![Three agents answer "What is the Huggies DIFOT this year?": only the one with Cortex Sense gets the order count right](docs/images/context-02-difot.png)

> An illustrative example on synthetic data, not a production solution and not official Snowflake software. Brand and supplier names are used for illustration and belong to their owners; every sales, margin and delivery figure is synthetic and describes no real company. Business Ontology and Cortex Sense are preview features: they must be enabled on your account to run this pack live.

## What's inside

| Screen | What you do there | Snowflake behind it |
|---|---|---|
| Compare | Ask one question of three agents at once and see each answer, the context it pulled in and the SQL it ran, checked against the reference answer | Three Cortex Agents over one plain semantic view; two of them also call the ontology and Cortex Sense through procedure tools |
| Context explorer: Semantic view | The tables, joins, dimensions and metrics every agent queries, and the rules it doesn't carry | `ANALYTICS.SV_CATEGORY_MANAGER_PLAIN` |
| Context explorer: Business Ontology | The 29 governed nodes: definitions, formulas, synonyms, policies, how they relate and what they're bound to | The "Baby Mart Category Manager" ontology domain, copied to `AI.ONTOLOGY_SNAPSHOT` |
| Context explorer: Cortex Sense | The documents Cortex Sense returns for a question: table pages with grain and caveats, ontology nodes, past queries | The Cortex Sense context `ANALYTICS.BABY_MART_CATEGORY_MANAGER` |

Each preset question hides a business rule the tables alone don't carry. The right answer is computed from the base tables, and each column shows **Matches reference** or **Differs from reference**.

## Prerequisites

- A Snowflake account with Cortex Agents, and `claude-sonnet-4-6` served in your region (or cross-region inference allowed; see the comment in `sql/setup.sql`).
- **Business Ontology and Cortex Sense enabled on the account.** Both are previews. `sql/setup.sql` grants them to the pack's role in step 1; if either isn't enabled, that line fails before anything else is created. Ask your Snowflake account team to enable them.
- `ACCOUNTADMIN` once, for the role, warehouse, Git integration and those two grants in step 1. Everything else runs as the pack's own role.
- For the app: Node.js 20 or later.
- Tested with Snowflake (December 2026), Next.js 14.2 and Node 22.

## Quick start (sample mode, no account)

```bash
git clone https://github.com/jar-ry/sfguide-category-agent-context.git
cd sfguide-category-agent-context
npm ci
npm run dev
```

Open http://localhost:3000. With no Snowflake connection configured, the app starts in **Sample** mode: every page reads recorded responses in `samples/`, and agent answers are recorded runs labelled **Sample AI response**. Only the preset questions have recorded answers.

## Run it live

1. In a Snowsight worksheet, run [`sql/setup.sql`](sql/setup.sql) top to bottom. It loads the data from this repository through a Git repository object, then its last statement, `CALL AI.BUILD_AGENT_CONTEXT()`, builds the ontology domain and the Cortex Sense context (about five minutes) and returns what it built.
2. Copy `.env.example` to `.env.local` and fill in:

   ```bash
   SNOWFLAKE_ACCOUNT=<your account identifier, e.g. MYORG-MYACCOUNT>
   SNOWFLAKE_USER=<your user>
   SNOWFLAKE_ROLE=SFGUIDE_CATEGORY_AGENT_CONTEXT_ROLE
   SNOWFLAKE_WAREHOUSE=SFGUIDE_CATEGORY_AGENT_CONTEXT_WH
   # Recommended: a programmatic access token, so agent answers stream with live progress.
   SNOWFLAKE_TOKEN=<programmatic access token>
   ```

   Without `SNOWFLAKE_TOKEN` the app signs in through your browser (SSO), and agent answers arrive in one piece when the run ends.
3. `npm run dev`, then pick **Live** in the sidebar.

Cortex Sense indexes the context in the background after setup, which can take a few hours. Until it's ready, the third agent answers without Cortex Sense documents, and the explorer's Cortex Sense tab shows none. The other two columns work straight away.

The hosted example on GitHub Pages is always in sample mode.

## Objects created

| Object | Name |
|---|---|
| Role | `SFGUIDE_CATEGORY_AGENT_CONTEXT_ROLE`, granted to the user who runs setup, with `CREATE ONTOLOGY DOMAIN` and `SNOWFLAKE.CORTEX_SENSE_USER` |
| Warehouse | `SFGUIDE_CATEGORY_AGENT_CONTEXT_WH`, XSMALL, auto-suspend 60 s |
| API integration | `SFGUIDE_CATEGORY_AGENT_CONTEXT_GIT` (Git over HTTPS, `https://github.com/jar-ry/` only) |
| Database | `SFGUIDE_CATEGORY_AGENT_CONTEXT`, with schemas `CURATED`, `ANALYTICS`, `AI`, `APP` |
| Tables | 14, loaded from `data/*.parquet` (about 596,000 rows), plus the two built by `AI.BUILD_AGENT_CONTEXT` |
| Semantic views | `ANALYTICS.SV_CATEGORY_MANAGER_PLAIN`, the one the agents query, and the six composed views the ontology and Cortex Sense describe |
| Procedures | `AI.ONTOLOGY_LOOKUP`, `AI.CORTEX_SENSE_LOOKUP` (the agents' context tools), `AI.BUILD_AGENT_CONTEXT`, `AI.DROP_AGENT_CONTEXT` |
| Cortex Agents | `AI.CM_COMPARE_SV_AGENT`, `AI.CM_COMPARE_ONTOLOGY_AGENT`, `AI.CM_COMPARE_SENSE_AGENT` |
| Business Ontology domain | "Baby Mart Category Manager": 29 nodes, 30 relationships, 33 representations |
| Cortex Sense context | `ANALYTICS.BABY_MART_CATEGORY_MANAGER` |
| Git repository and stage | `APP.REPO`, `APP.DATA` |

[`sql/cleanup.sql`](sql/cleanup.sql) removes all of it. The ontology domain and the context live outside the database, so cleanup removes them first with `CALL AI.DROP_AGENT_CONTEXT()`. On an account where ontology deletes aren't available, that call reports what it couldn't remove, and the rest of cleanup still runs.

## Expected cost and time

- **Setup:** about 10 minutes on an XSMALL warehouse: the data load, then about five minutes to build the ontology and register the context. Cortex Sense then indexes in the background.
- **Running:** pages run short queries on the XSMALL warehouse, which suspends after 60 seconds idle. Each preset runs three agents, each a Cortex AI call billed by tokens, and takes one to three minutes. Check `SNOWFLAKE.ACCOUNT_USAGE.CORTEX_FUNCTIONS_USAGE_HISTORY` after a session to see what yours cost.

## Known limitations

- Business Ontology and Cortex Sense are previews; their behaviour, names and privileges can change.
- Cortex Sense's past-query documents come from your account's query history. The lookup keeps only queries that read this pack's own tables, so a new install starts with none, and they appear as the agents run.
- The data is a fixed snapshot: FY2025 and FY2026 to 7 May 2026 (FY2026 is a part year, which is the point of the first preset).
- Agent answers vary run to run. The check is on the figures, so a run can occasionally differ from the column's usual result.
- Live mode runs the app on your machine; this pack doesn't deploy it into Snowflake.
- In sample mode only the preset questions have recorded answers.

## Customize with Cortex Code

- "Explain how CM_COMPARE_ONTOLOGY_AGENT and CM_COMPARE_SENSE_AGENT differ, and what each of their tools returns for the Huggies DIFOT question. Don't change anything."
- "Add a policy to the Baby Mart Category Manager ontology: promotional revenue is excluded from like-for-like growth. Bind it to SV_CM_SALES and show me how the ontology agent's answer changes."
- "Point the three compare agents at my own semantic view, and propose the ontology nodes and Cortex Sense scope it would need first."

For the full walkthrough, see [BUILD-GUIDE.md](BUILD-GUIDE.md).

## How it works

- One agent definition, three times over. The three agents share the model, the instructions and the plain semantic view; they differ only in which context tools they have.
- The ontology agent calls `AI.ONTOLOGY_LOOKUP`, which returns the nodes named in the question and every policy. The sense agent also calls `AI.CORTEX_SENSE_LOOKUP`, which returns what Cortex Sense finds for the question.
- The reference answers are worked out in SQL from the base tables, so the check doesn't depend on any agent.
- `AI.BUILD_AGENT_CONTEXT` builds the ontology and the context in plain SQL, so the setup is the same on every account.

More in [BUILD-GUIDE.md](BUILD-GUIDE.md).

## License and disclaimer

Apache 2.0; see [LICENSE](LICENSE) and [LEGAL.md](LEGAL.md). This is an illustrative example, not an official Snowflake product, and it is not supported by Snowflake Support. Running it in your account uses Snowflake credits and storage that you pay for. AI output can be wrong; check it before you rely on it.

Owner: Jarry Chen ([@jar-ry](https://github.com/jar-ry)) · Last reviewed: December 2026
