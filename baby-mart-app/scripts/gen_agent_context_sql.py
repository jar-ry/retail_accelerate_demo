"""Generate an Agent Context build procedure from its ontology definitions.

The Agent Context persona's ontology and Cortex Sense context are defined once,
in scripts/build_category_ontology.py (NODES, RELS, REPS). This writes them into
AI.BUILD_AGENT_CONTEXT, a caller's-rights procedure that builds both on any
account in plain SQL: the Snow Pack's setup.sql calls it, so a new account gets
the same ontology and context the demo has.

--demo bunnings does the same for the Bunnings Warehouse cut of the demo, from
scripts/bunnings_ontology.py into BUNNINGS.BUILD_BUNNINGS_CONTEXT (sql/63).

    python scripts/gen_agent_context_sql.py [--demo babymart|bunnings]
"""
import argparse
import json
import os

import build_category_ontology as onto
import bunnings_ontology

HERE = os.path.dirname(os.path.abspath(__file__))

# What differs between the demos: the definitions, where the procedures, tables
# and context live, the views Cortex Sense indexes, and the words in the header.
DEMOS = {
    "babymart": {
        "spec": onto,
        "out": "56_build_agent_context.sql",
        "ai": "BABY_MART_DEMO.AI",
        "analytics": "BABY_MART_DEMO.ANALYTICS",
        "build": "BUILD_AGENT_CONTEXT",
        "drop": "DROP_AGENT_CONTEXT",
        "context": "BABY_MART_CATEGORY_MANAGER",
        "views": ["SV_CATEGORY_MANAGER", "SV_CM_SALES", "SV_CM_CUSTOMER", "SV_CM_COMMERCIAL", "SV_CM_SUPPLY", "SV_CM_BRAND_BASE"],
        "prompt": "Composed view + ontology",
        "title": "Agent Context: build the Business Ontology and the Cortex Sense context",
        "source": "scripts/build_category_ontology.py",
        "bound": "the views of sql/53 and\n--      the curated tables",
        "after": "sql/53 and sql/55 (the views the ontology binds to)",
        "description": ("Baby Mart baby-products retail category management: brand sales, margin %, ASP and rate of sale, "
                        "like-for-like growth, customer lifetime value, customer segments and brand switching, promotion "
                        "effectiveness by mechanic, competitor price gaps, and supplier DIFOT, joined by brand and supplier. "
                        "Covers FY2025 to May 2026 (FY2026 partial); invented demo data."),
    },
    "bunnings": {
        "spec": bunnings_ontology,
        "out": "63_build_bunnings_context.sql",
        "ai": "BABY_MART_DEMO.BUNNINGS",
        "analytics": "BABY_MART_DEMO.BUNNINGS",
        "build": "BUILD_BUNNINGS_CONTEXT",
        "drop": "DROP_BUNNINGS_CONTEXT",
        "context": "BUNNINGS_WAREHOUSE",
        "views": ["SV_BUNNINGS"],
        "prompt": "Documented view + ontology",
        "title": "Bunnings Warehouse Agent Context: build the ontology and the Cortex Sense context",
        "source": "scripts/bunnings_ontology.py",
        "bound": "SV_BUNNINGS (sql/61) and\n--      the tables of sql/60",
        "after": "sql/60 and sql/61 (the tables and views the ontology binds to). Snowhouse\n-- only: run it with PARENT_DOMAIN 'SE Workflow'",
        "description": ("Bunnings Warehouse home improvement retail: weekly sales by store, product and customer type "
                        "(DIY or PowerPass trade), comparable store growth, and the weekly stock count by store and state. "
                        "Covers FY2025 to November 2026; invented demo data."),
    },
}
DEMO = DEMOS["babymart"]


def canon(s):
    """The build script targets Snowhouse names; the SQL files use the canonical ones."""
    return s.replace("TEMP.JARCHEN_", "BABY_MART_DEMO.")


