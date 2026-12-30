# Baby Mart demo platform: admin runbook

Account **SFSEAPAC-RETAIL_APJ_AWS** (AWS ap-southeast-2). Owner: Jarry Chen. Daily work runs as
`PLATFORM_ADMIN` (your default role); `ACCOUNTADMIN` is for the few things only it can do.

## Layout

| Thing | Where | Owner |
|---|---|---|
| Account bootstrap (roles, warehouses + resource monitors, email integration, parameters) | `bootstrap/00_accountadmin.sql` | ACCOUNTADMIN, run once, idempotent |
| Control plane: governance, quality, ops, TMP, fork tools, ops dashboard | `dcm/platform` → `PLATFORM.DCM.PLATFORM` | PLATFORM_ADMIN |
| Layer databases, bronze, pipeline procedures | `dcm/core` → `PLATFORM.DCM.RETAIL_CORE` | CORE_DEPLOYER |
| Silver + gold transforms | `dbt/retail` → `PLATFORM.PIPELINE.RETAIL_DBT` (dbt 1.12.3) | CORE_DEPLOYER |
| Policies, tags, expectations on dbt tables | `dcm/govern` → `PLATFORM.DCM.RETAIL_GOVERN` | CORE_DEPLOYER |
| Semantic views, AI layer procedure, task graph | `dcm/serve` → `PLATFORM.DCM.RETAIL_SERVE` | CORE_DEPLOYER |
| Sign-up requests, provisioning, lifecycle | `dcm/onboarding` → `PLATFORM.DCM.ONBOARDING` | PROVISIONER |
| Sign-up app (Streamlit; not exposed outside Snowsight) | `dcm/signup_app` → `PLATFORM.DCM.SIGNUP_APP` | SIGNUP_APP_ROLE |
| Public sign-up page (static) | `apps/signup-page` → GitHub Pages, https://jar-ry.github.io/retail_accelerate_demo/ | you (workflow *Sign-up page*) |
| Sign-up API (calls `REQUEST_ACCESS`) | `apps/signup-api` → Vercel function; identity in `bootstrap/10_signup_api.sql` | you (Vercel project) |
| Git integration for Snowsight workspaces | `bootstrap/30_git_workspace.sql` → `GITHUB_RETAIL_ACCELERATE_DEMO` | ACCOUNTADMIN; usage to PLATFORM_ADMIN |

Roles: `PLATFORM_ADMIN` (yours) ⊃ `SYSADMIN`, `SECURITYADMIN`, `CORE_DEPLOYER`, `PROVISIONER` ⊃
`SBX_<USER>` roles ⊃ `DEMO_USER`; `PROVISIONER` ⊃ `SIGNUP_APP_ROLE`. Only `CORE_DEPLOYER` owns core
objects. `DEMO_USER` reads the three layers through database roles `RETAIL_*.READER` (inherited
grants, so new tables are covered automatically).

Warehouses (Gen2, auto-suspend 60 s): `LOAD_WH`, `TRANSFORM_WH` (S), `ADMIN_WH` on monitor `CORE_RM`
(300 credits/month); `SERVE_WH` (multi-cluster ≤3) on `SERVE_RM` (200); `SANDBOX_WH` (≤4, 30-min
statement timeout) on `SANDBOX_RM` (300). Monitors notify at 50/75/90% and suspend at 100/110%.

## Deploying a change

`main` is protected: every change lands through a pull request with one approving review (as repository
admin you can merge your own with `gh pr merge --admin`); no force pushes or branch deletion.

**Through GitHub (the normal route).** Open a pull request that touches `demo-platform/`: the
*Demo platform* workflow plans every DCM project (a dry run, nothing changes) and prints each
changeset, with a warning for any DROP. Merge to `main`: the deploy job waits for your approval on the
`retail-apj-aws` environment, then deploys core → dbt → govern → serve → onboarding → sign-up app.
Pull requests plan as `SVC_GITHUB_PLAN` (role `CI_PLANNER`: PLAN on each project and the scratch stage
`PLATFORM.DCM.CI_PLANS`, nothing else); the deploy job deploys as `SVC_GITHUB_DEPLOY` (role
`CI_DEPLOYER`, which holds the project owner roles). The repository's OIDC subject is the repository
plus the job's context, so only a job the `retail-apj-aws` environment admitted (main, your approval)
can sign in as the deployer; a pull request, or a workflow pushed on a branch, can at most plan.
PLATFORM is never deployed by CI; the job warns when a merge changed it. CI deployments are
aliased `ci <commit> run <run id>-<attempt>` in
`SHOW DEPLOYMENTS IN DCM PROJECT …`, so a rollback can name one (`DEPLOY FROM DEPLOYMENT "<alias>"`).

