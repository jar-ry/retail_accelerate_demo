-- =============================================================================
-- Fork tools: copy the core into a user's sandbox database so they own it.
--
-- Phase 0 findings these are built on:
--   * A SCHEMA clone keeps the source owner on every object inside it, so the
--     user could not change their copy. Tables are therefore cloned one by one,
--     which makes the caller the owner (zero-copy; storage is shared until the
--     user changes a row). Masking policies and DMF attachments come along.
--   * A cloned semantic view still points at the source tables, and Cortex
--     Search services and agents are not cloned at all. They are rebuilt from
--     their definitions (GET_DDL / DESCRIBE), re-pointed at the user's copies.
-- Caller's rights: everything is created as, and owned by, the calling role.
-- =============================================================================

DEFINE SCHEMA PLATFORM.TOOLS
    WITH MANAGED ACCESS
    COMMENT = 'Self-service tools for account teams: fork the core into a sandbox.';

DEFINE PROCEDURE PLATFORM.TOOLS.FORK_GOLD(
    DOMAINS ARRAY,
    TARGET_DATABASE VARCHAR,
    REBUILD_SEARCH BOOLEAN
)
RETURNS VARIANT
LANGUAGE PYTHON
RUNTIME_VERSION = '3.11'
PACKAGES = ('snowflake-snowpark-python')
HANDLER = 'run'
COMMENT = 'Fork RETAIL_GOLD domains into a sandbox the caller owns: tables cloned, semantic views, agents (and optionally search services) rebuilt on the copies. DOMAINS like [''SALES''] or [''ALL'']; TARGET_DATABASE NULL = SBX_<CURRENT_USER>.'
EXECUTE AS CALLER
AS
$$
import json
import re

SOURCE_DB = "RETAIL_GOLD"
SHARED = "SHARED"          # conformed dimensions + the base semantic view; always forked
ENTERPRISE = "ENTERPRISE"  # imports every domain view; forked only with all domains
IDENT = re.compile(r"^[A-Z_][A-Z0-9_$]*$")
DOLLARS = "$" * 2          # dollar-quote delimiter, built so this body never contains it


def q(session, sql):
    return session.sql(sql).collect()


def ident(name):
    name = (name or "").strip().upper()
    if not IDENT.match(name):
        raise ValueError(f"Not a valid unquoted identifier: {name!r}")
    return name


def lit(s):
    return "'" + str(s).replace("\\", "\\\\").replace("'", "''") + "'"


def repoint(text, target_db):
    # Every reference to the core gold database becomes the sandbox database.
    return re.sub(r'\b"?RETAIL_GOLD"?\.', target_db + ".", text)


def gold_domains(session):
    rows = q(session, f"SHOW SCHEMAS IN DATABASE {SOURCE_DB}")
    return [r["name"] for r in rows if r["name"] not in ("INFORMATION_SCHEMA", "PUBLIC")]


def fork_tables(session, schema, target_db, report):
    rows = q(session, f"""SELECT TABLE_NAME, IS_TRANSIENT FROM {SOURCE_DB}.INFORMATION_SCHEMA.TABLES
                          WHERE TABLE_SCHEMA = {lit(schema)} AND TABLE_TYPE = 'BASE TABLE'
                          ORDER BY TABLE_NAME""")
    for r in rows:
        t = r["TABLE_NAME"]
        kind = "TRANSIENT TABLE" if r["IS_TRANSIENT"] == "YES" else "TABLE"   # a transient table clones only to transient
        q(session, f'CREATE OR REPLACE {kind} {target_db}.{schema}."{t}" CLONE {SOURCE_DB}.{schema}."{t}"')
        report["tables"].append(f"{schema}.{t}")


def fork_semantic_views(session, schema, target_db, report):
    views = q(session, f"SHOW SEMANTIC VIEWS IN SCHEMA {SOURCE_DB}.{schema}")
    # Views that import others in the same schema are created after them.
    ordered = sorted(views, key=lambda v: 1 if (v["imports"] or "").strip() not in ("", "[]") else 0)
    for v in ordered:
        name = v["name"]
        ddl = q(session, f"SELECT GET_DDL('SEMANTIC_VIEW', '{SOURCE_DB}.{schema}.\"{name}\"', TRUE) AS D")[0]["D"]
        q(session, repoint(ddl, target_db))
        report["semantic_views"].append(f"{schema}.{name}")


