#!/usr/bin/env python3
"""
Snapshot the Snowflake objects one pack needs into that pack's setup:

  sql/setup.sql    run top to bottom in a worksheet: role, XS warehouse,
                   database, Git repository, tables loaded from data/, then
                   views, dynamic tables, functions, procedures, semantic views
                   and agents in dependency order
  sql/cleanup.sql  drops everything setup.sql created
  data/<SCHEMA>.<TABLE>.parquet  the rows of every base table

The objects are read from a working demo account (GET_DDL / DESCRIBE AGENT),
starting from the ones the exported pack's code names and its agents use, and
following each object's DDL to the objects it reads. Names of the source
account (its database, schemas, warehouse, user) are rewritten to the pack's.

  python3 packs/snapshot_pack.py <pack id> [--dry-run]

Connection: the same environment as baby-mart-app/scripts/run_sql.py. Source
namespace: SRC_DB (default TEMP) and SRC_PREFIX (default JARCHEN_).
"""
import json
import os
import re
import sys
from collections import OrderedDict

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "baby-mart-app", "scripts"))
from run_sql import connect  # noqa: E402

SCHEMAS = ["CURATED", "ANALYTICS", "AI", "CAMPAIGN", "SENTIMENT", "HEAD_OF_PLANNING"]
SRC_DB = os.getenv("SRC_DB", "TEMP")
SRC_PREFIX = os.getenv("SRC_PREFIX", "JARCHEN_")
SRC_USER_NAMES = re.compile(r"jarchen|jarry\s*chen|jarry", re.I)
LEAK_SQL = "'%jarchen%', '%jarry%', '%snowhouse%', '%sfseapac%', '%sfcogsops%', '%anko%'"
NAME = re.compile(r"\b(?:[A-Z0-9_$]+\.)?(?:[A-Z0-9_$]+\.)?([A-Z][A-Z0-9_$]*)\b")


def q(s):
    return '"' + s.replace('"', '""') + '"'


