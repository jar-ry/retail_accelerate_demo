// ─── Static pages for the hosted example's dynamic routes ────────────────────
//
// The hosted example is a static export, so every dynamic page (/brand/[name],
// /meeting/[brand], ...) needs its parameters at build time. They come from the
// pages the capture visited (samples/<persona>/index.json, copied to
// public/sample/ by the pack build): those are exactly the pages the sample
// data can answer.
//
// Each dynamic folder's layout.tsx calls paramsFor with its route pattern and
// the parent segments' params Next hands it, and gets the remaining params. In
// the live build (no HOSTED_EXAMPLE) this returns nothing and pages render on
// demand as before.

import { readFileSync } from "node:fs";
import { join } from "node:path";

type Params = Record<string, string>;
let pagesCache: string[] | null = null;

function capturedPages(): string[] {
  if (pagesCache) return pagesCache;
  let pages: string[] = [];
  try {
    const index = JSON.parse(readFileSync(join(process.cwd(), "public", "sample", "index.json"), "utf8"));
    if (Array.isArray(index.pages)) pages = index.pages;
  } catch {
    /* no sample data: no static pages */
  }
  pagesCache = pages;
  return pages;
}

/** Match an app path against a route pattern; the params, or null. With
 *  `prefix`, a longer path matches on its first segments, so a parent route's
 *  params come from its child pages too (/brand/Huggies/skus gives
 *  /brand/[name] the name Huggies). */
export function matchRoute(pattern: string, path: string, prefix = false): Params | null {
  const want = pattern.split("/").filter(Boolean);
  let got = path.split("/").filter(Boolean);
  if (prefix && got.length > want.length) got = got.slice(0, want.length);
  if (want.length !== got.length) return null;
  const params: Params = {};
  for (let i = 0; i < want.length; i++) {
    const m = /^\[(.+)\]$/.exec(want[i]);
    let seg = got[i];
    try {
      seg = decodeURIComponent(seg);
    } catch {
      /* keep as written */
    }
    if (m) params[m[1]] = seg;
    else if (want[i] !== seg) return null;
  }
  return params;
}

/** The params for a dynamic route that the captured pages cover, consistent
 *  with the parent params already fixed, without those parent params. `skip`
 *  lists fixed sibling folders (demand/store beside demand/[brand]), which are
 *  their own pages, not values of the param. */
export function paramsFor(pattern: string, given: Params = {}, pages: string[] | null = null, skip: string[] = []): Params[] {
  if (pages === null && process.env.HOSTED_EXAMPLE !== "true") return [];
  const seen = new Map<string, Params>();
  for (const page of pages ?? capturedPages()) {
    const p = matchRoute(pattern, page, true);
    if (!p || Object.entries(given).some(([k, v]) => p[k] !== v)) continue;
    const own = Object.fromEntries(Object.entries(p).filter(([k]) => !(k in given)));
    if (Object.values(own).some((v) => skip.includes(v))) continue;
    seen.set(JSON.stringify(own), own);
  }
  return [...seen.values()];
}
