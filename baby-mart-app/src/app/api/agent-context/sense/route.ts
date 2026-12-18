import { NextResponse } from "next/server";
import { querySnowflakeWithBinds } from "@/lib/snowflake";
import { parseSense } from "@/lib/agent-context";
import { demoSources } from "@/lib/context-demo-sources";

// GET /api/agent-context/sense?q=<question>[&demo=]
//
// What Cortex Sense hands the sense agent for a question: the same call its
// CortexSenseLookup tool makes (AI.CORTEX_SENSE_LOOKUP), so the page shows exactly
// the documents the agent would have been given.

export async function GET(req: Request) {
  const src = demoSources(req);
  if (!src) return NextResponse.json({ error: "Unknown demo." }, { status: 400 });
  const q = (new URL(req.url).searchParams.get("q") ?? "").trim().slice(0, 500);
  if (!q) return NextResponse.json({ error: "Ask a question." }, { status: 400 });
  try {
    const rows = await querySnowflakeWithBinds(`CALL ${src.senseLookup}(?)`, [q]);
    const raw = rows[0] ? Object.values(rows[0])[0] : null;
    return NextResponse.json({ question: q, ...parseSense(raw) });
  } catch (e) {
    return NextResponse.json({ error: e instanceof Error ? e.message : "Cortex Sense could not be read." }, { status: 500 });
  }
}