def spec():
    o = DEMO["spec"]
    nodes = [{"name": n, "kind": k, "description": d, "synonyms": syn, "formula": f}
             for n, k, d, syn, f in o.NODES]
    rels = [{"source": s, "target": t, "type": typ} for s, t, typ in o.RELS]
    reps = []
    for name, refs in o.REPS.items():
        for ref, role in refs:
            r = {k: canon(v) if isinstance(v, str) else v for k, v in ref.items()}
            reps.append({"node": name, "ref": r, "role": role,
                         "source": "SV_DEFINITION" if ref["refType"] == "SEMANTIC_VIEW" else "MANUAL"})
    return {"domain": o.DOMAIN, "description": o.DOMAIN_DESC, "nodes": nodes, "rels": rels, "reps": reps}


# The Cortex Sense scope: the demo's views, the ontology domain and query history.
# The warehouse is filled in at run time with the caller's.
def scope_yaml():
    rules = "\n".join(f"  - type: pattern\n    pattern: {DEMO['analytics']}.{v}\n    user_prompt: {DEMO['prompt']}"
                      for v in DEMO["views"])
    return f"""business_domain: __CONTEXT__
warehouse: __WAREHOUSE__
sources:
- name: semantic_views
  type: snowflake_content
  enabled: true
  rules:
{rules}
- name: business_ontology
  type: snowflake_metadata
  enabled: true
  rules:
  - type: ontology_domain
    domain: __DOMAIN__
    user_prompt: __PROMPT__
- name: catalog_objects
  type: snowflake_metadata
  enabled: false
- name: streamlit_apps
  type: snowflake_content
  enabled: false
- name: dbt_projects
  type: snowflake_content
  enabled: false
- name: query_history
  type: snowflake_metadata
  enabled: true
additional_instructions: []
in_account_instructions: []
status: active
"""


