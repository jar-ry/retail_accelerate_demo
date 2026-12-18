import snowflake from "snowflake-sdk";
import { readFileSync, existsSync } from "fs";

const SPCS_TOKEN_PATH = "/snowflake/session/token";

interface SnowflakeRow {
  [key: string]: any;
}

// ─── Target namespace ─────────────────────────────────────────────────────────
// The demo was originally built against a dedicated BABY_MART_DEMO database with
// CURATED / ANALYTICS / AI schemas. Some accounts don't allow creating a
// database, so the same objects can live in schemas inside an existing
// database instead.
//
// Rather than rewriting the ~150 fully-qualified table references scattered
// across the API routes, the configured namespace is substituted into each
// statement just before execution (see remapNamespace).
//
// These defaults must be committed rather than supplied as env vars at deploy
// time: Snowflake App Runtime builds the image remotely, so anything set on the
// deploy machine never reaches the running service. Per-account overrides go in
// app.yml under environment_variables.
//
//   Default: the BABY_MART_DEMO database and the schemas below.
//   Override, for example: BABY_MART_DATABASE=SHARED_DB,
//                        BABY_MART_SCHEMA_CURATED=BM_CURATED,
//                        BABY_MART_SCHEMA_ANALYTICS=BM_ANALYTICS,
//                        BABY_MART_SCHEMA_AI=BM_AI,
//                        SNOWFLAKE_WAREHOUSE=MY_WH
export const DB = process.env.BABY_MART_DATABASE || "BABY_MART_DEMO";
export const SCHEMA_CURATED = process.env.BABY_MART_SCHEMA_CURATED || "CURATED";
export const SCHEMA_ANALYTICS = process.env.BABY_MART_SCHEMA_ANALYTICS || "ANALYTICS";
export const SCHEMA_AI = process.env.BABY_MART_SCHEMA_AI || "AI";
const WAREHOUSE = process.env.SNOWFLAKE_WAREHOUSE || "DEMO_ANALYTICS_WH";
// The database name the SQL in the routes is written against.
const SOURCE_DB = "BABY_MART_DEMO";

const NAMESPACE_MAP: Array<[RegExp, string]> = [
  // Fully-qualified table references.
  [new RegExp(`\\b${SOURCE_DB}\\.CURATED\\.`, "gi"), `${DB}.${SCHEMA_CURATED}.`],
  [new RegExp(`\\b${SOURCE_DB}\\.ANALYTICS\\.`, "gi"), `${DB}.${SCHEMA_ANALYTICS}.`],
  [new RegExp(`\\b${SOURCE_DB}\\.AI\\.`, "gi"), `${DB}.${SCHEMA_AI}.`],
  // Session context statements (some routes set context explicitly).
  [new RegExp(`\\bUSE\\s+DATABASE\\s+${SOURCE_DB}\\b`, "gi"), `USE DATABASE ${DB}`],
  [/\bUSE\s+SCHEMA\s+CURATED\b/gi, `USE SCHEMA ${DB}.${SCHEMA_CURATED}`],
  [/\bUSE\s+SCHEMA\s+ANALYTICS\b/gi, `USE SCHEMA ${DB}.${SCHEMA_ANALYTICS}`],
  [/\bUSE\s+SCHEMA\s+AI\b/gi, `USE SCHEMA ${DB}.${SCHEMA_AI}`],
  // Warehouses that only exist on the original account.
  [/\bDEMO_(?:LOAD|ANALYTICS|AI)_WH\b/gi, WAREHOUSE],
];

const NEEDS_REMAP =
  DB !== "BABY_MART_DEMO" ||
  SCHEMA_CURATED !== "CURATED" ||
  SCHEMA_ANALYTICS !== "ANALYTICS" ||
  SCHEMA_AI !== "AI" ||
  WAREHOUSE !== "DEMO_ANALYTICS_WH";

