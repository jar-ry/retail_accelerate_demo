"use client";

import { BarChart3, CheckCircle2, Database, FlaskConical, Loader2, MessagesSquare, MinusCircle, PenLine, Search, ShieldCheck, Sigma, Users, XCircle } from "lucide-react";
import type { Step, Turn } from "./useAgentRun";
import { SampleAiBadge } from "@/components/sample/SampleAiBadge";

// ─── Progress: the agent's steps as they happen ──────────────────────────────
//
// The customer-sentiment-health investigation trail, in the campaign pages'
// style: one line per tool call with what it was asked, a spinner while it runs
// and a tick or a cross when it returns, the agent's status line at the bottom,
// and a tail of its reasoning while it works.

type Meta = { icon: typeof Database; label: string };

const TOOL_META: Record<string, Meta> = {
  // pack:only campaign
  CustomerSignals: { icon: Users, label: "Cortex Analyst · Customer life stage and value" },
  // pack:end
  // pack:only campaign
  CustomerVoice: { icon: Sigma, label: "Cortex Analyst · Customer voice" },
  // pack:end
  // pack:only campaign
  CampaignResults: { icon: Database, label: "Cortex Analyst · Campaign results" },
  // pack:end
  // pack:only campaign,nps
  VoiceSearch: { icon: Search, label: "Cortex Search · Customer verbatims" },
  // pack:end
  // pack:only campaign
  SizeAudience: { icon: Users, label: "Tool · Size the audience" },
  // pack:end
  // pack:only campaign
  CheckCampaignGuardrails: { icon: ShieldCheck, label: "Tool · Stock, sentiment and overlap guardrails" },
  // pack:end
  // pack:only campaign
  EstimateLift: { icon: FlaskConical, label: "Tool · Expected lift from past campaigns" },
  // pack:end
  // pack:only campaign
  CreateCampaignDraft: { icon: PenLine, label: "Tool · Create the draft brief" },
  // pack:end
  // pack:only campaign
  CampaignEvidence: { icon: Database, label: "Tool · Campaign evidence pack" },
  // pack:end
  // pack:only campaign
  TestHypothesis: { icon: FlaskConical, label: "Tool · Test a hypothesis" },
  // pack:end
  // pack:only planning
  PlanEvidence: { icon: Database, label: "Tool · Plan evidence pack" },
  // pack:end
  // pack:only planning
  TestPlanHypothesis: { icon: FlaskConical, label: "Tool · Test a cause of the gap" },
  // pack:end
  // pack:only planning
  PlanData: { icon: Sigma, label: "Cortex Analyst · Merchandise plan" },
  // pack:end
  // pack:only planning
  OptionSearch: { icon: Search, label: "Cortex Search · Option range" },
  // pack:end
  // pack:only planning
  GoalSeek: { icon: FlaskConical, label: "Solver · Goal seek GP (draft scenarios)" },
  // pack:end
  // pack:only planning
  RangeCut: { icon: PenLine, label: "Solver · Range rationalisation (draft scenario)" },
  // pack:end
  // pack:only planning
  ScenarioReview: { icon: ShieldCheck, label: "Tool · Scenario impact and guardrails" },
  // pack:end
  // pack:only hop
  StoreEvidence: { icon: Database, label: "Tool · Store plan evidence pack" },
  // pack:end
  // pack:only hop
  TestStoreHypothesis: { icon: FlaskConical, label: "Tool · Test a cause of the LFL gap" },
  // pack:end
  // pack:only hop
  ChainEvidence: { icon: Database, label: "Tool · Planning chain evidence pack" },
  // pack:end
  // pack:only hop
  TestChainGap: { icon: FlaskConical, label: "Tool · Test a cause of the chain gap" },
  // pack:end
  // pack:only category
  BrandEvidence: { icon: Database, label: "Tool · Brand evidence pack (POS)" },
  // pack:end
  // pack:only category
  TestBrandHypothesis: { icon: FlaskConical, label: "Tool · Test a cause of the brand's move" },
  // pack:end
  // pack:only category
  CheckReportedDemand: { icon: ShieldCheck, label: "Tool · Reported demand vs POS" },
  // pack:end
  // pack:only supply
  StockoutEvidence: { icon: Database, label: "Tool · Stockout evidence pack" },
  // pack:end
  // pack:only supply
  BuildRecoveryPlan: { icon: PenLine, label: "Solver · Cost the recovery options (draft plan)" },
  // pack:end
  // pack:only supply
  DifotEvidence: { icon: Database, label: "Tool · Supplier DIFOT evidence pack" },
  // pack:end
  // pack:only supply
  TestDifotHypothesis: { icon: FlaskConical, label: "Tool · Test a cause of the DIFOT miss" },
  // pack:end
  // pack:only category
  NegotiationEvidence: { icon: Database, label: "Tool · Negotiation evidence pack" },
  // pack:end
  // pack:only category
  BuildNegotiationBrief: { icon: PenLine, label: "Solver · Size the asks (draft brief)" },
  // pack:end
  // pack:only hop
  SandboxEvidence: { icon: Database, label: "Tool · Store plan position" },
  // pack:end
  // pack:only hop
  BuildSandbox: { icon: PenLine, label: "Solver · Cost the sandbox options (draft proposal)" },
  // pack:end
  // pack:only nps
  NpsEvidence: { icon: Database, label: "Tool · NPS evidence pack" },
  // pack:end
  // pack:only nps
  TestNpsCause: { icon: FlaskConical, label: "Tool · Test a cause of the NPS move" },
  // pack:end
  // pack:only nps
  CustomerSentiment: { icon: Sigma, label: "Cortex Analyst · Customer sentiment" },
  // pack:end
  system_execute_sql: { icon: Database, label: "Running the query" },
  data_to_chart: { icon: BarChart3, label: "Building a chart" },
};

