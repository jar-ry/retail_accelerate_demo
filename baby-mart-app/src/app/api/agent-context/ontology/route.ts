import { NextResponse } from "next/server";
import { querySnowflake } from "@/lib/snowflake";
import { parseOntology } from "@/lib/agent-context";

// GET /api/agent-context/ontology
//
// The Business Ontology as the ontology agent sees it: AI.ONTOLOGY_SNAPSHOT, the
// copy of the domain's ACTIVE nodes that AI.ONTOLOGY_LOOKUP reads (the live graph
// reads take tens of seconds, so the tool and this page read the copy).

export async function GET() {
  try {
    const rows = await querySnowflake(`
      SELECT NAME, ITEM_KIND, DEFINITION, FORMULA, SYNONYMS, RELATIONSHIPS, REPRESENTED_BY, DOMAIN,
             TO_VARCHAR(SNAPSHOT_AT, 'YYYY-MM-DD') AS SNAPSHOT_AT
      FROM BABY_MART_DEMO.AI.ONTOLOGY_SNAPSHOT`);
    return NextResponse.json(parseOntology(rows));
  } catch (e) {
    return NextResponse.json({ error: e instanceof Error ? e.message : "The Business Ontology could not be read." }, { status: 500 });
  }
}