/** Rewrite hardcoded BABY_MART_DEMO.<schema> references to the configured namespace. */
export function remapNamespace(sql: string): string {
  if (!NEEDS_REMAP) return sql;
  let out = sql;
  for (const [pattern, replacement] of NAMESPACE_MAP) {
    out = out.replace(pattern, replacement);
  }
  return out;
}

/**
 * Host + token for calling Snowflake REST APIs (the Cortex Agents run API).
 * Inside the container: the SPCS OAuth token. Running locally: a programmatic
 * access token in SNOWFLAKE_TOKEN, if set, against the account's host. Returns
 * null otherwise, and callers fall back to the SQL driver.
 */
export function getSpcsRestAuth(): { host: string; token: string; tokenType: string } | null {
  if (existsSync(SPCS_TOKEN_PATH)) {
    const host = process.env.SNOWFLAKE_HOST;
    if (!host) return null;
    return { host, token: readFileSync(SPCS_TOKEN_PATH, "utf-8").trim(), tokenType: "OAUTH" };
  }
  const pat = process.env.SNOWFLAKE_TOKEN?.trim();
  const account = process.env.SNOWFLAKE_ACCOUNT?.trim();
  if (!pat || !account) return null;
  const host = process.env.SNOWFLAKE_HOST?.trim() || `${account.toLowerCase().replace(/_/g, "-")}.snowflakecomputing.com`;
  return { host, token: pat, tokenType: "PROGRAMMATIC_ACCESS_TOKEN" };
}

// pack:only category
/** Fully-qualified name of the Cortex Agent backing the chat page.
 *  Kept as the default export for the category persona. */
export const AGENT_FQN = `${DB}.${SCHEMA_AI}.${
  process.env.BABY_MART_AGENT || "CATEGORY_MANAGER_AGENT"
}`;
// pack:end

/** The agents this app can talk to, keyed by the id the chat page sends.
 *
 *  One agent per job, each with its own data and instructions: an agent that
 *  holds every semantic view will happily answer one job's question from
 *  another job's data, which is worse than having no agent at all. */
