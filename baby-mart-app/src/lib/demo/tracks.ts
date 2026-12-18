// ─── Demo talk tracks: one story per persona ─────────────────────────────────
//
// What /demo shows and what the presenter guide (components/demo/DemoGuide.tsx)
// walks through in demo mode. Each track opens with "Imagine you wake up
// tomorrow and ...", then follows the route a presenter takes that persona
// through the app: what is on screen, what to say, what to click next.
//
// The figures in `proof` are what the seeded data shows (checked on the pages);
// agent answers are live, so a run may word a finding differently. Keep a step's
// route a real page: the guide matches the current path against it.

export type DemoPersona =
  // pack:only category
  | "category"
  // pack:end
  // pack:only supply
  | "supply"
  // pack:end
  // pack:only planning
  | "planning"
  // pack:end
  // pack:only hop
  | "hop"
  // pack:end
  // pack:only campaign
  | "campaign"
  // pack:end
  // pack:only nps
  | "nps"
  // pack:end
  // pack:only context
  | "context"
  // pack:end
  // pack:full
  | "bunnings"
  | "writeback"
  // pack:end
  ;

export type DemoStep = {
  title: string;
  /** Where the step happens. May carry a query (?q= auto-asks an agent). */
  route: string;
  /** What is on screen to point at. */
  show: string;
  /** The line to say. */
  say: string;
  /** What to click to move the story on. */
  click?: string;
  /** Figures worth quoting on this step. */
  proof?: string[];
};

export type DemoTrack = {
  id: DemoPersona;
  role: string;
  minutes: number;
  /** "Imagine you wake up tomorrow and ..." */
  hook: string;
  /** Why it matters before lunch. */
  stakes: string;
  today: string[];
  withIt: string[];
  steps: DemoStep[];
  close: string;
  /** The Snowflake capabilities the track shows. */
  snowflake: string[];
  /** Set-up and clean-up so the story lands the same way every time. */
  prep: string[];
};

const q = (s: string) => encodeURIComponent(s);