def fork_search_services(session, schema, target_db, warehouse, report):
    for s in q(session, f"SHOW CORTEX SEARCH SERVICES IN SCHEMA {SOURCE_DB}.{schema}"):
        name = s["name"]
        d = q(session, f'DESCRIBE CORTEX SEARCH SERVICE {SOURCE_DB}.{schema}."{name}"')[0].as_dict()
        attrs = (d.get("attribute_columns") or "").strip()
        sql = (f'CREATE OR REPLACE CORTEX SEARCH SERVICE {target_db}.{schema}."{name}" '
               f'ON {d["search_column"]} '
               + (f"ATTRIBUTES {attrs} " if attrs else "")
               + f"WAREHOUSE = {warehouse} TARGET_LAG = '7 days' "
               + (f"EMBEDDING_MODEL = {lit(d['embedding_model'])} " if d.get("embedding_model") else "")
               + f"COMMENT = {lit('Forked from ' + SOURCE_DB + '.' + schema + '.' + name)} "
               + f"AS {repoint(d['definition'], target_db)}")
        q(session, sql)
        report["search_services"].append(f"{schema}.{name}")


def fork_agents(session, schema, target_db, warehouse, rebuild_search, report):
    for a in q(session, f"SHOW AGENTS IN SCHEMA {SOURCE_DB}.{schema}"):
        name = a["name"]
        d = q(session, f'DESCRIBE AGENT {SOURCE_DB}.{schema}."{name}"')[0].as_dict()
        spec = json.loads(d["agent_spec"])
        for res in (spec.get("tool_resources") or {}).values():
            if "semantic_view" in res:
                res["semantic_view"] = repoint(res["semantic_view"], target_db)
            if "search_service" in res and rebuild_search:
                res["search_service"] = repoint(res["search_service"], target_db)
            env = res.get("execution_environment")
            if isinstance(env, dict) and env.get("type") == "warehouse":
                env["warehouse"] = warehouse
        body = json.dumps(spec)
        if DOLLARS in body:
            raise ValueError(f"Agent {name}: specification contains a dollar-quote delimiter")
        comment = d.get("comment") or ""
        q(session, f'CREATE OR REPLACE AGENT {target_db}.{schema}."{name}" '
                   f"COMMENT = {lit(comment)} FROM SPECIFICATION {DOLLARS}{body}{DOLLARS}")
        report["agents"].append(f"{schema}.{name}")


def run(session, domains, target_database, rebuild_search):
    user = session.sql("SELECT CURRENT_USER() AS U, CURRENT_ROLE() AS R").collect()[0]
    target_db = ident(target_database or f"SBX_{user['U']}")
    if target_db.startswith("RETAIL_") or target_db in ("PLATFORM", "SNOWFLAKE"):
        raise ValueError(f"{target_db} is a core database; fork into your sandbox (SBX_<USER>) or TMP.")
    warehouse = "SANDBOX_WH"
    rebuild_search = bool(rebuild_search)

    available = gold_domains(session)
    wanted = [ident(d) for d in (domains or ["ALL"])]
    if "ALL" in wanted:
        wanted = [d for d in available if d not in (SHARED, ENTERPRISE)]
    unknown = [d for d in wanted if d not in available]
    if unknown:
        raise ValueError(f"Unknown gold domain(s) {unknown}; available: {available}")
    with_enterprise = ENTERPRISE in available and set(wanted) >= set(d for d in available if d not in (SHARED, ENTERPRISE))
    schemas = ([SHARED] if SHARED in available else []) + [d for d in wanted if d not in (SHARED, ENTERPRISE)] \
              + ([ENTERPRISE] if with_enterprise else [])

    report = {"target_database": target_db, "schemas": schemas, "tables": [], "semantic_views": [],
              "search_services": [], "agents": [], "search_rebuilt": rebuild_search,
              "notes": []}
    if not with_enterprise and ENTERPRISE in available:
        report["notes"].append("ENTERPRISE was skipped: it imports every domain view, so it needs DOMAINS => ['ALL'].")
    if not rebuild_search:
        report["notes"].append("Agents still search the core Cortex Search services (read-only, no indexing cost). "
                               "Pass REBUILD_SEARCH => TRUE to index your own copies.")

    for schema in schemas:
        q(session, f"CREATE SCHEMA IF NOT EXISTS {target_db}.{schema} "
                   f"COMMENT = {lit('Forked from ' + SOURCE_DB + '.' + schema)}")
        fork_tables(session, schema, target_db, report)
    # Views after all tables (they can join across schemas), domain views before ENTERPRISE.
    for schema in schemas:
        fork_semantic_views(session, schema, target_db, report)
    for schema in schemas:
        if rebuild_search:
            fork_search_services(session, schema, target_db, warehouse, report)
        fork_agents(session, schema, target_db, warehouse, rebuild_search, report)

    q(session, f"""INSERT INTO PLATFORM.OPS.FORK_LOG (TARGET_DATABASE, SCOPE, DETAILS)
                   SELECT {lit(target_db)}, 'GOLD', PARSE_JSON({lit(json.dumps(report))})""")
    return report
