"use client";

// ─── Sample mode: answering /api calls from recorded responses ───────────────
//
// Installed once, when this module is imported (AppShell and the meeting pack
// import it), so it is in place before any page's first fetch: child effects
// run before their parent's, so installing from a parent effect would be late.
//
// Three behaviours, picked per request:
//  - live: the request goes to the app's API as normal;
//  - capture (live, with bm.capture.v1 set in localStorage): as live, and a
//    copy of the response -- each NDJSON line of an agent stream with the second
//    it arrived -- is posted to /api/sample/capture, which records it in
//    Snowflake for scripts/pull_samples.py;
//  - sample: the request is answered from public/sample/, with the recorded
//    response's own rhythm (replay.ts). A request with no recording gets a clear
//    "not in the sample data" error, never live data; a write that was not
//    recorded is acknowledged as a sample and changes nothing.

import { appPath, BASE_PATH, readMode } from "./config";
import { sampleId, sampleKey } from "./key";
import { replaySchedule, replaySeconds, responseDelayMs, type RecordedLine } from "./replay";

export type SampleEntry = { key: string; kind: "json" | "text" | "ndjson"; ms: number };
export type SampleIndex = { version: 1; persona: string; entries: Record<string, SampleEntry>; pages: string[] };
type RecordedBody = { status: number; contentType: string; body: string } | { lines: RecordedLine[] };

const CAPTURE_KEY = "bm.capture.v1";
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));

/** The app path and query of a fetch target, when it is one of the app's /api
 *  routes; null for anything else (assets, other origins). */
function apiTarget(input: RequestInfo | URL): { path: string; search: string } | null {
  const raw = typeof input === "string" ? input : input instanceof URL ? input.href : input.url;
  let url: URL;
  try {
    url = new URL(raw, window.location.href);
  } catch {
    return null;
  }
  if (url.origin !== window.location.origin) return null;
  const path = appPath(url.pathname);
  return path.startsWith("/api/") ? { path, search: url.search } : null;
}

function bodyText(init?: RequestInit): string | null {
  const b = init?.body;
  return typeof b === "string" ? b : null;
}

// ─── Sample answers ──────────────────────────────────────────────────────────

let indexPromise: Promise<SampleIndex | null> | null = null;
function loadIndex(realFetch: typeof fetch): Promise<SampleIndex | null> {
  indexPromise ??= realFetch(`${BASE_PATH}/sample/index.json`)
    .then((r) => (r.ok ? (r.json() as Promise<SampleIndex>) : null))
    .catch(() => null);
  return indexPromise;
}

/** The recorded entry for a key: the exact request, else (for a GET) the same
 *  path with any query, so a page asked with a different filter still shows
 *  the recorded view rather than an error. */
function findEntry(index: SampleIndex, key: string): string | null {
  const id = sampleId(key);
  if (index.entries[id]) return id;
  if (!key.startsWith("GET ")) return null;
  const path = key.split(/[? ]/, 2).join(" ").replace(/^GET /, "");
  const prefix = `GET ${path}`;
  for (const [eid, e] of Object.entries(index.entries)) {
    if (e.key === prefix || e.key.startsWith(`${prefix}?`)) return eid;
  }
  return null;
}

function jsonResponse(status: number, value: unknown): Response {
  return new Response(JSON.stringify(value), { status, headers: { "Content-Type": "application/json" } });
}

/** An agent stream replayed: the recorded NDJSON lines, in order, spread over
 *  a few seconds, as a streaming body the chat client reads like a live one. */
function replayStream(lines: RecordedLine[], recordedSeconds: number): Response {
  const at = replaySchedule(lines, replaySeconds(recordedSeconds));
  const enc = new TextEncoder();
  const body = new ReadableStream<Uint8Array>({
    async start(controller) {
      const start = Date.now();
      for (let i = 0; i < lines.length; i++) {
        const wait = at[i] - (Date.now() - start);
        if (wait > 0) await sleep(wait);
        controller.enqueue(enc.encode(`${lines[i].line}\n`));
      }
      controller.close();
    },
  });
  return new Response(body, { status: 200, headers: { "Content-Type": "application/x-ndjson" } });
}

