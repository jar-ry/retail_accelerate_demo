import { NextRequest, NextResponse } from "next/server";
import { QueryError } from "@/lib/db";
import { sessionUser } from "@/lib/session";
import { getAudit, getLists, getRow, getWorklist, resetActions, saveAction } from "@/lib/writeback/handlers";

// ─── Unhealthy Stock write-back API ──────────────────────────────────────────────────
//
// One catch-all route for the /writeback pages (src/lib/writeback/handlers.ts).
// Saves name the signed-in Snowflake user (from the SPCS ingress header), so the
// audit trail records who made each change. Errors come back as JSON {error}.

export const dynamic = "force-dynamic";

type Ctx = { params: Promise<{ path: string[] }> | { path: string[] } };

const p = (req: NextRequest, k: string) => req.nextUrl.searchParams.get(k);

const GETS: Record<string, (req: NextRequest) => Promise<unknown>> = {
  worklist: () => getWorklist(),
  row: (req) => getRow(p(req, "id")),
  lists: () => getLists(),
  audit: (req) => getAudit(p(req, "id")),
};

const POSTS: Record<string, (req: NextRequest) => Promise<unknown>> = {
  save: async (req) => saveAction(await req.json().catch(() => null), sessionUser(req)),
  reset: (req) => resetActions(sessionUser(req)),
};

function fail(e: unknown, where: string) {
  if (e instanceof QueryError) return NextResponse.json({ error: e.message }, { status: e.status });
  console.error(new Date().toISOString(), `[api/writeback/${where}] failed`, e);
  return NextResponse.json({ error: e instanceof Error ? e.message : "Request failed" }, { status: 500 });
}

/** The handler for a path, from the map's own keys: a plain lookup would also
 *  answer "constructor" or "toString" with whatever Object.prototype holds. */
function route<T>(map: Record<string, T>, key: string): T | undefined {
  return Object.hasOwn(map, key) ? map[key] : undefined;
}

async function handle(map: Record<string, (req: NextRequest) => Promise<unknown>>, request: NextRequest, ctx: Ctx) {
  const { path } = await ctx.params;
  const key = path.join("/");
  const handler = route(map, key);
  if (!handler) return NextResponse.json({ error: `No write-back endpoint '${key}'` }, { status: 404 });
  try {
    return NextResponse.json(await handler(request));
  } catch (e) {
    return fail(e, key);
  }
}

export const GET = (request: NextRequest, ctx: Ctx) => handle(GETS, request, ctx);
export const POST = (request: NextRequest, ctx: Ctx) => handle(POSTS, request, ctx);
