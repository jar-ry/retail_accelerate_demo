"use client";

import { useEffect, useState } from "react";
import { FlaskConical } from "lucide-react";
import { readMode } from "@/lib/sample/config";

/** "Sample AI response": shown on every AI answer while the app is on sample
 *  data, where the answer is a recorded run rather than live inference. Nothing
 *  in live mode. */
export function SampleAiBadge({ className = "" }: { className?: string }) {
  const [sample, setSample] = useState(false);
  useEffect(() => setSample(readMode() === "sample"), []);
  if (!sample) return null;
  return (
    <span className={`inline-flex items-center gap-1 rounded-full border border-amber-300 bg-amber-50 px-2 py-0.5 text-[10px] font-semibold text-amber-900 ${className}`}
      title="Recorded from a live run on the synthetic data. Switch to Live to run it on your account.">
      <FlaskConical className="h-3 w-3" /> Sample AI response
    </span>
  );
}