/** The agent's own plumbing: shown as part of the step that asked for it. */
const HIDDEN = new Set(["server_skill"]);

function spec(s: unknown): Record<string, unknown> | null {
  if (typeof s !== "string") return (s as Record<string, unknown>) ?? null;
  try {
    return JSON.parse(s);
  } catch {
    return null;
  }
}

/** One line saying what a step was asked, in words. */
export function describeInput(name: string, input: unknown): string {
  if (!input || typeof input !== "object") return "";
  const o = input as Record<string, unknown>;
  if (o.query) return String(o.query);
  if (o.pruning_question) return String(o.pruning_question);
  if (name === "TestHypothesis") return `${o.CAMPAIGN_ID} · split by ${String(o.DIMENSION)}`;
  if (name === "CampaignEvidence") return String(o.CAMPAIGN_ID ?? "");
  if (name === "PlanEvidence") return String(o.NODE ?? "");
  if (name === "TestPlanHypothesis") return `${o.NODE} · split by ${String(o.DIMENSION)}`;
  if (name === "GoalSeek") {
    const t = typeof o.TARGET_GP_AUD === "number" ? o.TARGET_GP_AUD : null;
    // A class-level target is usually thousands: A$15K, not A$0.0M.
    const gp = t === null ? null : t >= 1e6 ? `A$${(t / 1e6).toFixed(1)}M GP` : `A$${Math.round(t / 1e3)}K GP`;
    return [o.NODE, gp, o.HALF].filter(Boolean).join(" · ");
  }
  if (name === "RangeCut") return [o.CLASS_NAME, o.BOTTOM_PCT ? `bottom ${o.BOTTOM_PCT}%` : null, o.HALF].filter(Boolean).join(" · ");
  if (name === "ScenarioReview") return String(o.SCENARIO_ID ?? "");
  if (name === "StoreEvidence") return String(o.SCOPE ?? "");
  if (name === "TestStoreHypothesis") return `${o.SCOPE} · split by ${String(o.DIMENSION)}`;
  if (name === "TestChainGap") return `${o.NODE} · split by ${String(o.DIMENSION)}`;
  if (name === "BrandEvidence" || name === "CheckReportedDemand") return [o.BRAND, o.CLASS].filter(Boolean).join(" · ");
  if (name === "TestBrandHypothesis") return `${[o.BRAND, o.CLASS].filter(Boolean).join(" ")} · split by ${String(o.DIMENSION)}`;
  if (name === "StockoutEvidence") return [o.BRAND, o.CLASS, o.STATE].filter(Boolean).join(" · ");
  if (name === "DifotEvidence") return [o.SUPPLIER, o.BRAND, o.CLASS].filter((v) => v && v !== "ALL").join(" · ") || "every supplier";
  if (name === "TestDifotHypothesis") return [[o.SUPPLIER, o.BRAND, o.CLASS].filter((v) => v && v !== "ALL").join(" "), o.DIMENSION ? `test ${String(o.DIMENSION).replace(/_/g, " ")}` : null].filter(Boolean).join(" · ");
  if (name === "NegotiationEvidence") return String(o.BRAND ?? "");
  if (name === "BuildNegotiationBrief") return [o.BRAND, o.STANCE ? `${String(o.STANCE).toLowerCase()} stance` : null].filter(Boolean).join(" · ");
  if (name === "SandboxEvidence") return String(o.SCOPE ?? "");
  if (name === "NpsEvidence" || name === "TestNpsCause") {
    const scope = !o.SCOPE || /^ALL$/i.test(String(o.SCOPE)) ? "all stores" : String(o.SCOPE);
    const win = o.START_DATE ? `${o.START_DATE} → ${o.END_DATE || "7 May"}` : null;
    return [scope, win, name === "TestNpsCause" && o.DIMENSION ? `test ${String(o.DIMENSION)}` : null].filter(Boolean).join(" · ");
  }
  if (name === "BuildSandbox") return [o.SCOPE, o.LEVER ? String(o.LEVER).toLowerCase().replace(/_/g, " ") + (typeof o.VALUE === "number" && o.VALUE ? ` ${o.VALUE}` : "") : null].filter(Boolean).join(" · ");
  if (name === "BuildRecoveryPlan") return [o.BRAND, o.CLASS, o.STATE, typeof o.TARGET_WEEKS === "number" ? `${o.TARGET_WEEKS} weeks cover` : null].filter(Boolean).join(" · ");
  if (name === "CheckCampaignGuardrails") return [o.CATEGORY, o.BRAND || "no brand", o.START_DATE && `${o.START_DATE} → ${o.END_DATE}`].filter(Boolean).join(" · ");
  if (name === "EstimateLift") return [o.CATEGORY || "all categories", o.CHANNELS, o.RECENCY_BAND].filter(Boolean).join(" · ");
  if (name === "SizeAudience" || name === "CreateCampaignDraft") {
    const sp = spec(o.SPEC);
    const all = Array.isArray(sp?.all) ? (sp!.all as Record<string, unknown>[]) : [];
    const conds = all.map((c) => `${String(c.field).toLowerCase().replace(/_/g, " ")} ${Array.isArray(c.values) ? (c.values as string[]).join("/") : c.op}`);
    const q = Array.isArray(sp?.quadrants) ? ` · ${(sp!.quadrants as string[]).join(", ").toLowerCase()}` : "";
    const brief = name === "CreateCampaignDraft" ? spec(o.BRIEF) : null;
    return (brief?.name ? `${String(brief.name)} · ` : "") + (conds.join(" · ") || "everyone") + q;
  }
  if (o.sql) return String(o.sql).replace(/\s+/g, " ").slice(0, 140) + "…";
  if (o.chart) {
    try {
      const t = JSON.parse(String(o.chart)).title;
      return typeof t === "string" ? t : t?.text ?? "";
    } catch {
      return "";
    }
  }
  return "";
}

