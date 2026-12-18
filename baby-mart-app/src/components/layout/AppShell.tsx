"use client";

import { useState, useEffect } from "react";
import { usePathname, useRouter } from "next/navigation";
import Link from "next/link";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import {
  LayoutDashboard, ShoppingCart, Baby, Car, Shirt, Utensils, Tag, Bot, Truck, Handshake, FlaskConical,
  AlertTriangle, ClipboardList, ChevronDown, Store, Warehouse, Users, Megaphone, Gift,
  DollarSign, Sparkles, TrendingUp, PackageCheck, UserCheck, ArrowRightFromLine, BarChart3,
  Scale, Clock, Layers, SlidersHorizontal, Lightbulb, Boxes, Wallet,
  ClipboardCheck, Settings, History, CalendarRange, Filter, Lock, ShieldCheck,
  PenTool, BookOpen, Activity, Map as MapIcon, Radar, Presentation, Menu, Columns3, ScanSearch,
} from "lucide-react";
import { DemoGuide } from "@/components/demo/DemoGuide";
import { DemoSwitch } from "@/components/demo/DemoSwitch";
import { useDemoMode } from "@/lib/demo/demo-mode";
// Patches window.fetch on import, before any page fetches: sample mode and capture.
import "@/lib/sample/fetch";
import { PACK_PERSONA, PACK_TITLE } from "@/lib/sample/config";
import { SampleSwitch } from "@/components/sample/SampleSwitch";

const categories = [
  { slug: "prams-strollers", label: "Prams & Strollers", icon: Baby },
  { slug: "car-seats", label: "Car Seats", icon: Car },
  { slug: "nappies-wipes", label: "Nappies & Wipes", icon: ShoppingCart },
  { slug: "clothing", label: "Clothing", icon: Shirt },
  { slug: "feeding", label: "Feeding", icon: Utensils },
];

const topBrands = [
  { name: "Huggies", slug: "Huggies" },
  { name: "Bugaboo", slug: "Bugaboo" },
  { name: "Uppababy", slug: "Uppababy" },
  { name: "Rascal + Friends", slug: "Rascal + Friends" },
  { name: "Maxi-Cosi", slug: "Maxi-Cosi" },
];


// Persona metadata as a lookup rather than parallel ternary chains. Adding the
// planning persona to the previous shape meant a fourth branch in each of three
// separate `a ? x : b ? y : z` chains plus a hand-written dropdown entry, which
// is four places to keep in sync for every future persona.
type PersonaMeta = {
    title: string;
    role: string;
    subtitle: string;
    color: string;
    home: string;
    /** Retailer brand shown in the sidebar header. Every persona is Baby Mart
     *  today, but this stays per-persona rather than collapsing to one global
     *  constant: the planning section has already been rebranded once and back
     *  again, and keeping the seam means the next time only this table changes. */
    brand: string;
    monogram: string;
};

