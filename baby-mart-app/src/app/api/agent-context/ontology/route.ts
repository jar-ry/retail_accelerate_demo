import { NextResponse } from "next/server";
import { querySnowflake } from "@/lib/snowflake";
import { parseOntology } from "@/lib/agent-context";
import { demoSources } from "@/lib/context-demo-sources";

// GET /api/agent-context/ontology[?demo=]
//
// The Business Ontology as the ontology agent sees it: AI.ONTOLOGY_SNAPSHOT, the
// copy of the domain's ACTIVE nodes that AI.ONTOLOGY_LOOKUP reads (the live graph
// reads take tens of seconds, so the tool and this page read the copy). Another
// ?demo= reads its own copy.

export async function GET(req: Request) {
  const src = demoSources(req);
  if (!src) return NextResponse.json({ error: "Unknown demo." }, { status: 400 });
  try {
    const rows = await querySnowflake(`
      SELECT NAME, ITEM_KIND, DEFINITION, FORMULA, SYNONYMS, RELATIONSHIPS, REPRESENTED_BY, DOMAIN,
             TO_VARCHAR(SNAPSHOT_AT, 'YYYY-MM-DD') AS SNAPSHOT_AT
      FROM ${src.ontologySnapshot}`);
    return NextResponse.json(parseOntology(rows));
  } catch (e) {
    return NextResponse.json({ error: e instanceof Error ? e.message : "The Business Ontology could not be read." }, { status: 500 });
  }
}