// A chart the agent could not build is not a failed analysis: data_to_chart only
// charts SQL results, and the answer stands without it.
const skipped = (s: Step) => s.status === "error" && s.name === "data_to_chart";

function StepIcon({ s }: { s: Step }) {
  if (s.status === "running") return <Loader2 className="h-3.5 w-3.5 animate-spin text-amber-600" />;
  if (s.status === "success") return <CheckCircle2 className="h-3.5 w-3.5 text-emerald-600" />;
  if (skipped(s)) return <MinusCircle className="h-3.5 w-3.5 text-slate-400" />;
  return <XCircle className="h-3.5 w-3.5 text-red-500" />;
}

export function ProgressTrail({ t, compact }: { t: Turn; compact?: boolean }) {
  const steps = t.steps.filter((s) => !HIDDEN.has(s.name));
  const secs = Math.max(0, Math.round(((t.done ? (steps.at(-1)?.endedAt ?? Date.now()) : Date.now()) - t.startedAt) / 1000));
  return (
    <div className="rounded-xl border border-slate-200 bg-white shadow-sm">
      <div className="flex items-center justify-between gap-2 border-b border-slate-100 px-4 py-2.5">
        <div className="flex items-center gap-1.5 text-xs font-semibold text-slate-900">
          <MessagesSquare className="h-3.5 w-3.5 text-amber-600" />Progress
          <SampleAiBadge className="ml-1" />
        </div>
        <div className="text-[10px] text-slate-500">{steps.length} step{steps.length === 1 ? "" : "s"}{t.done ? ` · ${secs}s` : ""}</div>
      </div>
      <ol className={`relative ml-5 space-y-2.5 border-l border-slate-200 py-3 pl-5 pr-4 ${compact ? "max-h-72 overflow-y-auto" : ""}`}>
        {steps.map((s) => {
          const meta = TOOL_META[s.name] ?? { icon: Database, label: s.name };
          const Icon = meta.icon;
          const what = describeInput(s.name, s.input);
          return (
            <li key={s.id || `${s.name}-${s.startedAt}`} className="relative">
              <span className="absolute -left-[27px] top-0.5 grid h-4 w-4 place-items-center rounded-full bg-white"><StepIcon s={s} /></span>
              <div className="flex items-center gap-1.5 text-[11px] font-medium text-slate-800"><Icon className="h-3 w-3 text-slate-500" />{meta.label}</div>
              {what && <div className="mt-0.5 text-[11px] leading-snug text-slate-500">{what}</div>}
              {skipped(s) && <div className="mt-0.5 text-[10px] text-slate-500">No chart for this result.</div>}
              {s.status === "error" && !skipped(s) && <div className="mt-0.5 text-[10px] text-red-600">This step failed; the agent will work around it.</div>}
            </li>
          );
        })}
        {!t.done && (
          <li className="relative text-[11px] text-amber-700">
            <span className="absolute -left-[25px] top-1 grid h-3 w-3 place-items-center"><span className="h-2 w-2 animate-ping rounded-full bg-amber-500" /></span>
            {t.status ?? "Working…"}
          </li>
        )}
        {t.done && steps.length === 0 && <li className="text-[11px] text-slate-500">No tools were called.</li>}
      </ol>
      {t.thinking && !t.done && (
        <p className="mx-4 mb-3 line-clamp-3 rounded-md bg-slate-50 p-2 text-[11px] italic leading-snug text-slate-500">{t.thinking}</p>
      )}
    </div>
  );
}