async function answerFromSample(realFetch: typeof fetch, key: string, method: string): Promise<Response> {
  const index = await loadIndex(realFetch);
  if (!index) return jsonResponse(503, { error: "The sample data could not be loaded." });
  const id = findEntry(index, key);
  if (!id) {
    if (key.startsWith("POST /api/agent/chat")) {
      // The chat client reads a stream; say why there is no answer, and end it.
      await sleep(600);
      const lines = [
        { type: "error", message: "In sample mode only the suggested questions have recorded answers. Pick one, or switch to Live to ask your own." },
        { type: "done" },
      ].map((e) => JSON.stringify(e)).join("\n");
      return new Response(`${lines}\n`, { status: 200, headers: { "Content-Type": "application/x-ndjson" } });
    }
    if (method !== "GET") {
      await sleep(400);
      return jsonResponse(200, { ok: true, sample: true, message: "Sample mode: nothing was saved." });
    }
    console.warn("[sample] no recorded response for", key);
    return jsonResponse(404, { error: "This view is not in the sample data. Switch to Live to load it from Snowflake." });
  }
  const entry = index.entries[id];
  const rec = (await realFetch(`${BASE_PATH}/sample/r/${id}.json`).then((r) => r.json())) as RecordedBody;
  if ("lines" in rec) return replayStream(rec.lines, entry.ms / 1000);
  await sleep(responseDelayMs(entry.ms));
  return new Response(rec.body, { status: rec.status, headers: { "Content-Type": rec.contentType || "application/json" } });
}

// ─── Capture ─────────────────────────────────────────────────────────────────

function captureTarget(): { persona: string } | null {
  try {
    const raw = window.localStorage.getItem(CAPTURE_KEY);
    return raw ? (JSON.parse(raw) as { persona: string }) : null;
  } catch {
    return null;
  }
}

function postCapture(realFetch: typeof fetch, record: Record<string, unknown>): void {
  realFetch(`${BASE_PATH}/api/sample/capture`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(record),
  }).catch(() => {});
}

/** Pass the response through, and record a copy once it has fully arrived. */
function captureResponse(realFetch: typeof fetch, res: Response, key: string, started: number, persona: string): Response {
  const page = appPath(window.location.pathname) + window.location.search;
  const type = res.headers.get("content-type") ?? "";
  const base = { id: sampleId(key), key, persona, page };
  if (type.includes("ndjson") && res.body) {
    const [mine, theirs] = res.body.tee();
    (async () => {
      const reader = mine.getReader();
      const dec = new TextDecoder();
      const lines: RecordedLine[] = [];
      let buf = "";
      for (;;) {
        const { done, value } = await reader.read();
        if (done) break;
        buf += dec.decode(value, { stream: true });
        let nl: number;
        while ((nl = buf.indexOf("\n")) >= 0) {
          const line = buf.slice(0, nl).trim();
          buf = buf.slice(nl + 1);
          // Pings keep a live connection open; a replay does not need them.
          if (line && !line.includes('"type":"ping"')) lines.push({ t: (Date.now() - started) / 1000, line });
        }
      }
      postCapture(realFetch, { ...base, kind: "ndjson", ms: Date.now() - started, payload: { lines } });
    })().catch(() => {});
    return new Response(theirs, { status: res.status, statusText: res.statusText, headers: res.headers });
  }
  res
    .clone()
    .text()
    .then((body) => {
      postCapture(realFetch, {
        ...base,
        kind: type.includes("json") ? "json" : "text",
        ms: Date.now() - started,
        payload: { status: res.status, contentType: type, body },
      });
    })
    .catch(() => {});
  return res;
}

// ─── Install ─────────────────────────────────────────────────────────────────

let installed = false;

export function installSampleFetch(): void {
  if (installed || typeof window === "undefined") return;
  installed = true;
  const realFetch = window.fetch.bind(window);

  window.fetch = async (input: RequestInfo | URL, init?: RequestInit): Promise<Response> => {
    const target = apiTarget(input);
    if (!target || target.path.startsWith("/api/sample/")) return realFetch(input, init);
    const method = (init?.method ?? (input instanceof Request ? input.method : "GET")).toUpperCase();
    const body = bodyText(init);
    // A reconnect to a live agent run has no recording of its own.
    if (body && body.includes('"resume"') && readMode() === "sample") {
      return jsonResponse(200, { ok: true });
    }
    const key = sampleKey(method, target.path, target.search, body);

    if (readMode() === "sample") return answerFromSample(realFetch, key, method);

    const capture = captureTarget();
    if (!capture || (body && body.includes('"resume"'))) return realFetch(input, init);
    const started = Date.now();
    const res = await realFetch(input, init);
    return captureResponse(realFetch, res, key, started, capture.persona);
  };
}

installSampleFetch();