**From Snowsight.** Projects » Workspaces » `retail_accelerate_demo` is your Git workspace on this
repository (signed in through the Snowflake GitHub App; it belongs to you, not a role) and holds all
six DCM projects and the dbt project. The `snowflakedb` app is installed on jar-ry for this repository
only (GitHub » Settings » Applications), so pushing works here and nowhere else. Make a branch in the
Changes tab, push, and open a pull request; a plan or deploy started from the workspace runs as the
project's owner role, not as CI. In CoCo's built-in browser the GitHub sign-in opens in the same tab
and the dialog loses it: reopen the dialog and it shows Signed in.

**By hand.** The same script, from `demo-platform/`, with `SNOW_CONNECTION=sfseapac-retail_apj_aws`
and `SNOWFLAKE_ROLE=PLATFORM_ADMIN` exported. The connection signs in through the browser
(`authenticator = "OAUTH_AUTHORIZATION_CODE"`); give it `oauth_scope = "refresh_token"` and
`oauth_enable_refresh_tokens = true` in `~/.snowflake/connections.toml`, or every call after the first
10 minutes opens a new browser prompt:

```bash
ci/dcm.sh plan   dcm/core     PLATFORM.DCM.RETAIL_CORE
ci/dcm.sh deploy dcm/core     PLATFORM.DCM.RETAIL_CORE CORE_DEPLOYER
ci/dcm.sh deploy dcm/platform PLATFORM.DCM.PLATFORM    PLATFORM_ADMIN
ci/dcm.sh dbt    dbt/retail
```

Equivalent SQL: `PUT file://... @PLATFORM.DCM.SOURCES/<project>/...` then
`EXECUTE DCM PROJECT <project> PLAN|DEPLOY USING CONFIGURATION RETAIL_APJ_AWS FROM '@PLATFORM.DCM.SOURCES/<project>'`.
Deploy order when several change: PLATFORM → RETAIL_CORE → dbt → RETAIL_GOVERN → RETAIL_SERVE →
ONBOARDING → SIGNUP_APP (then `dcm/signup_app/post_deploy.sql`). Nothing scheduled reads the stage:
the pipeline's GOVERN step redeploys RETAIL_GOVERN's last deployment.

**After any `--full-refresh` of gold:** redeploy RETAIL_GOVERN (attachments are dropped with the
tables), drop both search services and `CALL PLATFORM.PIPELINE.REFRESH_AI_LAYER()` (they track the
replaced tables).

## The pipeline

`PLATFORM.PIPELINE.DRIP_GRAPH`, daily 05:00 Melbourne time: `DRIP → GATE_BRONZE → DBT_SILVER → GATE_SILVER →
DBT_GOLD → GOVERN → GATE_GOLD → REFRESH_AI`, finalizer `FINALIZE` (records `PLATFORM.OPS.PIPELINE_RUN`
and emails you on failure). Suspends itself after 5 failed runs in a row. Alert
`PLATFORM.OPS.PIPELINE_STALE` emails you if nothing succeeded for 26 hours.

```sql
EXECUTE TASK GRAPH PLATFORM.PIPELINE.DRIP_GRAPH;              -- run now
EXECUTE TASK GRAPH PLATFORM.PIPELINE.DRIP_GRAPH RETRY LAST;   -- retry failed steps (graph unchanged since)
SELECT * FROM PLATFORM.OPS.PIPELINE_HEALTH;                   -- last 30 runs with gate results
SELECT * FROM PLATFORM.OPS.DQ_RESULT WHERE VIOLATED ORDER BY CHECKED_AT DESC;
```

