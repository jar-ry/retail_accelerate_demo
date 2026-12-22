// Minimal embed host for the Baby Mart demo platform sign-up app.
//
// Serves one page with the sign-up app in an iframe, and one endpoint that mints
// a fresh, single-use embed URL per visit (the "viewers without a Snowflake
// account" model). The SIGNUP_SVC service user signs a key-pair JWT; nothing
// else is exposed. No dependencies: Node 20+.
//
//   SNOWFLAKE_ACCOUNT=SFSEAPAC-RETAIL_APJ_AWS \
//   SNOWFLAKE_ACCOUNT_URL=https://sfseapac-retail_apj_aws.snowflakecomputing.com \
//   SNOWFLAKE_PRIVATE_KEY_PATH=/secure/signup_svc_rsa_key.p8 \
//   PARENT_ORIGIN=https://<your-host> PORT=3000 node server.mjs
//
// PARENT_ORIGIN must be registered in STREAMLIT_EMBEDDING_CONTROLS (see
// demo-platform/bootstrap/10_signup_embedding.sql) and be the exact origin
// browsers load this page from.
import crypto from "node:crypto";
import fs from "node:fs";
import http from "node:http";

const env = (name, fallback) => {
  const v = process.env[name] ?? fallback;
  if (v === undefined) throw new Error(`Set ${name}`);
  return v;
};

const ACCOUNT = env("SNOWFLAKE_ACCOUNT").toUpperCase().replace(/\./g, "-");
const ACCOUNT_URL = env("SNOWFLAKE_ACCOUNT_URL");
const USER = env("SNOWFLAKE_USER", "SIGNUP_SVC").toUpperCase();
const ROLE = env("SNOWFLAKE_ROLE", "SIGNUP_APP_ROLE");
const APP = env("STREAMLIT_APP", "PLATFORM.SIGNUP.SIGNUP_APP");
const PARENT_ORIGIN = env("PARENT_ORIGIN");
const PORT = Number(env("PORT", "3000"));
const KEY = crypto.createPrivateKey({
  key: fs.readFileSync(env("SNOWFLAKE_PRIVATE_KEY_PATH")),
  ...(process.env.SNOWFLAKE_PRIVATE_KEY_PASSPHRASE && { passphrase: process.env.SNOWFLAKE_PRIVATE_KEY_PASSPHRASE }),
});

// RS256 JWT: iss = ACCOUNT.USER.SHA256:<public key fingerprint>, sub = ACCOUNT.USER.
function keypairJwt() {
  const fingerprint = crypto
    .createHash("sha256")
    .update(crypto.createPublicKey(KEY).export({ type: "spki", format: "der" }))
    .digest("base64");
  const qualifiedUser = `${ACCOUNT}.${USER}`;
  const now = Math.floor(Date.now() / 1000);
  const b64 = (o) => Buffer.from(JSON.stringify(o)).toString("base64url");
  const body = `${b64({ alg: "RS256", typ: "JWT" })}.${b64({
    iss: `${qualifiedUser}.SHA256:${fingerprint}`,
    sub: qualifiedUser,
    iat: now,
    exp: now + 300,
  })}`;
  return `${body}.${crypto.sign("RSA-SHA256", Buffer.from(body), KEY).toString("base64url")}`;
}

async function mintEmbedUrl() {
  const [db, schema, name] = APP.split(".").map(encodeURIComponent);
  const res = await fetch(`${ACCOUNT_URL}/api/v2/databases/${db}/schemas/${schema}/streamlits/${name}:generate-embed-url`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Authorization: `Bearer ${keypairJwt()}`,
      "X-Snowflake-Authorization-Token-Type": "KEYPAIR_JWT",
      "X-Snowflake-Role": ROLE, // required: the app is resolved and run under this role
    },
    body: JSON.stringify({ parent_origin: PARENT_ORIGIN }),
  });
  if (!res.ok) throw new Error(`${res.status}`);
  return (await res.json()).embed_url;
}

// A cheap per-IP limit: each embed URL starts a viewer session in Snowflake.
const recent = new Map();
const allowed = (ip) => {
  const now = Date.now();
  const hits = (recent.get(ip) || []).filter((t) => now - t < 60_000);
  hits.push(now);
  recent.set(ip, hits);
  return hits.length <= 10;
};

const PAGE = `<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Baby Mart demo platform: sign up</title>
<style>html,body{margin:0;height:100%;font-family:system-ui,sans-serif}#msg{padding:2rem}iframe{border:0;width:100%;height:100vh}</style>
</head><body><p id="msg">Loading...</p>
<script>
let requested = false;
async function load() {
  if (requested) return; // the embed URL is single-use: mint once per page load
  requested = true;
  try {
    const r = await fetch("/api/embed-url", { cache: "no-store" });
    const d = await r.json();
    if (!d.embedUrl) throw new Error();
    const f = document.createElement("iframe");
    f.src = d.embedUrl;
    f.title = "Baby Mart demo platform sign-up";
    f.allow = "clipboard-read; clipboard-write";
    document.body.replaceChildren(f);
  } catch {
    document.getElementById("msg").textContent = "The sign-up page is unavailable right now. Please try again shortly.";
  }
}
window.addEventListener("message", (e) => {
  if (!e.origin.endsWith(".snowflake.app")) return;
  if (e.data?.type === "SNOWFLAKE_EMBED_SESSION_EXPIRED") location.reload();
});
load();
</script></body></html>`;

http
  .createServer(async (req, res) => {
    const security = {
      "Cache-Control": "no-store",
      "Referrer-Policy": "no-referrer",
      "X-Content-Type-Options": "nosniff",
    };
    if (req.method === "GET" && req.url === "/") {
      res.writeHead(200, { ...security, "Content-Type": "text/html; charset=utf-8" });
      return res.end(PAGE);
    }
    if (req.method === "GET" && req.url === "/api/embed-url") {
      if (!allowed(req.socket.remoteAddress || "?")) {
        res.writeHead(429, { ...security, "Content-Type": "application/json" });
        return res.end(JSON.stringify({ error: "Too many requests" }));
      }
      try {
        const embedUrl = await mintEmbedUrl(); // a bearer credential: never log or cache it
        res.writeHead(200, { ...security, "Content-Type": "application/json" });
        return res.end(JSON.stringify({ embedUrl }));
      } catch (e) {
        console.error("mint failed:", e.message); // the status code only
        res.writeHead(502, { ...security, "Content-Type": "application/json" });
        return res.end(JSON.stringify({ error: "unavailable" }));
      }
    }
    res.writeHead(404, security);
    res.end();
  })
  .listen(PORT, () => console.log(`sign-up host on :${PORT}, embedding ${APP} for ${PARENT_ORIGIN}`));
