// ─── Sample mode: build flags and the base path ──────────────────────────────
//
// One app, three ways to run:
//  - live (default): every /api call reaches Snowflake;
//  - sample: /api calls are answered from recorded responses in
//    public/sample/ (src/lib/sample/fetch.ts), so the app runs with no account;
//  - hosted example: a static export for GitHub Pages, always in sample mode,
//    served under a base path (/<repo>/try).
// A pack build also locks the app to one persona (NEXT_PUBLIC_PACK_PERSONA).
//
// NEXT_PUBLIC_* values are inlined at build time, so these are constants in the
// browser bundle.

export const IS_HOSTED = process.env.NEXT_PUBLIC_HOSTED_EXAMPLE === "true";
export const BASE_PATH = (process.env.NEXT_PUBLIC_BASE_PATH ?? "").replace(/\/+$/, "");
export const PACK_PERSONA = process.env.NEXT_PUBLIC_PACK_PERSONA || "";
export const PACK_TITLE = process.env.NEXT_PUBLIC_PACK_TITLE || "";
/** Where the hosted example sends a reader who picks Live: the repository's
 *  live-mode guide. */
export const LIVE_GUIDE_URL = process.env.NEXT_PUBLIC_LIVE_GUIDE_URL || "";
/** Whether this build can reach Snowflake: SNOWFLAKE_ACCOUNT was set (in
 *  .env.local) when the dev server or build started. */
export const LIVE_CONFIGURED = process.env.NEXT_PUBLIC_LIVE_CONFIGURED === "true";

export type DataMode = "live" | "sample";
const MODE_KEY = "bm.mode.v1";

/** The data mode the reader picked. The hosted example is always sample; a pack
 *  run locally remembers the reader's choice and otherwise starts live only when
 *  a Snowflake connection is configured. The full demo app (no pack persona) is
 *  live unless sample was picked. */
export function readMode(): DataMode {
  if (IS_HOSTED) return "sample";
  const fallback: DataMode = !PACK_PERSONA || LIVE_CONFIGURED ? "live" : "sample";
  if (typeof window === "undefined") return fallback;
  try {
    const stored = window.localStorage.getItem(MODE_KEY);
    return stored === "sample" || stored === "live" ? stored : fallback;
  } catch {
    return fallback;
  }
}

export function writeMode(mode: DataMode): void {
  if (IS_HOSTED) return;
  try {
    window.localStorage.setItem(MODE_KEY, mode);
  } catch {
    /* private mode: the choice lasts for this page only */
  }
}

/** An app path with the base path in front, for the few places that set
 *  window.location or write a raw <a href> (next/link adds it by itself). */
export function withBase(path: string): string {
  if (!BASE_PATH || !path.startsWith("/") || path.startsWith(`${BASE_PATH}/`)) return path;
  return `${BASE_PATH}${path}`;
}

/** The app path of a URL or path, without the origin or the base path. */
export function appPath(pathname: string): string {
  if (BASE_PATH && (pathname === BASE_PATH || pathname.startsWith(`${BASE_PATH}/`))) {
    return pathname.slice(BASE_PATH.length) || "/";
  }
  return pathname;
}