const PERSONAS = {
  // pack:only category
  category: {
    title: "Category Intelligence",
    role: "Category Manager",
    subtitle: "Commercial & negotiation",
    color: "blue",
    home: "/dashboard",
    brand: "Baby Mart",
    monogram: "BM",
  },
  // pack:end
  // pack:only supply
  supply: {
    title: "Supply Chain",
    role: "Supply Chain Planner",
    subtitle: "Inventory & replenishment",
    color: "emerald",
    home: "/replenishment",
    brand: "Baby Mart",
    monogram: "BM",
  },
  // pack:end
  // pack:only planning
  planning: {
    title: "Global Planning",
    role: "Merchandise Planner",
    subtitle: "MFP & open-to-buy",
    color: "violet",
    home: "/planning",
    brand: "Baby Mart",
    monogram: "BM",
  },
  // pack:end
  // pack:only hop
  hop: {
    title: "Head of Planning",
    role: "Head of Planning",
    subtitle: "WSSI and MFP",
    color: "teal",
    home: "/hop",
    brand: "Baby Mart",
    monogram: "BM",
  },
  // pack:end
  // pack:only campaign
  campaign: {
    title: "Campaign & CRM",
    role: "Campaign Manager",
    subtitle: "Ideas to measured lift",
    color: "amber",
    home: "/campaigns",
    brand: "Baby Mart",
    monogram: "BM",
  },
  // pack:end
  // pack:only nps
  nps: {
    title: "Customer Sentiment Health",
    role: "NPS Analyst",
    subtitle: "Voice of the customer & NPS",
    color: "rose",
    home: "/sentiment",
    brand: "Baby Mart",
    monogram: "BM",
  },
  // pack:end
  // pack:only context
  context: {
    title: "Category Manager Agent",
    role: "Category Manager Agent",
    subtitle: "Agent Context",
    color: "indigo",
    home: "/agent-context",
    brand: "Baby Mart",
    monogram: "BM",
  },
  // pack:end
  // pack:full
  // The Bunnings Warehouse cut of the Agent Context demo, for a data team
  // (lib/context-demos.ts). Snowhouse only: never part of a pack.
  bunnings: {
    title: "Agent Context",
    role: "Bunnings Data Team",
    subtitle: "Agent Context",
    color: "bunnings",
    home: "/bunnings",
    brand: "Bunnings Warehouse",
    monogram: "BW",
  },
  // pack:end
  // pack:full
  // Unhealthy stock management: category and supply chain review stock near or
  // past expiry, set its status and commentary, and every edit is written back
  // to Snowflake (sql/70-71). Snowhouse only: never part of a pack.
  writeback: {
    title: "Unhealthy Stock Management",
    role: "Unhealthy Stock Review",
    subtitle: "Category & Supply Chain",
    color: "sky",
    home: "/writeback",
    brand: "Baby Mart",
    monogram: "BM",
  },
  // pack:end
} satisfies Record<string, PersonaMeta>;

type Persona = keyof typeof PERSONAS;

const PERSONA_ORDER = Object.keys(PERSONAS) as Persona[];

// Route prefix -> persona, so a deep link lands on the right sidebar.
//
// /assessment, /agent and /settings are DELIBERATELY absent: all three are
// reachable from more than one persona, so a prefix rule would pin them to the
// wrong one. They resolve via the `?persona=` override below instead.
const PERSONA_ROUTES: [string, Persona][] = [
  // pack:only supply
  ["/replenishment", "supply"],
  // pack:end
  // pack:only planning
  ["/planning", "planning"],
  // pack:end
  // pack:only hop
  ["/hop", "hop"],
  // pack:end
  // pack:only campaign
  ["/campaigns", "campaign"],
  // pack:end
  // pack:only nps
  ["/sentiment", "nps"],
  // pack:end
  // pack:only context
  ["/agent-context", "context"],
  ["/ontology", "context"],
  // pack:end
  // pack:full
  ["/bunnings", "bunnings"],
  ["/writeback", "writeback"],
  // pack:end
];

/** Resolve the active persona for a path.
 *
 *  The `?persona=` query parameter wins over the prefix map. That override is
 *  load-bearing rather than cosmetic: the SPCS ingress CSP blocks Next's RSC
 *  prefetch, so every internal link is a full page reload and React state is
 *  discarded on navigation. Without the parameter, clicking "AI Assessment" from
 *  the planning sidebar would land on a page that resolved to the category
 *  persona and rebranded itself Baby Mart mid-journey.
 *
 *  Read from window.location rather than useSearchParams() on purpose:
 *  useSearchParams forces every page under this shell into a Suspense boundary
 *  at prerender time, and most of them are static. */
function resolvePersona(pathname: string): Persona {
  // A pack is one persona's app: nothing else to resolve to.
  if (PACK_PERSONA && PACK_PERSONA in PERSONAS) return PACK_PERSONA as Persona;
  if (typeof window !== "undefined") {
    const p = new URLSearchParams(window.location.search).get("persona");
    if (p && p in PERSONAS) return p as Persona;
  }
  return PERSONA_ROUTES.find(([prefix]) => pathname.startsWith(prefix))?.[1] ?? PERSONA_ORDER[0];
}

// Tailwind cannot see dynamically built class names, so every variant a persona
// uses has to appear literally somewhere in the source.
const PERSONA_STYLES: Record<
  string,
  { navActive: string; chip: string; chipText: string; chipSub: string; chevron: string; menuActive: string }
