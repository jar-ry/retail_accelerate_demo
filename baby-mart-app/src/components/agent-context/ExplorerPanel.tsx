"use client";

import { useEffect, useState } from "react";
import { BookOpen, Database, Loader2, ScanSearch, Search, Sparkles } from "lucide-react";
import { Button, Pill, inputCls } from "@/components/ui/kit";
import { NODE_KINDS, SENSE_KIND, type Ontology, type SemanticView, type SenseResult } from "@/lib/agent-context";
import { demoApi, type ContextDemo } from "@/lib/context-demos";

// ─── Agent Context: the context explorer ─────────────────────────────────────
//
// What each compare agent is given, layer by layer: the plain semantic view all
// three query, the Business Ontology the second and third look up, and the
// documents Cortex Sense returns to the third for a question. When an answer on
// the compare page is wrong, this is where you see why. Which demo's data:
// lib/context-demos.ts.

type Tab = "sv" | "ontology" | "sense";
const TABS: { id: Tab; label: string; icon: typeof Database; note: string }[] = [
  { id: "sv", label: "Semantic view", icon: Database, note: "All three agents query this view. It has the tables, joins and plain totals, and no business rules." },
  { id: "ontology", label: "Business Ontology", icon: BookOpen, note: "The second and third agents look these up: governed definitions, formulas, synonyms, policies and how concepts relate." },
  { id: "sense", label: "Cortex Sense", icon: Sparkles, note: "The third agent also gets what Cortex Sense returns for the question: table pages with grain and caveats, ontology nodes and past queries." },
];

function useJson<T>(url: string | null) {
  const [data, setData] = useState<T | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [loading, setLoading] = useState(false);
  useEffect(() => {
    if (!url) return;
    let live = true;
    setLoading(true);
    setError(null);
    fetch(url)
      .then((r) => r.json())
      .then((d) => {
        if (!live) return;
        if (d?.error) setError(String(d.error));
        else setData(d as T);
      })
      .catch(() => live && setError("Could not load."))
      .finally(() => live && setLoading(false));
    return () => {
      live = false;
    };
  }, [url]);
  return { data, error, loading };
}

export function ExplorerPanel({ demo }: { demo: ContextDemo }) {
  const [tab, setTab] = useState<Tab>("sv");
  const [senseQ, setSenseQ] = useState<string | null>(null);
  // ?tab= opens a layer and ?q= a Cortex Sense question: links from the talk
  // track and the compare page.
  useEffect(() => {
    const p = new URLSearchParams(window.location.search);
    const t = p.get("tab");
    if (t && TABS.some((x) => x.id === t)) setTab(t as Tab);
    const q = p.get("q")?.slice(0, 500);
    if (q) {
      setSenseQ(q);
      setTab("sense");
    }
  }, []);
  const current = TABS.find((t) => t.id === tab)!;
  return (
    <div className="p-6 space-y-5">
      <div className="flex items-start gap-3">
        <ScanSearch className={`w-5 h-5 mt-1 ${demo.accent.icon}`} />
        <div>
          <h1 className="text-xl font-bold text-slate-900">Context explorer</h1>
          <p className="text-sm text-slate-500 mt-0.5 max-w-4xl">
            What each agent on the compare page is given. The answers differ only because of what is here.
          </p>
        </div>
      </div>
      <div className="flex flex-wrap items-center gap-1 border-b border-slate-200">
        {TABS.map((t) => (
          <button key={t.id} onClick={() => setTab(t.id)}
            className={`-mb-px inline-flex items-center gap-1.5 border-b-2 px-3 py-2 text-sm ${
              tab === t.id ? `font-medium ${demo.accent.tab}` : "border-transparent text-slate-500 hover:text-slate-800"}`}>
            <t.icon className="h-4 w-4" />
            {t.label}
          </button>
        ))}
      </div>
      <p className="text-xs text-slate-500">{current.note}</p>
      {tab === "sv" && <SemanticViewTab demo={demo} />}
      {tab === "ontology" && <OntologyTab demo={demo} />}
      {tab === "sense" && <SenseTab key={senseQ ?? ""} demo={demo} initial={senseQ} />}
    </div>
  );
}

function State({ loading, error, what }: { loading: boolean; error: string | null; what: string }) {
  if (error) return <div className="rounded-lg border border-red-200 bg-red-50 p-3 text-xs text-red-800">{error}</div>;
  if (loading) return <div className="flex items-center gap-2 text-xs text-slate-500"><Loader2 className="h-3.5 w-3.5 animate-spin" />Loading {what}…</div>;
  return null;
}

function Section({ title, count, children }: { title: string; count?: number; children: React.ReactNode }) {
  return (
    <div className="rounded-xl border border-slate-200 bg-white shadow-sm">
      <div className="flex items-center gap-2 border-b border-slate-100 px-4 py-2.5">
        <h3 className="text-sm font-semibold text-slate-800">{title}</h3>
        {count !== undefined && <span className="text-[11px] text-slate-400">{count}</span>}
      </div>
      <div className="p-4">{children}</div>
    </div>
  );
}

