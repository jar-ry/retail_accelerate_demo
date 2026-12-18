import { NextResponse } from "next/server";
import { queryBatch } from "@/lib/snowflake";
import type { Reference } from "@/lib/ontology-compare";
import { demoOf } from "@/lib/context-demo-sources";
// pack:full
import { bunningsSchema } from "@/lib/context-demo-sources";
// pack:end

// GET /api/agent-context/reference[?demo=]
//
// The right answer to each /agent-context preset question, computed here from the
// base tables with Baby Mart's rules applied by hand, so the page can show which
// column got it right. Nothing in it comes from an agent.
//
//   growth        like-for-like revenue growth: FY2026 against the same fiscal
//                 weeks of FY2025 (27-52 and 1-18; POS ends 7 May 2026)
//   huggiesDifot  Huggies FY2026 DIFOT weighted by orders, brand-total rows only
//   redFlag       suppliers whose FY2026 DIFOT (weighted, brand totals) is below 90
//
// Another ?demo= answers its own presets the same way.

const A = "BABY_MART_DEMO.ANALYTICS";
const C = "BABY_MART_DEMO.CURATED";
type Row = Record<string, unknown>;

const GROWTH = `
  WITH lfl AS (
    SELECT BRAND_NAME,
           SUM(IFF(FISCAL_YEAR = 2026, REVENUE, 0)) AS CY,
           SUM(IFF(FISCAL_YEAR = 2025, REVENUE, 0)) AS LY
    FROM ${A}.DT_SELLTHROUGH_WEEKLY
    WHERE FISCAL_YEAR IN (2025, 2026) AND (FISCAL_WEEK BETWEEN 27 AND 52 OR FISCAL_WEEK BETWEEN 1 AND 18)
    GROUP BY 1),
  full_year AS (
    SELECT BRAND_NAME,
           SUM(IFF(FISCAL_YEAR = 2026, REVENUE, 0)) / NULLIF(SUM(IFF(FISCAL_YEAR = 2025, REVENUE, 0)), 0) - 1 AS NAIVE
    FROM ${A}.DT_SELLTHROUGH_WEEKLY GROUP BY 1)
  SELECT l.BRAND_NAME, 100 * (l.CY / NULLIF(l.LY, 0) - 1) AS LFL_PCT, 100 * f.NAIVE AS NAIVE_PCT,
         COUNT_IF(l.CY > l.LY) OVER () AS GROWING
  FROM lfl l JOIN full_year f USING (BRAND_NAME)
  ORDER BY LFL_PCT DESC LIMIT 3`;

const HUGGIES = `
  SELECT SUM(IFF(CLASS IS NULL, DIFOT_PCT * ORDERS_TOTAL, 0)) / NULLIF(SUM(IFF(CLASS IS NULL, ORDERS_TOTAL, 0)), 0) AS DIFOT,
         SUM(IFF(CLASS IS NULL, ORDERS_TOTAL, 0)) AS ORDERS,
         SUM(ORDERS_TOTAL) AS ORDERS_ALL_ROWS
  FROM ${A}.DT_SUPPLIER_DIFOT
  WHERE BRAND_NAME = 'Huggies' AND FISCAL_YEAR = 2026`;

const RED_FLAG = `
  SELECT s.SUPPLIER_NAME, SUM(d.DIFOT_PCT * d.ORDERS_TOTAL) / NULLIF(SUM(d.ORDERS_TOTAL), 0) AS DIFOT
  FROM ${A}.DT_SUPPLIER_DIFOT d
  JOIN ${C}.DIM_BRAND b ON b.BRAND_NAME = d.BRAND_NAME
  JOIN ${C}.DIM_SUPPLIER s ON s.SUPPLIER_KEY = b.SUPPLIER_KEY
  WHERE d.CLASS IS NULL AND d.FISCAL_YEAR = 2026
  GROUP BY 1 HAVING DIFOT < 90 ORDER BY DIFOT`;

const n = (v: unknown) => Number(v);
const pct = (v: number) => `${v >= 0 ? "+" : ""}${v.toFixed(1)}%`;

export async function GET(req: Request) {
  const demo = demoOf(req);
  if (!demo) return NextResponse.json({ error: "Unknown demo." }, { status: 400 });
  try {
    // pack:full
    if (demo === "bunnings") return NextResponse.json(await bunningsReferences());
    // pack:end
    const [growth, huggies, red] = (await queryBatch([{ sql: GROWTH }, { sql: HUGGIES }, { sql: RED_FLAG }])) as Row[][];
    const top = growth[0];
    const h = huggies[0];
    const refs: Reference[] = [
      {
        id: "growth",
        summary: `${top.BRAND_NAME} is growing fastest at ${pct(n(top.LFL_PCT))} like-for-like; ${n(top.GROWING)} of 25 brands grew. `
          + `Compared full year on part year it would read ${pct(n(top.NAIVE_PCT))}.`,
        rule: "Like-for-like Period: fiscal weeks 27-52 and 1-18 of both years",
        expect: [
          { label: String(top.BRAND_NAME), text: String(top.BRAND_NAME) },
          { label: pct(n(top.LFL_PCT)), number: Math.abs(n(top.LFL_PCT)), decimals: 1 },
        ],
      },
      {
        id: "huggiesDifot",
        summary: `Huggies FY2026 DIFOT is ${n(h.DIFOT).toFixed(1)}% on ${n(h.ORDERS).toLocaleString("en-AU")} orders `
          + `(${n(h.ORDERS_ALL_ROWS).toLocaleString("en-AU")} if the class rows are counted too).`,
        rule: "Weighted by orders; brand-total rows only",
        expect: [
          { label: `${n(h.DIFOT).toFixed(1)}%`, number: n(h.DIFOT), decimals: 1 },
          { label: `${n(h.ORDERS).toLocaleString("en-AU")} orders`, number: n(h.ORDERS), decimals: 0 },
        ],
      },
      {
        id: "redFlag",
        summary: `${red.length} suppliers are below 90% DIFOT in FY2026: `
          + red.map((r) => `${r.SUPPLIER_NAME} ${n(r.DIFOT).toFixed(1)}%`).join(", ") + ".",
        rule: "DIFOT Target: below 90% is a red flag (target 96%)",
        expect: red.map((r) => ({ label: String(r.SUPPLIER_NAME), text: String(r.SUPPLIER_NAME) })),
      },
    ];
    return NextResponse.json(refs);
  } catch (e) {
    return NextResponse.json({ error: e instanceof Error ? e.message : "The reference answers could not be computed." }, { status: 500 });
  }
}

