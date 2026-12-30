# Baby Mart demo platform: user guide

A shared Snowflake demo estate for APJ account teams on **SFSEAPAC-RETAIL_APJ_AWS** (AWS Sydney).
You get read access to a governed, medallion-style retail estate and your **own database** to copy
any of it into and change freely.

## Getting access

1. Open the sign-up page, https://jar-ry.github.io/retail_accelerate_demo/, and request access with
   your **@snowflake.com** address. (If the page prepares an email instead, send it from that
   address; the platform owner then sets you up.)
2. Snowflake emails you a link to **verify your address**. Click it.
3. Within about 10 minutes a second email arrives with a **one-time password link** (valid 12
   hours) and your user name. Set your password and sign in at
   `https://sfseapac-retail_apj_aws.snowflakecomputing.com`. You'll be asked to set up MFA.

You sign in with role `SBX_<YOUR_USER>`, warehouse `SANDBOX_WH`, and your database `SBX_<YOUR_USER>`.

## What's in the estate

| Database | What it is | You can |
|---|---|---|
| `RETAIL_BRONZE` | Raw data as each source system lands it: POS, ERP, PIM, CRM, WMS, MARKET (competitor prices), FEEDBACK | read |
| `RETAIL_SILVER` | Cleaned, typed, deduplicated and conformed data (dbt), plus SCD2 snapshots | read |
| `RETAIL_GOLD` | Data products, one schema per domain: `SHARED`, `SALES`, `CUSTOMER`, `MERCH`, `SUPPLY`, `VOICE`, `ENTERPRISE` | read, use the agents |
| `SBX_<YOU>` | Your sandbox | anything |
| `TMP` | Shared scratch space: create a schema, it's dropped after 7 idle days | create schemas |

Each gold domain has its tables, a **semantic view** (`SV_<DOMAIN>`, composable: each imports
`SHARED.SV_RETAIL_BASE`) and an **agent** (`<DOMAIN>_AGENT`). `ENTERPRISE.SV_ENTERPRISE` composes
every domain view, and `ENTERPRISE.ENTERPRISE_AGENT` answers across domains. `MERCH.PRODUCT_SEARCH`
and `VOICE.FEEDBACK_SEARCH` are Cortex Search services.

Personal data (member names, emails, mobiles; supplier contacts) is **masked** for you, everywhere,
including in your copies. The data is synthetic: Baby Mart, an Australian baby and nursery retailer
with 60 stores, from July 2024. A new day of trading lands every morning at 05:00 Melbourne time.

## Fork the estate into your sandbox

Tables are cloned zero-copy (storage is shared until you change a row), and **you own every copy**.
Semantic views, agents and (optionally) search services are rebuilt pointing at your copies.

```sql
-- One domain, plus SHARED (the dimensions every domain joins to):
CALL PLATFORM.TOOLS.FORK_GOLD(['SALES'], NULL, FALSE);

-- Every domain, plus ENTERPRISE (it imports all of them):
CALL PLATFORM.TOOLS.FORK_GOLD(['ALL'], NULL, FALSE);

-- Also index your own copies for Cortex Search (costs indexing credits):
CALL PLATFORM.TOOLS.FORK_GOLD(['VOICE'], NULL, TRUE);

-- All three layers, to change the transformations themselves:
CALL PLATFORM.TOOLS.FORK_ALL(NULL);
```

`NULL` means your own `SBX_<USER>` database; you can also pass a `TMP` schema-owning database you
created. The result lists what was cloned and rebuilt. Without `REBUILD_SEARCH`, your agents keep
searching the core search services (read-only, no indexing cost).

After a fork, change anything: update rows, add columns, edit a semantic view, change an agent's
instructions, and ask your agent: its answers come from **your** copy.

```sql
UPDATE SBX_<USER>.SALES.DT_SELLTHROUGH_WEEKLY SET REVENUE = REVENUE * 2 WHERE BRAND_NAME = 'Huggies';
SELECT * FROM SEMANTIC_VIEW(SBX_<USER>.SALES.SV_SALES DIMENSIONS brands.brand_name METRICS sellthrough.total_revenue);
```

## Change the transformations (dbt)

`FORK_ALL` puts bronze and silver in `BRONZE__<SCHEMA>` / `SILVER__<SCHEMA>` schemas in your
sandbox and gold in the domain schemas. The dbt project (`demo-platform/dbt/retail` in the public
repo `github.com/jar-ry/retail_accelerate_demo`) has a `sandbox` target that reads and builds
entirely inside your database. Deploy your own copy from a clone of the repo, then run it:

```bash
snow dbt deploy MY_RETAIL_DBT --source demo-platform/dbt/retail --database SBX_<USER> --schema PUBLIC
```

```sql
EXECUTE DBT PROJECT SBX_<USER>.PUBLIC.MY_RETAIL_DBT
  ARGS = 'build --target sandbox'
  ENV_VARS = ('DBT_SANDBOX_DB' = 'SBX_<USER>', 'DBT_SANDBOX_ROLE' = 'SBX_<USER>');
```

## Data quality demos

Every layer has data metric functions with expectations, and the pipeline has a gate after each
layer: `WARN_*` expectations report, the rest stop the pipeline so gold keeps the last good data.
See `PLATFORM.QUALITY.DQ_SCORECARD` and `PLATFORM.OPS.DQ_RESULT`. The platform owner can plant
problems in the next day's data (re-sent lines, unknown store codes, missing SKUs, negative stock, a
late stock file) to show the gates catching them.

## Your own ontology and Cortex Sense

Your role can create a Business Ontology domain and build a Cortex Sense context over your forked
semantic views. In CoCo, run `/context-builder` and ask, for example, *"Generate a Business
Ontology from the semantic views in SBX_<USER>.SALES into a new domain SBX_<USER>_SALES"*. Keep the
context in your own database.

- **Name domains `SBX_<USER>_<NAME>`.** Domain names are account-wide, so the prefix keeps yours
  from clashing with anyone else's.
- **Create it as `SBX_<USER>`.** Only the primary role counts for creating a domain; it's your
  default role, so this just works unless you switched roles.
- **Builds cost credits** (on `SANDBOX_WH`). Drafts wait for your approval before anything is published.
- **Domains can't be undropped.** Offboarding deletes every domain your role owns, along with your database.

## Housekeeping

- No sign-in for **30 days**: reminder email. **45 days**: your user is disabled, `SBX_<USER>`
  dropped (the owner can `UNDROP` it for a day) and your ontology domains deleted (permanently).
- Cortex Code is capped at 20 estimated credits per user per day per surface.
- `SANDBOX_WH` cuts off statements after 30 minutes.