BODY = r"""
// Built from __SOURCE__ by scripts/gen_agent_context_sql.py:
// edit the definitions there and regenerate, not here.
const SPEC = __SPEC__;
const SCOPE = __SCOPE__;
const CONTEXT_DESC = __CONTEXT_DESC__;
const ANALYTICS = "__ANALYTICS__";
const AI = "__AI__";

// SYSTEM functions, spelt without a dollar sign: this body is dollar-quoted.
const SYS = "SYSTEM" + String.fromCharCode(36);
const lit = (s) => "'" + String(s).replace(/\\/g, "\\\\").replace(/'/g, "''") + "'";
const call = (fn, ...args) => {
  const rs = snowflake.execute({ sqlText: "SELECT " + SYS + fn + "(" + args.map(lit).join(", ") + ")" });
  rs.next();
  return JSON.parse(rs.getColumnValue(1));
};
const one = (sql, binds) => {
  const rs = snowflake.execute({ sqlText: sql, binds: binds || [] });
  return rs.next() ? rs.getColumnValue(1) : null;
};
const fail = (step, res) => { throw new Error(step + ": " + (res.errorMessage || res.message || JSON.stringify(res).slice(0, 300))); };

const report = { ontology: {}, cortex_sense: {} };

// ── Business Ontology ──────────────────────────────────────────────────────
// A top-level domain needs CREATE ONTOLOGY DOMAIN on the account; PARENT_DOMAIN
// puts it under a domain the role already owns instead.
const domainName = DOMAIN_NAME || SPEC.domain;
const path = PARENT_DOMAIN ? "Business Ontology > " + PARENT_DOMAIN + " > " + domainName : "Business Ontology > " + domainName;
const summary = call("GET_ONTOLOGY_SUMMARY");
if (summary.error) fail("Business Ontology is not available on this account", summary);
let domainId = ((summary.domains || []).find((d) => d.path === path) || {}).domainId;
if (domainId) report.ontology.domain = "exists";
else {
  const res = call("CREATE_ONTOLOGY_DOMAIN", PARENT_DOMAIN ? PARENT_DOMAIN + "." + domainName : domainName, SPEC.description);
  if (res.error) fail("Creating the ontology domain " + domainName, res);
  domainId = res.domainId;
  report.ontology.domain = "created";
}

// Nodes: draft and approve whatever is not already ACTIVE.
const listTerms = () => (call("GET_ONTOLOGY_TERM_LIST", domainId, "TERM", "", "10000", "0").terms || []);
const ids = {};
for (const t of listTerms()) ids[t.name] = t.termId;
const active = new Set(Object.keys(ids));
const drafts = call("GET_ONTOLOGY_TERM_DRAFTS", domainId, "100", "0");
for (const t of (drafts.terms || drafts.drafts || [])) {
  const n = t.name || t.termName;
  if ((t.draftKind || "CREATE") === "CREATE" && t.termId && !(n in ids)) ids[n] = t.termId;
}
let created = 0;
for (const n of SPEC.nodes) {
  if (active.has(n.name)) continue;
  if (!(n.name in ids)) {
    const payload = { name: n.name, domainId, itemKind: n.kind, description: n.description, synonyms: n.synonyms, sourceType: "MANUAL" };
    if (n.formula) payload.formula = n.formula;
    const res = call("DRAFT_ONTOLOGY_TERM", JSON.stringify(payload));
    if (res.error) fail("Drafting node " + n.name, res);
    ids[n.name] = res.termId;
  }
  const res = call("APPROVE_ONTOLOGY_TERM", ids[n.name]);
  if (res.error) fail("Approving node " + n.name, res);
  created++;
}
report.ontology.nodes_added = created;

// Relationships: CREATE is not idempotent, so skip the edges that exist.
const edges = () => {
  const out = new Set();
  for (const id of Object.values(ids)) {
    const t = call("GET_ONTOLOGY_TERM", id);
    for (const e of ((t.relationships || {}).edges || [])) if (e.status === "ACTIVE") out.add(e.sourceTermId + "|" + e.targetTermId + "|" + e.relationshipType);
  }
  return out;
};
const have = edges();
let relsAdded = 0;
for (const r of SPEC.rels) {
  if (have.has(ids[r.source] + "|" + ids[r.target] + "|" + r.type)) continue;
  const res = call("CREATE_ONTOLOGY_RELATIONSHIP", ids[r.source], ids[r.target], r.type);
  if (res.error) fail("Relating " + r.source + " " + r.type + " " + r.target, res);
  relsAdded++;
}
report.ontology.relationships_added = relsAdded;

// Representations: idempotent on the server.
for (const p of SPEC.reps) {
  const res = call("CREATE_ONTOLOGY_ASSOCIATION", ids[p.node], JSON.stringify(p.ref), p.role, p.source);
  if (res.error) fail("Binding " + p.node + " to " + (p.ref.subObjectName || p.ref.objectName), res);
}

// Read back, then copy the live nodes into AI.ONTOLOGY_SNAPSHOT for the
// ontology agent's tool (listing a domain is too slow for a tool to wait on).
const terms = listTerms().filter((t) => t.status === "ACTIVE");
const names = {};
for (const t of terms) names[t.termId] = t.name;
snowflake.execute({ sqlText: "CREATE OR REPLACE TABLE " + AI + ".ONTOLOGY_SNAPSHOT (TERM_ID VARCHAR, NAME VARCHAR, ITEM_KIND VARCHAR, DEFINITION VARCHAR, FORMULA VARCHAR, SYNONYMS ARRAY, RELATIONSHIPS ARRAY, REPRESENTED_BY ARRAY, DOMAIN VARCHAR, DOMAIN_ID VARCHAR, SNAPSHOT_AT TIMESTAMP_LTZ DEFAULT CURRENT_TIMESTAMP()) COMMENT = 'ACTIVE nodes of the " + domainName.replace(/'/g, "''") + " ontology, copied by __AI_SHORT__.__BUILD__'" });
let rels = 0, reps = 0;
for (const t of terms) {
  const full = call("GET_ONTOLOGY_TERM", t.termId);
  const es = ((full.relationships || {}).edges || []).filter((e) => e.status === "ACTIVE")
    .map((e) => (names[e.sourceTermId] || e.sourceTermId) + " " + e.relationshipType.toLowerCase().replace(/_/g, " ") + " " + (names[e.targetTermId] || e.targetTermId));
  rels += ((full.relationships || {}).edges || []).filter((e) => e.status === "ACTIVE" && e.sourceTermId === t.termId).length;
  const rs = (full.representedAs || []).map((r) => r.subObjectName
    ? r.fqn + " " + String(r.subObjectType || "").toLowerCase() + " " + (r.entityQualifier ? r.entityQualifier + "." : "") + r.subObjectName
    : (r.fqn || r.objectName));
  reps += rs.length;
  snowflake.execute({ sqlText: "INSERT INTO " + AI + ".ONTOLOGY_SNAPSHOT (TERM_ID, NAME, ITEM_KIND, DEFINITION, FORMULA, SYNONYMS, RELATIONSHIPS, REPRESENTED_BY, DOMAIN, DOMAIN_ID) SELECT ?, ?, ?, ?, ?, PARSE_JSON(?), PARSE_JSON(?), PARSE_JSON(?), ?, ?",
    binds: [t.termId, t.name, t.itemKind, t.description, t.formula || null, JSON.stringify(t.synonyms || []),
            JSON.stringify([...new Set(es)].sort()), JSON.stringify(rs), domainName, String(domainId)] });
}
report.ontology.read_back = { nodes: terms.length + "/" + SPEC.nodes.length, relationships: rels + "/" + SPEC.rels.length,
                              representations: reps + "/" + SPEC.reps.length };

// ── Cortex Sense ───────────────────────────────────────────────────────────
// Created once; a context that exists is left as it is (a rebuild re-indexes
// everything). The build runs in the background for several minutes.
const [ctxDb, ctxSchema] = ANALYTICS.split(".");
const ctxName = CONTEXT_NAME || "__CTX_DEFAULT__";
const B = "CORTEX_AGENT_CORTEX_CONTEXT_BUILDER";
const build = (action, params) => call(B, JSON.stringify({ action, parameters: Object.assign({ name: ctxName, database_name: ctxDb, schema_name: ctxSchema }, params || {}) }));
const listed = ((call(B, JSON.stringify({ action: "list-contexts" })).response_structured || {}).cortex_contexts || [])
  .find((c) => c.name === ctxName && c.database_name === ctxDb && c.schema_name === ctxSchema);
let ctx = listed;
if (listed) report.cortex_sense.context = "exists";
else {
  build("create-context", { description: CONTEXT_DESC });
  // Saved the way the Cortex Sense setup saves a scope: a versioned copy first,
  // then the live scope.yaml, each carrying the version and its timestamps.
  const now = new Date().toISOString();
  const vid = "v-" + now.slice(0, 19).replace(/[-:]/g, "").replace("T", "-") + "-" + Math.random().toString(16).slice(2, 8);
  const yaml = SCOPE.replace("__CONTEXT__", ctxName).replace("__DOMAIN__", domainName)
    .replace("__WAREHOUSE__", one("SELECT CURRENT_WAREHOUSE()") || "")
    + "updated_at: '" + now + "'\nversion_id: " + vid + "\ncreated_at: '" + now + "'\n";
  build("put-stage-file", { path: "scope_" + vid + ".yaml", content: yaml, overwrite: false });
  build("put-stage-file", { path: "scope.yaml", content: yaml, overwrite: true });
  build("force-reprocess");
  ctx = ((build("get-context").response_structured) || {}).cortex_context;
  report.cortex_sense.context = "created; building in the background";
}
if (!ctx || !ctx.id) throw new Error("Cortex Sense: the context " + ctxName + " was not found after creating it.");
snowflake.execute({ sqlText: "CREATE OR REPLACE TABLE " + AI + ".CORTEX_SENSE_CONTEXT (CONTEXT_NAME VARCHAR, CONTEXT_ID NUMBER, LAST_PROCESSED_AT VARCHAR) COMMENT = 'The Cortex Sense context CORTEX_SENSE_LOOKUP reads, recorded by __AI_SHORT__.__BUILD__'" });
snowflake.execute({ sqlText: "INSERT INTO " + AI + ".CORTEX_SENSE_CONTEXT VALUES (?, ?, ?)",
  binds: [ctxDb + "." + ctxSchema + "." + ctxName, Number(ctx.id), String(ctx.last_processed_at || "")] });
report.cortex_sense.name = ctxDb + "." + ctxSchema + "." + ctxName;
return JSON.stringify(report);
"""


