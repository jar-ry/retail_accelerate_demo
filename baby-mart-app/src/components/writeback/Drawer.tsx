"use client";

import { useEffect, useState } from "react";
import { History, Loader2, RotateCcw, Save, X } from "lucide-react";
import { Banner, Button, Field, Pill, inputCls } from "@/components/ui/kit";
import { HEALTH_TONE, OwnerSelect, StatusSelect, level1Of } from "./Selects";
import { NOTES_MAX, changedFields, FIELD_LABELS, type ActionFields, type AuditRow, type Lists, type WorklistRow } from "@/lib/writeback/model";

// ─── Unhealthy Stock: one load unit, with everything that can be edited ─────────────
//
// The mock-up's detail panel: the OSR / Reserve / Active position, the signal
// the stock suggests, the full action form, and the load unit's change history
// read back from WRITEBACK.STOCK_ACTION_AUDIT.

export type SaveMessage = { tone: "ok" | "error" | "warn"; text: string; conflict?: boolean };

const fmt = (v: number) => v.toLocaleString("en-AU");

export function expiryLabel(iso: string) {
  const d = new Date(`${iso}T00:00:00Z`);
  return isNaN(d.getTime()) ? iso : d.toLocaleDateString("en-AU", { day: "2-digit", month: "short", year: "2-digit", timeZone: "UTC" });
}

/** What the stock position suggests, in the words a replenishment team uses. */
export function signal(r: WorklistRow): string {
  if (r.healthStatus === "Expired")
    return `Past its expiry date (${expiryLabel(r.expiryDate)}). It cannot be sold: write it off, or claim it back from ${r.supplier} if the deal allows.`;
  if (r.healthStatus === "Past MLOD")
    return `${Math.abs(r.daysToMlod)} days past MLOD: the DC can no longer dispatch it to stores. Options are a supplier RTV, a markdown through another channel, or a write-off.`;
  if (r.healthStatus === "At risk")
    return `${r.daysToMlod} days left before MLOD, with ${r.coverWks} weeks of OSR cover. Push it to stores or load a deal before it stops being dispatchable.`;
  return `${r.daysToMlod} days before MLOD and ${r.coverWks} weeks of cover: no expiry risk at the current rate of sale.`;
}

