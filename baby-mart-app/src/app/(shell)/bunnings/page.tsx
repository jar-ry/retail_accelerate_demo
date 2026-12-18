"use client";

import { ComparePanel } from "@/components/agent-context/ComparePanel";
import { BUNNINGS } from "@/lib/context-demos";

// /bunnings: the Bunnings Warehouse cut of the Agent Context compare page, for a
// data team (sql/60-63, agent/deploy_bunnings_compare_agents.sql). Snowhouse only.
export default function BunningsComparePage() {
  return <ComparePanel demo={BUNNINGS} />;
}
