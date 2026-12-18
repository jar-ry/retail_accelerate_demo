import { NextResponse } from "next/server";
import { querySnowflake } from "@/lib/snowflake";
import { parseSemanticView } from "@/lib/agent-context";
import { demoSources } from "@/lib/context-demo-sources";

// GET /api/agent-context/semantic-view[?demo=]
//
// The plain semantic view every compare agent queries (sql/55, or the one the
// ?demo= names): its tables, relationships, dimensions, facts and metrics, as
// DESCRIBE reports them.

export async function GET(req: Request) {
  const src = demoSources(req);
  if (!src) return NextResponse.json({ error: "Unknown demo." }, { status: 400 });
  const SV = src.semanticView;
  try {
    const rows = await querySnowflake(`DESCRIBE SEMANTIC VIEW ${SV}`);
    return NextResponse.json({ name: SV.split(".").pop(), ...parseSemanticView(rows) });
  } catch (e) {
    return NextResponse.json({ error: e instanceof Error ? e.message : "The semantic view could not be read." }, { status: 500 });
  }
}
