-- ============================================================
-- Bunnings Warehouse — Agent Context demo: the two context tools
--
-- The same two procedures as sql/54, reading the Bunnings Warehouse ontology
-- snapshot and Cortex Sense context that BUNNINGS.BUILD_BUNNINGS_CONTEXT
-- (sql/63) records. The compare agents call them
-- (agent/deploy_bunnings_compare_agents.sql), and so does the app's context
-- explorer, so the page shows exactly what an agent was given.
--
--   ONTOLOGY_LOOKUP      the nodes the question names, every policy, and the
--                        glossary, from BUNNINGS.ONTOLOGY_SNAPSHOT.
--   CORTEX_SENSE_LOOKUP  what Cortex Sense returns for the question: table
--                        pages, ontology nodes, the domain overview and past
--                        queries (only those that read the BUNNINGS schema).
--
-- Run after sql/63 has been called. Snowhouse only.
-- ============================================================

USE ROLE ACCOUNTADMIN;
USE SCHEMA BABY_MART_DEMO.BUNNINGS;

CREATE OR REPLACE PROCEDURE BABY_MART_DEMO.BUNNINGS.ONTOLOGY_LOOKUP(QUESTION VARCHAR)
RETURNS VARCHAR
LANGUAGE JAVASCRIPT
COMMENT = 'Business Ontology definitions, rules and relationships for Bunnings Warehouse'
EXECUTE AS OWNER
AS
$$
const MAX_DETAIL = 8;

try {
  let rs;
  try {
    rs = snowflake.execute({ sqlText: `SELECT TERM_ID, NAME, ITEM_KIND, DEFINITION, FORMULA, SYNONYMS,
        RELATIONSHIPS, REPRESENTED_BY, DOMAIN FROM BABY_MART_DEMO.BUNNINGS.ONTOLOGY_SNAPSHOT ORDER BY NAME` });
  } catch (e) {
    return JSON.stringify({ available: false, note: "The Business Ontology snapshot is missing (run CALL BUNNINGS.BUILD_BUNNINGS_CONTEXT('SE Workflow'))." });
  }
  const terms = [];
  let domain = null;
  while (rs.next()) {
    domain = rs.getColumnValue(9);
    terms.push({ termId: rs.getColumnValue(1), name: rs.getColumnValue(2), kind: rs.getColumnValue(3),
      definition: rs.getColumnValue(4), formula: rs.getColumnValue(5), synonyms: rs.getColumnValue(6) || [],
      relationships: rs.getColumnValue(7) || [], represented_by: rs.getColumnValue(8) || [] });
  }
  if (!terms.length) return JSON.stringify({ available: false, note: "The Business Ontology snapshot is empty." });

  // A node is named by the question when its name or a synonym appears in it.
  const norm = (s) => " " + String(s || "").toLowerCase().replace(/[^a-z0-9%+ ]+/g, " ").replace(/ +/g, " ").trim() + " ";
  const q = norm(QUESTION);
  const mentions = (t) => [t.name, ...t.synonyms].some((n) => {
    const w = norm(n).trim();
    return w.length > 2 && q.includes(" " + w + " ");
  });
  const named = terms.filter(mentions);
  const policies = terms.filter((t) => t.kind === "POLICY");
  const detail = [...new Map([...named, ...policies].map((t) => [t.termId, t])).values()].slice(0, MAX_DETAIL);

  return JSON.stringify({
    available: true,
    domain,
    named_in_question: named.map((t) => t.name),
    detail: detail.map((t) => ({ name: t.name, kind: t.kind, definition: t.definition,
      formula: t.formula || undefined, relationships: t.relationships, represented_by: t.represented_by })),
    glossary: terms.map((t) => ({ name: t.name, kind: t.kind, synonyms: t.synonyms, definition: t.definition,
      formula: t.formula || undefined })),
  });
} catch (err) {
  return JSON.stringify({ available: false, note: "Business Ontology could not be read: " + String(err.message || err).slice(0, 300) });
}
$$;

CREATE OR REPLACE PROCEDURE BABY_MART_DEMO.BUNNINGS.CORTEX_SENSE_LOOKUP(QUESTION VARCHAR)
RETURNS VARCHAR
LANGUAGE JAVASCRIPT
COMMENT = 'Cortex Sense context for Bunnings Warehouse: table pages, ontology nodes and past queries'
EXECUTE AS CALLER
AS
$$
const PER_DOC = 3800;
const MAX_DOCS = 6;

const lit = (s) => "'" + String(s).replace(/\\/g, "\\\\").replace(/'/g, "''") + "'";
const call = (fn, payload) => {
  const rs = snowflake.execute({ sqlText: "SELECT SYSTEM$" + fn + "(" + lit(JSON.stringify(payload)) + ")" });
  rs.next();
  return JSON.parse(rs.getColumnValue(1));
};

try {
  const rs = snowflake.execute({ sqlText: "SELECT CONTEXT_NAME, CONTEXT_ID FROM BABY_MART_DEMO.BUNNINGS.CORTEX_SENSE_CONTEXT LIMIT 1" });
  if (!rs.next()) return JSON.stringify({ available: false, note: "No Cortex Sense context is recorded for Bunnings Warehouse (run CALL BUNNINGS.BUILD_BUNNINGS_CONTEXT('SE Workflow'))." });
  const name = rs.getColumnValue(1);
  const id = Number(rs.getColumnValue(2));

  const res = call("CORTEX_AGENT_CORTEX_CONTEXT", { request_structured: {
    query: String(QUESTION || "").slice(0, 2000), cortex_context_ids: [id], max_results: MAX_DOCS * 2 } });
  const body = res.response_structured || {};
  // Some past-query documents come back with no content; they tell the agent nothing.
  // Past queries come from the whole account's history, so only those that read
  // this demo's own tables are kept: anything else is someone else's work.
  const OWN = ["BABY_MART_DEMO.BUNNINGS"];
  const ours = (d) => d.doc_type !== "qbe" || OWN.some((s) => String(d.cam_content || "").toUpperCase().includes(s));
  const docs = (body.documents || []).filter((d) => String(d.cam_content || "").trim() && ours(d)).slice(0, MAX_DOCS).map((d) => ({
    kind: d.doc_type, about: d.entity_key,
    content: String(d.cam_content || "").slice(0, PER_DOC),
  }));
  return JSON.stringify({ available: true, context: name, documents: docs,
                          corrections: body.corrections || [] });
} catch (err) {
  return JSON.stringify({ available: false, note: "Cortex Sense could not be read: " + String(err.message || err).slice(0, 300) });
}
$$;
