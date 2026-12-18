// ─── Unhealthy Stock: write-back handlers (server only) ──────────────────────────────
//
// Reads come from WRITEBACK.V_STOCK_WORKLIST and the governed lists; every write
// goes through WRITEBACK.SAVE_STOCK_ACTION (sql/71), which validates the values
// against the lists, checks the row version and writes the audit trail in one
// transaction. Nothing here interpolates user input: ids are matched against a
// pattern and every value is bound.

import { q, batch, QueryError, str, type Row } from "@/lib/db";
import { S } from "./schema";
import { NOTES_MAX, type ActionFields, type AuditRow, type Lists, type SaveResult, type WorklistRow } from "./model";

const LOAD_UNIT = /^LU-\d{6}$/;
const DATE = /^\d{4}-\d{2}-\d{2}$/;
// Times are shown as Sydney wall-clock time, like the rest of the app.
const SYD = (col: string) => `TO_VARCHAR(CONVERT_TIMEZONE('Australia/Sydney', ${col}), 'YYYY-MM-DD HH24:MI:SS')`;

const n = (v: unknown) => (v === null || v === undefined ? 0 : Number(v));
const d = (v: unknown) => (v instanceof Date ? v.toISOString().slice(0, 10) : v === null || v === undefined ? null : String(v).slice(0, 10));

function toRow(r: Row): WorklistRow {
  return {
    loadUnitId: String(r.LOAD_UNIT_ID),
    site: String(r.SITE),
    location: String(r.LOCATION),
    department: String(r.DEPARTMENT),
    className: String(r.CLASS),
    skuCode: String(r.SKU_CODE),
    article: String(r.ARTICLE),
    brand: String(r.BRAND),
    supplier: String(r.SUPPLIER),
    expiryDate: d(r.EXPIRY_DATE) ?? "",
    mlodDays: n(r.MLOD_DAYS),
    daysToMlod: n(r.DAYS_TO_MLOD),
    bucket: String(r.BUCKET),
    healthStatus: String(r.HEALTH_STATUS),
    osrUnits: n(r.OSR_UNITS),
    reserveUnits: n(r.RESERVE_UNITS),
    activeUnits: n(r.ACTIVE_UNITS),
    avgGi13wk: n(r.AVG_GI_13WK),
    forecastWk: n(r.FORECAST_WK),
    coverWks: n(r.COVER_WKS),
    valueAtCost: n(r.VALUE_AT_COST),
    level2Status: str(r.LEVEL2_STATUS),
    level1Status: str(r.LEVEL1_STATUS),
    owner: str(r.OWNER),
    cm: str(r.CM),
    notes: str(r.NOTES),
    writeOffRequested: r.WRITE_OFF_REQUESTED === true || r.WRITE_OFF_REQUESTED === "true",
    actionDue: d(r.ACTION_DUE),
    rowVersion: n(r.ROW_VERSION),
    updatedBy: str(r.UPDATED_BY),
    updatedAt: str(r.UPDATED_AT_SYD),
  };
}

const WORKLIST = `SELECT w.*, ${SYD("w.UPDATED_AT")} AS UPDATED_AT_SYD FROM ${S}.V_STOCK_WORKLIST w`;

/** The whole worklist (about 900 load units) and the lists its dropdowns use. */
export async function getWorklist(): Promise<{ rows: WorklistRow[]; lists: Lists; snapshotDate: string | null }> {
  const [rows, lists] = await Promise.all([
    q(`${WORKLIST} ORDER BY w.DAYS_TO_MLOD, w.LOAD_UNIT_ID`),
    getLists(),
  ]);
  return { rows: rows.map(toRow), lists, snapshotDate: rows[0] ? d(rows[0].SNAPSHOT_DATE) : null };
}

export async function getRow(id: string | null): Promise<WorklistRow> {
  if (!id || !LOAD_UNIT.test(id)) throw new QueryError(400, "A load unit id looks like LU-100042.");
  const rows = await q(`${WORKLIST} WHERE w.LOAD_UNIT_ID = ?`, [id]);
  if (!rows[0]) throw new QueryError(404, `No load unit ${id}.`);
  return toRow(rows[0]);
}

export async function getLists(): Promise<Lists> {
  const [statuses, owners] = await batch([
    `SELECT LEVEL2_STATUS, LEVEL1_STATUS, ACTIVE FROM ${S}.STATUS_LIST ORDER BY SORT_ORDER`,
    `SELECT OWNER, ACTIVE FROM ${S}.OWNER_LIST ORDER BY SORT_ORDER`,
  ]);
  return {
    statuses: statuses.map((r) => ({ level2: String(r.LEVEL2_STATUS), level1: String(r.LEVEL1_STATUS), active: r.ACTIVE === true })),
    owners: owners.map((r) => ({ owner: String(r.OWNER), active: r.ACTIVE === true })),
  };
}

