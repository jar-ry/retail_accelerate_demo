#!/usr/bin/env python3
"""
Pull the responses recorded in capture mode into samples/<persona>/, the
recorded data a pack's no-account (sample) mode answers from.

Capture (src/lib/sample/fetch.ts + /api/sample/capture) writes one row per
request into <AI schema>.SAMPLE_CAPTURE while someone clicks through the live
app. This writes, per persona:

  samples/<persona>/index.json   {version, persona, entries: {id: {key, kind, ms}}, pages}
  samples/<persona>/r/<id>.json  the recorded body, or an agent stream's lines

`pages` lists the app paths the capture visited; the hosted build turns the
dynamic ones (/brand/Huggies) into static pages.

Usage (same environment as run_sql.py):
  SNOWFLAKE_ACCOUNT=... SNOWFLAKE_USER=... [SNOWFLAKE_HOST/ROLE/WAREHOUSE] \
  python3 scripts/pull_samples.py <capture table FQN> <persona> [<persona>...]
"""
import json
import os
import re
import shutil
import sys
from urllib.parse import urlsplit

sys.path.insert(0, os.path.dirname(__file__))
from run_sql import connect  # noqa: E402

APP_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TABLE = re.compile(r"^[A-Za-z0-9_$]+\.[A-Za-z0-9_$]+\.[A-Za-z0-9_$]+$")
ID = re.compile(r"^[0-9a-z]{14}$")


def pull(cur, table: str, persona: str) -> None:
    cur.execute(
        f"SELECT ID, KEY, KIND, MS, PAGE, PAYLOAD FROM {table} WHERE PERSONA = %s ORDER BY CAPTURED_AT",
        (persona,),
    )
    rows = cur.fetchall()
    out = os.path.join(APP_DIR, "samples", persona)
    shutil.rmtree(out, ignore_errors=True)
    os.makedirs(os.path.join(out, "r"))
    entries, pages = {}, set()
    for rid, key, kind, ms, page, payload in rows:
        if not ID.match(rid):
            continue
        body = json.loads(payload)
        # A failed call is not worth replaying: the page would show the error.
        if kind != "ndjson" and int(body.get("status", 200)) >= 400:
            continue
        entries[rid] = {"key": key, "kind": kind, "ms": int(ms)}
        with open(os.path.join(out, "r", f"{rid}.json"), "w") as f:
            json.dump(body, f, separators=(",", ":"))
        if page:
            pages.add(urlsplit(page).path.rstrip("/") or "/")
    with open(os.path.join(out, "index.json"), "w") as f:
        json.dump({"version": 1, "persona": persona, "entries": entries, "pages": sorted(pages)}, f, indent=1)
    size = sum(os.path.getsize(os.path.join(out, "r", n)) for n in os.listdir(os.path.join(out, "r")))
    print(f"{persona}: {len(entries)} responses, {len(pages)} pages, {size / 1e6:.1f} MB -> samples/{persona}/")


def main() -> None:
    if len(sys.argv) < 3 or not TABLE.match(sys.argv[1]):
        sys.exit(__doc__)
    conn = connect()
    try:
        cur = conn.cursor()
        for persona in sys.argv[2:]:
            pull(cur, sys.argv[1], persona)
    finally:
        conn.close()


if __name__ == "__main__":
    main()