// ─── Semantic view ───────────────────────────────────────────────────────────

function SemanticViewTab({ demo }: { demo: ContextDemo }) {
  const { data, error, loading } = useJson<SemanticView & { name: string }>(demoApi(demo, "semantic-view"));
  if (!data) return <State loading={loading} error={error} what="the semantic view" />;
  const fields = (title: string, list: SemanticView["metrics"]) => (
    <Section title={title} count={list.length}>
      <div className="overflow-x-auto">
        <table className="w-full text-xs">
          <thead><tr className="text-left text-[10px] uppercase tracking-wide text-slate-400">
            <th className="py-1 pr-3">Name</th><th className="py-1 pr-3">Table</th><th className="py-1 pr-3">Expression</th><th className="py-1">Comment</th>
          </tr></thead>
          <tbody>
            {list.map((f) => (
              <tr key={`${f.table}.${f.name}`} className="border-t border-slate-100 align-top">
                <td className="py-1.5 pr-3 font-medium text-slate-800">{f.name.toLowerCase()}</td>
                <td className="py-1.5 pr-3 text-slate-500">{f.table.toLowerCase()}</td>
                <td className="py-1.5 pr-3 font-mono text-[11px] text-slate-700">{f.expression}</td>
                <td className="py-1.5 text-slate-500">{f.comment ?? "—"}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </Section>
  );
  return (
    <div className="space-y-4">
      <div className="rounded-xl border border-slate-200 bg-slate-50 p-4">
        <div className="text-sm font-semibold text-slate-800">{data.name}</div>
        {data.comment && <p className="mt-1 text-xs text-slate-600">{data.comment}</p>}
        <p className="mt-2 text-xs text-slate-500">
          {demo.svLeavesOut} Those rules are what the other two layers add.
        </p>
      </div>
      <div className="grid gap-4 lg:grid-cols-2">
        <Section title="Tables" count={data.tables.length}>
          <ul className="space-y-1.5 text-xs">
            {data.tables.map((t) => (
              <li key={t.name}><span className="font-medium text-slate-800">{t.name.toLowerCase()}</span>
                <span className="text-slate-400"> · {t.base}</span>
                {t.comment && <div className="text-slate-500">{t.comment}</div>}</li>
            ))}
          </ul>
        </Section>
        <Section title="Relationships" count={data.relationships.length}>
          <ul className="space-y-1.5 text-xs">
            {data.relationships.map((r) => (
              <li key={r.name}><span className="font-medium text-slate-800">{r.from.toLowerCase()}</span>
                <span className="text-slate-400"> → </span><span className="font-medium text-slate-800">{r.to.toLowerCase()}</span>
                <span className="font-mono text-[11px] text-slate-500"> on {r.on.replace(/[[\]"]/g, "")}</span></li>
            ))}
          </ul>
        </Section>
      </div>
      {fields("Metrics", data.metrics)}
      {fields("Dimensions", data.dimensions)}
    </div>
  );
}

// ─── Business Ontology ───────────────────────────────────────────────────────

const KIND_TONE: Record<string, "blue" | "violet" | "amber" | "green" | "slate"> = {
  ENTITY: "blue", DIMENSION: "slate", METRIC: "violet", POLICY: "amber", TERM: "green",
};

function OntologyTab({ demo }: { demo: ContextDemo }) {
  const { data, error, loading } = useJson<Ontology>(demoApi(demo, "ontology"));
  const [kind, setKind] = useState<string>("ALL");
  if (!data) return <State loading={loading} error={error} what="the Business Ontology" />;
  const counts = Object.fromEntries(NODE_KINDS.map((k) => [k, data.nodes.filter((n) => n.kind === k).length]));
  const shown = data.nodes.filter((n) => kind === "ALL" || n.kind === kind);
  return (
    <div className="space-y-4">
      <div className="rounded-xl border border-slate-200 bg-slate-50 p-4 text-xs text-slate-600">
        <span className="font-semibold text-slate-800">{data.domain ?? "Business Ontology"}</span>
        {" · "}{data.nodes.length} nodes{data.snapshotAt ? ` · copied from the live domain on ${data.snapshotAt}` : ""}
      </div>
      <div className="flex flex-wrap gap-1.5">
        {["ALL", ...NODE_KINDS].map((k) => (
          <button key={k} onClick={() => setKind(k)}
            className={`rounded-full border px-2.5 py-1 text-[11px] ${kind === k ? demo.accent.chip : "border-slate-200 bg-white text-slate-600 hover:bg-slate-50"}`}>
            {k === "ALL" ? `All ${data.nodes.length}` : `${k.charAt(0)}${k.slice(1).toLowerCase()} ${counts[k]}`}
          </button>
        ))}
      </div>
      <div className="grid gap-3 lg:grid-cols-2">
        {shown.map((n) => (
          <div key={n.name} className="rounded-xl border border-slate-200 bg-white p-4 shadow-sm">
            <div className="flex items-center gap-2">
              <span className="text-sm font-semibold text-slate-900">{n.name}</span>
              <Pill tone={KIND_TONE[n.kind] ?? "slate"}>{n.kind.toLowerCase()}</Pill>
            </div>
            {n.synonyms.length > 0 && <div className="mt-0.5 text-[11px] text-slate-400">Also: {n.synonyms.join(", ")}</div>}
            <p className="mt-2 text-xs text-slate-700">{n.definition}</p>
            {n.formula && <div className="mt-2 rounded-md bg-slate-50 px-2 py-1 font-mono text-[11px] text-slate-700">{n.formula}</div>}
            {n.relationships.length > 0 && (
              <div className="mt-2">
                <div className="text-[10px] font-semibold uppercase tracking-wide text-slate-400">How it relates</div>
                <ul className="mt-0.5 space-y-0.5 text-[11px] text-slate-600">{n.relationships.map((r) => <li key={r}>{r}</li>)}</ul>
              </div>
            )}
            {n.representedBy.length > 0 && (
              <div className="mt-2">
                <div className="text-[10px] font-semibold uppercase tracking-wide text-slate-400">Bound to</div>
                <ul className="mt-0.5 space-y-0.5 font-mono text-[10px] text-slate-500">{n.representedBy.map((r) => <li key={r}>{r}</li>)}</ul>
              </div>
            )}
          </div>
        ))}
      </div>
    </div>
  );
}

// ─── Cortex Sense ────────────────────────────────────────────────────────────

function SenseTab({ demo, initial }: { demo: ContextDemo; initial: string | null }) {
  const [question, setQuestion] = useState<string>(initial ?? demo.presets[demo.sensePreset].question);
  const [input, setInput] = useState("");
  const [open, setOpen] = useState<number | null>(0);
  const { data, error, loading } = useJson<SenseResult & { question: string }>(
    question ? demoApi(demo, "sense", { q: question }) : null);
  useEffect(() => setOpen(0), [question]);
  const ask = (q: string) => {
    const t = q.trim();
    if (t) { setQuestion(t); setInput(""); }
  };
  return (
    <div className="space-y-4">
      <div className="rounded-xl border border-slate-200 bg-white p-4 shadow-sm space-y-3">
        <div className="flex flex-wrap gap-2">
          {demo.presets.map((p) => (
            <button key={p.id} onClick={() => ask(p.question)}
              className={`rounded-lg border px-3 py-2 text-left text-xs ${question === p.question ? demo.accent.chip : "border-slate-200 bg-white text-slate-700 hover:bg-slate-50"}`}>
              {p.question}
            </button>
          ))}
        </div>
        <form onSubmit={(e) => { e.preventDefault(); ask(input); }} className="flex items-center gap-2">
          <input className={inputCls} value={input} onChange={(e) => setInput(e.target.value)} placeholder="Or ask your own question of Cortex Sense" />
          <Button type="submit" variant="primary" disabled={!input.trim() || loading}><Search className="h-3.5 w-3.5" />Look up</Button>
        </form>
      </div>
      <State loading={loading} error={error} what="what Cortex Sense returns" />
      {data && !loading && !error && (data.available ? (
        <div className="space-y-2">
          <div className="text-xs text-slate-500">
            {data.documents.length} documents for <span className="font-medium text-slate-700">&ldquo;{data.question}&rdquo;</span>
            {data.context ? ` from the context ${data.context.split(".").pop()}` : ""}
          </div>
          {data.documents.map((d, i) => (
            <div key={`${d.about}-${i}`} className="rounded-xl border border-slate-200 bg-white shadow-sm">
              <button onClick={() => setOpen(open === i ? null : i)} className="flex w-full items-center gap-2 px-4 py-2.5 text-left">
                <Pill tone={d.kind === "ontology_node" ? "blue" : d.kind === "qbe" ? "amber" : d.kind === "table_entity" ? "violet" : "slate"}>
                  {SENSE_KIND[d.kind] ?? d.kind}
                </Pill>
                <span className="truncate text-xs font-medium text-slate-800">{d.title}</span>
              </button>
              {open === i && (
                <pre className="max-h-96 overflow-auto whitespace-pre-wrap border-t border-slate-100 px-4 py-3 text-[11px] leading-relaxed text-slate-700">{d.content}</pre>
              )}
            </div>
          ))}
        </div>
      ) : (
        <div className="rounded-lg border border-amber-200 bg-amber-50 p-3 text-xs text-amber-900">{data.note}</div>
      ))}
    </div>
  );
}
