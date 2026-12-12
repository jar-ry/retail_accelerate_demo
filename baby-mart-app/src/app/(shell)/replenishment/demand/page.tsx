"use client";

import { useState, useEffect } from "react";
import Link from "next/link";
import { Store, Loader2, TrendingUp, TrendingDown, Minus, ArrowRight, Globe } from "lucide-react";
import dynamic from "next/dynamic";

const Plot = dynamic(() => import("react-plotly.js"), { ssr: false });

interface TrendPoint { brand: string; week: number; units: number; }
interface WeekLabel { week: number; label: string; }

// The chart and the acceleration table read the same demand feed
// (V_DEMAND_ROLLUP) over the same full fiscal weeks: the chart shows weeks 7-18
// with the table's two windows shaded, so a line rising into the latest window
// is a row the table calls accelerating. Brands are the top eight by units in
// the latest window.
const TOP_N = 8;
interface Acceleration { brand: string; skuClass: string; priorAvg: number; latestAvg: number; changePct: number; signal: string; }
interface StateDemand { state: string; units: number; revenue: number; stores: number; }

const BRAND_COLORS: Record<string, string> = {
  "Huggies": "#2563eb", "Pampers": "#8b5cf6", "Rascal + Friends": "#10b981",
  "Bugaboo": "#f59e0b", "Bonds Baby": "#ec4899", "Uppababy": "#14b8a6",
  "Dr Browns": "#f97316", "Maxi-Cosi": "#6366f1", "Cybex": "#84cc16", "Infasecure": "#ef4444",
  "Cotton On Baby": "#0f172a", "Avent": "#0ea5e9", "Mountain Buggy": "#a16207", "NUK": "#be185d",
  "Tommee Tippee": "#0d9488", "Britax": "#7c3aed",
};

