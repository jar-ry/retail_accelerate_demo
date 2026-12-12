import { NextResponse } from "next/server";
import { querySnowflakeWithBinds } from "@/lib/snowflake";
import { parseSense } from "@/lib/agent-context";

// GET /api/agent-context/sense?q=<question>
//
// What Cortex Sense hands the sense agent for a question: the same call its
// CortexSenseLookup tool makes (AI.CORTEX_SENSE_LOOKUP), so the page shows exactly
// the documents the agent would have been given.

export async function GET(req: Request) {
  const q = (new URL(req.url).searchParams.get("q") ?? "").trim().slice(0, 500);
  if (!q) return NextResponse.json({ error: "Ask a question." }, { status: 400 });
  try {
    const rows = await querySnowflakeWithBinds("CALL BABY_MART_DEMO.AI.CORTEX_SENSE_LOOKUP(?)", [q]);
    const raw = rows[0] ? Object.values(rows[0])[0] : null;
    return NextResponse.json({ question: q, ...parseSense(raw) });
  } catch (e) {
    return NextResponse.json({ error: e instanceof Error ? e.message : "Cortex Sense could not be read." }, { status: 500 });
  }
}
