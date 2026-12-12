import { describe, expect, it } from "vitest";
import { asList, parseOntology, parseSemanticView, parseSense } from "./agent-context";

describe("agent context explorer", () => {
  it("groups DESCRIBE SEMANTIC VIEW rows by object", () => {
    const row = (object_kind: string | null, object_name: string | null, property: string, property_value: string) =>
      ({ object_kind, object_name, parent_entity: null, property, property_value });
    const sv = parseSemanticView([
      row(null, null, "COMMENT", "Plain view"),
      row("TABLE", "DIFOT", "BASE_TABLE_DATABASE_NAME", "DB"),
      row("TABLE", "DIFOT", "BASE_TABLE_SCHEMA_NAME", "ANALYTICS"),
      row("TABLE", "DIFOT", "BASE_TABLE_NAME", "DT_SUPPLIER_DIFOT"),
      row("RELATIONSHIP", "DIFOT_TO_BRANDS", "TABLE", "DIFOT"),
      row("RELATIONSHIP", "DIFOT_TO_BRANDS", "REF_TABLE", "BRANDS"),
      row("RELATIONSHIP", "DIFOT_TO_BRANDS", "FOREIGN_KEY", "[\"BRAND_NAME\"]"),
      row("RELATIONSHIP", "DIFOT_TO_BRANDS", "REF_KEY", "[\"BRAND_NAME\"]"),
      row("METRIC", "DIFOT_RATE", "TABLE", "DIFOT"),
      row("METRIC", "DIFOT_RATE", "EXPRESSION", "AVG(DIFOT_PCT)"),
    ]);
    expect(sv.comment).toBe("Plain view");
    expect(sv.tables).toEqual([{ name: "DIFOT", base: "DB.ANALYTICS.DT_SUPPLIER_DIFOT", comment: null, primaryKey: null }]);
    expect(sv.relationships[0]).toMatchObject({ from: "DIFOT", to: "BRANDS" });
    expect(sv.metrics[0]).toMatchObject({ name: "DIFOT_RATE", expression: "AVG(DIFOT_PCT)", table: "DIFOT" });
  });

  it("reads VARIANT arrays from the driver as arrays or JSON text", () => {
    expect(asList(["a", "b"])).toEqual(["a", "b"]);
    expect(asList('[\n  "DIFOT",\n  "OTIF"\n]')).toEqual(["DIFOT", "OTIF"]);
    expect(asList(null)).toEqual([]);
    expect(asList("not json")).toEqual([]);
  });

  it("orders ontology nodes entity first, policies after metrics", () => {
    const o = parseOntology([
      { NAME: "DIFOT Target", ITEM_KIND: "POLICY", DEFINITION: "96%", SYNONYMS: "[]", DOMAIN: "Baby Mart Category Manager" },
      { NAME: "DIFOT %", ITEM_KIND: "METRIC", FORMULA: "SUM(a*b)/SUM(b)", SYNONYMS: '["OTIF"]' },
      { NAME: "Brand", ITEM_KIND: "ENTITY", RELATIONSHIPS: '["Brand has part Product"]' },
    ]);
    expect(o.domain).toBe("Baby Mart Category Manager");
    expect(o.nodes.map((n) => n.name)).toEqual(["Brand", "DIFOT %", "DIFOT Target"]);
    expect(o.nodes[1].synonyms).toEqual(["OTIF"]);
    expect(o.nodes[0].relationships).toEqual(["Brand has part Product"]);
  });

  it("titles each Cortex Sense document from its first line", () => {
    const r = parseSense(JSON.stringify({ available: true, context: "C", documents: [
      { kind: "table_entity", about: "DB.ANALYTICS.DT_SUPPLIER_DIFOT", content: "# DB.ANALYTICS.DT_SUPPLIER_DIFOT\n\n**Grain:** ..." },
      { kind: "qbe", about: "query_history:1", content: "Question: Which suppliers are below 90?\n\n```sql\nSELECT 1\n```" },
    ] }));
    expect(r.available).toBe(true);
    expect(r.documents.map((d) => d.title)).toEqual(["DB.ANALYTICS.DT_SUPPLIER_DIFOT", "Which suppliers are below 90?"]);
    expect(parseSense(JSON.stringify({ available: false, note: "No context" }))).toEqual({ available: false, note: "No context", documents: [] });
    expect(parseSense("{").available).toBe(false);
  });
});
