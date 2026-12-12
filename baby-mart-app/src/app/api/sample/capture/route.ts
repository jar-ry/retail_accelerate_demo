import { NextRequest, NextResponse } from "next/server";
import { querySnowflakeWithBinds } from "@/lib/snowflake";

// ─── POST /api/sample/capture: record a response for sample mode ─────────────
//
// src/lib/sample/fetch.ts posts here, in capture mode only, a copy of each /api
// response the browser received: its key, how long it took, the page it was on,
// and the body (or an agent stream's lines). scripts/pull_samples.py turns the
// rows into public/sample/ for the packs' no-account mode.
//
// Writes only into AI.SAMPLE_CAPTURE, which is created by hand for a capture
// session and dropped afterwards; with no table there, this does nothing. The
// hosted example has no API routes at all (next.config.js), so this never runs
// there.

const MAX_BYTES = 8_000_000;
const ID = /^[0-9a-z]{14}$/;

export async function POST(req: NextRequest) {
  const text = await req.text();
  if (text.length > MAX_BYTES) return NextResponse.json({ ok: false, error: "too large" }, { status: 413 });
  let r: Record<string, unknown>;
  try {
    r = JSON.parse(text);
  } catch {
    return NextResponse.json({ ok: false, error: "bad json" }, { status: 400 });
  }
  const id = String(r.id ?? "");
  const kind = String(r.kind ?? "");
  if (!ID.test(id) || !["json", "text", "ndjson"].includes(kind)) {
    return NextResponse.json({ ok: false, error: "bad record" }, { status: 400 });
  }
  try {
    await querySnowflakeWithBinds(
      `MERGE INTO BABY_MART_DEMO.AI.SAMPLE_CAPTURE t
       USING (SELECT ? AS PERSONA, ? AS ID, ? AS KEY, ? AS KIND, ? AS MS, ? AS PAGE, ? AS PAYLOAD) s
       ON t.PERSONA = s.PERSONA AND t.ID = s.ID
       WHEN MATCHED THEN UPDATE SET KEY = s.KEY, KIND = s.KIND, MS = s.MS, PAGE = s.PAGE, PAYLOAD = s.PAYLOAD,
         CAPTURED_AT = CURRENT_TIMESTAMP()
       WHEN NOT MATCHED THEN INSERT (PERSONA, ID, KEY, KIND, MS, PAGE, PAYLOAD, CAPTURED_AT)
         VALUES (s.PERSONA, s.ID, s.KEY, s.KIND, s.MS, s.PAGE, s.PAYLOAD, CURRENT_TIMESTAMP())`,
      [
        String(r.persona ?? "").slice(0, 40),
        id,
        String(r.key ?? "").slice(0, 4000),
        kind,
        Math.max(0, Math.round(Number(r.ms) || 0)),
        String(r.page ?? "").slice(0, 1000),
        JSON.stringify(r.payload ?? null),
      ],
    );
    return NextResponse.json({ ok: true });
  } catch {
    // No capture table: capture is off on this deployment.
    return NextResponse.json({ ok: false }, { status: 404 });
  }
}
