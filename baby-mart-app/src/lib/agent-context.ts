// ─── The Agent Context explorer: what each agent is given ────────────────────
//
// /agent-context/explorer shows the three layers the compare page's agents work
// from: the plain semantic view (sql/55), the Business Ontology (read from
// AI.ONTOLOGY_SNAPSHOT, the copy the ontology agent's tool reads) and what Cortex
// Sense returns for a question (AI.CORTEX_SENSE_LOOKUP, the sense agent's tool).
// This file turns the raw rows into what the page renders; the routes under
// /api/agent-context only query.

export type Row = Record<string, unknown>;

// ─── Semantic view ───────────────────────────────────────────────────────────

export type SvTable = { name: string; base: string; comment: string | null; primaryKey: string | null };
export type SvRelationship = { name: string; from: string; to: string; on: string };
export type SvField = { name: string; table: string; expression: string; comment: string | null; dataType: string | null };
export type SemanticView = {
  comment: string | null;
  tables: SvTable[];
  relationships: SvRelationship[];
  dimensions: SvField[];
  facts: SvField[];
  metrics: SvField[];
};

const s = (v: unknown) => (v === null || v === undefined || v === "" ? null : String(v));
const col = (r: Row, k: string) => s(r[k] ?? r[k.toUpperCase()] ?? r[k.toLowerCase()]);

/** DESCRIBE SEMANTIC VIEW rows (object_kind, object_name, parent_entity,
 *  property, property_value) to one object per table, relationship and field. */
export function parseSemanticView(rows: Row[]): SemanticView {
  const props = new Map<string, Map<string, string>>();
  let comment: string | null = null;
  for (const r of rows) {
    const kind = col(r, "object_kind");
    const name = col(r, "object_name");
    const prop = col(r, "property");
    const value = col(r, "property_value");
    if (!kind || !name) {
      if (prop === "COMMENT") comment = value;
      continue;
    }
    const key = `${kind}\u0000${name}`;
    if (!props.has(key)) props.set(key, new Map());
    if (prop && value !== null) props.get(key)!.set(prop, value);
  }
  const of = (kind: string) => [...props.entries()].filter(([k]) => k.startsWith(`${kind}\u0000`))
    .map(([k, p]) => ({ name: k.split("\u0000")[1], p }));
  const field = ({ name, p }: { name: string; p: Map<string, string> }): SvField => ({
    name, table: p.get("TABLE") ?? "", expression: p.get("EXPRESSION") ?? "",
    comment: p.get("COMMENT") ?? null, dataType: p.get("DATA_TYPE") ?? null,
  });
  const byTableThenName = (a: SvField, b: SvField) => a.table.localeCompare(b.table) || a.name.localeCompare(b.name);
  return {
    comment,
    tables: of("TABLE").map(({ name, p }) => ({
      name,
      base: [p.get("BASE_TABLE_DATABASE_NAME"), p.get("BASE_TABLE_SCHEMA_NAME"), p.get("BASE_TABLE_NAME")].filter(Boolean).join("."),
      comment: p.get("COMMENT") ?? null,
      primaryKey: p.get("PRIMARY_KEY") ?? p.get("UNIQUE_KEY") ?? null,
    })).sort((a, b) => a.name.localeCompare(b.name)),
    relationships: of("RELATIONSHIP").map(({ name, p }) => ({
      name, from: p.get("TABLE") ?? "", to: p.get("REF_TABLE") ?? "",
      on: `${p.get("FOREIGN_KEY") ?? "?"} = ${p.get("REF_KEY") ?? "?"}`,
    })).sort((a, b) => a.from.localeCompare(b.from) || a.to.localeCompare(b.to)),
    dimensions: of("DIMENSION").map(field).sort(byTableThenName),
    facts: of("FACT").map(field).sort(byTableThenName),
    metrics: of("METRIC").map(field).sort(byTableThenName),
  };
}

// ─── Business Ontology ───────────────────────────────────────────────────────

export const NODE_KINDS = ["ENTITY", "DIMENSION", "METRIC", "POLICY", "TERM"] as const;
export type NodeKind = (typeof NODE_KINDS)[number];
export type OntologyNode = {
  name: string;
  kind: string;
  definition: string;
  formula: string | null;
  synonyms: string[];
  relationships: string[];
  representedBy: string[];
};
export type Ontology = { domain: string | null; snapshotAt: string | null; nodes: OntologyNode[] };

/** A VARIANT array as it arrives from the driver: an array, or its JSON text. */
export function asList(v: unknown): string[] {
  if (Array.isArray(v)) return v.map(String);
  if (typeof v === "string" && v.trim().startsWith("[")) {
    try {
      const a = JSON.parse(v);
      return Array.isArray(a) ? a.map(String) : [];
    } catch {
      return [];
    }
  }
  return [];
}

/** AI.ONTOLOGY_SNAPSHOT rows to nodes, in the kind order the page groups by. */
export function parseOntology(rows: Row[]): Ontology {
  const nodes = rows.map((r) => ({
    name: col(r, "NAME") ?? "",
    kind: col(r, "ITEM_KIND") ?? "TERM",
    definition: col(r, "DEFINITION") ?? "",
    formula: col(r, "FORMULA"),
    synonyms: asList(r.SYNONYMS),
    relationships: asList(r.RELATIONSHIPS),
    representedBy: asList(r.REPRESENTED_BY),
  }));
  const rank = (k: string) => {
    const i = (NODE_KINDS as readonly string[]).indexOf(k);
    return i < 0 ? NODE_KINDS.length : i;
  };
  nodes.sort((a, b) => rank(a.kind) - rank(b.kind) || a.name.localeCompare(b.name));
  const first = rows[0];
  return { domain: first ? col(first, "DOMAIN") : null, snapshotAt: first ? col(first, "SNAPSHOT_AT") : null, nodes };
}

// ─── Cortex Sense ────────────────────────────────────────────────────────────

export type SenseDoc = { kind: string; about: string; title: string; content: string };
export type SenseResult = { available: boolean; context?: string; note?: string; documents: SenseDoc[] };

/** The kinds of document a Cortex Sense context returns, in words. */
export const SENSE_KIND: Record<string, string> = {
  table_entity: "Table page",
  ontology_node: "Ontology node",
  datamart: "Domain overview",
  qbe: "Past query",
};

/** AI.CORTEX_SENSE_LOOKUP's JSON to documents with a readable title: a table
 *  page's heading, an ontology node's first line, a past query's question. */
export function parseSense(raw: unknown): SenseResult {
  let body: Record<string, unknown>;
  try {
    body = typeof raw === "string" ? JSON.parse(raw) : (raw as Record<string, unknown>) ?? {};
  } catch {
    return { available: false, note: "Cortex Sense returned something that isn't JSON.", documents: [] };
  }
  if (!body.available) return { available: false, note: s(body.note) ?? "Cortex Sense isn't available.", documents: [] };
  const docs = Array.isArray(body.documents) ? (body.documents as Row[]) : [];
  return {
    available: true,
    context: s(body.context) ?? undefined,
    documents: docs.map((d) => {
      const content = String(d.content ?? "");
      const firstLine = content.split("\n").map((l) => l.trim()).find(Boolean) ?? "";
      const title = firstLine.replace(/^#+\s*/, "").replace(/^Question:\s*/, "").slice(0, 140);
      return { kind: String(d.kind ?? ""), about: String(d.about ?? ""), title: title || String(d.about ?? ""), content };
    }),
  };
}
