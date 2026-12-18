#!/usr/bin/env python3
"""
Pull the responses recorded in capture mode into samples/<persona>.json, the
recorded data a pack's no-account (sample) mode answers from.

Capture (src/lib/sample/fetch.ts + /api/sample/capture) writes one row per
request into <AI schema>.SAMPLE_CAPTURE while someone clicks through the live
app. This writes one file per persona:

  samples/<persona>.json   {version, persona, entries: {id: {key, kind, ms}}, pages,
                            responses: {id: the recorded body, or an agent stream's lines}}

One file, not one per response, so the repo holds 7 sample files rather than
hundreds; each response sits on its own line, so a re-recording diffs cleanly.
The pack export (packs/export_pack.mjs) splits it into the index.json and
r/<id>.json files the app's sample mode fetches.

`pages` lists the app paths the capture visited; the hosted build turns the
dynamic ones (/brand/Huggies) into static pages.

Usage (same environment as run_sql.py):
  SNOWFLAKE_ACCOUNT=... SNOWFLAKE_USER=... [SNOWFLAKE_HOST/ROLE/WAREHOUSE] \
  python3 scripts/pull_samples.py <capture table FQN> <persona> [<persona>...]
"""
import json
import os
import re
import sys
from urllib.parse import urlsplit

sys.path.insert(0, os.path.dirname(__file__))

APP_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TABLE = re.compile(r"^[A-Za-z0-9_$]+\.[A-Za-z0-9_$]+\.[A-Za-z0-9_$]+$")
ID = re.compile(r"^[0-9a-z]{14}$")


def write_bundle(path: str, persona: str, entries: dict, pages: list, responses: dict) -> int:
    """Write samples/<persona>.json: the index fields, then one response per line.
    Returns the size in bytes."""
    compact = lambda v: json.dumps(v, separators=(",", ":"), ensure_ascii=False)  # noqa: E731
    head = {"version": 2, "persona": persona, "entries": entries, "pages": pages}
    lines = [f" {compact(rid)}:{compact(responses[rid])}" for rid in entries]
    text = json.dumps(head, indent=1, ensure_ascii=False)[:-2] + ',\n "responses": {\n' + ",\n".join(lines) + "\n }\n}\n"
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)
    return len(text.encode("utf-8"))


def pull(cur, table: str, persona: str) -> None:
    cur.execute(
        f"SELECT ID, KEY, KIND, MS, PAGE, PAYLOAD FROM {table} WHERE PERSONA = %s ORDER BY CAPTURED_AT",
        (persona,),
    )
    rows = cur.fetchall()
    entries, responses, pages = {}, {}, set()
    for rid, key, kind, ms, page, payload in rows:
        if not ID.match(rid):
            continue
        body = json.loads(payload)
        # A failed call is not worth replaying: the page would show the error.
        if kind != "ndjson" and int(body.get("status", 200)) >= 400:
            continue
        entries[rid] = {"key": key, "kind": kind, "ms": int(ms)}
        responses[rid] = body
        if page:
            pages.add(urlsplit(page).path.rstrip("/") or "/")
    os.makedirs(os.path.join(APP_DIR, "samples"), exist_ok=True)
    size = write_bundle(os.path.join(APP_DIR, "samples", f"{persona}.json"), persona, entries, sorted(pages), responses)
    print(f"{persona}: {len(entries)} responses, {len(pages)} pages, {size / 1e6:.1f} MB -> samples/{persona}.json")


def main() -> None:
    if len(sys.argv) < 3 or not TABLE.match(sys.argv[1]):
        sys.exit(__doc__)
    from run_sql import connect

    conn = connect()
    try:
        cur = conn.cursor()
        for persona in sys.argv[2:]:
            pull(cur, sys.argv[1], persona)
    finally:
        conn.close()


if __name__ == "__main__":
    main()
