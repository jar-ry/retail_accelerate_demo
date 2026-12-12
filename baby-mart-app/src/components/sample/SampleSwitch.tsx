"use client";

import { useEffect, useState } from "react";
import { Database, FlaskConical, X } from "lucide-react";
import { IS_HOSTED, LIVE_CONFIGURED, LIVE_GUIDE_URL, readMode, writeMode, type DataMode } from "@/lib/sample/config";

// ─── Sample / Live switch ─────────────────────────────────────────────────────
//
// Always shows which data the app is on. Sample answers every page from
// recorded responses (src/lib/sample/fetch.ts); Live reads Snowflake. Picking
// Live without a connection shows the setup steps instead of switching, and the
// hosted example (always sample) points to the repository's live-mode guide.
// Credentials are never asked for here.

export function SampleSwitch() {
  const [mode, setMode] = useState<DataMode>("live");
  const [help, setHelp] = useState(false);
  useEffect(() => setMode(readMode()), []);

  const pick = (next: DataMode) => {
    if (next === mode) return;
    if (next === "live" && (IS_HOSTED || !LIVE_CONFIGURED)) {
      setHelp(true);
      return;
    }
    writeMode(next);
    window.location.reload();
  };

  return (
    <div className="relative">
      <div className="flex items-center rounded-md border border-slate-200 bg-slate-50 p-0.5 text-[11px]" role="group" aria-label="Data mode">
        <button type="button" onClick={() => pick("sample")} aria-pressed={mode === "sample"}
          className={`flex flex-1 items-center justify-center gap-1 rounded px-2 py-1 font-medium ${mode === "sample" ? "bg-amber-100 text-amber-900" : "text-slate-500 hover:text-slate-700"}`}>
          <FlaskConical className="h-3 w-3" /> Sample
        </button>
        <button type="button" onClick={() => pick("live")} aria-pressed={mode === "live"}
          className={`flex flex-1 items-center justify-center gap-1 rounded px-2 py-1 font-medium ${mode === "live" ? "bg-emerald-100 text-emerald-900" : "text-slate-500 hover:text-slate-700"}`}>
          <Database className="h-3 w-3" /> Live
        </button>
      </div>
      <p className="mt-1 text-[10px] leading-snug text-slate-500">
        {mode === "sample"
          ? "Synthetic sample data. AI answers are recorded runs, labelled as samples."
          : "Live: every page reads your Snowflake account."}
      </p>
      {help && (
        <div role="dialog" aria-label="Run it live" className="absolute bottom-full left-0 right-0 z-50 mb-2 rounded-lg border border-slate-200 bg-white p-3 text-[11px] text-slate-700 shadow-lg">
          <button type="button" onClick={() => setHelp(false)} aria-label="Close" className="absolute right-2 top-2 text-slate-400 hover:text-slate-700">
            <X className="h-3.5 w-3.5" />
          </button>
          <div className="mb-1 font-semibold text-slate-900">Run it live on Snowflake</div>
          {IS_HOSTED ? (
            <p>
              This hosted example always runs on sample data. To run the same app on your own account, follow the
              live-mode steps in the{" "}
              {LIVE_GUIDE_URL ? <a href={LIVE_GUIDE_URL} target="_blank" rel="noreferrer" className="font-medium text-blue-700 underline">repository guide</a> : "repository README"}.
            </p>
          ) : (
            <>
              <p>No Snowflake connection is configured. Run <code>sql/setup.sql</code>, then add to <code>.env.local</code>:</p>
              <pre className="mt-1.5 overflow-x-auto rounded bg-slate-900 p-2 text-[10px] leading-relaxed text-slate-100">{"SNOWFLAKE_ACCOUNT=<your account identifier>\nSNOWFLAKE_USER=<your user>"}</pre>
              <p className="mt-1.5">and restart with <code>npm run dev</code>.</p>
            </>
          )}
        </div>
      )}
    </div>
  );
}