export const AGENTS = {
  // pack:only category
  category: {
    id: "category",
    label: "Category Intelligence Agent",
    fqn: AGENT_FQN,
  },
  // pack:end
  // pack:only planning
  merch: {
    id: "merch",
    label: "Merch Planning Agent",
    fqn: `${DB}.${SCHEMA_AI}.${
      process.env.BABY_MART_AGENT_MERCH || "MERCH_PLANNING_AGENT"
    }`,
  },
  // pack:end
  // pack:only campaign
  // The campaign persona's two agents live with its data in the campaign schema
  // (agent/deploy_campaign_agents.sql). Same rule as above: a builder that could
  // also answer investigations would blur the two jobs' instructions.
  campaignBuilder: {
    id: "campaignBuilder",
    label: "Campaign Builder",
    fqn: `${process.env.CAMPAIGN_SCHEMA?.trim() || `${DB}.CAMPAIGN`}.CAMPAIGN_BUILDER_AGENT`,
  },
  // pack:end
  // pack:only campaign
  campaignInvestigator: {
    id: "campaignInvestigator",
    label: "Campaign Investigator",
    fqn: `${process.env.CAMPAIGN_SCHEMA?.trim() || `${DB}.CAMPAIGN`}.CAMPAIGN_INVESTIGATOR_AGENT`,
  },
  // pack:end
  // pack:only planning
  // Global Planning's investigator and scenario builder (agent/deploy_plan_agents.sql),
  // beside the merch agent in the AI schema.
  planInvestigator: {
    id: "planInvestigator",
    label: "Plan Investigator",
    fqn: `${DB}.${SCHEMA_AI}.PLAN_INVESTIGATOR_AGENT`,
  },
  // pack:end
  // pack:only planning
  planBuilder: {
    id: "planBuilder",
    label: "Scenario Builder",
    fqn: `${DB}.${SCHEMA_AI}.PLAN_BUILDER_AGENT`,
  },
  // pack:end
  // pack:only hop
  // Head of Planning's investigator lives with its data (agent/deploy_hop_agents.sql),
  // resolved the way src/lib/hop/schema.ts resolves the schema.
  hopInvestigator: {
    id: "hopInvestigator",
    label: "Planning Investigator",
    fqn: `${process.env.HOP_SCHEMA?.trim() || `${DB}.HEAD_OF_PLANNING`}.HOP_INVESTIGATOR_AGENT`,
  },
  // pack:end
  // pack:only hop
  // Head of Planning's sandbox builder (agent/deploy_hop_agents.sql): costed
  // store plan what-ifs as a DRAFT proposal a planner opens as a sandbox.
  hopSandbox: {
    id: "hopSandbox",
    label: "Sandbox Builder",
    fqn: `${process.env.HOP_SCHEMA?.trim() || `${DB}.HEAD_OF_PLANNING`}.HOP_SANDBOX_AGENT`,
  },
  // pack:end
  // pack:only category
  // The Category Manager's brand investigator (agent/deploy_brand_agents.sql),
  // beside the category agent in the AI schema. Separate from it for the same
  // reason: an investigator's playbook would blur the text-to-SQL agent's job.
  // One entry fronts both: /agent routes a brand's "why" here and the rest to
  // the category agent (src/lib/ai/category-route.ts).
  brandInvestigator: {
    id: "brandInvestigator",
    label: "Brand Investigator",
    fqn: `${DB}.${SCHEMA_AI}.BRAND_INVESTIGATOR_AGENT`,
  },
  // pack:end
  // pack:only supply
  // Supply Chain's stockout recovery builder (agent/deploy_supply_agents.sql).
  // It writes DRAFT plans only; a planner approves on /replenishment/recovery.
  supplyRecovery: {
    id: "supplyRecovery",
    label: "Stockout Recovery",
    fqn: `${DB}.${SCHEMA_AI}.SUPPLY_RECOVERY_AGENT`,
  },
  // pack:end
  // pack:only supply
  // Supply Chain's supplier DIFOT investigator (agent/deploy_supply_agents.sql):
  // what drives a supplier's miss and whether it is the supplier's or ours.
  supplierDifot: {
    id: "supplierDifot",
    label: "DIFOT Investigator",
    fqn: `${DB}.${SCHEMA_AI}.SUPPLIER_DIFOT_AGENT`,
  },
  // pack:end
  // pack:only category
  // Category Manager's negotiation brief builder (agent/deploy_brand_agents.sql):
  // sized asks for a supplier meeting, as a DRAFT a category manager approves.
  negotiationBrief: {
    id: "negotiationBrief",
    label: "Negotiation Brief",
    fqn: `${DB}.${SCHEMA_AI}.NEGOTIATION_BRIEF_AGENT`,
  },
  // pack:end
  // pack:only nps
  // The NPS analyst's investigator lives with its data in the sentiment schema
  // (agent/deploy_sentiment_agents.sql), resolved the way
  // src/lib/sentiment/schema.ts resolves the schema.
  npsInvestigator: {
    id: "npsInvestigator",
    label: "NPS Investigator",
    fqn: `${process.env.SENTIMENT_SCHEMA?.trim() || `${DB}.SENTIMENT`}.NPS_INVESTIGATOR_AGENT`,
  },
  // pack:end
  // pack:only context
  // The Agent Context compare page (agent/deploy_ontology_compare_agents.sql):
  // one agent three times over the same plain semantic view, with no context, the
  // Business Ontology, or the ontology plus Cortex Sense.
  cmpSv: {
    id: "cmpSv",
    label: "Semantic view",
    fqn: `${DB}.${SCHEMA_AI}.CM_COMPARE_SV_AGENT`,
  },
  cmpOntology: {
    id: "cmpOntology",
    label: "Semantic view + ontology",
    fqn: `${DB}.${SCHEMA_AI}.CM_COMPARE_ONTOLOGY_AGENT`,
  },
  cmpSense: {
    id: "cmpSense",
    label: "Semantic view + ontology + Cortex Sense",
    fqn: `${DB}.${SCHEMA_AI}.CM_COMPARE_SENSE_AGENT`,
  },
  // pack:end
  // pack:full
  // The Bunnings Warehouse cut of the compare page (agent/deploy_bunnings_compare_agents.sql),
  // in its own schema. Snowhouse only: never part of a pack.
  bwSv: {
    id: "bwSv",
    label: "Semantic view",
    fqn: `${process.env.BUNNINGS_SCHEMA?.trim() || `${DB}.BUNNINGS`}.BW_COMPARE_SV_AGENT`,
  },
  bwOntology: {
    id: "bwOntology",
    label: "Semantic view + ontology",
    fqn: `${process.env.BUNNINGS_SCHEMA?.trim() || `${DB}.BUNNINGS`}.BW_COMPARE_ONTOLOGY_AGENT`,
  },
  bwSense: {
    id: "bwSense",
    label: "Semantic view + ontology + Cortex Sense",
    fqn: `${process.env.BUNNINGS_SCHEMA?.trim() || `${DB}.BUNNINGS`}.BW_COMPARE_SENSE_AGENT`,
  },
  // pack:end
} as const;

