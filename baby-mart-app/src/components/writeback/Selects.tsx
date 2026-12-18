"use client";

import { inputCls } from "@/components/ui/kit";
import { groupStatuses, type Lists } from "@/lib/writeback/model";

// ─── Unhealthy Stock: the governed dropdowns ─────────────────────────────────────────
//
// Both read their options from Snowflake (WRITEBACK.STATUS_LIST and OWNER_LIST,
// via /api/writeback/lists), so a value added to a list appears here with no
// code change. The save procedure checks the value again, so a value that is
// not on the list cannot be saved by any route, not only this one.

export function StatusSelect({ lists, value, onChange, compact, disabled }: {
  lists: Lists; value: string | null; onChange: (v: string | null) => void; compact?: boolean; disabled?: boolean;
}) {
  return (
    <select
      value={value ?? ""}
      disabled={disabled}
      onChange={(e) => onChange(e.target.value || null)}
      className={`${inputCls} ${compact ? "py-1 text-[11px]" : ""}`}
      aria-label="Level 2 status"
    >
      <option value="">No action set</option>
      {groupStatuses(lists.statuses, value).map((g) => (
        <optgroup key={g.level1} label={g.level1}>
          {g.options.map((o) => (
            <option key={o.level2} value={o.level2}>
              {o.level2}{o.active ? "" : " (retired)"}
            </option>
          ))}
        </optgroup>
      ))}
    </select>
  );
}

export function OwnerSelect({ lists, value, onChange, compact, disabled }: {
  lists: Lists; value: string | null; onChange: (v: string | null) => void; compact?: boolean; disabled?: boolean;
}) {
  const owners = lists.owners.filter((o) => o.active || o.owner === value);
  return (
    <select
      value={value ?? ""}
      disabled={disabled}
      onChange={(e) => onChange(e.target.value || null)}
      className={`${inputCls} ${compact ? "py-1 text-[11px]" : ""}`}
      aria-label="Owner"
    >
      <option value="">No owner</option>
      {owners.map((o) => (
        <option key={o.owner} value={o.owner}>{o.owner}</option>
      ))}
    </select>
  );
}

/** The Level 1 status a Level 2 status sits under, as the lists say. */
export function level1Of(lists: Lists, level2: string | null): string | null {
  return level2 ? lists.statuses.find((s) => s.level2 === level2)?.level1 ?? null : null;
}

export const HEALTH_TONE: Record<string, "red" | "amber" | "blue" | "green"> = {
  Expired: "red",
  "Past MLOD": "amber",
  "At risk": "blue",
  Healthy: "green",
};