export function Drawer({ row, lists, draft, setDraft, onSave, onUndo, onReload, onClose, saving, message, historyKey }: {
  row: WorklistRow;
  lists: Lists;
  draft: ActionFields;
  setDraft: (d: ActionFields) => void;
  onSave: () => void;
  onUndo: () => void;
  onReload: () => void;
  onClose: () => void;
  saving: boolean;
  message?: SaveMessage;
  historyKey: number;
}) {
  const changed = changedFields(row, draft);
  const [history, setHistory] = useState<AuditRow[] | null>(null);
  useEffect(() => {
    let live = true;
    setHistory(null);
    fetch(`/api/writeback/audit?id=${encodeURIComponent(row.loadUnitId)}`)
      .then((r) => r.json())
      .then((d) => live && setHistory(Array.isArray(d) ? d : []))
      .catch(() => live && setHistory([]));
    return () => {
      live = false;
    };
  }, [row.loadUnitId, historyKey]);
  useEffect(() => {
    const k = (e: KeyboardEvent) => e.key === "Escape" && onClose();
    window.addEventListener("keydown", k);
    return () => window.removeEventListener("keydown", k);
  }, [onClose]);

  const set = <K extends keyof ActionFields>(k: K, v: ActionFields[K]) => setDraft({ ...draft, [k]: v });
  const notesLen = (draft.notes ?? "").length;

  return (
    <div className="fixed inset-0 z-[80] flex justify-end bg-slate-900/20" onMouseDown={onClose}>
      <aside className="h-full w-full max-w-md overflow-y-auto border-l border-slate-200 bg-white shadow-xl" onMouseDown={(e) => e.stopPropagation()}>
        <div className="sticky top-0 z-10 flex items-start justify-between gap-3 border-b border-slate-100 bg-white px-5 py-3">
          <div className="min-w-0">
            <div className="text-[11px] text-slate-500">{row.skuCode} · {row.loadUnitId} · {row.site} {row.location}</div>
            <div className="text-sm font-semibold text-slate-900">{row.article}</div>
            <div className="mt-1 flex flex-wrap items-center gap-1.5">
              <Pill tone={HEALTH_TONE[row.healthStatus] ?? "slate"}>{row.healthStatus}</Pill>
              <span className="text-[11px] text-slate-500">{row.brand} · {row.className} · expires {expiryLabel(row.expiryDate)}</span>
            </div>
          </div>
          <button onClick={onClose} className="text-slate-400 hover:text-slate-700" aria-label="Close"><X className="h-4 w-4" /></button>
        </div>

        <div className="space-y-4 px-5 py-4">
          <div className="grid grid-cols-3 gap-2">
            {([["OSR", row.osrUnits], ["Reserve", row.reserveUnits], ["Active", row.activeUnits]] as const).map(([k, v]) => (
              <div key={k} className="rounded-lg border border-slate-200 p-2 text-center">
                <div className="text-[10px] uppercase tracking-wide text-slate-500">{k}</div>
                <div className="font-mono text-lg font-semibold tabular-nums text-slate-900">{fmt(v)}</div>
              </div>
            ))}
          </div>
          <div className="text-[11px] text-slate-600">
            13-wk avg GI {fmt(row.avgGi13wk)}/wk · Forecast {fmt(row.forecastWk)}/wk · MLOD {row.mlodDays} days · {row.daysToMlod} days to MLOD
            · AUD {fmt(Math.round(row.valueAtCost))} at cost
          </div>
          <div className="rounded-lg border border-sky-200 bg-sky-50 p-3">
            <div className="text-[11px] font-semibold text-sky-900">Replenishment signal</div>
            <div className="mt-0.5 text-xs text-sky-900">{signal(row)}</div>
          </div>

          <div className="space-y-3 rounded-lg border border-slate-200 p-3">
            <div className="flex items-center justify-between">
              <div className="text-xs font-semibold text-slate-800">Action</div>
              <div className="text-[10px] text-slate-500">version {row.rowVersion}{row.updatedBy ? ` · saved by ${row.updatedBy} ${row.updatedAt ?? ""}` : ""}</div>
            </div>
            <Field label="Level 2 status" hint={<>Level 1: <span className="font-medium text-slate-700">{level1Of(lists, draft.level2Status) ?? "none"}</span> (set by the status, never typed)</>}>
              <StatusSelect lists={lists} value={draft.level2Status} onChange={(v) => set("level2Status", v)} disabled={saving} />
            </Field>
            <div className="grid grid-cols-2 gap-2">
              <Field label="Owner">
                <OwnerSelect lists={lists} value={draft.owner} onChange={(v) => set("owner", v)} disabled={saving} />
              </Field>
              <Field label="CM (category manager)">
                <input className={inputCls} value={draft.cm ?? ""} maxLength={100} disabled={saving}
                  list="wb-cms" onChange={(e) => set("cm", e.target.value)} placeholder="e.g. Priya Nair" />
                <datalist id="wb-cms"><option value="Priya Nair" /><option value="Tom Walsh" /></datalist>
              </Field>
            </div>
            <Field label="Notes" hint={<span className={notesLen > NOTES_MAX ? "text-red-600" : ""}>{notesLen}/{NOTES_MAX} characters</span>}>
              <textarea className={`${inputCls} min-h-[64px]`} value={draft.notes ?? ""} disabled={saving}
                onChange={(e) => set("notes", e.target.value)} placeholder="What has been agreed, with whom" />
            </Field>
            <div className="grid grid-cols-2 gap-2">
              <Field label="Action due">
                <input type="date" className={inputCls} value={draft.actionDue ?? ""} disabled={saving}
                  onChange={(e) => set("actionDue", e.target.value || null)} />
              </Field>
              <label className="mt-5 flex items-center gap-2 text-xs text-slate-700">
                <input type="checkbox" checked={draft.writeOffRequested} disabled={saving}
                  onChange={(e) => set("writeOffRequested", e.target.checked)} />
                Write-off requested
              </label>
            </div>

            {message && (
              <Banner tone={message.tone === "ok" ? "ok" : message.tone === "warn" ? "warn" : "error"}>
                {message.text}
                {message.conflict && (
                  <button onClick={onReload} className="ml-2 font-semibold underline">Reload this load unit</button>
                )}
              </Banner>
            )}
            <div className="flex items-center justify-between gap-2">
              <div className="text-[10px] text-slate-500">
                {changed.length ? `Unsaved: ${changed.map((k) => FIELD_LABELS[k]).join(", ")}` : "No unsaved changes"}
              </div>
              <div className="flex gap-1.5">
                <Button variant="ghost" onClick={onUndo} disabled={!changed.length || saving}><RotateCcw className="h-3.5 w-3.5" />Undo</Button>
                <Button variant="primary" onClick={onSave} disabled={!changed.length || saving}>
                  {saving ? <Loader2 className="h-3.5 w-3.5 animate-spin" /> : <Save className="h-3.5 w-3.5" />}Save to Snowflake
                </Button>
              </div>
            </div>
          </div>

          <div>
            <div className="mb-1.5 flex items-center gap-1.5 text-xs font-semibold text-slate-800"><History className="h-3.5 w-3.5" />Change history</div>
            {history === null ? (
              <div className="flex items-center gap-2 text-[11px] text-slate-500"><Loader2 className="h-3 w-3 animate-spin" />Reading the audit trail…</div>
            ) : history.length === 0 ? (
              <div className="text-[11px] text-slate-500">No changes since the data was loaded.</div>
            ) : (
              <ul className="space-y-1.5">
                {history.map((h) => (
                  <li key={h.auditId} className="rounded-md border border-slate-100 px-2 py-1.5 text-[11px]">
                    <div className="text-slate-500">{h.changedAt} · {h.changedBy} · v{h.rowVersion}{h.source === "reset" ? " · demo reset" : ""}</div>
                    <div className="text-slate-800">
                      <span className="font-medium">{h.field}:</span>{" "}
                      <span className="text-slate-400 line-through">{h.oldValue ?? "blank"}</span> → {h.newValue ?? "blank"}
                    </div>
                  </li>
                ))}
              </ul>
            )}
          </div>
        </div>
      </aside>
    </div>
  );
}
