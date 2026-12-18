"use client";

import { useEffect, useMemo, useState } from "react";
import { Search } from "lucide-react";
import { Card, ErrorState, Loading, PageHeader, Pill, Td, Th, inputCls } from "@/components/ui/kit";
import type { AuditRow } from "@/lib/writeback/model";

// ─── Unhealthy Stock: edit history ──────────────────────────────────────────────
//
// WRITEBACK.STOCK_ACTION_AUDIT, newest first: one row per field a save changed,
// with who, when and the version it created. The table is append-only -- the save
// procedure inserts, nothing updates or deletes -- so the demo reset shows up here
// as changes too.

export default function AuditTrailPage() {
  const [rows, setRows] = useState<AuditRow[] | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [search, setSearch] = useState("");
  const [field, setField] = useState("All");
  const [user, setUser] = useState("All");

  useEffect(() => {
    fetch("/api/writeback/audit")
      .then((r) => r.json())
      .then((d) => (Array.isArray(d) ? setRows(d) : setError(d?.error ?? "The edit history could not be loaded.")))
      .catch(() => setError("The edit history could not be loaded."));
  }, []);

  const fields = useMemo(() => [...new Set(rows?.map((r) => r.field) ?? [])].sort(), [rows]);
  const users = useMemo(() => [...new Set(rows?.map((r) => r.changedBy) ?? [])].sort(), [rows]);
  const shown = useMemo(() => {
    const s = search.trim().toLowerCase();
    return (rows ?? []).filter((r) =>
      (field === "All" || r.field === field) && (user === "All" || r.changedBy === user) &&
      (!s || [r.loadUnitId, r.article ?? "", r.oldValue ?? "", r.newValue ?? ""].some((v) => v.toLowerCase().includes(s))));
  }, [rows, search, field, user]);

  if (error) return <ErrorState message={error} />;
  if (!rows) return <Loading what="the edit history" />;
  const saves = new Set(rows.map((r) => `${r.loadUnitId}/${r.rowVersion}`)).size;

  return (
    <div className="p-6 space-y-4">
      <PageHeader
        title="Edit history"
        subtitle="Every change written back to Snowflake, one row per field, newest first: who edited what, and what it was before. Read from WRITEBACK.STOCK_ACTION_AUDIT, which nothing can edit or delete through the app."
      />
      <Card
        title={`${rows.length.toLocaleString("en-AU")} field changes from ${saves.toLocaleString("en-AU")} saves`}
        subtitle={rows.length >= 500 ? "The newest 500 changes" : undefined}
        bodyClass="p-0"
        right={
          <div className="flex flex-wrap items-center gap-2">
            <select className={inputCls.replace("w-full", "w-40")} value={field} onChange={(e) => setField(e.target.value)} aria-label="Field">
              <option value="All">All fields</option>
              {fields.map((f) => <option key={f}>{f}</option>)}
            </select>
            <select className={inputCls.replace("w-full", "w-48")} value={user} onChange={(e) => setUser(e.target.value)} aria-label="Changed by">
              <option value="All">Everyone</option>
              {users.map((u) => <option key={u}>{u}</option>)}
            </select>
            <div className="relative w-56">
              <Search className="absolute left-2 top-2 h-3.5 w-3.5 text-slate-400" />
              <input className={`${inputCls} pl-7`} value={search} onChange={(e) => setSearch(e.target.value)} placeholder="Search load unit, article, value" />
            </div>
          </div>
        }
      >
        <div className="overflow-x-auto">
          <table className="w-full text-xs">
            <thead className="bg-slate-50">
              <tr><Th>When (Sydney)</Th><Th>Who</Th><Th>Load unit</Th><Th>Field</Th><Th>Was</Th><Th>Now</Th><Th align="right">Version</Th><Th>Source</Th></tr>
            </thead>
            <tbody>
              {shown.map((r) => (
                <tr key={r.auditId} className="border-t border-slate-100 align-top">
                  <Td mono className="text-[11px]">{r.changedAt}</Td>
                  <Td>{r.changedBy}</Td>
                  <Td><div className="font-medium">{r.loadUnitId}</div><div className="max-w-[220px] truncate text-[10px] text-slate-500" title={r.article ?? ""}>{r.article}</div></Td>
                  <Td>{r.field}</Td>
                  <Td><div className="w-56 whitespace-normal break-words text-slate-400 line-through">{r.oldValue ?? "blank"}</div></Td>
                  <Td><div className="w-56 whitespace-normal break-words">{r.newValue ?? "blank"}</div></Td>
                  <Td align="right" mono>{r.rowVersion}</Td>
                  <Td><Pill tone={r.source === "reset" ? "amber" : "blue"}>{r.source === "reset" ? "demo reset" : r.source}</Pill></Td>
                </tr>
              ))}
              {shown.length === 0 && (
                <tr><td colSpan={8} className="px-4 py-8 text-center text-xs text-slate-500">
                  {rows.length ? "No changes match these filters." : "No changes yet. Save an action on Unhealthy Stock and it appears here."}
                </td></tr>
              )}
            </tbody>
          </table>
        </div>
      </Card>
    </div>
  );
}