export type AgentId = keyof typeof AGENTS;

/** Resolve an agent id to its FQN, defaulting to the app's first agent so an
 *  older client that sends no id keeps working. Own keys only:
 *  `"constructor" in AGENTS` is true. */
export function resolveAgentFqn(id: string | null | undefined): string {
  if (id && Object.hasOwn(AGENTS, id)) return AGENTS[id as AgentId].fqn;
  return Object.values(AGENTS)[0].fqn;
}

function getConnectionOptions(): snowflake.ConnectionOptions {
  // In SPCS / App Runtime: read OAuth token from filesystem
  if (existsSync(SPCS_TOKEN_PATH)) {
    const token = readFileSync(SPCS_TOKEN_PATH, "utf-8").trim();
    return {
      account: process.env.SNOWFLAKE_ACCOUNT || "",
      host: process.env.SNOWFLAKE_HOST || "",
      authenticator: "OAUTH",
      token,
      database: DB,
      schema: SCHEMA_ANALYTICS,
      warehouse: WAREHOUSE,
    };
  }

  // Local development (no SPCS token mounted). The Node driver does not read
  // connections.toml, so the account must come from the environment -- there is
  // deliberately no default, so the repo isn't pinned to one account.
  const account = process.env.SNOWFLAKE_ACCOUNT;
  if (!account) {
    throw new Error(
      "SNOWFLAKE_ACCOUNT is not set. For local development, export SNOWFLAKE_ACCOUNT " +
        "(your account identifier, e.g. MYORG-MYACCOUNT) plus any namespace overrides. Inside Snowflake " +
        "App Runtime this is provided automatically.",
    );
  }

  // Local development. Sign-in, in order: a programmatic access token
  // (SNOWFLAKE_TOKEN, sent as the password, which Snowflake accepts and this
  // driver version has no separate authenticator for), a password
  // (SNOWFLAKE_PASSWORD), else the browser (SSO).
  const pat = process.env.SNOWFLAKE_TOKEN?.trim();
  const password = pat || process.env.SNOWFLAKE_PASSWORD;
  const auth = password
    ? { authenticator: "SNOWFLAKE", username: process.env.SNOWFLAKE_USER, password }
    : { authenticator: "EXTERNALBROWSER", ...(process.env.SNOWFLAKE_USER ? { username: process.env.SNOWFLAKE_USER } : {}) };
  return {
    account,
    ...auth,
    database: DB,
    schema: SCHEMA_ANALYTICS,
    warehouse: WAREHOUSE,
    // Optional, and only used for local development. Accounts reached through a
    // non-default hostname need an explicit host, and accounts
    // whose default role cannot see the demo namespace need an explicit role.
    // Omitted rather than defaulted so the canonical account is unaffected.
    ...(process.env.SNOWFLAKE_HOST ? { host: process.env.SNOWFLAKE_HOST } : {}),
    ...(process.env.SNOWFLAKE_ROLE ? { role: process.env.SNOWFLAKE_ROLE } : {}),
  };
}