Each run adds one business day (the history ends 2026-05-07; the drip moves the clock forward a day
per run). `GENERATE('BASELINE')` rebuilds all bronze history from the original Baby Mart seeds:
suspend the graph, run it, then `dbt build --full-refresh` (and the full-refresh steps above).

## Data-quality demo: plant an issue

```sql
CALL PLATFORM.PIPELINE.SET_PLANTED_ISSUE('UNKNOWN_STORE', TRUE);  -- also DUPLICATE_LINES, NULL_SKU, NEGATIVE_STOCK, LATE_STOCK_FILE
EXECUTE TASK GRAPH PLATFORM.PIPELINE.DRIP_GRAPH;
-- bronze warns, the silver gate fails, gold is not touched, FINALIZE emails you.
CALL PLATFORM.PIPELINE.CLEAR_PLANTED_DATA();                       -- turns issues off, removes the planted rows
EXECUTE TASK GRAPH PLATFORM.PIPELINE.DRIP_GRAPH RETRY LAST;        -- finishes the failed run
```

`DUPLICATE_LINES` never fails: silver deduplicates (that's the point of the demo). `LATE_STOCK_FILE`
only warns (freshness).

## Users

```sql
CALL PLATFORM.ADMIN.ONBOARD_USER('first.last@snowflake.com', 'First Last', 'Solution Engineer');
CALL PLATFORM.ADMIN.OFFBOARD_USER('FIRST_LAST', 'left the team');
UPDATE PLATFORM.ADMIN.SIGNUP_SETTING SET VALUE = 'FALSE' WHERE SETTING = 'SIGNUPS_OPEN';  -- kill switch
UPDATE PLATFORM.ADMIN.SIGNUP_SETTING SET VALUE = 'FALSE' WHERE SETTING = 'AUTO_APPROVE';  -- approve each one:
CALL PLATFORM.ADMIN.APPROVE_REQUEST('first.last@snowflake.com');
SELECT * FROM PLATFORM.ADMIN.ACCESS_REQUEST ORDER BY REQUESTED_AT DESC;
SELECT * FROM PLATFORM.ADMIN.PROVISION_LOG ORDER BY LOGGED_AT DESC;
```

A request moves `PENDING → VERIFICATION_SENT` (user created, no password, Snowflake emails a
verification link) `→ ACTIVE` (once `IS_EMAIL_VERIFIED`: role + database created, one-time password
link emailed). With `AUTO_APPROVE = FALSE`, a sign-up stays `PENDING` until you call
`APPROVE_REQUEST` (or `ONBOARD_USER`) for it. Unverified requests expire after 7 days. Settings live in
`PLATFORM.ADMIN.SIGNUP_SETTING`.
A lost password: `ALTER USER <name> RESET PASSWORD` (as PROVISIONER) and send them the link.
Offboarding also deletes every ontology domain the user's `SBX_<USER>` role owns (empty it, then
`DROP ONTOLOGY DOMAIN`; there is no UNDROP). A domain it couldn't delete is logged as `PARTIAL` and
passes to PROVISIONER with the role.

## The RETAIL ontology

The shared Business Ontology domain `RETAIL` (owned by CORE_DEPLOYER) is generated by the Cortex
Sense workspace `PLATFORM.SENSE.RETAIL` (owned by CORE_DEPLOYER, built on SERVE_WH) from the seven
gold semantic views; the two are linked permanently. A generation run only proposes drafts: nothing
is published until a steward approves it in Snowsight (Business Ontology, domain RETAIL). Every role
reads it through PUBLIC (`READ` on the domain, `USAGE` on the workspace and `PLATFORM.SENSE`). To add
sources or re-run it, use `/context-builder` in CoCo as CORE_DEPLOYER; each run uses warehouse
credits.

The first build's drafts were all approved on 29 Dec 2026: 95 terms, 155 relationships and 141
semantic-view, table and column links. Seven metrics (Average Retail Price, Fill Rate Pct, Negative
Share Pct, Supplier Count, Survey Count, Total Stock On Order, Total Stock Units) were admitted under
a steward override as published KPIs: their definitions only restate the aggregate, so they are the
first to enrich. The seven fiscal-year policies overlap, and "Latest Fiscal Year Incompleteness" also
applies to the promotion metrics, which have no time dimension; both are worth tidying.

## The sign-up page

