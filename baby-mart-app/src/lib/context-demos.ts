// ─── Agent Context demos: one compare page, more than one story ──────────────
//
// The compare page and the context explorer (components/agent-context) are the
// same for every cut of the demo: one question, three agents over the same plain
// semantic view, differing only in the context they bring. What changes per cut
// is here: the three agents, the preset questions and what each hides, the
// copy, and which data the /api/agent-context routes read (`?demo=`).
//
//   babymart  /agent-context   Baby Mart's Category Manager (the Snow Pack)
// pack:full
//   bunnings  /bunnings        Bunnings Warehouse, for a data team (Snowhouse only)
// pack:end

import { LAYERS, PRESETS } from "./ontology-compare";
import type { AgentId } from "@/components/agent/useAgentRun";

export type DemoId =
  | "babymart"
  // pack:full
  | "bunnings"
  // pack:end
  ;
export type DemoLayer = { agent: AgentId; title: string; adds: string; color: "slate" | "blue" | "violet" };
export type DemoPreset = { id: string; question: string; trap: string };

export type ContextDemo = {
  id: DemoId;
  /** Whose ontology it is, for the page copy: "Baby Mart's". */
  owner: string;
  /** The agents' Cortex Analyst tool, shown as "Cortex Analyst" on the page. */
  analystTool: string;
  layers: [DemoLayer, DemoLayer, DemoLayer];
  presets: DemoPreset[];
  /** The preset the explorer's Cortex Sense tab opens on. */
  sensePreset: number;
  /** What the plain semantic view leaves out, in the explorer's words. */
  svLeavesOut: string;
  compareHref: string;
  explorerHref: string;
  /** Literal Tailwind classes (Tailwind cannot see built names). */
  accent: { icon: string; tab: string; chip: string };
};

export const BABY_MART: ContextDemo = {
  id: "babymart",
  owner: "Baby Mart's",
  analystTool: "category_manager",
  layers: LAYERS.map((l) => ({ agent: l.id, title: l.title, adds: l.adds, color: l.color })) as ContextDemo["layers"],
  presets: PRESETS,
  sensePreset: 1,
  svLeavesOut: "No like-for-like weeks, no DIFOT target, no note that the DIFOT table holds class rows beside the brand totals.",
  compareHref: "/agent-context",
  explorerHref: "/agent-context/explorer",
  accent: { icon: "text-indigo-700", tab: "border-indigo-600 text-indigo-800", chip: "border-indigo-400 bg-indigo-50 text-indigo-800" },
};

// pack:full
export const BUNNINGS: ContextDemo = {
  id: "bunnings",
  owner: "Bunnings'",
  analystTool: "bunnings_data",
  layers: [
    {
      agent: "bwSv", title: "Semantic view", color: "slate",
      adds: "The tables, joins and plain totals. No business definitions or rules, and no notes about how the tables are built.",
    },
    {
      agent: "bwOntology", title: "Semantic view + ontology", color: "blue",
      adds: "Adds Bunnings' Business Ontology: what the business words mean (sales, stock, store performance, trade), their formulas, and the rules for using them.",
    },
    {
      agent: "bwSense", title: "Semantic view + ontology + Cortex Sense", color: "violet",
      adds: "Adds Cortex Sense: what each table really holds (its grain and caveats, e.g. rows that double count), the ontology in context, and past queries.",
    },
  ],
  // Left to right like the layers: the first needs only the semantic view, the
  // second the ontology too, the third all three.
  presets: [
    {
      id: "tradeShare",
      question: "What share of FY2026 sales came from trade customers?",
      trap: "Needs the semantic view only: a plain ratio of trade (PowerPass) sales to all sales, which the tables already carry. Every layer should get it right.",
    },
    {
      id: "storePerformance",
      question: "Which stores performed best in FY2026?",
      trap: "Needs the ontology: Bunnings ranks stores on sales per square metre, not total sales, because a bigger warehouse always sells more. Nothing in the data says so; the ontology does.",
    },
    {
      id: "ryobiStock",
      question: "How many Ryobi 18V ONE+ drill kits do we have in stock right now?",
      trap: "Needs all three: the ontology says to use the latest count, but the stock table also has a subtotal row per state, so adding up every row counts the stock twice. Only the table's own documentation says so, which is what Cortex Sense reads.",
    },
  ],
  sensePreset: 2,
  svLeavesOut: "No definition of store performance, no rule to use the latest stock count, no note that the stock table holds state subtotal rows, and no join from stock to stores.",
  compareHref: "/bunnings",
  explorerHref: "/bunnings/explorer",
  accent: { icon: "text-[#0D5257]", tab: "border-[#0D5257] text-[#0D5257]", chip: "border-[#0D5257] bg-[#E6F0F0] text-[#0D5257]" },
};
// pack:end

/** An /api/agent-context route for a demo: Baby Mart is the default, so its
 *  URLs (and the recorded samples keyed on them) are unchanged. */
export function demoApi(demo: ContextDemo, path: string, params: Record<string, string> = {}): string {
  const q = new URLSearchParams(params);
  if (demo.id !== "babymart") q.set("demo", demo.id);
  const s = q.toString();
  return `/api/agent-context/${path}${s ? `?${s}` : ""}`;
}
