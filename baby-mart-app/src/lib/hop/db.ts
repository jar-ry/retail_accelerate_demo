// ─── Head of Planning: query helpers ──────────────────────────────────────────
// Shared helpers (src/lib/db.ts), under this persona's error name.

export { q, batch, tx, str, NOW, QueryError as HopError, type Row, type Stmt, type Run } from "@/lib/db";