export const DEMO_TRACKS: DemoTrack[] = [
  // pack:only category
  {
    id: "category",
    role: "Category Manager",
    minutes: 10,
    hook:
      "Imagine you wake up tomorrow and you run Nappies & Wipes. Your biggest brand, Huggies, is losing share and making less margin than the rest of the category, the demand feed says its Crawler Nappies are spiking, and Kimberly-Clark's account team is in your office at ten.",
    stakes:
      "Walk in with the wrong story and you either concede margin on a spike that never sold, or blame a supplier for misses that were your own orders, while the real decline goes unfixed.",
    today: [
      "Pull POS, the demand feed and the DIFOT scorecard into three spreadsheets that don't agree",
      "Ask an analyst \"why\" and wait two days for a deck",
      "Build the negotiation ask from last year's template and gut feel",
    ],
    withIt: [
      "One set of numbers from the tills, from the dashboard down to the brand",
      "An investigator that tests every cause and shows its working, with each figure checked against the data",
      "A supplier meeting prepared from the same evidence: the arguments, the sized asks, what to give and where to walk away",
      "Written your way: the AI follows your Head of Department's negotiation SOP, and the asks are sized by their rules",
    ],
    steps: [
      {
        title: "Start where the day starts",
        route: "/dashboard",
        show: "Category Performance Dashboard: the last 28 days against the same days last year, and the Brand Performance Matrix (growth across, margin up, bubble size is revenue).",
        say: "Every number here comes straight from the tills, refreshed by dynamic tables, and every page below reads the same figures. I run Nappies & Wipes, so let's go to my category.",
        click: "Open Nappies & Wipes from the sidebar.",
      },
      {
        title: "My category: one brand stands out",
        route: "/category/nappies-wipes",
        show: "The Nappies & Wipes matrix against the category's own lines: Huggies is alone in the bottom-left, growing slower and earning less margin than the category. The ranking shows it is also the biggest brand, and losing share.",
        say: "The category is roughly flat. Huggies, my number one brand, is down 4.5% and makes 1.3 points less margin than the category. When the biggest brand underperforms on both, the whole category feels it.",
        click: "Click Huggies.",
        proof: ["Huggies -4.5% vs the category -0.9%", "Margin 37.4% vs 38.7% for the category", "#1 brand, 36.0% share, down 1.4 pts"],
      },
      {
        title: "The brand page",
        route: "/brand/Huggies",
        show: "The Huggies KPIs, the peer comparison and the class table, and an amber banner: \"Reported demand disagrees with POS\" for Crawler Nappies.",
        say: "Two things to explain before Kimberly-Clark walk in: why is Huggies down, and why does the demand feed say Crawler Nappies are spiking when the tills don't? Let's take the decline first.",
        click: "Click Investigate decline.",
        proof: ["Revenue AUD 81.4K in 28 days, -4.5% vs last year", "Crawler Nappies reported demand +15.0% vs POS, FY2026 weeks 1-19"],
      },
      {
        title: "Investigate the decline",
        route: `/agent?mode=investigate&q=${q("Why is Huggies down on last year?")}`,
        show: "The Brand Investigator's progress trail (each cause tested as a tool call) and the root-cause card: the causal chain, What was tested with a verdict for each cause, and the actions.",
        say: "It rules out the easy answers first. The market grew, price barely moved, supply and competitor prices didn't drive it. It's volume, and one group explains it: guest shoppers without a loyalty card are buying less Huggies, while loyalty members actually grew. And it flags something separate: four manual overrides inflating the Crawler Nappies demand feed.",
        click: "Go back to Huggies and click Investigate the spike (or press Next).",
        proof: ["Market (other Nappies & Wipes brands) +1.2% while Huggies fell 4.5%", "Guest shoppers -18.2% (about AUD -5.8K); loyalty segments +3.7%", "Volume is 82.6% of the change; price, supply and competitor price ruled out"],
      },
      {
        title: "Investigate the spike: it isn't in sales",
        route: `/agent?mode=investigate&q=${q("What drove the Huggies Crawler Nappies spike?")}`,
        show: "The root-cause card at High confidence with a \"figures verified\" badge: reported demand against POS, the four overrides, and DIFOT falling in the same weeks.",
        say: "The spike isn't real. Four planner overrides entered on 2 April for a Kimberly-Clark TV campaign, due for review on 30 April, are still inflating the feed. The tills barely moved. The orders followed the inflated number, and that's when DIFOT collapsed, so some of the misses we'd want to blame on Kimberly-Clark are ours.",
        click: "Scroll to What we tested, then open Huggies and click Prepare supplier meeting.",
        proof: ["Reported demand +73.9% vs POS +3.7%, weeks 15-18", "Overrides DOV-26-0415 to 0418 (x1.35 to x2.20), Sam Patel, review 30 Apr, still active", "Crawler DIFOT down to 54% in week 18"],
      },
      {
        title: "Prepare the supplier meeting",
        route: "/meeting/Huggies",
        show: "The Supplier Meeting, one page in three steps: the Facts and the battlecard's arguments (every figure checked against the evidence), the Plan (a brief sized at the stance you pick), and Approve, with past meetings. The Meeting pack prints it.",
        say: "Now the meeting writes itself from what we found. The margin gap and the promo co-funding are the asks, and co-funded promotions are how we win the guest shoppers back. And it's honest: three quarters of the DIFOT misses were our own override-sized orders, so the brief offers to waive them instead of claiming them. None of this is the model's taste. The arguments and the brief are written to your Head of Department's negotiation SOP, and every ask is sized by their negotiation rules: how much the target keeps at each stance, where to walk away, how much co-funding to open with. Both live in Settings, versioned, with who changed what. Change the SOP and the next battlecard follows it.",
        click: "Point at \"Arguments written to your Head of Department's SOP\" and the rules line under the stance picker. Pick Balanced and build the brief; approve it in step 3. Open Settings from either link to show the SOP and the Negotiation rules tab. Open the Meeting pack to print it.",
        proof: ["FY2026 to date: margin 37.6% vs 38.8% for the category", "Supplier co-funds 50% of promotional discount (AUD 28,480 given so far this year)", "DIFOT since 6 April: 75.2% of misses are our ordering, offered back as a give", "Balanced: target keeps 60% of each opening ask, walk away below 25% (Settings > Negotiation rules)", "Written to the Supplier negotiation prep SOP (Settings > SOP & Templates)"],
      },
    ],
    close:
      "You walk into ten o'clock knowing why Huggies is down (guest shoppers, not price or supply), that the spike isn't in sales, that most of the DIFOT miss was ours, and with asks you can defend line by line. That took ten minutes, not two days.",
    snowflake: [
      "Cortex Agents (Brand Investigator, Negotiation Brief) with procedure tools",
      "Cortex AI writing the battlecard to your SOP, with every figure checked against the evidence",
      "House rules in Snowflake tables: a versioned SOP and negotiation rules with an audit trail",
      "Dynamic tables over POS",
      "Answer verification against tool output",
      "Snowflake App Runtime",
    ],
    prep: [
      "Category Agent: start with New so the thread is empty.",
      "Supplier Meeting: each brief build supersedes the brand's earlier drafts. Approve only if you want the approved state shown next time.",
      "If you edit the SOP or a negotiation rule live, change it back afterwards (the history keeps both edits). An edited SOP rewrites the battlecard the next time the meeting page opens.",
    ],
  },
  // pack:end
  // pack:only supply
  {
    id: "supply",
    role: "Supply Chain Planner",
    minutes: 9,
    hook:
      "Imagine you wake up tomorrow and 12 of your 17 NSW stores have no Rascal + Friends Crawler Nappies, the DC has none to send, and the supplier's scorecard says it's not their fault.",
    stakes:
      "Every week out costs sales and sends customers to Woolworths, and chasing the wrong supplier wastes the week.",
    today: [
      "An exception email, a phone call to the supplier, and a guess at how much to transfer",
      "Planner overrides in the demand feed that nobody reviews",
      "DIFOT penalties argued from the supplier's scorecard, not ours",
    ],
    withIt: [
      "Alerts that turn straight into a recovery plan",
      "A recovery plan with costed options, approved in one click",
      "A DIFOT investigator that tells you whether a miss was the supplier's or ours",
    ],
    steps: [
      {
        title: "The morning picture",
        route: "/replenishment",
        show: "Replenishment dashboard: weeks of cover by brand. Uppababy, Huggies, Rascal + Friends and Bonds Baby are critical; Bugaboo is overstocked.",
        say: "POs, DC stock, the forecast and POS live in one place, so this is one view of the whole network. Four brands are critically low on cover, and Bugaboo is sitting on far too much.",
        click: "Open Alerts.",
        proof: ["Rascal + Friends 3 weeks of cover, below the 4-week minimum", "Bugaboo 18.3 weeks: overstock"],
      },
      {
        title: "One alert, two problems",
        route: "/replenishment/alerts",
        show: "The critical Rascal + Friends card: Rascal & Co has short-shipped NSW Crawler Nappies since May and NSW stores are running out.",
        say: "The supplier is short-shipping and the DC has nothing to send. Every day we wait is another day of empty shelves in NSW.",
        click: "Click Build a recovery plan on the Rascal + Friends card.",
      },
      {
        title: "Build the recovery",
        route: `/replenishment/recovery?q=${q("Rascal + Friends Crawler Nappies are out of stock in NSW. Get them back on shelf.")}`,
        show: "The Stockout Recovery agent's options: A transfer, B PO, C both, each costed, with the recommended option marked.",
        say: "It reads real demand from the tills and actual DC stock, then costs each way back to cover. Transfer alone isn't enough while supplier fill is under 90%, so it recommends both: move stock from VIC now and raise a PO to sustain it.",
        click: "Approve the recommended option. NSW moves from SHORT to LOW.",
        proof: ["12 of 17 NSW stores out, about 0.6 weeks of cover", "About AUD 467 a week of lost sales", "Option C: 79 units from VIC plus a 240-unit PO"],
      },
      {
        title: "Them or us?",
        route: `/replenishment/investigate?q=${q("Which suppliers are below the DIFOT target, and is it them or us?")}`,
        show: "The DIFOT Investigator: each supplier below the 96% target, with the miss attributed to SUPPLIER or BABY_MART and the evidence for each.",
        say: "Rascal & Co's misses are theirs: that's a credit claim. Kimberly-Clark's Huggies Crawler misses are ours: we ordered against an inflated demand feed. We'd have penalised the wrong supplier.",
        click: "Follow the Build a recovery plan hand-off on any supplier action, or move on.",
      },
      {
        title: "Find the source",
        route: "/replenishment/demand",
        show: "Customer Demand. Open Huggies, then a Crawler Nappies SKU: the override banner names the planner, the dates and the review date.",
        say: "Here's where the inflated orders came from: a manual uplift for a supplier TV campaign, past its review date and still live. Fix the override and the next PO is sized on what the tills sell.",
        click: "Point at the override banner. Check the DIFOT impact re-runs the investigator on that line, if there's time.",
      },
    ],
    close:
      "Before the first coffee is cold, stock is moving back into NSW, and you know which supplier to chase and which mistake was yours to fix.",
    snowflake: [
      "Cortex Agents with procedure tools that write DRAFT plans",
      "Human approval writing back to Snowflake tables",
      "One copy of POs, DC stock, the forecast and POS",
    ],
    prep: [
      "Stockout Recovery: press Reset demo before you present, so NSW is short again.",
      "Reset again after the demo.",
    ],
  },
  // pack:end
  // pack:only planning
  {
    id: "planning",
    role: "Merchandise Planner",
    minutes: 9,
    hook:
      "Imagine you wake up tomorrow and the trading meeting wants to know why Prams & Strollers is 14% behind budget, and what you'll do about it before the H2 buys are locked.",
    stakes:
      "If the budget is wrong, chasing it means overbuying stock that won't sell. If trading is wrong, the fix is in range and price. You need to know which before you commit open-to-buy.",
    today: [
      "Export the MFP, pivot it by class and month, and still not know if it's demand or the budget",
      "Model a range cut in a spreadsheet copy that drifts from the plan",
      "Argue the scenario in the meeting with no audit trail",
    ],
    withIt: [
      "Exceptions that come with an \"Investigate why\"",
      "An investigator that tests class, month, price vs volume and buying before it names a cause",
      "Scenario options with guardrails, written to a sandbox, approved as a versioned forecast",
    ],
    steps: [
      {
        title: "The exceptions",
        route: "/planning",
        show: "The planning dashboard: departments against budget. Prams & Strollers is the worst sales exception; Nappies & Wipes and Feeding trade ahead. Amounts are in AUD.",
        say: "The hardgoods carry the shortfall and the consumables trade ahead: prams are the first purchase a nervous shopper delays. The question is whether Prams is underperforming, or the budget was wrong.",
        click: "Click Investigate why on PRAMS & STROLLERS.",
        proof: ["Prams & Strollers -14.2% to budget"],
      },
      {
        title: "Budget, not trading",
        route: `/planning/investigate?node=${q("PRAMS & STROLLERS")}`,
        show: "The Plan Investigator's root-cause card: the gap is uniform across classes and months, volume-led, and the weeks already traded are on forecast.",
        say: "Every class and every month is about 14% short, and what we've already traded is on forecast. That pattern means the budget was set above demand. It ruled out a bad class, seasonality, Bugaboo's late POs and margin.",
        click: "Click Run in Scenario Builder on an action.",
        proof: ["Gap about -A$2.60M (-14.2%) in H1", "Traded weeks about +1.2% to forecast, -13.2% to budget"],
      },
      {
        title: "Options, with guardrails",
        route: `/planning/scenarios?builder=${q("PRAMS & STROLLERS is behind budget and overbought. What can we do in H2?")}`,
        show: "The Scenario Builder card: range-cut options with sales, GP, stock and GP-rate deltas, guardrails marked PASS, CAUTION or BLOCK, and one recommended.",
        say: "It doesn't just say \"cut the range\". It runs the solvers and shows what each option does to sales, margin and stock, then writes them as drafts in a sandbox. The approved forecast is never touched.",
        click: "Open the Sandbox tab: the approved Travel System range cut is v1 in the history.",
      },
      {
        title: "The near-miss",
        route: `/planning/scenarios?builder=${q("Find A$15K of GP in H2 for SINGLE STROLLER and give me options")}`,
        show: "The goal-seek options: the price route can't reach the target within the price elasticity, so the builder blocks it; adding options gets there but adds stock.",
        say: "It tells you when the maths doesn't work. That's the trade-off the meeting needs to see: margin through price is capped, and margin through range costs stock.",
      },
      {
        title: "Where the money is tied up",
        route: "/planning/otb",
        show: "OTB Position: overbought overall, and the class table with Travel System's cover against its target and its negative open-to-buy.",
        say: "This is why the range cut matters: Travel System is already overbought, so every unit we don't buy frees open-to-buy for the classes trading ahead.",
        proof: ["Open-to-buy -A$2.73M overall", "Travel System 14.4 weeks cover vs a 6.1-week target, OTB -A$1.73M"],
      },
    ],
    close:
      "You go into the trading meeting saying the budget was wrong, not the business, with a costed range cut, a guarded margin option and an audit trail, without one exported spreadsheet.",
    snowflake: [
      "Cortex Agents over the merchandise plan",
      "Stored-procedure solvers (goal seek, range rationalisation)",
      "Versioned scenarios with an audit trail",
      "Cortex Analyst (Merch Agent)",
    ],
    prep: [
      "Each Scenario Builder run writes DRAFT scenarios. Discard them with the trash icon on each row after the demo.",
      "The approved Travel System v1 and the Single Stroller goal-seek drafts are seeded. Don't approve the goal-seek during rehearsal.",
    ],
  },
  // pack:end
  // pack:only hop
  {
    id: "hop",
    role: "Head of Planning",
    minutes: 9,
    hook:
      "Imagine you wake up tomorrow and the plan the board signed in May (AUD 90.32M at +4.3% like-for-like) is already AUD 2.18M short on the latest estimate, the business is trading 2.4% behind last year, and someone has edited a store's December like-for-like through a spreadsheet import.",
    stakes:
      "You own the number. If the store plan and the product plan don't add up, or the locked plan is changing without sign-off, it's your credibility at the next board.",
    today: [
      "A store plan workbook, an MFP workbook and a WSSI, reconciled by hand",
      "No record of who changed a locked number, or why",
      "\"Which states are weak?\" answered with a pivot table, not a cause",
    ],
    withIt: [
      "Store plan, MFP and WSSI on one governed model that ties to the cent",
      "Every edit after lock owned, reasoned and flagged",
      "An investigator and a sandbox builder that turn a weak plan into costed options",
    ],
    steps: [
      {
        title: "The locked plan",
        route: "/hop",
        show: "Overview: the H1 store plan against the baseline approved on 27 May, like-for-like, new stores, trading to date, the latest estimate, and an AI read of the screen with every number checked.",
        say: "This is the plan of record, locked at the board and versioned. Trading is behind, the latest estimate is short of budget, and the AI read tells you where the risk sits: Buying's committed range doesn't deliver the growth.",
        proof: ["Latest estimate AUD 88.14M vs the AUD 90.32M budget (-2.4%)", "Trading to date -2.4% vs last year", "Live plan +AUD 274K since approval"],
      },
      {
        title: "Where the plan is weak",
        route: "/hop/store-plan",
        show: "The store plan by state, region and format, with each store's like-for-like and any recorded reason.",
        say: "Sixty stores, each with its own like-for-like. The question every Head of Planning gets is \"which states are soft, and is that real?\"",
        click: "Open the Planning Investigator from the page link.",
      },
      {
        title: "Mix, not performance",
        route: `/hop/investigate?q=${q("Why does QLD plan weaker like-for-like than the rest of the business?")}`,
        show: "The Planning Investigator separates store mix from rate: QLD is weakest mostly because of which stores it has.",
        say: "QLD isn't underperforming store for store. It has more of the regional standard stores that plan lower everywhere. And VIC isn't weak at all: two stores with a recorded refurbishment and a cannibalisation are dragging its average.",
        click: "Click Build it in a sandbox on the action.",
        proof: ["QLD plans about 3.85% like-for-like, and most of the gap is store mix"],
      },
      {
        title: "Try it safely",
        route: `/hop/sandbox?q=${q("What if the QLD Metro Standard stores planned at their peer rate?")}`,
        show: "The Sandbox builder's options, with guardrails: above the best store, overriding a recorded reason, or moving the plan off the approved total.",
        say: "Each option is costed against the approved plan. It warns before you plan a store above the best performer, or overwrite a reason someone recorded. Open one and it becomes a real sandbox; the live plan doesn't change.",
        click: "Open as sandbox. It opens the store plan with the sandbox loaded.",
      },
      {
        title: "Governance",
        route: "/hop/approve",
        show: "Approve & lock: the approved baseline, the live plan, every edit since approval with its owner and reason, and the one failing the rules.",
        say: "Eight edits since the plan was locked, each with an owner and a reason. One failed the rules: S009's December like-for-like went from 7.9% to 8.9% through a spreadsheet import, with no escalation, and the system caught it. That's the control the board actually cares about.",
        proof: ["8 edits since approval, 1 failing the rules", "S009 Dec LFL 7.90% to 8.90%, spreadsheet-import, post-lock without escalation"],
      },
    ],
    close:
      "You can tell the board where the plan is soft and why, show a costed fix in a sandbox, and prove every change to the locked plan has an owner, in one place instead of three workbooks.",
    snowflake: [
      "Governed planning model in Snowflake (views tie store plan, MFP and WSSI)",
      "Transactional writes with an audit trail",
      "Cortex Agents (Planning Investigator, Sandbox builder)",
      "AI insights with guardrails on every figure",
    ],
    prep: [
      "Sandbox builder: proposals are kept, and opened sandboxes create PLAN_SCENARIO rows. Delete your test sandboxes afterwards.",
      "Leave other users' sandboxes alone.",
    ],
  },
  // pack:end
  // pack:only campaign
  {
    id: "campaign",
    role: "Campaign Manager",
    minutes: 9,
    hook:
      "Imagine you wake up tomorrow and your best-performing loyalty campaign is quietly making customers angry, because it's sending them to stores with empty shelves.",
    stakes:
      "The campaign dashboard says it's working. The voice of the customer says it's backfiring. You need to know which before you spend the rest of the budget.",
    today: [
      "Campaign results in one tool, stock in another, complaints in a third",
      "Audiences built by gut feel, offers sent to people who'd have bought anyway",
      "Post-campaign reports with no causal read",
    ],
    withIt: [
      "Measured lift against a holdout, with an investigator that reads stock and customer voice",
      "A campaign builder that sizes the audience, checks stock and guardrails, and estimates lift before you spend",
      "Learnings that feed the next brief",
    ],
    steps: [
      {
        title: "The portfolio",
        route: "/campaigns",
        show: "Overview: lift against a randomised holdout, and Needs attention. Crawler Nappies Surge – Loyalty Push (camp-001) has four alerts, one of them a stock conflict.",
        say: "Every campaign is measured against a holdout, so last-touch can't claim sales that would have happened anyway. camp-001 is live, but it shows no lift, the replies are negative, and thousands of its members shop at stores that are short of the product it promotes.",
        click: "Click Open on the stock alert, then Investigate.",
        proof: ["3,374 treated members shop at a store short of Rascal + Friends", "No lift over the holdout after 10 days (-0.40 pts)", "83% of 329 replies negative"],
      },
      {
        title: "Why it's backfiring",
        route: "/campaigns/performance/camp-001?investigate=1",
        show: "The Campaign Investigator: lift by stock position, out-of-stock replies, and the root cause.",
        say: "Members at short stores did worse than the holdout, and the replies are about empty shelves. The campaign isn't failing on its own; it's sending members to empty shelves, and amplifying the stockout.",
        click: "Point at the stock alert's fix: Suppress short-store members takes them out of the audience until their store has stock.",
        proof: ["About 263 out-of-stock replies from short stores"],
      },
      {
        title: "Build the next one properly",
        route: `/campaigns/builder?q=${q("We are carrying too much Bugaboo stock. Who should we tell, and is it worth an offer?")}`,
        show: "The Campaign Builder card: audience sized from real customers, persuadables vs sure things, guardrails (stock, consent, contact pressure), an estimated incremental lift and a recommended offer.",
        say: "Bugaboo is overstocked and down on last year, so this is a clearance problem. The builder sizes who's persuadable, checks we actually have the stock, and tells us whether an offer pays for itself before we send anything.",
        click: "Save it as a draft brief.",
      },
      {
        title: "Ideas from the data",
        route: "/campaigns/ideas",
        show: "The ideas board: campaign ideas generated from customer signals, each re-sized and guardrail-checked in code.",
        say: "The ideas aren't free text from a model. Every number on a card is re-computed by the app before you see it.",
      },
      {
        title: "Close the loop",
        route: "/campaigns/learnings",
        show: "Learnings: templated from treated-vs-holdout numbers, not written by a model. Empty until a measured campaign's learnings are published from Performance.",
        say: "When a campaign is measured, you publish what it taught you, and the next ideas and audiences read it. Nothing here is a model's opinion; it's the holdout result.",
      },
    ],
    close:
      "Before you spend another dollar, you know camp-001 is amplifying a stockout, the short-store members can come out of it, and the next campaign is sized, checked and costed.",
    snowflake: [
      "Cortex Agents (Campaign Builder, Campaign Investigator)",
      "AI_SENTIMENT and AI_CLASSIFY on customer voice",
      "Cortex Search over verbatims",
      "Semantic views",
      "Tools built from the same TypeScript as the app",
    ],
    prep: [
      "camp-001's stock conflict needs NSW Rascal + Friends to be short. If it has cleared, press Reset demo on /replenishment/recovery.",
      "Suppressing the short-store members changes camp-001's audience. Show the button; only click it if you will reset afterwards.",
      "Saving a builder draft writes a BRIEF campaign and a DRAFT audience. Delete them after the demo.",
    ],
  },
  // pack:end
  // pack:only nps
  {
    id: "nps",
    role: "NPS Analyst",
    minutes: 8,
    hook:
      "Imagine you wake up tomorrow and NSW's NPS has fallen 25 points in three weeks, from +15.6 to -9.6, and the CEO wants to know why by lunch.",
    stakes:
      "Guess wrong and you'll retrain store staff for a problem that is actually an empty shelf and a campaign shouting about it.",
    today: [
      "Survey exports, a word cloud and a guess",
      "No link from a complaint to stock, campaigns or deliveries",
      "Find out about the next break when it has already happened",
    ],
    withIt: [
      "Every verbatim read by AI for sentiment and theme",
      "An investigator that splits the fall exactly and tests stock, campaigns, delivery, price and app",
      "A risk radar that predicts the next store to break",
    ],
    steps: [
      {
        title: "The pulse",
        route: "/sentiment",
        show: "Pulse: national NPS for the focus week, out-of-stock complaints against their baseline, the AI sentiment index, and the sentiment-break banner for NSW.",
        say: "Every survey comment, review, care email, social post and campaign reply is read by AI for sentiment and theme. NPS is always rebuilt from promoter and detractor counts, never averaged. And it has already spotted the break: NSW, with out-of-stock complaints up more than twenty-fold.",
        click: "Click Open the state map.",
        proof: ["NSW NPS -12.2 in the week of 27 Apr, -18.6 pts on the four weeks before", "Out-of-stock complaints 24.2x their weekly baseline"],
      },
      {
        title: "Find it",
        route: "/sentiment/map",
        show: "The state map for the week of 27 April: NSW is lowest and falling, and its top theme is out of stock. States with fewer than 20 surveys are greyed out.",
        say: "It's not national, it's NSW, and NSW customers are telling us the shelves are empty.",
        click: "Click NSW, then Investigate NSW.",
        proof: ["NSW NPS -12.2 in the week of 27 Apr, -18.6 vs the four weeks before", "342 out-of-stock mentions"],
      },
      {
        title: "Explain it",
        route: `/sentiment/investigate?q=${q("Why did NSW NPS fall in late April?")}`,
        show: "The NPS Investigator: the exact split of the fall by category, the stock test, the campaign test, supplier DIFOT, and the root cause at High confidence.",
        say: "Nappies & Wipes is almost 80% of the fall. Rascal + Friends is short in 12 of 15 stores, and it's DC-wide, not one store. And camp-001 has been pointing loyalty members straight at those stores.",
        click: "Scroll to the actions: the stock fix and pausing camp-001 for the short stores.",
        proof: ["NSW NPS 15.6 to -9.6 (-25.2 pts)", "Nappies & Wipes 77.8% of the fall", "Rascal + Friends short in 12 of 15 stores", "263 of 267 out-of-stock replies from short stores"],
      },
      {
        title: "One store, 360",
        route: "/sentiment/store",
        show: "Store 360: pick an NSW store to see its NPS, themes, supply status and verbatims side by side.",
        say: "Every store gets the same view: is it this store, or something its whole state shares?",
      },
      {
        title: "Predict the next one",
        route: "/sentiment/risk",
        show: "Risk radar: a Snowflake ML classification model scores every store for the six weeks after the voice clock. It shows the stores at HIGH or CRITICAL risk, the share of each state's stores at risk by week, the drivers, and the holdout AUC.",
        say: "Most of the flagged stores are short of a brand, so a recovery plan can stop the break before it happens. SA lights up next: Uppababy is short there, and customers haven't complained yet.",
        click: "Re-score with live supply: the scores follow today's stock position.",
        proof: ["16 stores at HIGH or CRITICAL, 14 of them short of a brand", "SA 50% of stores at risk in the week of 25 May", "Holdout AUC 0.79"],
      },
    ],
    close:
      "By lunch the CEO hears it's a supply problem made louder by a campaign, not a service problem, with the fix to ask for and the next stores at risk named.",
    snowflake: [
      "AI_SENTIMENT and AI_CLASSIFY",
      "Cortex Search over customer voice",
      "Cortex Agent with exact decomposition tools",
      "Snowflake ML classification",
      "Semantic view",
    ],
    prep: [
      "The NSW story needs Rascal + Friends to be short. If it has cleared, press Reset demo on /replenishment/recovery.",
      "Second story if there's time: \"What has driven the national NPS decline since February?\" (Gold & Platinum members, on price).",
    ],
  },
  // pack:end
  // pack:only context
  {
    id: "context",
    role: "Category Manager Agent",
    minutes: 8,
    hook:
      "Imagine you wake up tomorrow and the category team's new agent, over a clean semantic view, says every brand is shrinking and gets Huggies' delivery count wrong by 3,600 orders.",
    stakes:
      "An agent that reads the tables but not the business rules gives answers that look right and aren't. The fix isn't a better model: it's the context the agent is given.",
    today: [
      "Business rules live in people's heads and slide decks, not where an agent can read them",
      "Every new agent re-learns that FY2026 is a part year, or that the DIFOT table's class rows double count",
      "Nobody can see what an agent was given when it got an answer wrong",
    ],
    withIt: [
      "The same question asked three ways side by side, each checked against the answer worked out from the base tables",
      "A Business Ontology that carries the definitions, formulas and policies",
      "Cortex Sense, which adds each table's grain and caveats, the ontology, and past queries",
    ],
    steps: [
      {
        title: "Three layers, one question",
        route: "/agent-context",
        show: "The compare page: the same agent three times over the same plain semantic view. Only the context changes: nothing, the Business Ontology, the ontology plus Cortex Sense.",
        say: "Same model, same tables, same joins. The only variable is what the agent knows about the business.",
        click: "Ask the preset \"Which brands are growing fastest this year?\"",
      },
      {
        title: "The part-year trap",
        route: `/agent-context?q=${encodeURIComponent("Which brands are growing fastest this year?")}`,
        show: "The semantic-view column compares FY2026, which ends 7 May, with all of FY2025, so every brand looks down. The ontology's Like-for-like Period policy compares the same weeks of both years.",
        say: "Without the rule, the agent tells you the whole category is collapsing. With it, Nuna is growing.",
        click: "Ask \"What is the Huggies DIFOT this year, and how many orders was that?\"",
        proof: ["Semantic view alone: no brand grew, Nuna -11.0%", "With the ontology: Nuna +2.9% like-for-like, 5 of 25 brands grew"],
      },
      {
        title: "The double count only Cortex Sense knows",
        route: `/agent-context?q=${encodeURIComponent("What is the Huggies DIFOT this year, and how many orders was that?")}`,
        show: "The ontology weights DIFOT by orders but still adds the class rows to the brand totals. Cortex Sense's page for the DIFOT table says its rows hold brand totals and class detail side by side, so the third agent counts the brand rows only.",
        say: "The ontology knows what DIFOT means. Cortex Sense knows how this table is built. You need both.",
        click: "Ask \"Which suppliers are a red flag on delivery?\"",
        proof: ["Semantic view: 92.8% on 8,822 orders", "+ ontology: 93.1% on 8,822 orders", "+ Cortex Sense: 93.7% on 5,222 orders, the reference"],
      },
      {
        title: "When the tables are enough",
        route: `/agent-context?q=${encodeURIComponent("Which suppliers are a red flag on delivery?")}`,
        show: "All three name the same seven suppliers below 90%. The context only adds why it matters: the DIFOT Target policy (96%, below 90% is a red flag).",
        say: "Context isn't magic: where the tables already carry the answer, all three agree. It matters where the business rule isn't in the data.",
        click: "Open the Context explorer.",
        proof: ["7 suppliers below 90% DIFOT in FY2026, Infasecure lowest at 82.3%"],
      },
      {
        title: "See what the agent was given",
        route: "/agent-context/explorer",
        show: "The Context explorer: the plain semantic view, the ontology's 29 nodes with their formulas and policies, and the documents Cortex Sense returns for each question.",
        say: "When an answer is wrong you can see why: here is exactly what each agent had to work with.",
        proof: ["29 ontology nodes: 6 entities, 5 dimensions, 14 metrics, 3 policies, 1 term"],
      },
    ],
    close:
      "You leave with the case for governing context, not just data: the same agent goes from confidently wrong to right when it is given the business's rules and the tables' caveats.",
    snowflake: [
      "Cortex Agents",
      "Semantic views and Cortex Analyst",
      "Business Ontology",
      "Cortex Sense",
    ],
    prep: [
      "Each preset takes one to three minutes: the three agents run side by side.",
      "Agent wording varies run to run; each column is checked on its figures against the reference.",
      "On a new install, Cortex Sense builds in the background after setup. Until it's ready the third column answers without its documents; the explorer's Cortex Sense tab shows when they arrive.",
    ],
  },
  // pack:end
  // pack:full
  // Bunnings Warehouse: the same compare page for a data team (lib/context-demos.ts,
  // sql/60-63). Snowhouse only. The audience knows the data better than the
  // business, so every step says what the business word means.
  {
    id: "bunnings",
    role: "Bunnings Data Team",
    minutes: 8,
    hook:
      "Imagine you wake up tomorrow and the new store agent your team built, over a clean semantic view, tells the State Manager that Geelong is the best store in the country, and tells the supply team there are 1,504 Ryobi drill kits on the shelves when there are 752.",
    stakes:
      "Both answers come from correct SQL over correct tables. One misses a business definition nobody wrote down; the other misses a quirk of how a table is built. Neither is a model problem. Both are context problems, and those are the data team's to fix.",
    today: [
      "Business definitions (what 'best store' means) live in people's heads and slide decks, not where an agent can read them",
      "Table quirks (subtotal rows, snapshots) live in a wiki page or one engineer's memory",
      "When an agent gets it wrong, nobody can see what it was given",
    ],
    withIt: [
      "The same question asked three ways side by side, each checked against the answer worked out from the base tables",
      "A Business Ontology: the business's words, their formulas and its rules, written once and governed",
      "Cortex Sense: what each table really holds, its grain and caveats, read from the tables and views your team already documents",
    ],
    steps: [
      {
        title: "Three layers, one question",
        route: "/bunnings",
        show: "The compare page: the same agent three times over the same plain semantic view of Bunnings' sales and stock tables. Only the context changes: nothing, the Business Ontology, the ontology plus Cortex Sense. The presets run left to right the same way: the first needs one layer, the second two, the third all three.",
        say: "Same model, same tables, same joins. The only variable is what the agent knows: about the business, and about the tables.",
        click: "Ask the preset \"What share of FY2026 sales came from trade customers?\"",
      },
      {
        title: "When the tables are enough",
        route: `/bunnings?q=${q("What share of FY2026 sales came from trade customers?")}`,
        show: "All three get 36.0%. Trade customers are builders and tradies buying on a PowerPass account; the share is a plain ratio of their sales to all sales, so the semantic view already carries the answer.",
        say: "Start with the easy one. Where the data already carries the answer, the semantic view is enough and all three agree. Context matters exactly where a definition or a caveat isn't in the data.",
        click: "Ask \"Which stores performed best in FY2026?\"",
        proof: ["Trade (PowerPass) customers: 36.0% of FY2026 sales, AUD 12.99M of AUD 36.05M"],
      },
      {
        title: "A business definition the data can't tell you",
        route: `/bunnings?q=${q("Which stores performed best in FY2026?")}`,
        show: "The semantic-view column ranks stores by total sales, so the biggest warehouse wins: Geelong. Bunnings ranks stores on sales per square metre of trading floor, because a bigger store always sells more. The ontology's Store Performance rule carries that, so the second and third columns find Hawthorn, a small city store, at AUD 223 per square metre.",
        say: "FY2026 is Bunnings' financial year, July 2025 to June 2026. Nothing in the tables says 'best' means per square metre. That's a business definition, and it's what the ontology is for: two layers get it right.",
        click: "Ask \"How many Ryobi 18V ONE+ drill kits do we have in stock right now?\"",
        proof: ["Semantic view alone: Geelong, AUD 1.31M of sales (the biggest store)", "With the ontology: Hawthorn, AUD 223 per m² (Geelong is 17th on that measure)"],
      },
      {
        title: "A table quirk only Cortex Sense knows",
        route: `/bunnings?q=${q("How many Ryobi 18V ONE+ drill kits do we have in stock right now?")}`,
        show: "The ontology says stock is a snapshot, so the agent uses the latest Sunday count, but it still adds up every row. The stock table has a row per store and a subtotal row per state, so that counts every drill kit twice. Cortex Sense's page for the table describes its grain, so the third agent keeps the store rows only.",
        say: "The ontology knows what 'in stock' means. Cortex Sense knows how this table is built. It takes all three layers. Your team writes both down already: in a semantic view, table comments, past queries. Cortex Sense puts them in front of the agent.",
        click: "Open the Context explorer.",
        proof: ["Semantic view: 1,504", "+ ontology: 1,504 (latest count, still double counted)", "+ Cortex Sense: 752, the reference"],
      },
      {
        title: "See what the agent was given",
        route: "/bunnings/explorer",
        show: "The Context explorer: the plain semantic view (no definitions, no join from stock to stores), the ontology's 23 nodes with their formulas and rules, and the documents Cortex Sense returns for each question.",
        say: "When an answer is wrong you can see why: here is exactly what each agent had to work with, and which layer would have fixed it.",
        proof: ["23 ontology nodes: 3 entities, 5 dimensions, 9 metrics, 4 policies, 2 terms"],
      },
    ],
    close:
      "You leave with a job for the data team: govern the context, not just the data. The same agent goes from confidently wrong to right when it is given the business's definitions and the tables' caveats, and both are things a data team already knows.",
    snowflake: [
      "Cortex Agents",
      "Semantic views and Cortex Analyst",
      "Business Ontology",
      "Cortex Sense",
    ],
    prep: [
      "Synthetic data under real Bunnings branding: no figure describes the real Bunnings. Say so up front.",
      "Each preset takes one to three minutes: the three agents run side by side.",
      "Agent wording varies run to run; each column is checked on its figures against the reference.",
      "Snowhouse only (TEMP.JARCHEN_BUNNINGS). The Cortex Sense context builds in the background; until it's ready the third column answers without its documents, and the explorer's Cortex Sense tab shows when they arrive.",
    ],
  },
  // Unhealthy stock management: category and supply chain review stock near or
  // past expiry and write status and commentary back to Snowflake (sql/70-71).
  // Snowhouse only.
  {
    id: "writeback",
    role: "Unhealthy Stock Review",
    minutes: 8,
    hook:
      "Imagine you wake up tomorrow and the unhealthy stock spreadsheet has three versions in three inboxes, someone has typed a status that isn't on the list, and nobody can say who changed the Huggies write-off last week.",
    stakes:
      "Stock inside its minimum shelf life can't go to stores, so every day it sits unreviewed it moves closer to a write-off instead of a clearance or a vendor return. Today the review happens in an Excel extract beside the data: statuses drift, two teams overwrite each other, and nobody can see who edited what.",
    today: [
      "A MicroStrategy extract lands in Excel, and each team works it row by row",
      "Statuses and commentary are typed by hand; the dropdown is a hidden tab anyone can edit",
      "When category and supply chain work the same rows, the last one to save wins, silently",
      "There is no record of who edited the report, or what a row said before",
    ],
    withIt: [
      "The unhealthy stock worklist and its review in one place, written straight to Snowflake",
      "Status dropdowns fed from a governed list in Snowflake, checked again by the database on every save",
      "A save that would overwrite someone else's change is stopped, and the user is told who and when",
      "Every edit logged with the signed-in user, the old value and the new value",
    ],
    steps: [
      {
        title: "The worklist",
        route: "/writeback",
        show: "Unhealthy Stock: about 900 Nappies & Wipes load units in three DCs, with expiry, days to MLOD (minimum life on dispatch: the shelf life stock needs left to be sent to stores), OSR units and cover. The tiles filter by health; the chips filter by site, class and whether a status is set.",
        say: "This is the Excel extract's job, but the rows come from Snowflake and so will the answers. Nothing here is a copy.",
        click: "Filter Health to Expired, then open a load unit with no status.",
      },
      {
        title: "Set a status and commentary, and save",
        route: "/writeback",
        show: "Pick a Level 2 status from the dropdown: the statuses sit under their Level 1 heading, and Level 1 fills itself in. Set the owner, add commentary, tick Write-off requested, and press Save to Snowflake. The row shows version 2, saved by you, and the change history updates.",
        say: "Two clicks and it's in Snowflake. Level 1 can't be wrong, because nobody types it: it's looked up from the status you chose. The write-off itself is still entered in SAP; this records the decision.",
        click: "Run SELECT * FROM TEMP.JARCHEN_WRITEBACK.STOCK_ACTION WHERE LOAD_UNIT_ID = '<that load unit>' in a Snowsight worksheet.",
        proof: ["The row in Snowflake has the new status, owner, commentary, ROW_VERSION 2 and your user name"],
      },
      {
        title: "Category and supply chain, one row",
        route: "/writeback",
        show: "Open the same load unit in a second browser tab. Change the owner there and save. Back in the first tab, change the status and save: it is stopped with 'someone else saved this load unit first', naming who and when, and offers Reload.",
        say: "No silent overwrites. Each row carries a version, and a save has to name the version it read. The database checks it, so this holds even if two apps write.",
        click: "Open Edit history.",
      },
      {
        title: "Who edited the report",
        route: "/writeback/audit",
        show: "One row per changed field: when, who (the signed-in Snowflake user), the load unit, the old value, the new value and the version. Filter by field or person.",
        say: "This is the question nobody can answer from the spreadsheet today. The history is append-only: even resetting the demo is recorded here, not erased.",
        click: "Open Lists & governance.",
      },
      {
        title: "The lists, and the rules",
        route: "/writeback/lists",
        show: "The 20 active Level 2 statuses under their 5 Level 1 groups, one retired status, and the owners: all rows in Snowflake tables. Beside them, the five rules that keep write-back safe.",
        say: "The dropdown is data, not code: adding a status is one row. And the rules live in the database, so a value that isn't on the list can't be saved by this page, a script or anything else.",
        proof: ["A status that isn't on the list, a retired status, an unknown owner and a past due date are all rejected by the database itself"],
      },
    ],
    close:
      "You leave knowing write-back is feasible and governable: users edit in a screen with dropdowns, the data lands in Snowflake, the database enforces the lists, stops overwrites and records every change. The open questions are yours: who may edit which columns, and who owns the lists.",
    snowflake: [
      "Snowflake App Runtime (the app and its sign-in)",
      "SQL stored procedures (validation and transactions)",
      "Tables as governed reference lists",
      "Role-based access control",
    ],
    prep: [
      "Press Reset demo on Unhealthy Stock before the session: it puts the statuses back to the start (and is itself recorded in the edit history).",
      "For the conflict step, have the same load unit open in two browser tabs before you start.",
      "Have a Snowsight worksheet open on TEMP.JARCHEN_WRITEBACK to show the write landing in Snowflake.",
      "Be ready for the governance question: here the app's role writes and the signed-in user is recorded; per-team edit rights would come from Snowflake roles or a row access policy.",
    ],
  },
  // pack:end
];

