// ─── Sample mode: which recorded response answers a request ──────────────────
//
// A request's key is its method, its app path (decoded, then re-encoded the one
// way encodeURIComponent writes it, so "Rascal + Friends" and
// "Rascal%20%2B%20Friends" are the same page), its query sorted by name, and for
// a POST its JSON body with sorted keys. The same function keys a request when
// it is recorded and when it is answered, so both sides agree by construction.
//
// Agent chat bodies carry the thread and parent message ids of a live
// conversation; the recorded answer belongs to the question, not to the thread,
// so only the fields that pick the answer are kept.

const AGENT_FIELDS = ["agent", "message", "stage", "campaignId"];

/** Canonical form of an app path: each segment decoded and re-encoded. */
function canonicalPath(path: string): string {
  const clean = path.replace(/\/+$/, "") || "/";
  return clean
    .split("/")
    .map((seg) => {
      try {
        return encodeURIComponent(decodeURIComponent(seg));
      } catch {
        return seg;
      }
    })
    .join("/");
}

function canonicalQuery(search: string): string {
  const params = new URLSearchParams(search);
  const pairs = [...params.entries()].sort(([a, av], [b, bv]) => (a === b ? av.localeCompare(bv) : a.localeCompare(b)));
  return pairs.map(([k, v]) => `${encodeURIComponent(k)}=${encodeURIComponent(v)}`).join("&");
}

/** JSON with object keys sorted, so two equal bodies serialise the same. */
export function stableStringify(value: unknown): string {
  if (Array.isArray(value)) return `[${value.map(stableStringify).join(",")}]`;
  if (value && typeof value === "object") {
    const entries = Object.entries(value as Record<string, unknown>)
      .filter(([, v]) => v !== undefined)
      .sort(([a], [b]) => a.localeCompare(b));
    return `{${entries.map(([k, v]) => `${JSON.stringify(k)}:${stableStringify(v)}`).join(",")}}`;
  }
  return JSON.stringify(value ?? null);
}

function canonicalBody(path: string, body: string | null | undefined): string {
  if (!body) return "";
  let parsed: unknown;
  try {
    parsed = JSON.parse(body);
  } catch {
    return body;
  }
  if (path === "/api/agent/chat" && parsed && typeof parsed === "object") {
    const src = parsed as Record<string, unknown>;
    const kept: Record<string, unknown> = {};
    for (const f of AGENT_FIELDS) if (src[f] !== undefined && src[f] !== null) kept[f] = src[f];
    if (typeof kept.message === "string") kept.message = kept.message.trim();
    parsed = kept;
  }
  return stableStringify(parsed);
}

/** The key of a request to an app path ("/api/..."), its query string, and body. */
export function sampleKey(method: string, path: string, search = "", body?: string | null): string {
  const m = (method || "GET").toUpperCase();
  const p = canonicalPath(path);
  const q = canonicalQuery(search);
  const b = m === "GET" || m === "HEAD" ? "" : canonicalBody(p, body);
  return `${m} ${p}${q ? `?${q}` : ""}${b ? ` ${b}` : ""}`;
}

/** A short, file-name-safe id for a key: two 32-bit FNV-1a hashes (different
 *  offsets), base 36. Collisions across a few thousand keys are not a concern. */
export function sampleId(key: string): string {
  const fnv = (seed: number) => {
    let h = seed >>> 0;
    for (let i = 0; i < key.length; i++) {
      h ^= key.charCodeAt(i);
      h = Math.imul(h, 0x01000193) >>> 0;
    }
    return h.toString(36).padStart(7, "0");
  };
  return fnv(0x811c9dc5) + fnv(0x2f0b3a6d);
}
