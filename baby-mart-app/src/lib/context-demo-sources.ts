import { DB } from "@/lib/snowflake";

// Which objects the /api/agent-context routes read for each Agent Context demo
// (lib/context-demos.ts), chosen by ?demo=. Baby Mart is the default and its
// names are written canonically (remapNamespace retargets them).

export type DemoSources = {
  /** The plain semantic view every compare agent queries. */
  semanticView: string;
  /** The copy of the ontology domain that ONTOLOGY_LOOKUP reads. */
  ontologySnapshot: string;
  /** The procedure behind the Cortex Sense agent's tool. */
  senseLookup: string;
};

const SOURCES: Record<string, DemoSources> = {
  babymart: {
    semanticView: "BABY_MART_DEMO.ANALYTICS.SV_CATEGORY_MANAGER_PLAIN",
    ontologySnapshot: "BABY_MART_DEMO.AI.ONTOLOGY_SNAPSHOT",
    senseLookup: "BABY_MART_DEMO.AI.CORTEX_SENSE_LOOKUP",
  },
  // pack:full
  bunnings: {
    semanticView: `${bunningsSchema()}.SV_BUNNINGS_PLAIN`,
    ontologySnapshot: `${bunningsSchema()}.ONTOLOGY_SNAPSHOT`,
    senseLookup: `${bunningsSchema()}.CORTEX_SENSE_LOOKUP`,
  },
  // pack:end
};

// pack:full
/** The Bunnings Warehouse demo's schema (sql/60-63): BUNNINGS_SCHEMA on Snowhouse,
 *  resolved the way its agents resolve it (lib/snowflake.ts). */
export function bunningsSchema(): string {
  return process.env.BUNNINGS_SCHEMA?.trim() || `${DB}.BUNNINGS`;
}
// pack:end

/** The demo a request names, from an allowlist; null for one that does not exist. */
export function demoOf(req: Request): string | null {
  const demo = new URL(req.url).searchParams.get("demo") || "babymart";
  return Object.hasOwn(SOURCES, demo) ? demo : null;
}

export function demoSources(req: Request): DemoSources | null {
  const demo = demoOf(req);
  return demo ? SOURCES[demo] : null;
}