export const trackById = (id: string | null | undefined): DemoTrack | undefined =>
  DEMO_TRACKS.find((t) => t.id === id);

/** The path a step's route points at, decoded, without its query. */
export function stepPath(route: string): string {
  const p = route.split("?")[0].split("#")[0];
  try { return decodeURIComponent(p); } catch { return p; }
}

/** The step of `track` a page is on. Two steps can share a page (/agent asks
 *  the decline, then the spike), so a page's ?q= picks the step that asks that
 *  question; otherwise the current step if it is on this page; otherwise the
 *  first step on it. -1 when the page is not in the track. The brand page's
 *  Investigate links carry ?q=, so a presenter who clicks them lands on the
 *  right step without touching Next. */
export function stepForPath(track: DemoTrack, pathname: string, current = -1, search = ""): number {
  let path = pathname;
  try { path = decodeURIComponent(pathname); } catch { /* keep raw */ }
  path = path.replace(/\/+$/, "") || "/";
  const onPage = track.steps.map((_, i) => i).filter((i) => stepPath(track.steps[i].route) === path);
  if (!onPage.length) return -1;
  const q = new URLSearchParams(search).get("q");
  if (q !== null) {
    const asked = onPage.find((i) => new URLSearchParams(track.steps[i].route.split("?")[1] ?? "").get("q") === q);
    if (asked !== undefined) return asked;
  }
  return current >= 0 && onPage.includes(current) ? current : onPage[0];
}

/** A step's route with the persona tag, so a shared page (/agent) keeps the
 *  track's sidebar across the full-page reload. */
export function stepHref(track: DemoTrack, step: DemoStep): string {
  if (!/^\/(agent|assessment|settings|demo)(\/|\?|$)/.test(step.route)) return step.route;
  return step.route + (step.route.includes("?") ? "&" : "?") + `persona=${track.id}`;
}