// pack:full
// ── Bunnings Warehouse (/bunnings, sql/60) ────────────────────────────────────────────
//
//   storePerformance  FY2026 sales per square metre of trading area, by store
//   ryobiStock        Ryobi 18V ONE+ Drill Driver Kit units at the latest count,
//                     store rows only (the state subtotal rows have no store)
//   tradeShare        trade customers' share of FY2026 sales

async function bunningsReferences(): Promise<Reference[]> {
  const S = bunningsSchema();
  const [perf, stock, trade] = (await queryBatch([
    { sql: `
      WITH s AS (
        SELECT d.STORE_NAME, d.TRADING_AREA_SQM, SUM(f.SALES_EX_GST) AS SALES
        FROM ${S}.FACT_SALES_WEEKLY f JOIN ${S}.DIM_STORE d ON d.STORE_CODE = f.STORE_CODE
        WHERE f.FISCAL_YEAR = 2026 GROUP BY 1, 2)
      SELECT STORE_NAME, SALES / TRADING_AREA_SQM AS PER_SQM, SALES,
             RANK() OVER (ORDER BY SALES DESC) AS BY_SALES, COUNT(*) OVER () AS STORES
      FROM s ORDER BY PER_SQM DESC` },
    { sql: `
      SELECT MAX(COUNT_DATE) AS COUNTED,
             SUM(IFF(STORE_CODE IS NOT NULL, UNITS_ON_HAND, 0)) AS UNITS,
             SUM(UNITS_ON_HAND) AS ALL_ROWS, COUNT(DISTINCT STORE_CODE) AS STORES
      FROM ${S}.FACT_STOCK_WEEKLY
      WHERE PRODUCT_CODE = 'I0001' AND COUNT_DATE = (SELECT MAX(COUNT_DATE) FROM ${S}.FACT_STOCK_WEEKLY)` },
    { sql: `
      SELECT 100 * SUM(IFF(CUSTOMER_TYPE = 'TRADE', SALES_EX_GST, 0)) / NULLIF(SUM(SALES_EX_GST), 0) AS SHARE,
             SUM(IFF(CUSTOMER_TYPE = 'TRADE', SALES_EX_GST, 0)) AS TRADE, SUM(SALES_EX_GST) AS TOTAL
      FROM ${S}.FACT_SALES_WEEKLY WHERE FISCAL_YEAR = 2026` },
  ])) as Row[][];
  const name = (v: unknown) => String(v).replace(/^Bunnings /, "");
  const aud = (v: unknown) => `AUD ${(n(v) / 1e6).toFixed(2)}M`;
  const top = perf[0];
  const biggest = perf.find((r) => n(r.BY_SALES) === 1)!;
  const s = stock[0];
  const t = trade[0];
  const counted = new Date(String(s.COUNTED)).toLocaleDateString("en-AU", { day: "numeric", month: "short", year: "numeric", timeZone: "UTC" });
  return [
    {
      id: "storePerformance",
      summary: `${name(top.STORE_NAME)} performed best: AUD ${n(top.PER_SQM).toFixed(0)} of sales per square metre in FY2026, `
        + `then ${name(perf[1].STORE_NAME)} (AUD ${n(perf[1].PER_SQM).toFixed(0)}). On total sales ${name(biggest.STORE_NAME)} `
        + `is first (${aud(biggest.SALES)}) and ${name(top.STORE_NAME)} is ${n(top.BY_SALES)} of ${n(top.STORES)}: it is one of the smallest stores.`,
      rule: "Store Performance: rank stores on sales per square metre of trading area, not total sales",
      expect: [
        { label: name(top.STORE_NAME), text: name(top.STORE_NAME) },
        { label: `AUD ${n(top.PER_SQM).toFixed(0)} per m²`, number: n(top.PER_SQM), decimals: 0 },
      ],
    },
    {
      id: "ryobiStock",
      summary: `${n(s.UNITS).toLocaleString("en-AU")} Ryobi 18V ONE+ Drill Driver Kits across ${n(s.STORES)} stores at the ${counted} count `
        + `(${n(s.ALL_ROWS).toLocaleString("en-AU")} if the state subtotal rows are added in as well).`,
      rule: "Latest Stock Count, store rows only: the state subtotal rows (no store code) already add up the stores",
      expect: [{ label: `${n(s.UNITS).toLocaleString("en-AU")} units`, number: n(s.UNITS), decimals: 0 }],
    },
    {
      id: "tradeShare",
      summary: `Trade (PowerPass) customers made ${n(t.SHARE).toFixed(1)}% of FY2026 sales: ${aud(t.TRADE)} of ${aud(t.TOTAL)}, ex GST.`,
      rule: "Trade Share of Sales: trade sales divided by all sales, ex GST",
      expect: [{ label: `${n(t.SHARE).toFixed(1)}%`, number: n(t.SHARE), decimals: 1 }],
    },
  ];
}
// pack:end
