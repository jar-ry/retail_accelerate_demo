"use client";

import { ExplorerPanel } from "@/components/agent-context/ExplorerPanel";
import { BABY_MART } from "@/lib/context-demos";

// /agent-context/explorer: what each Baby Mart compare agent is given.
export default function ContextExplorerPage() {
  return <ExplorerPanel demo={BABY_MART} />;
}
