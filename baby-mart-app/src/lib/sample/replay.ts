// ─── Sample mode: replaying a recorded agent run ─────────────────────────────
//
// A recorded run is the NDJSON lines /api/agent/chat sent, each with the second
// it arrived. Live runs take 30-90 s; a reader clicking through an example
// should not wait that long, but an instant answer reads as fake. The replay
// keeps the run's own order and rhythm (its progress steps name what the live
// path really did) and squeezes it into a few seconds.

export type RecordedLine = { t: number; line: string };

/** Total replay time for a recorded run: 4-8 s, longer runs nearer 8, with a
 *  little jitter so two answers never land on the same beat. */
export function replaySeconds(recordedSeconds: number, jitter = Math.random()): number {
  const base = 4 + Math.min(1, Math.max(0, recordedSeconds) / 90) * 3;
  return Math.min(8, base + jitter * 0.8);
}

/** When each line should be sent, in ms from the start, keeping the recorded
 *  spacing scaled to the replay time. The last line lands at the end. */
export function replaySchedule(lines: RecordedLine[], totalSeconds: number): number[] {
  if (!lines.length) return [];
  const last = Math.max(...lines.map((l) => l.t), 0.001);
  return lines.map((l) => Math.round((Math.max(0, l.t) / last) * totalSeconds * 1000));
}

/** Delay for a recorded JSON response: quick calls stay quick; slow ones (AI
 *  calls) wait 4-8 s, as they would live. */
export function responseDelayMs(recordedMs: number, jitter = Math.random()): number {
  if (recordedMs < 2500) return Math.round(120 + jitter * 280);
  return Math.round(Math.min(8000, 4000 + (Math.min(recordedMs, 60000) / 60000) * 3000 + jitter * 800));
}