class Snapshot:
    def __init__(self, pack, cur):
        self.pack = pack
        self.cur = cur
        self.db = pack["database"]
        self.wh = pack["warehouse"]
        self.role = pack["role"]
        self.objects = {}  # (schema, name) -> {kind, ddl, deps}
        self.inventory = {}  # (schema, name) -> kind
        self.why = {}  # (schema, name) -> what pulled it in
        # An agent is SCHEMA.NAME, or a bare name in AI.
        self.agents = {tuple(a.split(".")) if "." in a else ("AI", a) for a in pack.get("agents", [])}
        self.excluded = {tuple(x.split(".")) for x in pack.get("excludeObjects", [])}
        # The source schemas this pack may take objects from. Two personas can
        # each own an object of the same name (PLANNING_SETTING), and a bare name
        # must not resolve to the other persona's.
        # HEAD_OF_PLANNING only when a pack names it, so packs snapshotted before
        # it was added resolve exactly as they did.
        self.schemas = [s for s in SCHEMAS if s in pack.get("schemas", SCHEMAS[:5])]

    # ── Source account ──────────────────────────────────────────────────────
    def src_schema(self, s):
        return f"{SRC_DB}.{SRC_PREFIX}{s}"

    def rows(self, sql, *binds):
        self.cur.execute(sql, binds or None)
        cols = [c[0] for c in self.cur.description]
        return [dict(zip(cols, r)) for r in self.cur.fetchall()]

    def load_inventory(self):
        for s in self.schemas:
            full = self.src_schema(s)
            for r in self.rows(f"SHOW TERSE OBJECTS IN SCHEMA {full}"):
                kind = r["kind"].upper()
                self.inventory[(s, r["name"])] = {"TABLE": "TABLE", "VIEW": "VIEW"}.get(kind, kind)
            for r in self.rows(f"SHOW DYNAMIC TABLES IN SCHEMA {full}"):
                self.inventory[(s, r["name"])] = "DYNAMIC TABLE"
            for r in self.rows(f"SHOW USER PROCEDURES IN SCHEMA {full}"):
                self.inventory[(s, r["name"])] = "PROCEDURE"
            for r in self.rows(f"SHOW USER FUNCTIONS IN SCHEMA {full}"):
                self.inventory[(s, r["name"])] = "FUNCTION"
            for r in self.rows(f"SHOW SEMANTIC VIEWS IN SCHEMA {full}"):
                self.inventory[(s, r["name"])] = "SEMANTIC VIEW"
            for r in self.rows(f"SHOW AGENTS IN SCHEMA {full}"):
                self.inventory[(s, r["name"])] = "AGENT"
            for r in self.rows(f"SHOW CORTEX SEARCH SERVICES IN SCHEMA {full}"):
                self.inventory[(s, r["name"])] = "CORTEX SEARCH SERVICE"

    def signatures(self, schema, name, kind):
        """Argument type lists for a procedure or function (all overloads)."""
        show = "PROCEDURES" if kind == "PROCEDURE" else "FUNCTIONS"
        out = []
        for r in self.rows(f"SHOW USER {show} LIKE '{name}' IN SCHEMA {self.src_schema(schema)}"):
            args = r["arguments"]  # e.g. NAME(VARCHAR, NUMBER) RETURN VARCHAR
            m = re.match(r".*?\((.*?)\)\s*RETURN", args)
            out.append(m.group(1) if m else "")
        return out

    def ddl(self, schema, name, kind):
        fq = f"{self.src_schema(schema)}.{q(name)}"
        if kind == "AGENT":
            r = self.rows(f"DESCRIBE AGENT {fq}")[0]
            spec = json.loads(r["agent_spec"])
            # Web search needs an account-level setting a pack cannot assume; a
            # tool another persona owns is not part of this pack.
            drop = set(self.pack.get("dropAgentTools", []))
            spec["tools"] = [t for t in spec.get("tools", [])
                             if t.get("tool_spec", {}).get("type") != "web_search" and t.get("tool_spec", {}).get("name") not in drop]
            names = {t["tool_spec"]["name"] for t in spec["tools"]}
            spec["tool_resources"] = {k: v for k, v in spec.get("tool_resources", {}).items() if k in names}
            comment = (r.get("comment") or "").replace("'", "''")
            profile = (r.get("profile") or "").replace("'", "''")
            stmt = f"CREATE OR REPLACE AGENT {fq}\n"
            if profile:
                stmt += f"  PROFILE = '{profile}'\n"
            stmt += f"  COMMENT = '{comment}'\n  FROM SPECIFICATION $$\n{json.dumps(spec, indent=2)}\n$$"
            return [stmt]
        if kind == "CORTEX SEARCH SERVICE":
            r = self.rows(f"SHOW CORTEX SEARCH SERVICES LIKE '{name}' IN SCHEMA {self.src_schema(schema)}")[0]
            attrs = r.get("attribute_columns") or ""
            stmt = (f"CREATE OR REPLACE CORTEX SEARCH SERVICE {fq}\n  ON {r['search_column']}\n"
                    + (f"  ATTRIBUTES {attrs}\n" if attrs else "")
                    + f"  WAREHOUSE = {r['warehouse']}\n  TARGET_LAG = '{r['target_lag']}'\n"
                    + (f"  COMMENT = '{(r.get('comment') or '').replace(chr(39), chr(39) * 2)}'\n" if r.get("comment") else "")
                    + (f"  AS {d}" if (d := r['definition'].strip()).startswith("(") else f"  AS (\n{d}\n  )"))
            return [stmt]
        if kind in ("PROCEDURE", "FUNCTION"):
            out = []
            for sig in self.signatures(schema, name, kind):
                self.cur.execute(f"SELECT GET_DDL('{kind}', '{self.src_schema(schema)}.{q(name)}({sig})', TRUE)")
                out.append(self.cut(schema, name, self.cur.fetchone()[0]))
            return out
        gd = {"DYNAMIC TABLE": "TABLE", "SEMANTIC VIEW": "SEMANTIC_VIEW"}.get(kind, kind)
        self.cur.execute(f"SELECT GET_DDL('{gd}', '{fq}', TRUE)")
        return [self.cur.fetchone()[0]]

    # ── Dependency walk ─────────────────────────────────────────────────────
    def cut(self, schema, name, ddl):
        """Remove a span of a procedure body another persona's data feeds (the
        assessment's commercial block), from `from` up to `to`. Cut before the
        dependency walk, so what it read is not pulled into the pack."""
        for c in self.pack.get("ddlCuts", []):
            if c["object"] != f"{schema}.{name}":
                continue
            i, j = ddl.find(c["from"]), ddl.find(c["to"])
            if i < 0 or j <= i:
                raise SystemExit(f"ddlCuts: span not found in {c['object']}")
            ddl = ddl[:i] + ddl[j:]
        return ddl

    def refs(self, schema, text):
        """Objects a DDL names: fully-qualified ones in the source schemas, and
        bare names of any source object (procedures often build names from a
        schema constant, e.g. `${A}.DEMAND_OVERRIDE`). A bare name in its own
        schema wins over the same name elsewhere."""
        found = set()
        for s in self.schemas:
            for m in re.finditer(rf"\b{re.escape(self.src_schema(s))}\.\"?([A-Za-z0-9_$]+)\"?", text, re.I):
                key = (s, m.group(1).upper())
                if key in self.inventory:
                    found.add(key)
        for m in re.finditer(r"\b([A-Z][A-Z0-9$]*_[A-Z0-9_$]+)\b", text):
            found |= self.bare(m.group(1), schema)
        # A name with no underscore counts only after a schema constant: `${K}.CAMPAIGN`.
        for m in re.finditer(r"\$\{[A-Za-z_]+\}\.([A-Z][A-Z0-9$]+)\b", text):
            found |= self.bare(m.group(1), schema)
        return {k for k in found if self.inventory[k] != "AGENT" or k in self.agents}

    def bare(self, name, schema=None):
        if schema and (schema, name) in self.inventory:
            return {(schema, name)}
        return {(s, name) for s in self.schemas if (s, name) in self.inventory}

    def seeds(self):
        """Objects the exported pack's code names, its agents, and extras."""
        tree = os.path.join(HERE, "..", "..", "packs-out", self.pack["repo"])
        seeds = set()
        pat = re.compile(rf"\b{re.escape(self.db)}\.({'|'.join(self.schemas)})\.\"?([A-Za-z0-9_$]+)", re.I)
        for root, _, files in os.walk(os.path.join(tree, "src")):
            for f in files:
                if not f.endswith((".ts", ".tsx")) or ".test." in f:
                    continue
                text = open(os.path.join(root, f)).read()
                # Only code that runs SQL names the objects it needs.
                if not re.search(r"\b(SELECT|CALL|MERGE|INSERT|UPDATE)\b", text):
                    continue
                for m in pat.finditer(text):
                    key = (m.group(1).upper(), m.group(2).upper())
                    if key in self.inventory and self.inventory[key] != "AGENT":
                        seeds.add(key)
                        self.why.setdefault(key, f"code {f}")
                # Names built from a schema constant: `${A}.NEGOTIATION_BRIEF`. A pack
                # whose code has one schema constant (`${S}`, HEAD_OF_PLANNING) names
                # it as bareSchema, so its PLANNING_SETTING is not also ANALYTICS'.
                for m in re.finditer(r"\.([A-Z][A-Z0-9$]*_[A-Z0-9_$]+)\b|\$\{[A-Za-z_]+\}\.([A-Z][A-Z0-9$]+)\b", text):
                    for key in self.bare(m.group(1) or m.group(2), self.pack.get("bareSchema")):
                        if self.inventory[key] != "AGENT":
                            seeds.add(key)
                            self.why.setdefault(key, f"code {f}")
        for a in self.agents:
            seeds.add(a)
            self.why[a] = "manifest agent"
        for x in self.pack.get("extraObjects", []):
            s, n = x.split(".")
            seeds.add((s, n))
            self.why[(s, n)] = "manifest extra"
        seeds -= self.excluded
        missing = [k for k in seeds if k not in self.inventory]
        if missing:
            raise SystemExit(f"not on the source account: {missing}")
        return seeds

    def walk(self):
        stack = sorted(self.seeds())
        while stack:
            key = stack.pop()
            if key in self.objects:
                continue
            kind = self.inventory[key]
            ddls = self.ddl(key[0], key[1], kind)
            text = "\n".join(ddls)
            # A table reads nothing: a name in its comment is prose, not a dependency.
            deps = set() if kind == "TABLE" else self.refs(key[0], text) - {key} - self.excluded
            self.objects[key] = {"kind": kind, "ddl": ddls, "deps": deps}
            for d in deps:
                self.why.setdefault(d, ".".join(key))
            stack.extend(sorted(deps))

    def order(self):
        """Tables first, then everything else so each object follows what it reads."""
        rank = {"TABLE": 0, "FUNCTION": 1, "VIEW": 2, "DYNAMIC TABLE": 2, "CORTEX SEARCH SERVICE": 3, "PROCEDURE": 3, "SEMANTIC VIEW": 4, "AGENT": 5}
        done, out = set(), []

        def visit(k, path=()):
            if k in done:
                return
            if k in path:
                return  # a procedure that reads a view that calls it: order by rank
            for d in sorted(self.objects[k]["deps"], key=lambda d: rank[self.objects[d]["kind"]]):
                if rank[self.objects[d]["kind"]] <= rank[self.objects[k]["kind"]]:
                    visit(d, path + (k,))
            done.add(k)
            out.append(k)

        for k in sorted(self.objects, key=lambda k: (rank[self.objects[k]["kind"]], k)):
            visit(k)
        return out

    # ── Rewriting for the pack ──────────────────────────────────────────────
    def target_schema(self, s):
        """The pack schema a source schema's objects go to (schemaMap folds a
        schema another persona owns into this pack's own)."""
        return self.pack.get("schemaMap", {}).get(s, s)

    def rewrite(self, text):
        for s in SCHEMAS:
            text = re.sub(rf"\b{re.escape(SRC_DB)}\.{re.escape(SRC_PREFIX)}{s}\b", f"{self.db}.{self.target_schema(s)}", text, flags=re.I)
        text = re.sub(rf"\b{re.escape(SRC_PREFIX)}({'|'.join(SCHEMAS)})\b", lambda m: self.target_schema(m.group(1)), text)
        text = re.sub(r"\b(?:MNEGLAY_XS|DEMO_(?:LOAD|ANALYTICS|AI)_WH|RETAIL_AI_EVAL_WH)\b", self.wh, text, flags=re.I)
        text = re.sub(r"\bBABY_MART_DEMO\b", self.db, text)
        text = SRC_USER_NAMES.sub("DEMO_USER", text)
        # A tool description written when the planning layer was another dataset.
        text = text.replace("Anko's RBU > DEPARTMENT > CLASS", "the RBU > DEPARTMENT > CLASS").replace("WISSI", "WSSI")
        for old, new in self.pack.get("ddlEdits", []):
            text = text.replace(old, new)
        return text

    # ── Data ────────────────────────────────────────────────────────────────
    def columns(self, schema, name):
        return self.rows(
            f"SELECT COLUMN_NAME, DATA_TYPE FROM {SRC_DB}.INFORMATION_SCHEMA.COLUMNS "
            "WHERE TABLE_SCHEMA = %s AND TABLE_NAME = %s ORDER BY ORDINAL_POSITION",
            f"{SRC_PREFIX}{schema}", name,
        )

    def unload(self, schema, name, out_dir):
        """Unload a base table to Parquet, with any source user names in text
        replaced, and fetch it."""
        cols = self.columns(schema, name)
        sel = []
        for c in cols:
            n, t = q(c["COLUMN_NAME"]), c["DATA_TYPE"]
            if t == "TEXT":
                sel.append(f"REGEXP_REPLACE({n}, 'jarchen|jarry chen|jarry', 'DEMO_USER', 1, 0, 'i') AS {n}")
            elif t in ("VARIANT", "OBJECT", "ARRAY"):
                sel.append(f"IFF({n} IS NULL, NULL, PARSE_JSON(REGEXP_REPLACE(TO_JSON({n}), 'jarchen|jarry chen|jarry', 'DEMO_USER', 1, 0, 'i'))) AS {n}")
            elif t in ("TIMESTAMP_LTZ", "TIMESTAMP_TZ"):
                # Parquet cannot carry these; the table keeps its type and the load converts back.
                sel.append(f"{n}::TIMESTAMP_NTZ AS {n}")
            else:
                sel.append(n)
        fq = f"{self.src_schema(schema)}.{q(name)}"
        where = self.pack.get("rowFilters", {}).get(f"{schema}.{name}")
        stage = f"@~/sfguide_pack/{self.target_schema(schema)}.{name}.parquet"
        self.cur.execute(
            f"COPY INTO {stage} FROM (SELECT {', '.join(sel)} FROM {fq}{f' WHERE {where}' if where else ''}) "
            "FILE_FORMAT = (TYPE = PARQUET) HEADER = TRUE SINGLE = TRUE OVERWRITE = TRUE MAX_FILE_SIZE = 4900000000"
        )
        self.cur.execute(f"GET {stage} 'file://{out_dir}/'")
        self.cur.execute(f"REMOVE {stage}")
        return os.path.join(out_dir, f"{self.target_schema(schema)}.{name}.parquet")

    def row_count(self, schema, name):
        where = self.pack.get("rowFilters", {}).get(f"{schema}.{name}")
        self.cur.execute(f"SELECT COUNT(*) FROM {self.src_schema(schema)}.{q(name)}{f' WHERE {where}' if where else ''}")
        return self.cur.fetchone()[0]

    def leaked_rows(self, schema, name):
        """Rows whose text names a customer or the source account. Source user
        names are rewritten on unload, so they are not counted."""
        texts = [c for c in self.columns(schema, name) if c["DATA_TYPE"] in ("TEXT", "VARIANT", "OBJECT", "ARRAY")]
        if not texts:
            return 0
        pats = "'%anko%', '%home mart%', '%snowhouse%', '%sfseapac%', '%sfcogsops%', '%jchen_aws1%'"
        cond = " OR ".join(f"TO_VARCHAR({q(c['COLUMN_NAME'])}) ILIKE ANY ({pats})" for c in texts)
        where = self.pack.get("rowFilters", {}).get(f"{schema}.{name}")
        self.cur.execute(f"SELECT COUNT(*) FROM {self.src_schema(schema)}.{q(name)} WHERE ({cond}){f' AND ({where})' if where else ''}")
        return self.cur.fetchone()[0]


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    pack = json.load(open(os.path.join(HERE, f"{sys.argv[1]}.json")))
    dry = "--dry-run" in sys.argv
    conn = connect()
    cur = conn.cursor()
    snap = Snapshot(pack, cur)
    snap.load_inventory()
    snap.walk()
    order = snap.order()
    empty = {tuple(x.split(".")) for x in pack.get("emptyTables", [])}
    # schemaMap folds one schema into another: two objects must not land on one name.
    landed = {}
    for k in order:
        landed.setdefault((snap.target_schema(k[0]), k[1]), []).append(".".join(k))
    clash = [v for v in landed.values() if len(v) > 1]
    if clash:
        raise SystemExit(f"schemaMap puts two objects on one name: {clash}")

    by_kind = OrderedDict()
    for k in order:
        by_kind.setdefault(snap.objects[k]["kind"], []).append(".".join(k))
    for kind, names in by_kind.items():
        print(f"{kind} ({len(names)}):")
        for n in names:
            k = tuple(n.split("."))
            print(f"    {n:52} <- {snap.why.get(k, '?')}")
    tables = [k for k in order if snap.objects[k]["kind"] == "TABLE"]
    total = 0
    leaks = []
    zero = set()
    for k in tables:
        n = 0 if k in empty else snap.row_count(*k)
        if n == 0:
            zero.add(k)  # COPY INTO writes no file for no rows
        total += n
        bad = 0 if k in empty else snap.leaked_rows(*k)
        if bad:
            leaks.append(f"{'.'.join(k)} ({bad} rows)")
        print(f"  rows {'.'.join(k)}: {n}{' (shipped empty)' if k in empty else ''}{f'  LEAK {bad}' if bad else ''}")
    print(f"{len(order)} objects, {len(tables)} tables, {total} rows")
    if leaks:
        raise SystemExit(f"rows name a customer or the source account; ship these empty or clean them: {leaks}")
    if dry:
        return

    tree = os.path.join(HERE, "..", "..", "packs-out", pack["repo"])
    data_dir = os.path.abspath(os.path.join(tree, "data"))
    os.makedirs(data_dir, exist_ok=True)
    empty |= zero
    keep = {f"{snap.target_schema(k[0])}.{k[1]}.parquet" for k in tables if k not in empty}
    for f in os.listdir(data_dir):
        if f.endswith(".parquet") and f not in keep:
            os.remove(os.path.join(data_dir, f))  # left from an earlier snapshot
    for k in tables:
        if k not in empty:
            p = snap.unload(*k, data_dir)
            print(f"  unloaded {os.path.basename(p)} ({os.path.getsize(p) / 1e6:.1f} MB)")

    write_sql(snap, order, empty, tree)
    conn.close()