https://jar-ry.github.io/retail_accelerate_demo/ is a static page (`apps/signup-page`) on GitHub
Pages. It checks the address is `@snowflake.com` and the name and team with the same rules as
`REQUEST_ACCESS`, then posts them to the sign-up API (`apps/signup-api`), a Vercel function that
calls `REQUEST_ACCESS` through the SQL API as `SVC_SIGNUP_API`. The provisioning task does the rest,
and Snowflake's verification email proves the person owns the mailbox. There is no secret anywhere:
the function signs in with the OIDC token Vercel gives that one project's production deployment, and
`SIGNUP_API_ROLE` can only call `REQUEST_ACCESS`, on `SIGNUP_WH` (60-second statements, 5 credits a
month on `SIGNUP_RM`). The function only answers the Pages origin, rate-limits each address, and
checks the input before Snowflake sees it; `REQUEST_ACCESS` caps sign-ups per hour across everyone.

While the page's `API_URL` is empty, or if the API doesn't answer, the page prepares an email to you
instead. Onboard those by hand, once you've checked the email came from the address it names:

```sql
CALL PLATFORM.ADMIN.ONBOARD_USER('first.last@snowflake.com', 'First Last', 'Solution Engineer');
```

Setting up the API (once):

1. Vercel: Add New » Project » import `jar-ry/retail_accelerate_demo`, Root Directory
   `demo-platform/apps/signup-api`, no framework, deploy. Then Settings » Security » Secure backend
   access with OIDC federation: enable it, issuer mode **Team**, and redeploy.
2. Here, as ACCOUNTADMIN: part 2 of `bootstrap/10_signup_api.sql` with your team slug and project
   name (part 1, the role and warehouse, is already applied).
3. `apps/signup-page`: set `API_URL` in `app.js` to `https://<project>.vercel.app/api/request-access`
   and add `connect-src https://<project>.vercel.app;` to the CSP in `index.html`; merge.

A merge to `main` that changes `apps/signup-page` republishes it (workflow *Sign-up page*), and Vercel
redeploys the API when `apps/signup-api` changes; the *Demo platform* workflow ignores `apps/`. The
Streamlit sign-up app stays for testing in Snowsight.

## Gotchas found while building

- A schema clone keeps the source owner on every object; cloned semantic views still point at the
  source; agents and search services aren't cloned. Hence the per-table fork tool.
- `GET_DDL` on a semantic view ignores an *inherited* REFERENCES grant: RETAIL_SERVE adds direct ones.
- A transient table only clones to transient: gold is permanent (`+transient: false`).
- `CREATE OR REPLACE` (dbt `table`) drops DMF, tag and policy attachments; `MERGE` keeps them.
- DCM: a two-table DMF attachment with same-named columns fails ("ambiguous column") → reference
  views with renamed columns; `DEFINE STREAMLIT` has no `ARTIFACT_REPOSITORIES`; Streamlit ownership
  can't be transferred at all; DMFs can't call `CURRENT_DATE()`.
- `SYSTEM$EVALUATE_DATA_QUALITY_EXPECTATIONS_PERSIST_RESULT` can't run inside an owner's-rights
  procedure; the gate uses the table function. `DCM TEST ALL` is slated for deprecation, so the
  gate replaces it.
- `AI_SENTIMENT` isn't served in Sydney and cross-region inference is AWS_AU only: silver uses
  `AI_CLASSIFY` for sentiment and theme, once per distinct text.
- `POLICY_CONTEXT` simulation shows clear text with `IS_ROLE_IN_SESSION` policies (it sees your real
  session); test masking with a real role session and `USE SECONDARY ROLES NONE`.
- Resource monitors only see usage once metering catches up: in a test, a 2% suspend trigger fired
  after a 7-minute query had finished, at 19%. Keep the notify buffers below the suspend thresholds.
- Business Ontology: the first domain created in an account makes its creator the owner of the root
  `"Business Ontology"` container, which can't be addressed by name, even by its owner; dropping the
  creator's role passed it to PLATFORM_ADMIN. `DROP ONTOLOGY DOMAIN` refuses a domain that still has
  nodes. A role that inherits a domain's owner can read, empty and drop it, but creating a domain
  counts only the primary role.