/** Open a connection, using the right connect call for the authenticator.
 *
 *  The Node driver rejects conn.connect() for EXTERNALBROWSER with "connect()
 *  does not work with external browser or okta authenticators, call
 *  connectAsync()". SPCS uses OAUTH and works with either, so this only matters
 *  for local development -- but without it local dev cannot reach Snowflake at
 *  all, which makes every page unverifiable outside a deploy.
 */
async function openConnection(): Promise<snowflake.Connection> {
  const options = getConnectionOptions();
  const conn = snowflake.createConnection(options);
  const needsAsync = String(options.authenticator).toUpperCase() === "EXTERNALBROWSER";

  return new Promise((resolve, reject) => {
    const cb = (err: unknown) => (err ? reject(err) : resolve(conn));
    if (needsAsync) {
      conn.connectAsync(cb);
    } else {
      conn.connect(cb);
    }
  });
}

export async function querySnowflake(sql: string): Promise<SnowflakeRow[]> {
  const conn = await openConnection();

  return new Promise((resolve, reject) => {
    conn.execute({
      sqlText: remapNamespace(sql),
      complete: (err, _stmt, rows) => {
        conn.destroy(() => {});
        if (err) return reject(err);
        resolve((rows as SnowflakeRow[]) || []);
      },
    });
  });
}

/** Execute a statement with BOUND parameters.
 *
 *  Use this for anything that writes user-supplied text. The alternative
 *  pattern this codebase used (the old src/app/api/campaign) interpolates values into
 *  the SQL string with hand-rolled `.replace(/'/g, "''")` quote-doubling, and
 *  passes numerics through with no escaping at all. That is both an injection
 *  hole and a correctness bug: free-text prose containing an apostrophe --
 *  "don't exceed 8 weeks' cover" -- either breaks the statement or silently
 *  corrupts the stored value.
 *
 *  Binds hand the values to the driver separately from the SQL, so quoting stops
 *  being the caller's problem. `?` placeholders are positional.
 */
export async function querySnowflakeWithBinds(
  sql: string,
  binds: unknown[],
): Promise<SnowflakeRow[]> {
  const conn = await openConnection();

  return new Promise((resolve, reject) => {
    conn.execute({
      sqlText: remapNamespace(sql),
      // eslint-disable-next-line @typescript-eslint/no-explicit-any
      binds: binds as any,
      complete: (err, _stmt, rows) => {
        conn.destroy(() => {});
        if (err) return reject(err);
        resolve((rows as SnowflakeRow[]) || []);
      },
    });
  });
}

/** Format a Snowflake DATE as an ISO date string (YYYY-MM-DD).
 *
 *  The Node driver returns DATE and TIMESTAMP columns as JavaScript Date
 *  objects, so `String(row.SOME_DATE)` yields
 *  "Thu Jan 07 2027 00:00:00 GMT+0000 (Coordinated Universal Time)". That string
 *  then leaks straight into chart axes and table cells, and any `.slice(0, 19)`
 *  intended to trim an ISO timestamp silently produces garbage. Always route
 *  date columns through here.
 */
export function toIsoDate(v: unknown): string | null {
  if (v === null || v === undefined || v === "") return null;
  if (v instanceof Date) return v.toISOString().slice(0, 10);
  const s = String(v);
  // Already ISO-ish: keep the date part as-is rather than re-parsing, which
  // would shift the value across a timezone boundary.
  if (/^\d{4}-\d{2}-\d{2}/.test(s)) return s.slice(0, 10);
  const d = new Date(s);
  return isNaN(d.getTime()) ? s : d.toISOString().slice(0, 10);
}