$$;

DEFINE PROCEDURE PLATFORM.TOOLS.FORK_ALL(
    TARGET_DATABASE VARCHAR
)
RETURNS VARIANT
LANGUAGE PYTHON
RUNTIME_VERSION = '3.11'
PACKAGES = ('snowflake-snowpark-python')
HANDLER = 'run'
COMMENT = 'Fork all three layers into a sandbox the caller owns: bronze and silver tables to BRONZE__<SCHEMA> / SILVER__<SCHEMA>, then FORK_GOLD for every domain. For changing the transformations with your own copy of the dbt project.'
EXECUTE AS CALLER
AS
$$
import json
import re

IDENT = re.compile(r"^[A-Z_][A-Z0-9_$]*$")


def lit(s):
    return "'" + str(s).replace("\\", "\\\\").replace("'", "''") + "'"


def run(session, target_database):
    user = session.sql("SELECT CURRENT_USER() AS U").collect()[0]["U"]
    target_db = (target_database or f"SBX_{user}").strip().upper()
    if not IDENT.match(target_db) or target_db.startswith("RETAIL_") or target_db in ("PLATFORM", "SNOWFLAKE"):
        raise ValueError(f"Fork into your sandbox (SBX_<USER>) or TMP, not {target_db!r}.")
    report = {"target_database": target_db, "bronze_silver_tables": []}
    for layer, db in (("BRONZE", "RETAIL_BRONZE"), ("SILVER", "RETAIL_SILVER")):
        rows = session.sql(f"""SELECT TABLE_SCHEMA, TABLE_NAME, IS_TRANSIENT FROM {db}.INFORMATION_SCHEMA.TABLES
                               WHERE TABLE_TYPE = 'BASE TABLE' AND TABLE_SCHEMA NOT IN ('INFORMATION_SCHEMA', 'PUBLIC')
                               ORDER BY 1, 2""").collect()
        for schema in sorted({r["TABLE_SCHEMA"] for r in rows}):
            session.sql(f"CREATE SCHEMA IF NOT EXISTS {target_db}.{layer}__{schema} "
                        f"COMMENT = {lit('Forked from ' + db + '.' + schema)}").collect()
        for r in rows:
            s, t = r["TABLE_SCHEMA"], r["TABLE_NAME"]
            kind = "TRANSIENT TABLE" if r["IS_TRANSIENT"] == "YES" else "TABLE"
            session.sql(f'CREATE OR REPLACE {kind} {target_db}.{layer}__{s}."{t}" CLONE {db}.{s}."{t}"').collect()
            report["bronze_silver_tables"].append(f"{layer}__{s}.{t}")
    gold = session.sql(f"CALL PLATFORM.TOOLS.FORK_GOLD(ARRAY_CONSTRUCT('ALL'), {lit(target_db)}, FALSE)").collect()[0][0]
    report["gold"] = json.loads(gold) if isinstance(gold, str) else gold
    session.sql(f"""INSERT INTO PLATFORM.OPS.FORK_LOG (TARGET_DATABASE, SCOPE, DETAILS)
                    SELECT {lit(target_db)}, 'ALL', PARSE_JSON({lit(json.dumps({'bronze_silver_tables': len(report['bronze_silver_tables'])}))})""").collect()
    return report
$$;

GRANT USAGE ON SCHEMA PLATFORM.TOOLS TO ROLE DEMO_USER;
GRANT USAGE ON PROCEDURE PLATFORM.TOOLS.FORK_GOLD(ARRAY, VARCHAR, BOOLEAN) TO ROLE DEMO_USER;
GRANT USAGE ON PROCEDURE PLATFORM.TOOLS.FORK_ALL(VARCHAR) TO ROLE DEMO_USER;