function toAudit(r: Row): AuditRow {
  return {
    auditId: n(r.AUDIT_ID),
    loadUnitId: String(r.LOAD_UNIT_ID),
    article: str(r.ARTICLE),
    field: String(r.FIELD_NAME),
    oldValue: str(r.OLD_VALUE),
    newValue: str(r.NEW_VALUE),
    rowVersion: n(r.ROW_VERSION),
    changedBy: String(r.CHANGED_BY),
    changedAt: String(r.CHANGED_AT_SYD),
    source: String(r.SOURCE),
  };
}

const AUDIT = `
  SELECT a.AUDIT_ID, a.LOAD_UNIT_ID, h.ARTICLE, a.FIELD_NAME, a.OLD_VALUE, a.NEW_VALUE, a.ROW_VERSION,
         a.CHANGED_BY, ${SYD("a.CHANGED_AT")} AS CHANGED_AT_SYD, a.SOURCE
  FROM ${S}.STOCK_ACTION_AUDIT a LEFT JOIN ${S}.STOCK_HEALTH h ON h.LOAD_UNIT_ID = a.LOAD_UNIT_ID`;

/** The newest changes first, optionally for one load unit. */
export async function getAudit(id: string | null): Promise<AuditRow[]> {
  if (id) {
    if (!LOAD_UNIT.test(id)) throw new QueryError(400, "A load unit id looks like LU-100042.");
    return (await q(`${AUDIT} WHERE a.LOAD_UNIT_ID = ? ORDER BY a.AUDIT_ID DESC LIMIT 200`, [id])).map(toAudit);
  }
  return (await q(`${AUDIT} ORDER BY a.AUDIT_ID DESC LIMIT 500`)).map(toAudit);
}

type SaveBody = ActionFields & { loadUnitId: string; expectedVersion: number };

/** Shape checks only: whether the values are allowed is the procedure's call,
 *  so the database enforces it for every caller, not just this page. */
function parseSave(body: unknown): SaveBody {
  const b = (body ?? {}) as Record<string, unknown>;
  const text = (k: string, max: number) => {
    const v = b[k];
    if (v === null || v === undefined || v === "") return null;
    if (typeof v !== "string" || v.length > max) throw new QueryError(400, `${k} must be text of at most ${max} characters.`);
    return v;
  };
  const id = b.loadUnitId;
  if (typeof id !== "string" || !LOAD_UNIT.test(id)) throw new QueryError(400, "A load unit id looks like LU-100042.");
  const version = b.expectedVersion;
  if (typeof version !== "number" || !Number.isInteger(version) || version < 1) throw new QueryError(400, "expectedVersion must be the row version you read.");
  const due = text("actionDue", 10);
  if (due !== null && !DATE.test(due)) throw new QueryError(400, "actionDue must be a date, YYYY-MM-DD.");
  return {
    loadUnitId: id,
    expectedVersion: version,
    level2Status: text("level2Status", 200),
    owner: text("owner", 100),
    cm: text("cm", 200),
    // A little over the limit, so an overlong note reaches the procedure and gets its message.
    notes: text("notes", NOTES_MAX * 2),
    writeOffRequested: b.writeOffRequested === true,
    actionDue: due,
  };
}

function parseResult(v: unknown): Record<string, unknown> {
  if (v && typeof v === "object") return v as Record<string, unknown>;
  try {
    return JSON.parse(String(v));
  } catch {
    return { ok: false, error: "The save returned an unexpected result." };
  }
}

export async function saveAction(body: unknown, user: string): Promise<SaveResult> {
  const b = parseSave(body);
  const rows = await q(`CALL ${S}.SAVE_STOCK_ACTION(?, ?, ?, ?, ?, ?, ?, ?, ?)`, [
    b.loadUnitId, b.expectedVersion, b.level2Status, b.owner, b.cm, b.notes, b.writeOffRequested, b.actionDue, user,
  ]);
  const r = parseResult(rows[0] ? Object.values(rows[0])[0] : null);
  if (r.ok === true) return { ok: true, rowVersion: n(r.row_version), updatedBy: String(r.updated_by) };
  return {
    ok: false,
    error: String(r.error ?? "The save was rejected."),
    field: r.field ? String(r.field) : undefined,
    conflict: r.conflict === true,
    currentVersion: r.current_version === undefined ? undefined : n(r.current_version),
    updatedBy: r.updated_by ? String(r.updated_by) : undefined,
    updatedAt: r.updated_at ? String(r.updated_at) : undefined,
  };
}

export async function resetActions(user: string): Promise<{ ok: boolean; reset?: number; error?: string }> {
  const rows = await q(`CALL ${S}.RESET_STOCK_ACTIONS(?)`, [user]);
  const r = parseResult(rows[0] ? Object.values(rows[0])[0] : null);
  return r.ok === true ? { ok: true, reset: n(r.reset) } : { ok: false, error: String(r.error ?? "The reset failed.") };
}