/** Format a Snowflake TIMESTAMP as "YYYY-MM-DD HH:MM:SS". Same reasoning. */
export function toIsoDateTime(v: unknown): string | null {
  if (v === null || v === undefined || v === "") return null;
  if (v instanceof Date) return v.toISOString().slice(0, 19).replace("T", " ");
  const s = String(v);
  if (/^\d{4}-\d{2}-\d{2}[ T]/.test(s)) return s.slice(0, 19).replace("T", " ");
  const d = new Date(s);
  return isNaN(d.getTime()) ? s : d.toISOString().slice(0, 19).replace("T", " ");
}

/** Run several statements on ONE connection, concurrently, with optional binds.
 *
 *  A page that needs six queries otherwise opens six connections, each paying
 *  the login round trip. The driver multiplexes statements over a session, so
 *  they still run in parallel. Results come back in input order; the first
 *  failure rejects the batch. For reads: writes that must land together go
 *  through queryTransaction. */
export async function queryBatch(
  statements: { sql: string; binds?: unknown[] }[],
): Promise<SnowflakeRow[][]> {
  const conn = await openConnection();
  try {
    return await Promise.all(statements.map((s) => runOn(conn, s.sql, s.binds)));
  } finally {
    conn.destroy(() => {});
  }
}

/** Run writes as ONE transaction: in order, on one connection, all or nothing.
 *
 *  queryBatch is wrong for writes that belong together -- a change and its audit
 *  row -- because its statements run concurrently and each commits on its own:
 *  one can fail while the other lands, and a statement cannot rely on seeing an
 *  earlier one's effect. Here `work` runs its statements one after another
 *  inside BEGIN ... COMMIT, so a later one can read what an earlier one wrote,
 *  and anything thrown -- a failed statement or a check in `work` -- rolls the
 *  lot back. */
export async function queryTransaction<T>(
  work: (run: (sql: string, binds?: unknown[]) => Promise<SnowflakeRow[]>) => Promise<T>,
): Promise<T> {
  const conn = await openConnection();
  const run = (sql: string, binds?: unknown[]) => runOn(conn, sql, binds);
  try {
    // Spelled out: a bare BEGIN also opens a Snowflake Scripting block.
    await run("BEGIN TRANSACTION");
    const out = await work(run);
    await run("COMMIT");
    return out;
  } catch (e) {
    // A failed statement leaves the transaction open; close it before the
    // connection goes. The original error is the one worth reporting.
    await run("ROLLBACK").catch(() => {});
    throw e;
  } finally {
    conn.destroy(() => {});
  }
}

function runOn(conn: snowflake.Connection, sql: string, binds?: unknown[]): Promise<SnowflakeRow[]> {
  return new Promise((resolve, reject) => {
    conn.execute({
      sqlText: remapNamespace(sql),
      // eslint-disable-next-line @typescript-eslint/no-explicit-any
      ...(binds ? { binds: binds as any } : {}),
      complete: (err, _stmt, rows) => (err ? reject(err) : resolve((rows as SnowflakeRow[]) || [])),
    });
  });
}

export async function executeMultiple(sqls: string[]): Promise<SnowflakeRow[][]> {
  const conn = await openConnection();

  return new Promise((resolve, reject) => {
    const results: SnowflakeRow[][] = [];
    let idx = 0;

    function next() {
      if (idx >= sqls.length) {
        conn.destroy(() => {});
        return resolve(results);
      }
      conn.execute({
        sqlText: remapNamespace(sqls[idx]),
        complete: (err, _stmt, rows) => {
          if (err) {
            conn.destroy(() => {});
            return reject(err);
          }
          results.push((rows as SnowflakeRow[]) || []);
          idx++;
          next();
        },
      });
    }

    next();
  });
}
