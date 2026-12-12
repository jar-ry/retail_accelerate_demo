import { NextResponse } from "next/server";
import { querySnowflake } from "@/lib/snowflake";
import { parseSemanticView } from "@/lib/agent-context";

// GET /api/agent-context/semantic-view
//
// The plain semantic view every compare agent queries (sql/55): its tables,
// relationships, dimensions, facts and metrics, as DESCRIBE reports them.

const SV = "BABY_MART_DEMO.ANALYTICS.SV_CATEGORY_MANAGER_PLAIN";

export async function GET() {
  try {
    const rows = await querySnowflake(`DESCRIBE SEMANTIC VIEW ${SV}`);
    return NextResponse.json({ name: SV.split(".").pop(), ...parseSemanticView(rows) });
  } catch (e) {
    return NextResponse.json({ error: e instanceof Error ? e.message : "The semantic view could not be read." }, { status: 500 });
  }
}