> = {
  blue: {
    navActive: "bg-blue-50 text-blue-800 border-blue-600 font-medium",
    chip: "bg-blue-50 border-blue-200",
    chipText: "text-blue-700",
    chipSub: "text-blue-500",
    chevron: "text-blue-400",
    menuActive: "bg-blue-50",
  },
  emerald: {
    navActive: "bg-emerald-50 text-emerald-800 border-emerald-600 font-medium",
    chip: "bg-emerald-50 border-emerald-200",
    chipText: "text-emerald-700",
    chipSub: "text-emerald-500",
    chevron: "text-emerald-400",
    menuActive: "bg-emerald-50",
  },
  violet: {
    navActive: "bg-violet-50 text-violet-800 border-violet-600 font-medium",
    chip: "bg-violet-50 border-violet-200",
    chipText: "text-violet-700",
    chipSub: "text-violet-500",
    chevron: "text-violet-400",
    menuActive: "bg-violet-50",
  },
  amber: {
    navActive: "bg-amber-50 text-amber-800 border-amber-600 font-medium",
    chip: "bg-amber-50 border-amber-200",
    chipText: "text-amber-700",
    chipSub: "text-amber-500",
    chevron: "text-amber-400",
    menuActive: "bg-amber-50",
  },
  teal: {
    navActive: "bg-teal-50 text-teal-800 border-teal-600 font-medium",
    chip: "bg-teal-50 border-teal-200",
    chipText: "text-teal-700",
    chipSub: "text-teal-500",
    chevron: "text-teal-400",
    menuActive: "bg-teal-50",
  },
  rose: {
    navActive: "bg-rose-50 text-rose-800 border-rose-600 font-medium",
    chip: "bg-rose-50 border-rose-200",
    chipText: "text-rose-700",
    chipSub: "text-rose-500",
    chevron: "text-rose-400",
    menuActive: "bg-rose-50",
  },
  indigo: {
    navActive: "bg-indigo-50 text-indigo-800 border-indigo-600 font-medium",
    chip: "bg-indigo-50 border-indigo-200",
    chipText: "text-indigo-700",
    chipSub: "text-indigo-500",
    chevron: "text-indigo-400",
    menuActive: "bg-indigo-50",
  },
  // pack:full
  // Bunnings green (#0D5257), for the Bunnings Warehouse persona.
  bunnings: {
    navActive: "bg-[#E6F0F0] text-[#0D5257] border-[#0D5257] font-medium",
    chip: "bg-[#E6F0F0] border-[#A7C7C8]",
    chipText: "text-[#0D5257]",
    chipSub: "text-[#3D7A7D]",
    chevron: "text-[#3D7A7D]",
    menuActive: "bg-[#E6F0F0]",
  },
  sky: {
    navActive: "bg-sky-50 text-sky-800 border-sky-600 font-medium",
    chip: "bg-sky-50 border-sky-200",
    chipText: "text-sky-800",
    chipSub: "text-sky-600",
    chevron: "text-sky-500",
    menuActive: "bg-sky-50",
  },
  // pack:end
};

// The sidebar monogram tile, per persona. Literal classes for the same reason as
// PERSONA_STYLES.
const MONOGRAM_TILE: Partial<Record<Persona, string>> = {
  // pack:only planning
  planning: "bg-violet-700",
  // pack:end
  // pack:only hop
  hop: "bg-teal-700",
  // pack:end
  // pack:only nps
  nps: "bg-rose-700",
  // pack:end
  // pack:only context
  context: "bg-indigo-700",
  // pack:end
  // pack:full
  bunnings: "bg-[#DA291C]",
  writeback: "bg-slate-900",
  // pack:end
};

function SectionLabel({ children }: { children: React.ReactNode }) {
  return (
    <div className="px-4 pt-4 pb-1 text-[10px] font-semibold text-slate-400 uppercase tracking-wider">
      {children}
    </div>
  );
}

const queryClient = new QueryClient({
  defaultOptions: { queries: { staleTime: 5 * 60 * 1000 } },
});

