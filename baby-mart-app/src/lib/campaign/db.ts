// ─── Campaign & CRM: query helpers ───────────────────────────────────────────
//
// The shared helpers (src/lib/db.ts) -- one statement, a parallel batch, or a
// transaction for a write and its audit row -- and the same error type, so the
// route maps a refusal to its status the same way.

export { q, batch, tx, str, NOW, QueryError as CmpError, type Row, type Stmt, type Run } from "@/lib/db";