# The inverse, for the pack's cleanup.sql: DROP DATABASE does not reach the
# ontology domain or the Cortex Sense context, which live at the account level.
DROP_BODY = r"""
const SPEC_DOMAIN = __DOMAIN__;
const ANALYTICS = "__ANALYTICS__";
const SYS = "SYSTEM" + String.fromCharCode(36);
const lit = (s) => "'" + String(s).replace(/\\/g, "\\\\").replace(/'/g, "''") + "'";
const call = (fn, ...args) => {
  const rs = snowflake.execute({ sqlText: "SELECT " + SYS + fn + "(" + args.map(lit).join(", ") + ")" });
  rs.next();
  return JSON.parse(rs.getColumnValue(1));
};
const report = {};
const safe = (k, f) => { try { const r = f(); report[k] = r && r.error ? "failed: " + (r.errorMessage || "") : "removed"; } catch (e) { report[k] = "failed: " + String(e.message || e).slice(0, 200); } };

// Only this domain's own nodes, and the edges and bindings that touch them.
const domainName = DOMAIN_NAME || SPEC_DOMAIN;
const path = PARENT_DOMAIN ? "Business Ontology > " + PARENT_DOMAIN + " > " + domainName : "Business Ontology > " + domainName;
let domainId = null;
try { domainId = ((call("GET_ONTOLOGY_SUMMARY").domains || []).find((d) => d.path === path) || {}).domainId; } catch (e) { report.ontology = "not available"; }
if (domainId) {
  const ids = (call("GET_ONTOLOGY_TERM_LIST", domainId, "TERM", "", "10000", "0").terms || []).map((t) => t.termId);
  const rels = new Map(), assocs = [];
  for (const id of ids) {
    const t = call("GET_ONTOLOGY_TERM", id);
    for (const e of ((t.relationships || {}).edges || [])) rels.set(e.sourceTermId + "|" + e.targetTermId + "|" + e.relationshipType, { source: e.sourceTermId, target: e.targetTermId, type: e.relationshipType });
    for (const r of (t.representedAs || [])) {
      const a = { term: id, refType: r.refType, fqn: r.fqn };
      for (const k of ["objectName", "subObjectType", "subObjectName", "entityQualifier"]) if (r[k]) a[k] = r[k];
      assocs.push(a);
    }
  }
  if (rels.size) safe("relationships", () => call("DELETE_ALL_ONTOLOGY_RELATIONSHIPS", JSON.stringify([...rels.values()])));
  if (assocs.length) safe("representations", () => call("DELETE_ALL_ONTOLOGY_ASSOCIATIONS", JSON.stringify(assocs)));
  if (ids.length) safe("nodes", () => call("DELETE_ALL_ONTOLOGY_TERMS", JSON.stringify(ids)));
  safe("domain", () => call("DELETE_ONTOLOGY_DOMAIN", domainId));
} else if (!report.ontology) report.ontology = "no domain " + path;

const [db, schema] = ANALYTICS.split(".");
safe("cortex_sense", () => call("CORTEX_AGENT_CORTEX_CONTEXT_BUILDER", JSON.stringify({ action: "delete-context",
  parameters: { name: CONTEXT_NAME || "__CTX_DEFAULT__", database_name: db, schema_name: schema } })));
return JSON.stringify(report);
"""


