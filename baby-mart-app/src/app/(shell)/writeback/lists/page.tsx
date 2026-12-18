"use client";

import { useEffect, useState } from "react";
import { Card, ErrorState, Loading, PageHeader, Pill } from "@/components/ui/kit";
import { groupStatuses, type Lists } from "@/lib/writeback/model";

// ─── Unhealthy Stock: the governed lists, and how write-back is governed ─────────────
//
// The dropdowns' values as Snowflake holds them (WRITEBACK.STATUS_LIST and
// OWNER_LIST), and a plain account of what keeps the write-back safe: the part
// a business owner needs to judge whether it suits their process.

const RULES: { title: string; body: string }[] = [
  {
    title: "One way in",
    body: "The app never updates the table directly. Every save calls one procedure, WRITEBACK.SAVE_STOCK_ACTION, so the same rules apply to any tool that writes: this page, a script, or a worksheet.",
  },
  {
    title: "Only governed values",
    body: "The procedure rejects a status or owner that is not an active value of these lists, a due date in the past, or notes over 500 characters. Level 1 is never stored: it is looked up from the Level 2 status, so the two cannot disagree.",
  },
  {
    title: "No silent overwrites",
    body: "Each row carries a version. A save names the version it read, and if someone saved in between, nothing is written: the user is told who saved and asked to reload.",
  },
  {
    title: "Every change recorded",
    body: "Each changed field is logged with its old and new value, the signed-in Snowflake user and the time, in the same transaction as the save. The log is append-only: even the demo reset is recorded, not erased.",
  },
  {
    title: "Who can do what",
    body: "In this demo the app's own role writes, and records the signed-in user from Snowflake's login. In production the app's role would be granted only the right to call the procedure, not to update the tables, and per-team edit rights would be added with Snowflake roles or a row access policy.",
  },
];

export default function GovernedListsPage() {
  const [lists, setLists] = useState<Lists | null>(null);
  const [error, setError] = useState<string | null>(null);
  useEffect(() => {
    fetch("/api/writeback/lists")
      .then((r) => r.json())
      .then((d) => (d?.statuses ? setLists(d) : setError(d?.error ?? "The lists could not be loaded.")))
      .catch(() => setError("The lists could not be loaded."));
  }, []);

  if (error) return <ErrorState message={error} />;
  if (!lists) return <Loading what="the governed lists" />;
  const groups = groupStatuses(lists.statuses.map((s) => ({ ...s, active: true })));

  return (
    <div className="p-6 space-y-4">
      <PageHeader
        title="Lists & governance"
        subtitle="The dropdown values are rows in Snowflake, not code: adding a status is one INSERT, retiring one sets ACTIVE to false. The app reads them every time the page loads."
      />

      <div className="grid gap-4 lg:grid-cols-[1fr_320px]">
        <Card title="Action statuses" subtitle={`WRITEBACK.STATUS_LIST · ${lists.statuses.length} Level 2 statuses under ${groups.length} Level 1 groups`}>
          <div className="space-y-3">
            {groups.map((g) => (
              <div key={g.level1}>
                <div className="text-[11px] font-semibold uppercase tracking-wide text-slate-500">{g.level1}</div>
                <ul className="mt-1 divide-y divide-slate-100 rounded-lg border border-slate-200">
                  {g.options.map((o) => {
                    const live = lists.statuses.find((s) => s.level2 === o.level2)?.active;
                    return (
                      <li key={o.level2} className="flex items-center justify-between gap-2 px-3 py-1.5 text-xs">
                        <span className={live ? "text-slate-800" : "text-slate-400 line-through"}>{o.level2}</span>
                        {live ? <Pill tone="green">Active</Pill> : <Pill tone="slate" title="Rows that carry it keep it; new saves cannot use it">Retired</Pill>}
                      </li>
                    );
                  })}
                </ul>
              </div>
            ))}
          </div>
        </Card>

        <div className="space-y-4">
          <Card title="Owners" subtitle="WRITEBACK.OWNER_LIST">
            <ul className="divide-y divide-slate-100 rounded-lg border border-slate-200">
              {lists.owners.map((o) => (
                <li key={o.owner} className="flex items-center justify-between px-3 py-1.5 text-xs">
                  <span>{o.owner}</span>
                  <Pill tone={o.active ? "green" : "slate"}>{o.active ? "Active" : "Retired"}</Pill>
                </li>
              ))}
            </ul>
          </Card>
          <Card title="How write-back is governed">
            <ol className="space-y-2.5">
              {RULES.map((r, i) => (
                <li key={r.title} className="text-xs">
                  <div className="font-semibold text-slate-800">{i + 1}. {r.title}</div>
                  <div className="mt-0.5 text-slate-600">{r.body}</div>
                </li>
              ))}
            </ol>
          </Card>
        </div>
      </div>
    </div>
  );
}
