"use client";

import { useCallback, useEffect, useMemo, useState } from "react";
import { ChevronLeft, ChevronRight, Loader2, RotateCcw, Save, Search } from "lucide-react";
import { Banner, Button, Card, ErrorState, Loading, Modal, PageHeader, Pill, Td, Th, Tile, inputCls } from "@/components/ui/kit";
import { HEALTH_TONE, OwnerSelect, StatusSelect, level1Of } from "@/components/writeback/Selects";
import { Drawer, expiryLabel, type SaveMessage } from "@/components/writeback/Drawer";
import { changedFields, clean, pick, type ActionFields, type Lists, type SaveResult, type WorklistRow } from "@/lib/writeback/model";

// ─── Unhealthy Stock: the review worklist ───────────────────────────────────────
//
// Category and supply chain review the DC's expiring stock here, and every
// action they set is written back to Snowflake (WRITEBACK.STOCK_ACTION) through
// one procedure that checks the governed lists and the row version and writes
// the audit trail. Edits stay on the page, highlighted, until they are saved;
// a save that loses a race is told who won and asked to reload.

const PAGE = 50;
const HEALTH = ["Expired", "Past MLOD", "At risk", "Healthy"] as const;
type Data = { rows: WorklistRow[]; lists: Lists; snapshotDate: string | null };

