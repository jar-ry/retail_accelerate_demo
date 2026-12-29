// Minimal embed host for the Baby Mart demo platform sign-up app.
//
// Serves one page with the sign-up app in an iframe, and one endpoint that mints
// a fresh, single-use embed URL per visit (the "viewers without a Snowflake
// account" model). The SIGNUP_SVC service user signs a key-pair JWT; nothing
// else is exposed. No dependencies: Node 20+.
//
// It runs on Snowhouse as a Snowflake App Runtime app (app.yml), so only
// signed-in Snowflake employees reach it. To run it locally:
//
//   SIGNUP_ACCOUNT=SFSEAPAC-RETAIL_APJ_AWS \
//   SIGNUP_ACCOUNT_URL=https://sfseapac-retail_apj_aws.snowflakecomputing.com \
//   SIGNUP_PRIVATE_KEY_PATH=/secure/signup_svc_rsa_key.p8 \
//   PARENT_ORIGIN=http://localhost:3000 PORT=3000 node server.mjs
//
// SIGNUP_* rather than SNOWFLAKE_*: App Runtime sets SNOWFLAKE_ACCOUNT and
// SNOWFLAKE_HOST to the account the app runs in, not the one it embeds from.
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

const ACCOUNT = env("SIGNUP_ACCOUNT").toUpperCase().replace(/\./g, "-");
const ACCOUNT_URL = env("SIGNUP_ACCOUNT_URL");
const USER = env("SIGNUP_USER", "SIGNUP_SVC").toUpperCase();
const ROLE = env("SIGNUP_ROLE", "SIGNUP_APP_ROLE");
const APP = env("STREAMLIT_APP", "PLATFORM.SIGNUP.SIGNUP_APP");
const PARENT_ORIGIN = env("PARENT_ORIGIN");
const PORT = Number(env("PORT", "3000"));
const HOSTNAME = env("HOSTNAME", "0.0.0.0");
// App Runtime mounts the SIGNUP_SVC_KEY secret here (app.yml).
const KEY_PATH = env("SIGNUP_PRIVATE_KEY_PATH", "/secrets/SIGNUP_SVC_KEY/secret_string");

// Read on every mint, so a rotated secret takes effect without a redeploy.
const privateKey = () =>
  crypto.createPrivateKey({
    key: fs.readFileSync(KEY_PATH),
    ...(process.env.SIGNUP_PRIVATE_KEY_PASSPHRASE && { passphrase: process.env.SIGNUP_PRIVATE_KEY_PASSPHRASE }),
  });

// RS256 JWT: iss = ACCOUNT.USER.SHA256:<public key fingerprint>, sub = ACCOUNT.USER.
function keypairJwt() {
  const key = privateKey();
  const fingerprint = crypto
    .createHash("sha256")
    .update(crypto.createPublicKey(key).export({ type: "spki", format: "der" }))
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
  return `${body}.${crypto.sign("RSA-SHA256", Buffer.from(body), key).toString("base64url")}`;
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

// A cheap per-visitor limit: each embed URL starts a viewer session in Snowflake.
// Behind App Runtime's sign-in proxy every request arrives from the proxy, so key
// on the signed-in user, a header the ingress sets and overwrites.
const recent = new Map();
const allowed = (who) => {
  const now = Date.now();
  const hits = (recent.get(who) || []).filter((t) => now - t < 60_000);
  hits.push(now);
  recent.set(who, hits);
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
      if (!allowed(req.headers["sf-context-current-user"] || req.socket.remoteAddress || "?")) {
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
  .listen(PORT, HOSTNAME, () => console.log(`sign-up host on ${HOSTNAME}:${PORT}, embedding ${APP} for ${PARENT_ORIGIN}`));