function NavItem({ href, icon: Icon, label, color }: { href: string; icon: any; label: string; color: string }) {
  const pathname = usePathname();
  // Compare against the path only. Some hrefs carry a ?persona= tag to keep a
  // shared route on the right sidebar, and usePathname never includes the query,
  // so matching the raw href would leave those items permanently unhighlighted.
  const path = href.split("?")[0];
  const isActive = pathname === path || (path !== "/" && pathname.startsWith(path + "/"));
  const activeClass = PERSONA_STYLES[color]?.navActive ?? PERSONA_STYLES.blue.navActive;
  return (
    <Link
      href={href}
      className={`flex items-center gap-3 px-4 py-2 text-sm cursor-pointer border-r-2 ${
        isActive ? activeClass : "text-slate-600 border-transparent hover:bg-slate-50"
      }`}
    >
      <Icon className="w-4 h-4" />
      {label}
    </Link>
  );
}

export default function AppShell({ children }: { children: React.ReactNode }) {
  const pathname = usePathname();
  const router = useRouter();
  const [persona, setPersona] = useState<Persona>(() => resolvePersona(pathname));
  const [showPersonaMenu, setShowPersonaMenu] = useState(false);
  // Phone width: the sidebar is a drawer behind a menu button.
  const [navOpen, setNavOpen] = useState(false);
  useEffect(() => setNavOpen(false), [pathname]);

  const meta = PERSONAS[persona];
  const demo = useDemoMode();
  const style = PERSONA_STYLES[meta.color];

  // The <title> lives in the root layout, which is server-rendered once and knows
  // nothing about the persona -- so every planning screen sat under a
  // browser tab reading "Baby Mart Retail Platform". Persona is resolved on the
  // client, so the tab has to be corrected here, where the branding already is.
  useEffect(() => {
    document.title = PACK_TITLE || `${meta.brand} — ${meta.title}`;
  }, [meta.brand, meta.title]);

  const switchPersona = (p: Persona) => {
    setPersona(p);
    setShowPersonaMenu(false);
    router.push(PERSONAS[p].home);
  };

  return (
    <QueryClientProvider client={queryClient}>
        <div className="flex h-screen overflow-hidden bg-slate-50">
          {/* Below md the sidebar slides in over the page; from md it sits beside it. */}
          {navOpen && <div className="fixed inset-0 z-30 bg-slate-900/30 md:hidden" onClick={() => setNavOpen(false)} aria-hidden />}
          <aside className={`fixed inset-y-0 left-0 z-40 w-64 bg-white border-r border-slate-200 flex flex-col transition-transform md:static md:translate-x-0 ${navOpen ? "translate-x-0" : "-translate-x-full"}`}>
            <div className="p-5 border-b border-slate-200">
              <div className="flex items-center gap-3">
                <div
                  className={`w-9 h-9 rounded-lg flex items-center justify-center ${
                    MONOGRAM_TILE[persona] ?? "bg-blue-700"
                  }`}
                >
                  <span className="text-white font-bold text-sm">{meta.monogram}</span>
                </div>
                <div>
                  <div className="font-bold text-slate-900 text-sm">{meta.brand}</div>
                  <div className="text-[10px] text-slate-500 font-medium">{PACK_TITLE || meta.title}</div>
                </div>
              </div>
            </div>
            <div className="p-3 border-b border-slate-100 relative">
              <button
                onClick={() => !PACK_PERSONA && setShowPersonaMenu(!showPersonaMenu)}
                className={`w-full px-3 py-2 rounded-md border flex items-center justify-between transition-all ${PACK_PERSONA ? "cursor-default" : "cursor-pointer"} ${style.chip}`}
              >
                <div>
                  <div className={`text-[10px] font-bold uppercase tracking-wide ${style.chipText}`}>
                    {meta.role}
                  </div>
                  <div className={`text-[9px] mt-0.5 ${style.chipSub}`}>{meta.subtitle}</div>
                </div>
                {!PACK_PERSONA && <ChevronDown className={`w-3.5 h-3.5 ${style.chevron}`} />}
              </button>
              {showPersonaMenu && (
                <div className="absolute top-full left-3 right-3 mt-1 bg-white border border-slate-200 rounded-lg shadow-lg z-50 overflow-hidden">
                  {PERSONA_ORDER.map((p, i) => {
                    const pm = PERSONAS[p];
                    const ps = PERSONA_STYLES[pm.color];
                    return (
                      <button
                        key={p}
                        onClick={() => switchPersona(p)}
                        className={`w-full px-3 py-2.5 text-left hover:bg-slate-50 ${
                          i > 0 ? "border-t border-slate-100" : ""
                        } ${persona === p ? ps.menuActive : ""}`}
                      >
                        <div className={`text-[10px] font-bold uppercase ${ps.chipText}`}>{pm.role}</div>
                        <div className="text-[9px] text-slate-500">{pm.subtitle}</div>
                      </button>
                    );
                  })}
                </div>
              )}
            </div>
            <nav className="flex-1 py-3 overflow-y-auto">
              {/* pack:only category */}
              {persona === "category" && (
                <>
                  <NavItem href="/dashboard" icon={LayoutDashboard} label="Dashboard" color="blue" />
                  <SectionLabel>Categories</SectionLabel>
                  {categories.map((cat) => (
                    <NavItem key={cat.slug} href={`/category/${cat.slug}`} icon={cat.icon} label={cat.label} color="blue" />
                  ))}
                  <SectionLabel>Brands</SectionLabel>
                  {topBrands.map((brand) => (
                    <NavItem key={brand.slug} href={`/brand/${encodeURIComponent(brand.slug)}`} icon={Tag} label={brand.name} color="blue" />
                  ))}
                  <SectionLabel>AI Tools</SectionLabel>
                  <NavItem href="/meeting" icon={Handshake} label="Supplier Meeting" color="blue" />
                  <NavItem href="/agent" icon={Bot} label="Category Agent" color="blue" />
                  <SectionLabel>Vendor Economics</SectionLabel>
                  <NavItem href="/vendor/profitability" icon={DollarSign} label="Vendor Profitability" color="blue" />
                  <NavItem href="/vendor/scorecard" icon={Scale} label="Vendor Scorecard" color="blue" />
                  <NavItem href="/vendor/benchmarking" icon={BarChart3} label="Vendor Benchmarking" color="blue" />
                  {/* pack:full */}
                  {/* The AI Assessment spans planning and commercial data, so in
                      the full app it appears under both personas. A pack is one
                      persona's app, so it is left out of this one. */}
                  <SectionLabel>Assessment</SectionLabel>
                  <NavItem href="/assessment" icon={ClipboardCheck} label="AI Assessment" color="blue" />
                  {/* pack:end */}
                  <NavItem href="/settings" icon={Settings} label="Settings" color="blue" />
                </>
              )}
              {/* pack:end */}
              {/* pack:only context */}
              {persona === "context" && (
                <>
                  {/* One question, three layers of context, then what each layer
                      actually hands the agent. */}
                  <NavItem href="/agent-context" icon={Columns3} label="Compare" color="indigo" />
                  <NavItem href="/agent-context/explorer" icon={ScanSearch} label="Context explorer" color="indigo" />
                </>
              )}
              {/* pack:end */}
              {/* pack:full */}
              {persona === "bunnings" && (
                <>
                  <NavItem href="/bunnings" icon={Columns3} label="Compare" color="bunnings" />
                  <NavItem href="/bunnings/explorer" icon={ScanSearch} label="Context explorer" color="bunnings" />
                </>
              )}
              {persona === "writeback" && (
                <>
                  {/* Enter an action, save it to Snowflake, see who changed what. */}
                  <NavItem href="/writeback" icon={PackageCheck} label="Unhealthy Stock" color="sky" />
                  <NavItem href="/writeback/audit" icon={History} label="Edit history" color="sky" />
                  <NavItem href="/writeback/lists" icon={ShieldCheck} label="Lists & governance" color="sky" />
                </>
              )}
              {/* pack:end */}
              {/* pack:only supply */}
              {persona === "supply" && (
                <>
                  <NavItem href="/replenishment" icon={LayoutDashboard} label="Dashboard" color="emerald" />
                  <SectionLabel>Supply Chain</SectionLabel>
                  <NavItem href="/replenishment/demand" icon={Store} label="Customer Demand" color="emerald" />
                  <NavItem href="/replenishment/dc" icon={Warehouse} label="DC Replenishment" color="emerald" />
                  <NavItem href="/replenishment/difot" icon={Truck} label="Supplier DIFOT" color="emerald" />
                  <NavItem href="/replenishment/reorder" icon={ClipboardList} label="Purchase Orders" color="emerald" />
                  <NavItem href="/replenishment/alerts" icon={AlertTriangle} label="Alerts" color="emerald" />
                  <NavItem href="/replenishment/recovery" icon={Bot} label="Stockout Recovery" color="emerald" />
                  <NavItem href="/replenishment/investigate" icon={Bot} label="DIFOT Investigator" color="emerald" />
                  <SectionLabel>Planning &amp; Demand</SectionLabel>
                  <NavItem href="/replenishment/planning/demand" icon={TrendingUp} label="Demand Forecast" color="emerald" />
                  <NavItem href="/replenishment/planning/difot" icon={Scale} label="DIFOT Breakdown" color="emerald" />
                  <NavItem href="/replenishment/planning/overtrading" icon={BarChart3} label="Overtrading" color="emerald" />
                  <NavItem href="/replenishment/planning/leadtime" icon={Clock} label="Lead Time & 3PL" color="emerald" />
                  <SectionLabel>Operations</SectionLabel>
                  <NavItem href="/replenishment/ops/inbound" icon={PackageCheck} label="Inbound" color="emerald" />
                  <NavItem href="/replenishment/ops/workforce" icon={UserCheck} label="Workforce" color="emerald" />
                  <NavItem href="/replenishment/ops/outbound" icon={ArrowRightFromLine} label="Outbound" color="emerald" />
                  <NavItem href="/replenishment/ops/capacity" icon={BarChart3} label="DC Capacity" color="emerald" />
                </>
              )}
              {/* pack:end */}
              {/* pack:only planning */}
              {persona === "planning" && (
                <>
                  <NavItem href="/planning" icon={LayoutDashboard} label="Dashboard" color="violet" />
                  <SectionLabel>Merchandise Financial Plan</SectionLabel>
                  <NavItem href="/planning/mfp" icon={Layers} label="MFP by Hierarchy" color="violet" />
                  <NavItem href="/planning/scenarios" icon={SlidersHorizontal} label="Scenario Planning" color="violet" />
                  <SectionLabel>Open-to-Buy (WISSI)</SectionLabel>
                  <NavItem href="/planning/otb" icon={Boxes} label="OTB Position" color="violet" />
                  <NavItem href="/planning/commitments" icon={Wallet} label="Supplier Commitments" color="violet" />
                  <SectionLabel>AI Tools</SectionLabel>
                  <NavItem href="/planning/investigate" icon={Bot} label="Plan Investigator" color="violet" />
                  <NavItem href="/planning/insights" icon={Lightbulb} label="Planning Insights" color="violet" />
                  <NavItem href="/planning/history" icon={History} label="Plan History & Audit" color="violet" />
                  {/* The ?persona= tag keeps these three on the planning sidebar.
                      They are shared with the category persona, and a full page
                      reload would otherwise resolve them back to Baby Mart. */}
                  <NavItem href="/assessment?persona=planning" icon={ClipboardCheck} label="AI Assessment" color="violet" />
                  <NavItem href="/agent?persona=planning" icon={Bot} label="Merch Agent" color="violet" />
                  <NavItem href="/settings?persona=planning" icon={Settings} label="Settings" color="violet" />
                </>
              )}
              {/* pack:end */}
              {/* pack:only hop */}
              {persona === "hop" && (
                <>
                  {/* Planning-sequence order: the store plan comes first because
                      like-for-like is a store concept, then the product plan that
                      has to add up to it, then the trading view, then the range. */}
                  <NavItem href="/hop" icon={LayoutDashboard} label="Overview" color="teal" />
                  <SectionLabel>Plan</SectionLabel>
                  <NavItem href="/hop/store-plan" icon={Store} label="Store plan" color="teal" />
                  <NavItem href="/hop/mfp" icon={Layers} label="MFP" color="teal" />
                  <NavItem href="/hop/wssi" icon={CalendarRange} label="WSSI" color="teal" />
                  <NavItem href="/hop/tpr" icon={Filter} label="Range review (TPR)" color="teal" />
                  <NavItem href="/hop/investigate" icon={Bot} label="Planning Investigator" color="teal" />
                  <NavItem href="/hop/sandbox" icon={FlaskConical} label="Sandbox builder" color="teal" />
                  <SectionLabel>Govern</SectionLabel>
                  <NavItem href="/hop/approve" icon={Lock} label="Approve & lock" color="teal" />
                  <NavItem href="/hop/ownership" icon={ShieldCheck} label="Ownership" color="teal" />
                  <NavItem href="/hop/settings" icon={Settings} label="Settings" color="teal" />
                </>
              )}
              {/* pack:end */}
              {/* pack:only nps */}
              {persona === "nps" && (
                <>
                  {/* Detect, locate, drill, explain, predict: the order an NPS
                      analyst works a sentiment break. */}
                  <NavItem href="/sentiment" icon={Activity} label="Pulse" color="rose" />
                  <SectionLabel>Find it</SectionLabel>
                  <NavItem href="/sentiment/map" icon={MapIcon} label="State map" color="rose" />
                  <NavItem href="/sentiment/store" icon={Store} label="Store 360" color="rose" />
                  <SectionLabel>Explain &amp; predict</SectionLabel>
                  <NavItem href="/sentiment/investigate" icon={Bot} label="NPS Investigator" color="rose" />
                  <NavItem href="/sentiment/risk" icon={Radar} label="Risk radar" color="rose" />
                </>
              )}
              {/* pack:end */}
              {/* pack:only campaign */}
              {persona === "campaign" && (
                <>
                  {/* The four stages in order, each a step a campaign moves
                      through: idea, audience, content and channels, measurement. */}
                  <NavItem href="/campaigns" icon={LayoutDashboard} label="Overview" color="amber" />
                  <SectionLabel>1 · Ideation</SectionLabel>
                  <NavItem href="/campaigns/builder" icon={Bot} label="Campaign Builder" color="amber" />
                  <NavItem href="/campaigns/ideas" icon={Lightbulb} label="Ideas" color="amber" />
                  <SectionLabel>2 · Audience</SectionLabel>
                  <NavItem href="/campaigns/audiences" icon={Users} label="Audience builder" color="amber" />
                  <SectionLabel>3 · Content &amp; channels</SectionLabel>
                  <NavItem href="/campaigns/studio" icon={PenTool} label="Studio" color="amber" />
                  <NavItem href="/campaigns/offers" icon={Gift} label="Offers & channels" color="amber" />
                  <SectionLabel>4 · Performance</SectionLabel>
                  <NavItem href="/campaigns/performance" icon={Megaphone} label="Campaigns" color="amber" />
                  <NavItem href="/campaigns/learnings" icon={BookOpen} label="Learnings" color="amber" />
                  <NavItem href="/campaigns/settings" icon={Settings} label="Settings" color="amber" />
                </>
              )}
              {/* pack:end */}
            </nav>
            <div className="p-4 border-t border-slate-200 space-y-2">
              {/* A pack shows which data it is on, and lets the reader switch. */}
              {PACK_PERSONA && <SampleSwitch />}
              {/* Demo mode: the presenter guide docks beside the page and follows
                  the talk track (/demo). Shown on every persona. */}
              <div className="flex items-center gap-2">
                <Presentation className="w-3.5 h-3.5 text-slate-400" />
                <span className="text-[11px] text-slate-600">Demo mode</span>
                <span className="ml-auto"><DemoSwitch on={demo.on} onChange={demo.setOn} /></span>
              </div>
              <Link href={`/demo?persona=${persona}`} className={`block text-[11px] ${demo.on ? "font-medium text-slate-700" : "text-slate-500"} hover:underline`}>
                Demo talk tracks →
              </Link>
              <div className="text-[10px] text-slate-500">Powered by Snowflake</div>
            </div>
          </aside>
          {/* min-w-0: a flex child will not shrink below its content otherwise,
              so the demo guide's rail pushed wide pages under itself. */}
          <main className="flex-1 min-w-0 overflow-y-auto">
            <div className="sticky top-0 z-20 flex items-center gap-3 border-b border-slate-200 bg-white px-4 py-2.5 md:hidden">
              <button type="button" onClick={() => setNavOpen(true)} aria-label="Open navigation"
                className="rounded-md border border-slate-200 p-1.5 text-slate-600 hover:bg-slate-50">
                <Menu className="h-4 w-4" />
              </button>
              <span className="truncate text-sm font-semibold text-slate-900">{PACK_TITLE || `${meta.brand} · ${meta.title}`}</span>
            </div>
            {children}
          </main>
          <DemoGuide persona={persona} />
        </div>
    </QueryClientProvider>
  );
}