export default function CustomerDemandPage() {
  const [trends, setTrends] = useState<TrendPoint[]>([]);
  const [pyData, setPyData] = useState<TrendPoint[] | null>(null);
  const [onlineShare, setOnlineShare] = useState(0);
  const [onlineShareBrands, setOnlineShareBrands] = useState(0);
  const [weeks, setWeeks] = useState<WeekLabel[]>([]);
  const [windows, setWindows] = useState<{ prior: number[]; latest: number[] }>({ prior: [11, 14], latest: [15, 18] });
  const [acceleration, setAcceleration] = useState<Acceleration[]>([]);
  const [stateData, setStateData] = useState<StateDemand[]>([]);
  const [loading, setLoading] = useState(true);
  const [showPY, setShowPY] = useState(false);

  useEffect(() => {
    setLoading(true);
    Promise.all([
      fetch(`/api/supply/demand/trends?includePY=${showPY}`).then((r) => r.json()),
      fetch("/api/supply/demand/acceleration").then((r) => r.json()),
      fetch("/api/supply/demand/by-state").then((r) => r.json()),
    ]).then(([trendResp, a, s]) => {
      if (trendResp.trends && Array.isArray(trendResp.trends)) {
        setTrends(trendResp.trends);
        setPyData(trendResp.pyData || null);
        setOnlineShare(trendResp.onlineShare || 0);
        setOnlineShareBrands(trendResp.onlineShareBrands || 0);
        if (Array.isArray(trendResp.weeks)) setWeeks(trendResp.weeks);
        if (trendResp.windows) setWindows(trendResp.windows);
      } else if (Array.isArray(trendResp)) {
        setTrends(trendResp);
      }
      if (Array.isArray(a)) setAcceleration(a);
      if (Array.isArray(s)) setStateData(s);
    }).catch(() => {}).finally(() => setLoading(false));
  }, [showPY]);

  if (loading) {
    return (
      <div className="p-6 flex flex-col items-center justify-center h-96">
        <Loader2 className="w-8 h-8 animate-spin text-emerald-500 mb-3" />
        <p className="text-sm text-slate-500">Loading demand data...</p>
      </div>
    );
  }

  const [latestFrom, latestTo] = windows.latest, [priorFrom, priorTo] = windows.prior;
  const latestUnits = (b: string) => trends.filter((t) => t.brand === b && t.week >= latestFrom && t.week <= latestTo).reduce((x, t) => x + t.units, 0);
  const brands = [...new Set(trends.map((t) => t.brand))];
  const topBrands = [...brands].sort((a, b) => latestUnits(b) - latestUnits(a)).slice(0, TOP_N);
  const totalUnits = stateData.reduce((s, d) => s + d.units, 0);
  const accelerating = acceleration.filter((a) => a.signal === "accelerating").length;
  const declining = acceleration.filter((a) => a.signal === "declining").length;
  const topGrower = acceleration.length > 0 ? acceleration[0] : null;

  const trendTraces: any[] = topBrands.map((brand) => {
    const pts = trends.filter((t) => t.brand === brand);
    return {
      x: pts.map((p) => p.week),
      y: pts.map((p) => p.units),
      name: brand,
      type: "scatter" as const,
      mode: "lines" as const,
      line: { color: BRAND_COLORS[brand] || "#64748b", width: 2 },
    };
  });

  // PY overlay traces
  if (showPY && pyData) {
    topBrands.forEach(brand => {
      const pts = pyData.filter(t => t.brand === brand);
      trendTraces.push({
        x: pts.map(p => p.week),
        y: pts.map(p => p.units),
        name: `${brand} (PY)`,
        type: "scatter" as const,
        mode: "lines" as const,
        line: { color: BRAND_COLORS[brand] || "#94a3b8", width: 1, dash: "dash" },
        opacity: 0.5,
        showlegend: false,
      });
    });
  }

  const stateChart = [{
    y: stateData.map((d) => d.state),
    x: stateData.map((d) => d.units),
    type: "bar" as const,
    orientation: "h" as const,
    marker: { color: stateData.map((_, i) => ["#2563eb", "#8b5cf6", "#10b981", "#f59e0b", "#ec4899", "#14b8a6", "#f97316", "#6366f1"][i] || "#64748b") },
    text: stateData.map((d) => `${d.units.toLocaleString()} units`),
    textposition: "outside" as const,
    textfont: { size: 10 },
  }];

  return (
    <div className="p-6">
      <div className="flex items-center justify-between mb-6">
        <div className="flex items-center gap-3">
          <Store className="w-5 h-5 text-emerald-700" />
          <h1 className="text-xl font-bold text-slate-900">Customer Demand</h1>
        </div>
        <div className="flex items-center gap-3">
          {/* PY Toggle */}
          <label className="flex items-center gap-1.5 text-xs text-slate-500 cursor-pointer">
            <input type="checkbox" checked={showPY} onChange={(e) => setShowPY(e.target.checked)} className="rounded border-slate-300" />
            PY Overlay
          </label>
        </div>
      </div>

      <div className="grid grid-cols-5 gap-4 mb-6">
        <div className="bg-white rounded-xl p-4 border border-slate-200 shadow-sm">
          <div className="text-[10px] font-medium text-slate-500 uppercase">Total Units (YTD)</div>
          <div className="mt-1 font-mono text-2xl font-bold text-slate-900">{totalUnits.toLocaleString()}</div>
          <div className="mt-1 text-xs text-slate-400">{Math.round(totalUnits / 18).toLocaleString()} avg/week</div>
        </div>
        <div className="bg-white rounded-xl p-4 border border-slate-200 shadow-sm">
          <div className="text-[10px] font-medium text-slate-500 uppercase">Accelerating SKUs</div>
          <div className="mt-1 font-mono text-2xl font-bold text-emerald-600">{accelerating}</div>
          <div className="mt-1 text-xs text-emerald-500">Latest 4 wks &gt;5% above the prior 4</div>
        </div>
        <div className="bg-white rounded-xl p-4 border border-slate-200 shadow-sm">
          <div className="text-[10px] font-medium text-slate-500 uppercase">Declining SKUs</div>
          <div className="mt-1 font-mono text-2xl font-bold text-red-600">{declining}</div>
          <div className="mt-1 text-xs text-red-500">Latest 4 wks &gt;5% below the prior 4</div>
        </div>
        <div className="bg-white rounded-xl p-4 border border-slate-200 shadow-sm">
          <div className="text-[10px] font-medium text-slate-500 uppercase">Fastest Grower</div>
          <div className="mt-1 font-mono text-lg font-bold text-emerald-700">{topGrower ? `+${topGrower.changePct}%` : "\u2014"}</div>
          <div className="mt-1 text-xs text-slate-500 truncate">{topGrower ? `${topGrower.brand} ${topGrower.skuClass}` : ""}</div>
        </div>
        <div className="bg-white rounded-xl p-4 border border-slate-200 shadow-sm">
          <div className="text-[10px] font-medium text-slate-500 uppercase flex items-center gap-1"><Globe className="w-3 h-3" /> Online Share</div>
          <div className="mt-1 font-mono text-2xl font-bold text-blue-600">{onlineShare}%</div>
          <div className="mt-1 text-xs text-blue-500">of L4W demand{onlineShareBrands ? ` · ${onlineShareBrands} brands with a channel forecast` : ""}</div>
        </div>
      </div>

      <div className="grid grid-cols-[2fr_1fr] gap-4 mb-6">
        <div className="bg-white rounded-xl p-5 border border-slate-200 shadow-sm">
          <div className="flex items-center justify-between mb-2">
            <h3 className="text-sm font-semibold text-slate-800">Weekly Demand Trend by Brand</h3>
            {showPY && <span className="text-[10px] bg-slate-100 text-slate-600 px-2 py-0.5 rounded font-medium">+ same weeks FY2025 (dashed)</span>}
          </div>
          <Plot
            data={trendTraces}
            layout={{
              height: 320, margin: { l: 50, r: 20, t: 22, b: 60 },
              legend: { orientation: "h" as const, y: -0.25, x: 0.5, xanchor: "center" as const, font: { size: 9 } },
              xaxis: { title: { text: "Fiscal week commencing", font: { size: 10 } },
                tickvals: weeks.map((w) => w.week), ticktext: weeks.map((w) => `W${w.week}<br>${w.label}`), tickfont: { size: 9 } },
              shapes: [
                { type: "rect" as const, xref: "x" as const, yref: "paper" as const, x0: priorFrom - 0.5, x1: priorTo + 0.5, y0: 0, y1: 1, fillcolor: "#e2e8f0", opacity: 0.35, line: { width: 0 }, layer: "below" as const },
                { type: "rect" as const, xref: "x" as const, yref: "paper" as const, x0: latestFrom - 0.5, x1: latestTo + 0.5, y0: 0, y1: 1, fillcolor: "#bbf7d0", opacity: 0.35, line: { width: 0 }, layer: "below" as const },
              ],
              annotations: [
                { x: (priorFrom + priorTo) / 2, y: 1, xref: "x" as const, yref: "paper" as const, text: "Prior 4 wks", showarrow: false, yanchor: "bottom" as const, font: { size: 9, color: "#64748b" } },
                { x: (latestFrom + latestTo) / 2, y: 1, xref: "x" as const, yref: "paper" as const, text: "Latest 4 wks", showarrow: false, yanchor: "bottom" as const, font: { size: 9, color: "#15803d" } },
              ],
              yaxis: { title: { text: "Units", font: { size: 10 } } },
              font: { family: "Inter, system-ui, sans-serif" },
            }}
            config={{ displayModeBar: false, responsive: true }}
            style={{ width: "100%" }}
          />
          <p className="mt-1 text-[10px] text-slate-400">
            Reported demand, the feed supply plans from: full fiscal weeks, the top {topBrands.length} of {brands.length} brands by units in the
            latest window. The table below compares the same two windows. Huggies&apos; rise in the latest weeks is planner
            overrides on Crawler Nappies, not sales: open its row for the detail.
          </p>
        </div>

        <div className="bg-white rounded-xl p-5 border border-slate-200 shadow-sm">
          <h3 className="text-sm font-semibold text-slate-800 mb-2">Demand by State</h3>
          <Plot
            data={stateChart}
            layout={{
              height: 300, margin: { l: 40, r: 80, t: 10, b: 20 },
              xaxis: { title: { text: "Units", font: { size: 10 } } },
              yaxis: { autorange: "reversed" as const },
              font: { family: "Inter, system-ui, sans-serif" },
            }}
            config={{ displayModeBar: false, responsive: true }}
            style={{ width: "100%" }}
          />
        </div>
      </div>

      <div className="bg-white rounded-xl p-5 border border-slate-200 shadow-sm">
        <div className="flex items-center justify-between mb-4">
          <h3 className="text-sm font-semibold text-slate-800">Demand Acceleration — All Brands & SKUs</h3>
          <div className="flex items-center gap-3 text-[10px]">
            <span className="flex items-center gap-1 text-emerald-600"><TrendingUp className="w-3 h-3" /> Accelerating ({accelerating})</span>
            <span className="flex items-center gap-1 text-blue-600"><Minus className="w-3 h-3" /> Stable ({acceleration.length - accelerating - declining})</span>
            <span className="flex items-center gap-1 text-red-600"><TrendingDown className="w-3 h-3" /> Declining ({declining})</span>
          </div>
        </div>
        <table className="w-full text-sm">
          <thead>
            <tr className="border-b border-slate-200">
              <th className="text-left py-2 text-xs font-semibold text-slate-500">Brand</th>
              <th className="text-left py-2 text-xs font-semibold text-slate-500">Product / SKU</th>
              <th className="text-right py-2 text-xs font-semibold text-slate-500">Prior 4wk Avg</th>
              <th className="text-right py-2 text-xs font-semibold text-slate-500">Latest 4wk Avg</th>
              <th className="text-right py-2 text-xs font-semibold text-slate-500">Change %</th>
              <th className="text-center py-2 text-xs font-semibold text-slate-500">Signal</th>
              <th className="text-center py-2 text-xs font-semibold text-slate-500">Action</th>
            </tr>
          </thead>
          <tbody>
            {acceleration.map((a, i) => {
              const signalColor = a.signal === "accelerating" ? "text-emerald-700 bg-emerald-100" : a.signal === "declining" ? "text-red-700 bg-red-100" : "text-blue-700 bg-blue-100";
              const SignalIcon = a.signal === "accelerating" ? TrendingUp : a.signal === "declining" ? TrendingDown : Minus;
              return (
                <tr key={i} className="border-b border-slate-50 hover:bg-slate-50">
                  <td className="py-2 font-medium text-slate-800">{a.brand}</td>
                  <td className="py-2 text-xs text-slate-600">{a.skuClass}</td>
                  <td className="py-2 text-right font-mono">{a.priorAvg.toLocaleString()}</td>
                  <td className="py-2 text-right font-mono">{a.latestAvg.toLocaleString()}</td>
                  <td className={`py-2 text-right font-mono font-semibold ${a.changePct > 0 ? "text-emerald-600" : a.changePct < 0 ? "text-red-600" : "text-slate-600"}`}>
                    {a.changePct > 0 ? "+" : ""}{a.changePct}%
                  </td>
                  <td className="py-2 text-center">
                    <span className={`inline-flex items-center gap-1 px-2 py-0.5 rounded-full text-[10px] font-semibold ${signalColor}`}>
                      <SignalIcon className="w-3 h-3" />{a.signal}
                    </span>
                  </td>
                  <td className="py-2 text-center">
                    <Link
                      href={`/replenishment/demand/${encodeURIComponent(a.brand)}/${encodeURIComponent(a.skuClass)}`}
                      className="inline-flex items-center gap-1 px-2 py-1 bg-emerald-50 border border-emerald-200 rounded text-[10px] font-semibold text-emerald-700 hover:bg-emerald-100"
                    >
                      View Detail <ArrowRight className="w-3 h-3" />
                    </Link>
                  </td>
                </tr>
              );
            })}
          </tbody>
        </table>
      </div>
    </div>
  );
}
