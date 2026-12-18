// ─── Unhealthy Stock: write-back schema (server only) ────────────────────────────────
//
// The Unhealthy Stock write-back demo lives in its own schema, BABY_MART_DEMO.WRITEBACK
// (sql/70-71). Interpolated into every query in ./handlers.ts, so it must never
// carry user input: it is an operator setting. Override with
// WRITEBACK_SCHEMA=<DB>.<SCHEMA> (app.yml).

import { DB } from "@/lib/snowflake";

export const S = process.env.WRITEBACK_SCHEMA?.trim() || `${DB}.WRITEBACK`;
