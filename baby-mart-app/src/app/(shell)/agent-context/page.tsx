"use client";

import { ComparePanel } from "@/components/agent-context/ComparePanel";
import { BABY_MART } from "@/lib/context-demos";

// /agent-context: the Baby Mart Category Manager cut of the compare page.
export default function AgentContextComparePage() {
  return <ComparePanel demo={BABY_MART} />;
}
