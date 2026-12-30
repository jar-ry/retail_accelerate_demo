// Sign-up API for the Baby Mart demo platform (SFSEAPAC-RETAIL_APJ_AWS).
//
// The GitHub Pages form (demo-platform/apps/signup-page) posts
// {email, name, team} here. This function checks them, then calls
// PLATFORM.ADMIN.REQUEST_ACCESS through the Snowflake SQL API as
// SVC_SIGNUP_API; the provisioning task does the rest. There is no secret:
// Vercel gives each request a short-lived OIDC token for this project's
// production environment, and Snowflake trusts exactly that token for that
// user (workload identity federation; demo-platform/bootstrap/10_signup_api.sql).
// No dependencies.
// Fixed, not configurable: this identity can only ever do this one thing.
const ACCOUNT_URL = "https://sfseapac-retail_apj_aws.snowflakecomputing.com";
const ROLE = "SIGNUP_API_ROLE";
const WAREHOUSE = "SIGNUP_WH";
const ALLOWED_ORIGIN = "https://jar-ry.github.io";

// The same rules as REQUEST_ACCESS, so junk never wakes the warehouse.
const TEAMS = ["Account Executive", "Solution Engineer", "Partner team", "Specialist", "Other"];
const EMAIL_RE = /^[a-z0-9._%+-]+@snowflake\.com$/;
const NAME_RE = /^[A-Za-z][A-Za-z .'-]{0,99}$/;
const UNAVAILABLE = "Sign-up is unavailable right now. Please try again in a few minutes.";

const CORS = {
  "Access-Control-Allow-Origin": ALLOWED_ORIGIN,
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type",
  "Access-Control-Max-Age": "600",
  Vary: "Origin",
};

const reply = (status, ok, message) =>
  Response.json({ ok, message }, { status, headers: { ...CORS, "Cache-Control": "no-store" } });

// Best effort, per instance: REQUEST_ACCESS also caps sign-ups per hour across everyone.
const recent = new Map();
function allowed(ip) {
  const now = Date.now();
  const hits = (recent.get(ip) || []).filter((t) => now - t < 10 * 60_000);
  hits.push(now);
  recent.set(ip, hits);
  if (recent.size > 5000) recent.clear();
  return hits.length <= 5;
}

function problem({ email, name, team }) {
  if (!EMAIL_RE.test(email) || email.length > 120) return "Use your @snowflake.com email address.";
  if (!NAME_RE.test(name)) return "Enter your name using letters, spaces, hyphens or apostrophes.";
  if (!TEAMS.includes(team)) return "Choose your team.";
  return "";
}

async function requestAccess(token, { email, name, team }) {
  const res = await fetch(`${ACCOUNT_URL}/api/v2/statements`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Accept: "application/json",
      Authorization: `Bearer WIF.OIDC.${token}`,
      "X-Snowflake-Authorization-Token-Type": "WORKLOAD_IDENTITY_FEDERATION",
      "User-Agent": "baby-mart-signup-api/1.0",
    },
    // Bind variables: the form's values never become part of the SQL text.
    body: JSON.stringify({
      statement: "CALL PLATFORM.ADMIN.REQUEST_ACCESS(?, ?, ?)",
      bindings: {
        1: { type: "TEXT", value: email },
        2: { type: "TEXT", value: name },
        3: { type: "TEXT", value: team },
      },
      role: ROLE,
      warehouse: WAREHOUSE,
      timeout: 30,
    }),
    signal: AbortSignal.timeout(25_000),
  });
  if (res.status !== 200) throw new Error(`Snowflake answered ${res.status}`);
  const raw = (await res.json()).data?.[0]?.[0];
  const result = typeof raw === "string" ? JSON.parse(raw) : raw;
  if (!result || typeof result.message !== "string") throw new Error("unexpected result shape");
  return { ok: result.ok === true, message: result.message };
}

export default {
  async fetch(request) {
    if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: CORS });
    if (request.method !== "POST") return reply(405, false, "Use the sign-up form.");
    if (request.headers.get("origin") !== ALLOWED_ORIGIN) return reply(403, false, "Use the sign-up form.");
    const ip = (request.headers.get("x-forwarded-for") || "").split(",")[0].trim() || "unknown";
    if (!allowed(ip)) return reply(429, false, "Too many requests. Please try again in a few minutes.");

    const text = await request.text();
    if (text.length > 2000) return reply(413, false, "That request is too large.");
    let body;
    try {
      body = JSON.parse(text);
    } catch {
      return reply(400, false, "Use the sign-up form.");
    }
    const input = {
      email: String(body?.email ?? "").trim().toLowerCase(),
      name: String(body?.name ?? "").trim().replace(/\s+/g, " "),
      team: String(body?.team ?? ""),
    };
    const invalid = problem(input);
    if (invalid) return reply(400, false, invalid);

    // Vercel adds this header to every request once OIDC federation is enabled.
    const token = request.headers.get("x-vercel-oidc-token");
    if (!token) {
      console.error("no OIDC token: enable OIDC federation for this Vercel project");
      return reply(503, false, UNAVAILABLE);
    }
    try {
      const result = await requestAccess(token, input);
      return reply(200, result.ok, result.message);
    } catch (e) {
      console.error("request failed:", e.message); // status or error name only, never the token or the inputs
      return reply(502, false, UNAVAILABLE);
    }
  },
};