def table_ddl(snap, key):
    ddl = snap.rewrite(snap.objects[key]["ddl"][0])
    ddl = re.sub(r"^create or replace table", "CREATE OR REPLACE TABLE", ddl.strip().rstrip(";"), flags=re.I)
    # A foreign key to a table the pack doesn't ship would fail the CREATE; the
    # constraint is informational in Snowflake, so it goes.
    shipped = {f"{snap.db}.{snap.target_schema(s)}.{n}".upper() for s, n in snap.objects if snap.objects[(s, n)]["kind"] == "TABLE"}
    fk = re.compile(r"^\s*foreign key \([^)]*\) references ([\w$.]+)\s*\(", re.I)
    lines = [l for l in ddl.split("\n") if not ((m := fk.match(l)) and m.group(1).upper() not in shipped)]
    # The constraint removed may have been the last item: no trailing comma before ")".
    for i in range(len(lines) - 1, 0, -1):
        if lines[i].strip().startswith(")"):
            lines[i - 1] = lines[i - 1].rstrip().rstrip(",")
            break
    return "\n".join(lines)


def write_sql(snap, order, empty, tree):
    p, db, wh, role = snap.pack, snap.db, snap.wh, snap.role
    repo_url = f"https://github.com/jar-ry/{p['repo']}.git"
    git_int = f"{db}_GIT"
    lines = [
        f"-- {p['title']}: setup",
        "--",
        "-- Run top to bottom in a Snowsight worksheet. Creates one role, one XSMALL",
        f"-- warehouse and one database ({db}), loads the synthetic data from this",
        "-- repository through a Git repository object, and creates the views, procedures,",
        "-- semantic views and Cortex Agents the app uses. Changes nothing that exists.",
        "-- sql/cleanup.sql removes all of it.",
        "",
        "-- ── 1. Account objects (ACCOUNTADMIN, once) ───────────────────────────────────",
        "USE ROLE ACCOUNTADMIN;",
        "SET PACK_USER = CURRENT_USER();",
        f"CREATE ROLE IF NOT EXISTS {role} COMMENT = '{p['title']} (Snow Pack)';",
        f"GRANT ROLE {role} TO USER IDENTIFIER($PACK_USER);",
        f"CREATE WAREHOUSE IF NOT EXISTS {wh} WAREHOUSE_SIZE = XSMALL AUTO_SUSPEND = 60 AUTO_RESUME = TRUE INITIALLY_SUSPENDED = TRUE;",
        f"GRANT USAGE, OPERATE ON WAREHOUSE {wh} TO ROLE {role};",
        f"GRANT CREATE DATABASE ON ACCOUNT TO ROLE {role};",
        f"GRANT DATABASE ROLE SNOWFLAKE.CORTEX_USER TO ROLE {role};",
        f"CREATE API INTEGRATION IF NOT EXISTS {git_int} API_PROVIDER = GIT_HTTPS_API",
        "  API_ALLOWED_PREFIXES = ('https://github.com/jar-ry/') ENABLED = TRUE;",
        f"GRANT USAGE ON INTEGRATION {git_int} TO ROLE {role};",
    ]
    # Account privileges a pack needs beyond the usual ones (previews, say). Each
    # line may name {role}; written as is, so a missing feature fails right here.
    lines += [x.replace("{role}", role) for x in p.get("accountSql", [])]
    lines += [
        "-- The AI features call claude-sonnet-4-6. If your region does not serve it, allow",
        "-- cross-region inference (an account setting; read the docs before you change it):",
        "-- ALTER ACCOUNT SET CORTEX_ENABLED_CROSS_REGION = 'ANY_REGION';",
        "",
        "-- ── 2. Everything else, as the pack's role ─────────────────────────────────────",
        f"USE ROLE {role};",
        f"USE WAREHOUSE {wh};",
        f"CREATE DATABASE IF NOT EXISTS {db} COMMENT = '{p['title']} (Snow Pack, synthetic data)';",
    ]
    used = {snap.target_schema(k[0]) for k in order}
    for s in sorted(used, key=lambda s: SCHEMAS.index(s) if s in SCHEMAS else 99) + ["APP"]:
        lines.append(f"CREATE SCHEMA IF NOT EXISTS {db}.{s};")
    lines += [
        f"CREATE OR REPLACE GIT REPOSITORY {db}.APP.REPO API_INTEGRATION = {git_int} ORIGIN = '{repo_url}';",
        f"ALTER GIT REPOSITORY {db}.APP.REPO FETCH;",
        f"CREATE OR REPLACE STAGE {db}.APP.DATA;",
        f"COPY FILES INTO @{db}.APP.DATA FROM @{db}.APP.REPO/branches/main/data/;",
        f"CREATE OR REPLACE FILE FORMAT {db}.APP.PARQUET TYPE = PARQUET USE_VECTORIZED_SCANNER = TRUE;",
        "",
        "-- ── 3. Tables and their data ───────────────────────────────────────────────────",
    ]
    for k in order:
        if snap.objects[k]["kind"] != "TABLE":
            continue
        lines.append(table_ddl(snap, k) + ";")
        if k not in empty:
            ts = snap.target_schema(k[0])
            lines.append(
                f"COPY INTO {db}.{ts}.{q(k[1])} FROM @{db}.APP.DATA/{ts}.{k[1]}.parquet "
                f"FILE_FORMAT = (FORMAT_NAME = {db}.APP.PARQUET) MATCH_BY_COLUMN_NAME = CASE_INSENSITIVE;"
            )
    lines += ["", "-- ── 4. Views, functions, procedures, semantic views, agents ───────────────────"]
    for k in order:
        o = snap.objects[k]
        if o["kind"] == "TABLE":
            continue
        for ddl in o["ddl"]:
            d = snap.rewrite(ddl).strip().rstrip(";")
            lines.append(d + ";")
            lines.append("")
    extra = p.get("extraSql", [])
    if extra:
        lines += ["-- ── 5. Built here rather than loaded ──────────────────────────────────────────"]
        for x in extra:
            lines += [snap.rewrite(x).strip().rstrip(";") + ";", ""]
    lines += ["-- Done. Start the app: see the README (Run it live).", ""]
    os.makedirs(os.path.join(tree, "sql"), exist_ok=True)
    setup = "\n".join(lines)
    leaks = [m.group(0) for m in re.finditer(r"(?i)sfseapac|jchen_aws1|snowhouse|sfcogsops|jarchen|jarry|\banko\b|home mart|\bTEMP\.|MNEGLAY|SALES_ENGINEER", setup)]
    if leaks:
        raise SystemExit(f"leak scan failed in setup.sql: {sorted(set(leaks))}")
    open(os.path.join(tree, "sql", "setup.sql"), "w").write(setup)

    cleanup = [
        f"-- {p['title']}: cleanup. Removes everything sql/setup.sql created.",
    ]
    # What lives outside the database (an ontology domain, a context), removed by
    # the pack's role, which owns it, before the database goes.
    if p.get("cleanupSql"):
        cleanup += [f"USE ROLE {role};", f"USE WAREHOUSE {wh};"]
        cleanup += [snap.rewrite(x).strip().rstrip(";") + ";" for x in p["cleanupSql"]]
    cleanup += [
        "USE ROLE ACCOUNTADMIN;",
        f"DROP DATABASE IF EXISTS {db};",
        f"DROP WAREHOUSE IF EXISTS {wh};",
        f"DROP INTEGRATION IF EXISTS {git_int};",
        f"DROP ROLE IF EXISTS {role};",
        "",
    ]
    open(os.path.join(tree, "sql", "cleanup.sql"), "w").write("\n".join(cleanup))
    print(f"wrote sql/setup.sql ({len(lines)} lines) and sql/cleanup.sql")


if __name__ == "__main__":
    main()