def main():
    global DEMO
    ap = argparse.ArgumentParser()
    ap.add_argument("--demo", choices=sorted(DEMOS), default="babymart")
    DEMO = DEMOS[ap.parse_args().demo]
    o = DEMO["spec"]
    ai, ai_short = DEMO["ai"], DEMO["ai"].split(".")[-1]
    build, drop_name = f"{ai}.{DEMO['build']}", f"{ai}.{DEMO['drop']}"
    fill = lambda s: (s.replace("__ANALYTICS__", DEMO["analytics"]).replace("__AI__", ai)
                       .replace("__AI_SHORT__", ai_short).replace("__BUILD__", DEMO["build"])
                       .replace("__CTX_DEFAULT__", DEMO["context"]).replace("__SOURCE__", DEMO["source"]))
    body = (fill(BODY).replace("__SPEC__", json.dumps(spec(), indent=1))
                .replace("__SCOPE__", json.dumps(scope_yaml().replace("__PROMPT__", DEMO["prompt"])))
                .replace("__CONTEXT_DESC__", json.dumps(DEMO["description"])))
    assert "$" not in body, "a dollar sign would end the procedure body"
    drop = fill(DROP_BODY).replace("__DOMAIN__", json.dumps(o.DOMAIN))
    assert "$" not in drop
    sql = f"""-- ============================================================
-- {DEMO['title']}
-- ============================================================
-- GENERATED by scripts/gen_agent_context_sql.py from the definitions in
-- {DEMO['source']}. Edit those and regenerate.
--
-- {ai_short}.{DEMO['build']}(PARENT_DOMAIN, DOMAIN_NAME, CONTEXT_NAME) builds, in
-- plain SQL, what the Agent Context compare page's second and third agents read:
--
--   1. the Business Ontology domain "{o.DOMAIN}" ({len(o.NODES)} nodes,
--      {len(o.RELS)} relationships, {sum(len(v) for v in o.REPS.values())} representations bound to {DEMO['bound']}), then a copy of it in {ai_short}.ONTOLOGY_SNAPSHOT for
--      ONTOLOGY_LOOKUP;
--   2. the Cortex Sense context {DEMO['context']} over those views, the
--      ontology domain and query history, recorded in {ai_short}.CORTEX_SENSE_CONTEXT for
--      CORTEX_SENSE_LOOKUP. Its build runs in the background for several minutes.
--
-- Idempotent: what exists is kept, what is missing is added. Caller's rights,
-- because the Cortex Sense context builder refuses an owner's-rights caller.
-- {ai_short}.{DEMO['drop']}, with the same arguments, removes both again (DROP
-- DATABASE does not reach them: they live at the account level).
-- Needs Business Ontology and Cortex Sense on the account; the role needs
-- CREATE ONTOLOGY DOMAIN (or pass PARENT_DOMAIN, a domain it owns) and the
-- SNOWFLAKE.CORTEX_SENSE_USER database role.
--
-- Run after {DEMO['after']}.
-- ============================================================

CREATE OR REPLACE PROCEDURE {build}(
  PARENT_DOMAIN VARCHAR DEFAULT NULL,
  DOMAIN_NAME VARCHAR DEFAULT NULL,
  CONTEXT_NAME VARCHAR DEFAULT NULL
)
RETURNS VARCHAR
LANGUAGE JAVASCRIPT
COMMENT = 'Builds the Agent Context Business Ontology and Cortex Sense context; returns what it built'
EXECUTE AS CALLER
AS
$${body}$$;

-- The inverse, for a pack's cleanup: removes the domain's own relationships,
-- representations and nodes (by id, nothing else), the domain, and the context.
-- Ontology deletes are not available on every account; what it could not remove
-- is reported, not raised.
CREATE OR REPLACE PROCEDURE {drop_name}(
  PARENT_DOMAIN VARCHAR DEFAULT NULL,
  DOMAIN_NAME VARCHAR DEFAULT NULL,
  CONTEXT_NAME VARCHAR DEFAULT NULL
)
RETURNS VARCHAR
LANGUAGE JAVASCRIPT
COMMENT = 'Removes what {ai_short}.{DEMO['build']} built; returns what it removed'
EXECUTE AS CALLER
AS
$${drop}$$;
"""
    out = os.path.join(HERE, "..", "sql", DEMO["out"])
    open(out, "w").write(sql)
    print("wrote", os.path.relpath(out), f"({len(sql)} chars)")


if __name__ == "__main__":
    main()
