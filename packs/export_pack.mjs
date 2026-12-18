#!/usr/bin/env node
// ─── Export one persona of the Baby Mart app as a standalone Snow Pack ───────
//
//   node packs/export_pack.mjs <pack id> [--out <dir>]
//
// Reads packs/<id>.json and writes a fresh tree (default ../packs-out/<repo>/):
// the persona's pages and API routes, the shared shell, and only the src files
// those import (followed through @/ and relative imports), plus the build
// config, the persona's recorded sample data (samples/<persona>.json), and a
// package.json whose scripts build the live app or the hosted example.
//
// The tree is checked before it is written out: an account identifier, a
// personal detail or a customer name anywhere in it fails the export (LEAKS).

import { cpSync, existsSync, mkdirSync, readdirSync, readFileSync, rmSync, statSync, writeFileSync } from "node:fs";
import { dirname, extname, join, relative, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const HERE = dirname(fileURLToPath(import.meta.url));
const APP = resolve(HERE, "../baby-mart-app");
const SRC = join(APP, "src");

// Text that must never leave in a pack. Case-insensitive. (The owner's name is
// public on purpose; their Snowflake user name, emails and accounts are not.)
export const LEAKS = [
  /sfseapac/i, /jchen_aws1/i, /snowhouse/i, /sfcogsops/i, /\bjarchen\b/i,
  /snowflakecomputing\.app/i, /[a-z0-9-]+-spcs\.[a-z0-9.-]+\.snowflake\.app/i, /c5qbiaixd/i, /n4cy5is/i,
  /\banko\b/i, /home mart/i, /kmart/i, /bunnings/i, /officeworks/i, /onedigital/i, /wesfarmers/i,
  /[A-Z0-9._%+-]+@snowflake\.com/i, /gmail\.com/i,
];

const args = process.argv.slice(2);
const id = args[0];
if (!id) {
  console.error("usage: node packs/export_pack.mjs <pack id> [--out <dir>]");
  process.exit(2);
}
const pack = JSON.parse(readFileSync(join(HERE, `${id}.json`), "utf8"));
const outIdx = args.indexOf("--out");
const OUT = resolve(outIdx >= 0 ? args[outIdx + 1] : join(HERE, "..", "..", "packs-out", pack.repo));

// Persona markers in the app's source keep one persona's code out of another's
// pack. Line comments, in JS or JSX:
//
//   // pack:only supply,planning     kept only in those packs (and the full app)
//   ...
//   // pack:end
//
//   // pack:full                      kept only in the full app; in every pack
//   ...                               these lines are replaced by the
//   // pack:replace <one line>        pack:replace lines, uncommented
//   // pack:replace:hop <one line>    (or only in the packs named)
//   // pack:end
//
// The marker lines themselves never reach a pack. A pack:replace line is a
// comment in the full app, so it cannot sit inside JSX.
const MARK = /^\s*(?:\/\/|\{\/\*)\s*pack:(only|full|replace|end)(?::([\w,]+))?\b ?(.*?)\s*(?:\*\/\})?\s*$/;
function stripPersonaBlocks(rel, text) {
  if (!text.includes("pack:")) return text;
  const out = [];
  const stack = []; // { keep, replace: [] }
  const keeping = () => stack.every((s) => s.keep);
  for (const line of text.split("\n")) {
    const m = MARK.exec(line);
    if (!m) {
      if (keeping()) out.push(line);
      continue;
    }
    const [, kind, only, arg] = m;
    if (kind === "only") stack.push({ keep: arg.split(",").map((s) => s.trim()).includes(pack.persona), replace: [] });
    else if (kind === "full") stack.push({ keep: false, replace: [] });
    else if (kind === "replace") {
      if (!stack.length) throw new Error(`${rel}: pack:replace outside pack:full`);
      if (!only || only.split(",").includes(pack.persona)) {
        stack[stack.length - 1].replace.push(line.replace(/^(\s*)\/\/\s*pack:replace(?::[\w,]+)? ?/, "$1"));
      }
    } else {
      const top = stack.pop();
      if (!top) throw new Error(`${rel}: pack:end without a start`);
      if (stack.every((s) => s.keep)) out.push(...top.replace);
    }
  }
  if (stack.length) throw new Error(`${rel}: unclosed pack: marker`);
  return out.join("\n");
}

// ─── The import graph ────────────────────────────────────────────────────────

const EXTS = [".ts", ".tsx", ".mjs", ".js", ".json"];
const IMPORT = /(?:import|export)\s[^'"`;]*?from\s*["']([^"']+)["']|import\s*["']([^"']+)["']|import\(\s*["']([^"']+)["']\s*\)|require\(\s*["']([^"']+)["']\s*\)/g;

function resolveImport(spec, fromFile) {
  let base;
  if (spec.startsWith("@/")) base = join(SRC, spec.slice(2));
  else if (spec.startsWith(".")) base = resolve(dirname(fromFile), spec);
  else return null; // a package
  const tries = [base, ...EXTS.map((e) => base + e), ...EXTS.map((e) => join(base, `index${e}`))];
  for (const t of tries) if (existsSync(t) && statSync(t).isFile()) return t;
  throw new Error(`cannot resolve "${spec}" from ${relative(APP, fromFile)}`);
}

function walk(entries) {
  const seen = new Set();
  const stack = [...entries];
  while (stack.length) {
    const f = stack.pop();
    if (seen.has(f)) continue;
    seen.add(f);
    if (![".ts", ".tsx", ".mjs", ".js"].includes(extname(f))) continue;
    // Follow only the imports the pack keeps: another persona's block can
    // import that persona's modules.
    const text = stripPersonaBlocks(relative(APP, f), readFileSync(f, "utf8"));
    for (const m of text.matchAll(IMPORT)) {
      const spec = m[1] ?? m[2] ?? m[3] ?? m[4];
      const target = resolveImport(spec, f);
      if (target) stack.push(target);
    }
  }
  return seen;
}

function filesUnder(dir) {
  if (!existsSync(dir)) throw new Error(`missing ${relative(APP, dir)}`);
  const out = [];
  for (const name of readdirSync(dir)) {
    const p = join(dir, name);
    if (statSync(p).isDirectory()) out.push(...filesUnder(p));
    else out.push(p);
  }
  return out;
}

// Entry points: the shell, the persona's pages and API routes -- Next's own
// files in those folders (page, layout, route); components come in only when
// one of those imports them. `pagesExclude` drops a sub-route nothing in the
// persona links to.
const NEXT_FILES = new Set(["page.tsx", "layout.tsx", "route.ts", "loading.tsx", "error.tsx", "not-found.tsx"]);
const nextFilesUnder = (dir) => filesUnder(dir).filter((f) => NEXT_FILES.has(f.split("/").pop()));
const excluded = (pack.pagesExclude ?? []).map((p) => join(SRC, "app/(shell)", p));
const entries = [
  join(SRC, "app/layout.tsx"),
  join(SRC, "app/globals.css"),
  join(SRC, "app/(shell)/layout.tsx"),
  ...pack.pages.flatMap((p) => nextFilesUnder(join(SRC, "app/(shell)", p))),
  ...(pack.appExtra ?? []).flatMap((p) => nextFilesUnder(join(SRC, "app", p))),
  ...pack.api.flatMap((p) => nextFilesUnder(join(SRC, "app/api", p))),
].filter((f) => !excluded.some((x) => f.startsWith(`${x}/`)));
const files = walk(entries);
// Ambient declarations (src/types/*.d.ts) are picked up by tsconfig, not imported.
for (const f of filesUnder(SRC)) if (f.endsWith(".d.ts")) files.add(f);

// Tests travel with the code they test, when everything they import is in.
for (const f of filesUnder(SRC)) {
  if (!/\.test\.tsx?$/.test(f)) continue;
  const subject = f.replace(/\.test\.(tsx?)$/, ".$1");
  if (!files.has(subject) && !files.has(subject.replace(/\.ts$/, ".tsx"))) continue;
  try {
    const deps = walk([f]);
    if ([...deps].every((d) => d === f || files.has(d) || d.includes("__fixtures__"))) for (const d of deps) files.add(d);
  } catch {
    /* imports something outside the pack: leave the test out */
  }
}

// ─── Write the tree ──────────────────────────────────────────────────────────

const written = new Map(); // relative path -> text (for the leak scan), or null for binary

// Every text file is rewritten for the pack: its own database and warehouse in
// place of the demo's, and the names of the account the samples were recorded
// on replaced, so nothing of that account ships.
const DB = pack.database;
const WH = pack.warehouse;
const REWRITES = [
  [/\bBABY_MART_DEMO\b/g, DB],
  [/\bTEMP\.JARCHEN_/g, `${DB}.`],
  [/\bJARCHEN_(CURATED|ANALYTICS|AI|CAMPAIGN|SENTIMENT|HEAD_OF_PLANNING|APP|RAW)\b/g, "$1"],
  [/\b(?:DEMO_(?:LOAD|ANALYTICS|AI)_WH|RETAIL_AI_EVAL_WH|MNEGLAY_XS)\b/g, WH],
  [/\bJARCHEN\b/g, "DEMO_USER"],
  [/\bjarchen\b/g, "demo_user"],
  [/\bSALES_ENGINEER\b/g, pack.role],
];
function rewrite(rel, text) {
  let out = /\.(tsx?|mjs|js)$/.test(rel) ? stripPersonaBlocks(rel, text) : text;
  for (const [re, to] of REWRITES) out = out.replace(re, to);
  for (const e of pack.textEdits ?? []) {
    if (e.file !== rel) continue;
    if (!out.includes(e.remove)) throw new Error(`textEdits: "${e.remove.slice(0, 50)}" not in ${rel}`);
    out = out.replace(e.remove, e.insert ?? "");
  }
  return out;
}

function put(rel, text) {
  const dest = join(OUT, rel);
  mkdirSync(dirname(dest), { recursive: true });
  const out = rewrite(rel, text);
  writeFileSync(dest, out);
  written.set(rel, out);
}

function copy(abs, rel = relative(APP, abs)) {
  const binary = /\.(png|jpe?g|gif|ico|woff2?|parquet|gz)$/i.test(abs);
  if (!binary) return put(rel, readFileSync(abs, "utf8"));
  const dest = join(OUT, rel);
  mkdirSync(dirname(dest), { recursive: true });
  cpSync(abs, dest);
  written.set(rel, null);
}

// Start clean, but keep what other steps own: the snapshot's data/ and sql/
// (packs/snapshot_pack.py), the hosted build in docs/try (build:example), and
// the repository itself (.git).
const KEEP = new Set([".git", "data", "sql", "node_modules"]);
mkdirSync(OUT, { recursive: true });
for (const name of readdirSync(OUT)) if (!KEEP.has(name)) rmSync(join(OUT, name), { recursive: true, force: true });
for (const keep of ["data", "sql"]) {
  const dir = join(OUT, keep);
  if (existsSync(dir)) for (const f of filesUnder(dir)) written.set(relative(OUT, f), /\.parquet$/.test(f) ? null : readFileSync(f, "utf8"));
}

for (const f of [...files].sort()) copy(f);

// The root page sends the reader to the persona's home.
put(
  "src/app/page.tsx",
  `import { redirect } from "next/navigation";\n\nexport default function Home() {\n  redirect("${pack.home}");\n}\n`,
);

for (const f of ["tsconfig.json", "next.config.js", "postcss.config.js", "tailwind.config.ts", "vitest.config.mts", "next-env.d.ts"]) {
  copy(join(APP, f));
}
copy(join(APP, "public/favicon.svg"));

put(
  "pack.config.json",
  `${JSON.stringify(
    { persona: pack.persona, title: pack.title, repo: pack.repo, liveGuideUrl: `https://github.com/jar-ry/${pack.repo}#run-it-live` },
    null,
    2,
  )}\n`,
);

// Sample data: the recorded responses the no-account mode answers from.
// A recorded list can hold old rows that name a customer or an account (an
// assessment run written before the dataset was renamed); those rows are
// dropped. Anything such a name is left in is caught by the leak scan below.
const leaky = (v) => LEAKS.some((re) => re.test(JSON.stringify(v)));
// Per pack: list items that belong to another persona (a planning-scoped SOP
// template in a recorded template list) are dropped the same way.
const foreign = (v) => (pack.sampleDrop ?? []).some((s) => JSON.stringify(v).includes(s));
function scrub(v) {
  if (Array.isArray(v)) return v.filter((x) => !leaky(x) && !foreign(x)).map(scrub);
  if (v && typeof v === "object") return Object.fromEntries(Object.entries(v).map(([k, x]) => [k, scrub(x)]));
  return v;
}
function scrubRecorded(text) {
  const rec = JSON.parse(text);
  if (!("body" in rec) || (!leaky(rec) && !foreign(rec))) return text;
  try {
    rec.body = JSON.stringify(scrub(JSON.parse(rec.body)));
  } catch {
    /* not JSON: left for the leak scan */
  }
  return JSON.stringify(rec);
}
// A recorded response ships only if this pack serves its route, and was
// captured on one of this pack's pages: a recording from a page or route the
// pack leaves out (the AI Assessment's runs) is not part of it.
const servedApi = (key) => {
  const path = key.split(" ")[1].split("?")[0];
  return pack.api.some((a) => path === `/api/${a}` || path.startsWith(`/api/${a}/`));
};
const excludedApi = (key) => (pack.sampleExcludeKeys ?? []).some((re) => new RegExp(re).test(key));
// The repo keeps one file per persona (samples/<persona>.json, written by
// scripts/pull_samples.py); the pack gets the layout sample mode fetches:
// samples/index.json and one samples/r/<id>.json per response.
const samples = join(APP, "samples", `${pack.persona}.json`);
if (existsSync(samples)) {
  const { responses, ...index } = JSON.parse(readFileSync(samples, "utf8"));
  const kept = Object.fromEntries(Object.entries(index.entries).filter(([, e]) => servedApi(e.key) && !excludedApi(e.key)));
  const pageOk = (p) => pack.pages.some((x) => p === `/${x}` || p.startsWith(`/${x}/`)) || (pack.appExtra ?? []).some((x) => p.startsWith(`/${x}/`));
  put("samples/index.json", JSON.stringify({ ...index, version: 1, entries: kept, pages: index.pages.filter(pageOk) }, null, 1));
  for (const id of Object.keys(kept)) put(join("samples", "r", `${id}.json`), scrubRecorded(JSON.stringify(responses[id])));
  const dropped = Object.keys(index.entries).length - Object.keys(kept).length;
  if (dropped) console.log(`  samples: ${dropped} recordings from routes this pack does not serve left out`);
} else {
  console.warn(`! no samples/${pack.persona}.json yet: the hosted example will have no data`);
}

// The pack's own pages and docs (README, BUILD-GUIDE, landing page, images),
// written by hand per pack in packs/<id>/, and the license.
const own = join(HERE, pack.id);
if (existsSync(own)) for (const f of filesUnder(own)) copy(f, relative(own, f));
copy(join(HERE, "LICENSE-APACHE-2.0"), "LICENSE");
put(".github/CODEOWNERS", "# Owners of this Snow Pack.\n* @jar-ry\n");
put("docs/.nojekyll", "");

// package.json: the app's dependencies, and scripts for both builds. The hosted
// build copies the samples into public/ and exports under /<repo>/try.
const pkg = JSON.parse(readFileSync(join(APP, "package.json"), "utf8"));
pkg.name = pack.repo;
pkg.description = pack.title;
pkg.license = "Apache-2.0";
pkg.scripts = {
  dev: "next dev",
  build: "next build",
  start: "next start",
  test: "vitest run",
  "build:example": "node scripts/build-example.mjs",
};
put("package.json", `${JSON.stringify(pkg, null, 2)}\n`);
copy(join(APP, "package-lock.json"));

put(
  "scripts/build-example.mjs",
  `#!/usr/bin/env node
// Build the hosted example: a static export of the app on its recorded sample
// data, for GitHub Pages at /${pack.repo}/try. Output: docs/try/.
//
// A static export needs every dynamic page's parameters at build time, and they
// come from the pages the capture visited. A dynamic route no captured page
// reaches has none, so it is set aside for the build (its links 404 in the
// hosted example) and put back afterwards.
import { cpSync, existsSync, readFileSync, readdirSync, renameSync, rmSync, statSync } from "node:fs";
import { join, relative } from "node:path";
import { execSync } from "node:child_process";

const pages = JSON.parse(readFileSync("samples/index.json", "utf8")).pages ?? [];
const segs = (p) => p.split("/").filter(Boolean).map((x) => { try { return decodeURIComponent(x); } catch { return x; } });
const reached = (pattern) => pages.some((page) => {
  const got = segs(page.split("?")[0]);
  return got.length >= pattern.length && pattern.every((w, i) => /^\\[.+\\]$/.test(w) || w === got[i]);
});
const aside = [];
function walk(dir) {
  for (const name of readdirSync(dir)) {
    const full = join(dir, name);
    if (!statSync(full).isDirectory()) continue;
    const route = relative("src/app", full).split("/").filter((x) => !/^\\(.*\\)$/.test(x));
    if (route[0] === "api") continue; // route handlers are left out of the export anyway
    // A layout can take its params from another route's pages (the meeting pack
    // from the meeting pages): use the pattern it passes to paramsFor.
    const layout = join(full, "layout.tsx");
    const from = existsSync(layout) && /paramsFor\\("([^"]+)"/.exec(readFileSync(layout, "utf8"));
    if (/^\\[.+\\]$/.test(name) && !reached(from ? segs(from[1]) : route)) aside.push(full);
    else walk(full);
  }
}
walk("src/app");
const hold = (p) => join(".example-aside", relative("src/app", p).replaceAll("/", "__"));
rmSync(".example-aside", { recursive: true, force: true });
for (const p of aside) {
  if (!existsSync(".example-aside")) execSync("mkdir .example-aside");
  renameSync(p, hold(p));
  console.log("not in the hosted example (no captured page):", relative("src/app", p));
}
try {
  rmSync("public/sample", { recursive: true, force: true });
  cpSync("samples", "public/sample", { recursive: true });
  execSync("next build", {
    stdio: "inherit",
    env: {
      ...process.env,
      HOSTED_EXAMPLE: "true",
      BASE_PATH: "/${pack.repo}/try",
    },
  });
  rmSync("docs/try", { recursive: true, force: true });
  cpSync("out", "docs/try", { recursive: true });
} finally {
  for (const p of aside) renameSync(hold(p), p);
  rmSync(".example-aside", { recursive: true, force: true });
  rmSync("public/sample", { recursive: true, force: true });
}
console.log("hosted example written to docs/try/");
`,
);

put(
  ".gitignore",
  ["node_modules", ".next/", "out/", "public/sample/", ".example-aside/", ".env.local", "*.log", "tsconfig.tsbuildinfo", ""].join("\n"),
);

// A local pack run reads its persona from the environment too.
put(
  ".env.example",
  `# Copy to .env.local and fill in to run the app live against your account.
# Leave SNOWFLAKE_ACCOUNT unset to run on the bundled sample data.
SNOWFLAKE_ACCOUNT=
SNOWFLAKE_USER=
SNOWFLAKE_ROLE=
SNOWFLAKE_WAREHOUSE=
`,
);

// ─── Leak scan ───────────────────────────────────────────────────────────────

// Each persona's fingerprints: its routes, agents, schemas and names. A pack
// must carry none of another persona's, so every demo stands on its own.
const PERSONA_PRINTS = {
  category: [/["'`]\/meeting\b/, /\bbrandInvestigator\b/, /\bnegotiationBrief\b/, /BRAND_INVESTIGATOR_AGENT/, /NEGOTIATION_BRIEF_AGENT/, /CATEGORY_MANAGER_AGENT/, /Category Manager/, /GENERATE_BATTLECARD/],
  supply: [/["'`]\/replenishment\b/, /\bsupplyRecovery\b/, /\bsupplierDifot\b/, /SUPPLY_RECOVERY_AGENT/, /SUPPLIER_DIFOT_AGENT/, /Supply Chain Planner/i, /\/api\/supply\b/, /Stockout Recovery/i, /DIFOT Investigator/i, /Build a recovery plan/i],
  planning: [/["'`]\/planning\b/, /\/api\/planning\b/, /\bplanInvestigator\b/, /\bplanBuilder\b/, /PLAN_INVESTIGATOR_AGENT/, /PLAN_BUILDER_AGENT/, /MERCH_PLANNING_AGENT/, /MERCH_PLANNING_VIEW/, /Merchandise Planner/i, /Merch Planning/i, /Global Planning/i, /Open-to-Buy Position/i, /Scenario Builder/i, /GENERATE_PLANNING_INSIGHTS/i,
    // Planning's own objects. The Head of Planning model has a DIM_MERCH_HIERARCHY, a
    // PLANNING_SETTING and VW_MFP_* views of its own, so those names alone are not planning's.
    /\b(?:VW_MFP_SUMMARY|VW_MFP_TOTAL|FACT_MFP_PLAN|FACT_MFP_WEEKLY|FACT_OTB_|VW_OTB_|VW_PLANNING_|PLANNING_CLASS_TARGET)\b/, /\bANALYTICS\.PLANNING_SETTING\b/],
  hop: [/["'`]\/hop\b/, /\/api\/hop\b/, /\bhopInvestigator\b/, /\bhopSandbox\b/, /HOP_INVESTIGATOR_AGENT/, /HOP_SANDBOX_AGENT/, /Head of Planning/i, /HEAD_OF_PLANNING/, /lib\/hop\b/, /Sandbox Builder/i, /Planning Investigator/i],
  campaign: [/["'`]\/campaigns\b/, /\/api\/cmp\b/, /\bcampaignBuilder\b/, /\bcampaignInvestigator\b/, /CAMPAIGN_BUILDER_AGENT/, /CAMPAIGN_INVESTIGATOR_AGENT/, /Campaign Manager/i, /Campaign & CRM/i, /Campaign Builder/i, /Campaign Investigator/i, /lib\/campaign\b/, /\bCAMPAIGN\.(?!SUPPLY_POSITION\b)[A-Z_]{3,}\b/, /CAMPAIGN_SCHEMA/, /the campaign persona/i],
  nps: [/["'`]\/sentiment\b/, /\/api\/sentiment\b/, /\bnpsInvestigator\b/, /NPS_INVESTIGATOR_AGENT/, /NPS Analyst/i, /Customer Sentiment Health/i, /NPS Investigator/i, /SENTIMENT_SCHEMA/, /\bSENTIMENT\.[A-Z_]{3,}\b/, /lib\/sentiment\b/],
  context: [/["'`]\/agent-context\b/, /\/api\/agent-context\b/, /CM_COMPARE_/, /\bcmp(?:Sv|Ontology|Sense)\b/, /Agent Context/, /ONTOLOGY_LOOKUP/, /CORTEX_SENSE_LOOKUP/, /SV_CATEGORY_MANAGER_PLAIN/, /lib\/ontology-compare\b/],
  // The Bunnings Warehouse cut of the Agent Context demo is Snowhouse only: no
  // pack has this persona, so every pack is scanned for it.
  bunnings: [/["'`]\/bunnings\b/, /\bbw(?:Sv|Ontology|Sense)\b/, /BW_COMPARE_/, /BUNNINGS/, /Bunnings/i],
  // The UI Demo write-back persona is Snowhouse only too.
  writeback: [/["'`]\/writeback\b/, /\/api\/writeback\b/, /WRITEBACK_SCHEMA/, /\bWRITEBACK\.[A-Z_]{3,}\b/, /lib\/writeback\b/, /SAVE_STOCK_ACTION/, /STOCK_ACTION_AUDIT/],
};
// A pack may share a name with another persona (Category Manager Agent is a
// category manager's agent): allowPrints lists those patterns' sources, and the
// other persona's remaining fingerprints still apply.
const allowed = new Set(pack.allowPrints ?? []);
const others = Object.entries(PERSONA_PRINTS).filter(([p]) => p !== pack.persona)
  .map(([p, prints]) => [p, prints.filter((re) => !allowed.has(re.source))]);
const crossed = [];
for (const [rel, text] of written) {
  if (text === null || rel === "LICENSE") continue;
  for (const [p, prints] of others) {
    for (const re of prints) {
      const m = text.match(re);
      if (m) crossed.push(`${rel}: ${p} "${m[0]}"`);
    }
  }
}
if (crossed.length) {
  console.error(`\nPersona scan failed (${crossed.length}): this pack names another persona.\n  ${crossed.slice(0, 80).join("\n  ")}`);
  process.exitCode = 1;
}

const leaks = [];
for (const [rel, text] of written) {
  if (text === null) continue;
  for (const re of LEAKS) {
    const m = text.match(re);
    if (m) leaks.push(`${rel}: "${m[0]}"`);
  }
}
if (leaks.length) {
  console.error(`\nLeak scan failed (${leaks.length}):\n  ${leaks.slice(0, 40).join("\n  ")}`);
  process.exit(1);
}

const src = [...written.keys()].filter((r) => r.startsWith("src/"));
console.log(`${pack.repo}: ${written.size} files (${src.length} in src/) -> ${OUT}`);
