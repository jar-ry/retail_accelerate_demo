// ─── Unhealthy Stock: the write-back model (shared by the pages and the server) ──────
//
// The editable fields of a stock action, how a form's values are cleaned before
// they are sent, and which fields a save changes. The real rules live in
// WRITEBACK.SAVE_STOCK_ACTION (sql/71); these only keep the page honest about
// what it is about to send.

export type ActionFields = {
  level2Status: string | null;
  owner: string | null;
  cm: string | null;
  notes: string | null;
  writeOffRequested: boolean;
  actionDue: string | null; // YYYY-MM-DD
};

export type WorklistRow = ActionFields & {
  loadUnitId: string;
  site: string;
  location: string;
  department: string;
  className: string;
  skuCode: string;
  article: string;
  brand: string;
  supplier: string;
  expiryDate: string;
  mlodDays: number;
  daysToMlod: number;
  bucket: string;
  healthStatus: string;
  osrUnits: number;
  reserveUnits: number;
  activeUnits: number;
  avgGi13wk: number;
  forecastWk: number;
  coverWks: number;
  valueAtCost: number;
  level1Status: string | null;
  rowVersion: number;
  updatedBy: string | null;
  updatedAt: string | null;
};

export type StatusOption = { level2: string; level1: string; active: boolean };
export type Lists = { statuses: StatusOption[]; owners: { owner: string; active: boolean }[] };

export type AuditRow = {
  auditId: number;
  loadUnitId: string;
  article: string | null;
  field: string;
  oldValue: string | null;
  newValue: string | null;
  rowVersion: number;
  changedBy: string;
  changedAt: string;
  source: string;
};

export type SaveResult =
  | { ok: true; rowVersion: number; updatedBy: string }
  | { ok: false; error: string; field?: string; conflict?: boolean; currentVersion?: number; updatedBy?: string; updatedAt?: string };

export const FIELD_LABELS: Record<keyof ActionFields, string> = {
  level2Status: "Level 2 status",
  owner: "Owner",
  cm: "CM",
  notes: "Notes",
  writeOffRequested: "Write-off requested",
  actionDue: "Action due",
};

export const NOTES_MAX = 500;
const KEYS = Object.keys(FIELD_LABELS) as (keyof ActionFields)[];

/** A form's values as they will be saved: text trimmed, blanks as null. */
export function clean(f: ActionFields): ActionFields {
  const t = (v: string | null) => (v === null ? null : v.trim() || null);
  return {
    level2Status: t(f.level2Status),
    owner: t(f.owner),
    cm: t(f.cm),
    notes: t(f.notes),
    writeOffRequested: Boolean(f.writeOffRequested),
    actionDue: t(f.actionDue),
  };
}

/** The fields an edit changes, compared after cleaning: a value typed and then
 *  deleted, or padded with spaces, is not a change. */
export function changedFields(before: ActionFields, after: ActionFields): (keyof ActionFields)[] {
  const a = clean(before);
  const b = clean(after);
  return KEYS.filter((k) => a[k] !== b[k]);
}

export function pick(row: ActionFields): ActionFields {
  return {
    level2Status: row.level2Status,
    owner: row.owner,
    cm: row.cm,
    notes: row.notes,
    writeOffRequested: row.writeOffRequested,
    actionDue: row.actionDue,
  };
}

/** Level 2 statuses grouped under their Level 1 heading, in list order, for a
 *  grouped dropdown. Retired statuses are left out unless the row already
 *  carries one, so an old value still displays rather than vanishing. */
export function groupStatuses(statuses: StatusOption[], keep: string | null = null): { level1: string; options: StatusOption[] }[] {
  const groups = new Map<string, StatusOption[]>();
  for (const s of statuses) {
    if (!s.active && s.level2 !== keep) continue;
    const list = groups.get(s.level1) ?? [];
    list.push(s);
    groups.set(s.level1, list);
  }
  return [...groups].map(([level1, options]) => ({ level1, options }));
}