export default function StockHealthPage() {
  const [data, setData] = useState<Data | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [edits, setEdits] = useState<Record<string, ActionFields>>({});
  const [messages, setMessages] = useState<Record<string, SaveMessage>>({});
  const [saving, setSaving] = useState<Set<string>>(new Set());
  const [selected, setSelected] = useState<string | null>(null);
  const [historyKey, setHistoryKey] = useState(0);
  const [banner, setBanner] = useState<SaveMessage | null>(null);
  const [confirmReset, setConfirmReset] = useState(false);
  const [resetting, setResetting] = useState(false);
  const [site, setSite] = useState("All");
  const [health, setHealth] = useState("All");
  const [cls, setCls] = useState("All");
  const [action, setAction] = useState("All");
  const [search, setSearch] = useState("");
  const [page, setPage] = useState(0);

  const load = useCallback(() => {
    setError(null);
    return fetch("/api/writeback/worklist")
      .then((r) => r.json())
      .then((d) => (d?.error ? setError(d.error) : setData(d)))
      .catch(() => setError("The worklist could not be loaded."));
  }, []);
  useEffect(() => {
    void load();
  }, [load]);

  // Leaving with unsaved edits loses them: say so.
  const dirtyIds = useMemo(
    () => (data ? data.rows.filter((r) => edits[r.loadUnitId] && changedFields(r, edits[r.loadUnitId]).length).map((r) => r.loadUnitId) : []),
    [data, edits],
  );
  useEffect(() => {
    if (!dirtyIds.length) return;
    const warn = (e: BeforeUnloadEvent) => e.preventDefault();
    window.addEventListener("beforeunload", warn);
    return () => window.removeEventListener("beforeunload", warn);
  }, [dirtyIds.length]);

  const classes = useMemo(() => [...new Set(data?.rows.map((r) => r.className) ?? [])].sort(), [data]);
  const sites = useMemo(() => [...new Set(data?.rows.map((r) => r.site) ?? [])].sort(), [data]);
  const filtered = useMemo(() => {
    if (!data) return [];
    const s = search.trim().toLowerCase();
    const actionOk = (r: WorklistRow) =>
      action === "All" ||
      (action === "With an action" && Boolean(r.level2Status)) ||
      (action === "No action" && !r.level2Status) ||
      (action === "Unsaved" && dirtyIds.includes(r.loadUnitId));
    return data.rows.filter((r) =>
      (site === "All" || r.site === site) &&
      (health === "All" || r.healthStatus === health) &&
      (cls === "All" || r.className === cls) &&
      actionOk(r) &&
      (!s || [r.article, r.skuCode, r.location, r.loadUnitId, r.brand].some((v) => v.toLowerCase().includes(s))));
  }, [data, site, health, cls, action, search, dirtyIds]);
  useEffect(() => setPage(0), [site, health, cls, action, search]);
  const shown = filtered.slice(page * PAGE, page * PAGE + PAGE);

  const draftOf = (r: WorklistRow) => edits[r.loadUnitId] ?? pick(r);
  const setDraft = (id: string, d: ActionFields) => {
    setEdits((e) => ({ ...e, [id]: d }));
    setMessages((m) => {
      const { [id]: _drop, ...rest } = m;
      return rest;
    });
  };
  const undo = (id: string) => {
    setEdits((e) => {
      const { [id]: _drop, ...rest } = e;
      return rest;
    });
    setMessages((m) => {
      const { [id]: _drop, ...rest } = m;
      return rest;
    });
  };

  /** Replace one row with what Snowflake holds now. */
  const refreshRow = async (id: string) => {
    const fresh: WorklistRow | { error: string } = await fetch(`/api/writeback/row?id=${encodeURIComponent(id)}`).then((r) => r.json());
    if ("error" in fresh) throw new Error(fresh.error);
    setData((d) => (d ? { ...d, rows: d.rows.map((r) => (r.loadUnitId === id ? fresh : r)) } : d));
    return fresh;
  };

  const save = async (id: string): Promise<boolean> => {
    const row = data?.rows.find((r) => r.loadUnitId === id);
    const draft = edits[id];
    if (!row || !draft) return true;
    setSaving((s) => new Set(s).add(id));
    try {
      const res: SaveResult | { error: string } = await fetch("/api/writeback/save", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ loadUnitId: id, expectedVersion: row.rowVersion, ...clean(draft) }),
      }).then((r) => r.json());
      if ("ok" in res && res.ok) {
        const fresh = await refreshRow(id);
        undo(id);
        setMessages((m) => ({ ...m, [id]: { tone: "ok", text: `Saved to Snowflake as version ${fresh.rowVersion} by ${res.updatedBy}.` } }));
        setHistoryKey((k) => k + 1);
        return true;
      }
      const r = res as Extract<SaveResult, { ok: false }> | { error: string };
      const conflict = "conflict" in r && r.conflict;
      setMessages((m) => ({
        ...m,
        [id]: conflict
          ? { tone: "warn", conflict: true, text: `Not saved: ${(r as { updatedBy?: string }).updatedBy ?? "someone"} saved this load unit at ${(r as { updatedAt?: string }).updatedAt ?? "a moment ago"} (now version ${(r as { currentVersion?: number }).currentVersion}). Reload to see their change, then make yours again.` }
          : { tone: "error", text: `Not saved: ${r.error}` },
      }));
      return false;
    } catch (e) {
      setMessages((m) => ({ ...m, [id]: { tone: "error", text: `Not saved: ${e instanceof Error ? e.message : "the request failed"}` } }));
      return false;
    } finally {
      setSaving((s) => {
        const next = new Set(s);
        next.delete(id);
        return next;
      });
    }
  };

  const saveAll = async () => {
    let ok = 0;
    const ids = [...dirtyIds];
    for (const id of ids) if (await save(id)) ok++;
    setBanner(ok === ids.length
      ? { tone: "ok", text: `Saved ${ok} load unit${ok === 1 ? "" : "s"} to Snowflake.` }
      : { tone: "warn", text: `Saved ${ok} of ${ids.length}. The rest are still highlighted with the reason.` });
  };

  const reload = async (id: string) => {
    undo(id);
    await refreshRow(id);
    setHistoryKey((k) => k + 1);
  };

  const reset = async () => {
    setResetting(true);
    try {
      const r = await fetch("/api/writeback/reset", { method: "POST" }).then((x) => x.json());
      if (!r.ok) throw new Error(r.error ?? "The reset failed.");
      setEdits({});
      setMessages({});
      await load();
      setHistoryKey((k) => k + 1);
      setBanner({ tone: "ok", text: `Demo reset: ${r.reset} load unit${r.reset === 1 ? "" : "s"} put back to the starting actions. The audit trail keeps every change, the reset included.` });
    } catch (e) {
      setBanner({ tone: "error", text: e instanceof Error ? e.message : "The reset failed." });
    } finally {
      setResetting(false);
      setConfirmReset(false);
    }
  };

  if (error) return <ErrorState message={error} />;
  if (!data) return <Loading what="the unhealthy stock worklist" />;

  const count = (h: string) => data.rows.filter((r) => r.healthStatus === h).length;
  const noAction = data.rows.filter((r) => r.healthStatus !== "Healthy" && !r.level2Status).length;
  const sel = selected ? data.rows.find((r) => r.loadUnitId === selected) : null;

  return (
    <div className="p-6 space-y-4">
      <PageHeader
        title="Unhealthy Stock"
        subtitle={<>Nappies &amp; Wipes load units in the DCs near or past expiry{data.snapshotDate ? `, as at ${expiryLabel(data.snapshotDate)}` : ""}. Set a status and commentary and save: it is written straight back to Snowflake.</>}
        right={<Button variant="outline" onClick={() => setConfirmReset(true)}><RotateCcw className="h-3.5 w-3.5" />Reset demo</Button>}
      />

      <div className="grid grid-cols-2 gap-3 md:grid-cols-5">
        <button className="text-left" onClick={() => setHealth("All")}><Tile label="Load units" value={data.rows.length.toLocaleString("en-AU")} sub="in the three DCs" /></button>
        {HEALTH.slice(0, 3).map((h) => (
          <button key={h} className="text-left" onClick={() => setHealth(h)}>
            <Tile label={h} value={count(h).toLocaleString("en-AU")} sub={health === h ? "Filtered" : "Click to filter"} emphasis={health === h} />
          </button>
        ))}
        <button className="text-left" onClick={() => { setHealth("All"); setAction("No action"); }}>
          <Tile label="Unhealthy, no action" value={noAction.toLocaleString("en-AU")} sub="still to be worked" />
        </button>
      </div>

      {banner && <Banner tone={banner.tone === "ok" ? "ok" : banner.tone === "warn" ? "warn" : "error"} onClose={() => setBanner(null)}>{banner.text}</Banner>}

      <Card bodyClass="p-0">
        <div className="flex flex-wrap items-center gap-2 border-b border-slate-100 px-4 py-3">
          <Chip label="Site" value={site} options={["All", ...sites]} onChange={setSite} />
          <Chip label="Health" value={health} options={["All", ...HEALTH]} onChange={setHealth} />
          <Chip label="Class" value={cls} options={["All", ...classes]} onChange={setCls} />
          <Chip label="Action" value={action} options={["All", "With an action", "No action", "Unsaved"]} onChange={setAction} />
          <div className="relative ml-auto w-full sm:w-64">
            <Search className="absolute left-2 top-2 h-3.5 w-3.5 text-slate-400" />
            <input className={`${inputCls} pl-7`} value={search} onChange={(e) => setSearch(e.target.value)} placeholder="Search article, SKU or location" />
          </div>
        </div>

        {dirtyIds.length > 0 && (
          <div className="flex flex-wrap items-center justify-between gap-2 border-b border-sky-100 bg-sky-50 px-4 py-2 text-xs text-sky-900">
            <span>{dirtyIds.length} load unit{dirtyIds.length === 1 ? " has" : "s have"} unsaved changes (highlighted). Nothing is written until you save.</span>
            <div className="flex gap-1.5">
              <Button variant="ghost" onClick={() => setEdits({})} disabled={saving.size > 0}>Discard all</Button>
              <Button variant="primary" onClick={saveAll} disabled={saving.size > 0}>
                {saving.size ? <Loader2 className="h-3.5 w-3.5 animate-spin" /> : <Save className="h-3.5 w-3.5" />}Save all to Snowflake
              </Button>
            </div>
          </div>
        )}

        <div className="overflow-x-auto">
          <table className="w-full text-xs">
            <thead className="bg-slate-50">
              <tr>
                <Th>Article</Th><Th>Location</Th><Th align="right">Expiry</Th><Th align="right" title="Days until the stock can no longer be dispatched">Days to MLOD</Th>
                <Th align="right">OSR units</Th><Th align="right">Cover (wks)</Th><Th>Health</Th>
                <Th>Level 2 status</Th><Th>Level 1</Th><Th>Owner</Th><Th>Last saved</Th><Th />
              </tr>
            </thead>
            <tbody>
              {shown.map((r) => {
                const draft = draftOf(r);
                const dirty = changedFields(r, draft).length > 0;
                const msg = messages[r.loadUnitId];
                const busy = saving.has(r.loadUnitId);
                return (
                  <tr key={r.loadUnitId} className={`border-t border-slate-100 align-middle ${dirty ? "bg-sky-50" : "hover:bg-slate-50"}`}>
                    <Td className="max-w-[230px]">
                      <button onClick={() => setSelected(r.loadUnitId)} className="block max-w-full truncate text-left font-medium text-sky-800 hover:underline" title={r.article}>
                        {r.article}
                      </button>
                      <div className="text-[10px] text-slate-500">{r.skuCode} · {r.loadUnitId}</div>
                    </Td>
                    <Td><div>{r.location}</div><div className="text-[10px] text-slate-500">{r.site}</div></Td>
                    <Td align="right">{expiryLabel(r.expiryDate)}</Td>
                    <Td align="right" mono className={r.daysToMlod < 0 ? "text-red-700" : ""}>{r.daysToMlod}</Td>
                    <Td align="right" mono>{r.osrUnits.toLocaleString("en-AU")}</Td>
                    <Td align="right" mono>{r.coverWks.toFixed(1)}</Td>
                    <Td><Pill tone={HEALTH_TONE[r.healthStatus] ?? "slate"}>{r.healthStatus}</Pill></Td>
                    <Td className="min-w-[240px] max-w-[280px]">
                      <StatusSelect compact lists={data.lists} value={draft.level2Status} disabled={busy}
                        onChange={(v) => setDraft(r.loadUnitId, { ...draft, level2Status: v })} />
                    </Td>
                    <Td className="max-w-[170px] truncate text-[11px] text-slate-600" title="Derived from the Level 2 status">{level1Of(data.lists, draft.level2Status) ?? "—"}</Td>
                    <Td className="min-w-[140px]">
                      <OwnerSelect compact lists={data.lists} value={draft.owner} disabled={busy}
                        onChange={(v) => setDraft(r.loadUnitId, { ...draft, owner: v })} />
                    </Td>
                    <Td className="text-[10px] text-slate-500">
                      {r.updatedBy ? <><div>{r.updatedBy}</div><div>{r.updatedAt?.slice(0, 16)} · v{r.rowVersion}</div></> : "—"}
                    </Td>
                    <Td className="min-w-[150px]">
                      {busy ? (
                        <span className="inline-flex items-center gap-1 text-[11px] text-slate-500"><Loader2 className="h-3 w-3 animate-spin" />Saving</span>
                      ) : dirty ? (
                        <div className="flex gap-1">
                          <Button variant="primary" onClick={() => void save(r.loadUnitId)}><Save className="h-3 w-3" />Save</Button>
                          <Button variant="ghost" onClick={() => undo(r.loadUnitId)}>Undo</Button>
                        </div>
                      ) : (
                        <button onClick={() => setSelected(r.loadUnitId)} className="text-[11px] text-sky-700 hover:underline">Details</button>
                      )}
                      {msg && (
                        <div className={`mt-1 max-w-[220px] whitespace-normal text-[10px] ${msg.tone === "ok" ? "text-emerald-700" : msg.tone === "warn" ? "text-amber-800" : "text-red-700"}`}>
                          {msg.text}
                          {msg.conflict && <button onClick={() => void reload(r.loadUnitId)} className="ml-1 font-semibold underline">Reload</button>}
                        </div>
                      )}
                    </Td>
                  </tr>
                );
              })}
              {shown.length === 0 && (
                <tr><td colSpan={12} className="px-4 py-8 text-center text-xs text-slate-500">No load units match these filters.</td></tr>
              )}
            </tbody>
          </table>
        </div>

        <div className="flex items-center justify-between border-t border-slate-100 px-4 py-2 text-[11px] text-slate-500">
          <span>
            Showing {filtered.length ? page * PAGE + 1 : 0}–{Math.min(filtered.length, page * PAGE + PAGE)} of {filtered.length.toLocaleString("en-AU")} load units
          </span>
          <div className="flex gap-1">
            <Button variant="ghost" onClick={() => setPage((p) => p - 1)} disabled={page === 0}><ChevronLeft className="h-3.5 w-3.5" />Previous</Button>
            <Button variant="ghost" onClick={() => setPage((p) => p + 1)} disabled={(page + 1) * PAGE >= filtered.length}>Next<ChevronRight className="h-3.5 w-3.5" /></Button>
          </div>
        </div>
      </Card>

      {sel && (
        <Drawer
          row={sel}
          lists={data.lists}
          draft={draftOf(sel)}
          setDraft={(d) => setDraft(sel.loadUnitId, d)}
          onSave={() => void save(sel.loadUnitId)}
          onUndo={() => undo(sel.loadUnitId)}
          onReload={() => void reload(sel.loadUnitId)}
          onClose={() => setSelected(null)}
          saving={saving.has(sel.loadUnitId)}
          message={messages[sel.loadUnitId]}
          historyKey={historyKey}
        />
      )}

      {confirmReset && (
        <Modal title="Reset the demo?" onClose={() => !resetting && setConfirmReset(false)}>
          <p className="text-xs text-slate-600">
            Puts every load unit&apos;s action back to how the demo started. Nothing is deleted from the audit trail: the reset is
            recorded there too, as a change by you.
          </p>
          <div className="mt-4 flex justify-end gap-2">
            <Button variant="ghost" onClick={() => setConfirmReset(false)} disabled={resetting}>Cancel</Button>
            <Button variant="danger" onClick={() => void reset()} disabled={resetting}>
              {resetting ? <Loader2 className="h-3.5 w-3.5 animate-spin" /> : <RotateCcw className="h-3.5 w-3.5" />}Reset
            </Button>
          </div>
        </Modal>
      )}
    </div>
  );
}

function Chip({ label, value, options, onChange }: { label: string; value: string; options: readonly string[]; onChange: (v: string) => void }) {
  return (
    <label className={`inline-flex items-center gap-1 rounded-full border px-2.5 py-1 text-[11px] ${value === "All" ? "border-slate-200 bg-white text-slate-600" : "border-sky-300 bg-sky-50 text-sky-900"}`}>
      <span className="font-medium">{label}:</span>
      <select value={value} onChange={(e) => onChange(e.target.value)} className="bg-transparent text-[11px] focus:outline-none">
        {options.map((o) => <option key={o} value={o}>{o}</option>)}
      </select>
    </label>
  );
}
