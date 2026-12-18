"use client";

import { ExplorerPanel } from "@/components/agent-context/ExplorerPanel";
import { BUNNINGS } from "@/lib/context-demos";

// /bunnings/explorer: what each Bunnings compare agent is given.
export default function BunningsExplorerPage() {
  return <ExplorerPanel demo={BUNNINGS} />;
}
