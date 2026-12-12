# Build guide

How this pack is put together, how its numbers are defined, and how to make it your own with Cortex Code (CoCo). Commands, the object list and limitations are in the [README](README.md).

## 1. Outcome and users

A head of planning owns the plan the board signed: here, Baby Mart's FY27 H1 plan (July to December 2026) for 60 trading stores and its new openings. Between board meetings they need to answer, from one model:

| Question | Where it's answered | Decision |
|---|---|---|
| Is the plan still on track, and what's the latest estimate? | Overview, WSSI | Whether to re-forecast |
| Do the store plan, the product plan and the weekly plan add up? | MFP, WSSI | Who has to move |
| Which states or stores are soft, and is it real? | Store plan, Planning Investigator | Where to push, or accept |
| What would a fix do to the plan? | Sandbox builder | Which sandbox to take forward |
| Who changed the locked plan, and was it allowed? | Approve & lock, Ownership | Accept, reverse or escalate an edit |

## 2. Architecture

```mermaid
flowchart LR
  subgraph data [Synthetic data, data/*.parquet]
    pos[POS lines and calendar]
    sp[Store plan drivers, new stores, approval snapshot]
    mfp[MFP product plan, WSSI weekly facts]
    gov[Overrides, reasons, ownership, settings]
  end
  pos --> recon[VW_STORE_PLAN_RECON]
  sp --> spv[VW_STORE_PLAN_WEEKLY]
  mfp --> ident[VW_MFP_IDENTITY, VW_WSSI_GRAIN]
  spv --> chain[VW_PLANNING_CHAIN, VW_MFP_WSSI_RECON]
  ident --> chain
  gov --> comp[VW_OVERRIDE_COMPLIANCE, VW_VARIANCE_TO_APPROVED]
  chain --> ev[Procedures: HOP_STORE_EVIDENCE, HOP_CHAIN_EVIDENCE, tests]
  ev --> inv[HOP_INVESTIGATOR_AGENT]
  chain --> eng[HOP_SANDBOX_ENGINE]
  eng --> sbx[HOP_SANDBOX_AGENT]
  inv --> app[Next.js app]
  sbx --> app
  comp --> app
  app --> writes[Edits, sandboxes, approvals: one transaction with their audit rows]
  writes --> gov
```

| Capability | Where it's used |
|---|---|
| A governed planning model | Store plan, MFP and WSSI are views over the same tables; reconciliation views show any gap |
| Cortex Agents | The Planning Investigator separates mix from rate; the Sandbox builder costs "what if" options |
| Stored procedures as agent tools | Evidence, tests and the sandbox engine are procedures: the numbers come from SQL, never from the model |
| Cortex AI_COMPLETE | A screen insight on each page, written from the figures on that screen only |
| Transactions | Every edit and its audit row commit together, or not at all |
| Git repository object | `sql/setup.sql` loads `data/` straight from this repository |

**How the AI is kept honest.** The agents copy figures from their tools, and the screen insights are written from the figures on the screen. The app matches every figure in an answer against its source (`src/lib/ai/grounded.ts`, `src/lib/hop/insights.ts`) and marks any it can't match.

**Governance.** The approved plan is a snapshot. Every edit after approval is recorded with its owner, reason and escalation, and checked against the rules in `VW_OVERRIDE_COMPLIANCE`.

## 3. KPIs

| KPI | Definition | Source | Screen |
|---|---|---|---|
| Plan sales | The live store plan for FY27 H1, by store and week | `HEAD_OF_PLANNING.VW_STORE_PLAN_WEEKLY` | Overview, Store plan |
| Like-for-like growth | Plan against last year on the comparable stores only, against the matched last-year sales | `VW_STORE_PLAN_WEEKLY`, `STORE_PLAN_ACTUAL` | Overview, Store plan |
| Trading to date | This year's tills against last year's for the weeks traded | `VW_STORE_PLAN_RECON` over `CURATED.FACT_TRANSACTION_LINES` | Overview |
| Latest estimate (LE) | Weeks traded at actual, then the merchandise forecast, with stock re-based at the last actual week | `VW_WSSI_DERIVED` | Overview, WSSI |
| Variance to approved | The live plan against the approval snapshot | `VW_VARIANCE_TO_APPROVED`, `PLAN_APPROVAL_SNAPSHOT` | Approve & lock |
| Planning chain | Store plan, split by the division mix target, against the MFP per division and department | `VW_PLANNING_CHAIN`, `RBU_MIX_TARGET` | MFP |
| MFP to WSSI | Whether the weekly plan adds up to the product plan, by period | `VW_MFP_WSSI_RECON` | WSSI |
| Range credibility | Whether the committed range can deliver the plan | `VW_RANGE_FUNNEL`, `VW_RANGE_CREDIBILITY` | Range review |
| Edit compliance | An edit fails with no reason code, an unknown reason, a reason that needs a narrative without one, or a post-lock amendment without escalation | `VW_OVERRIDE_COMPLIANCE` | Approve & lock |

Assumptions (materiality, new-store halo, shrink) are rows in `HEAD_OF_PLANNING.PLANNING_SETTING`, editable on Settings. The planted stories are described in [data/README.md](data/README.md).

## 4. Build it with CoCo

| Phase | Prompt to CoCo | Done when |
|---|---|---|
| Understand | "Read this repository and explain how VW_PLANNING_CHAIN links the store plan, the MFP and the WSSI. Don't change anything." | You can name the table behind each hop of the chain |
| Deploy as-is | "Run sql/setup.sql against my account, then start the app in Live mode with .env.local." | Approve & lock shows the 27 May approval and the failing S009 edit |
| Map your data | "Using the worksheet in BUILD-GUIDE.md section 5, map my store plan, MFP and WSSI onto HEAD_OF_PLANNING. Propose views, not copies." | The planning chain ties for your own plan |
| Adapt the rules | "Add a compliance rule: an edit above one point of like-for-like needs an escalation note." | The rule flags the edits you expect |
| Adapt the screens | "Add the store's format and region to the Approve & lock edit list." | The columns show and match the store master |
| Govern | "Create a role that can edit the store plan but not approve it." | Only the approver role can lock a plan |
| Validate | "Reconcile FY27 H1 plan sales and like-for-like for two states with my planning workbook." | The numbers agree within your rounding |

## 5. Map your data

| Pack table or column | What it means | Your source | Notes |
|---|---|---|---|
| `HEAD_OF_PLANNING.DIM_STORE` | Stores with state, region, format and opening date | | New stores are flagged and phased from their opening week |
| `HEAD_OF_PLANNING.STORE_PLAN_DRIVER`, `STORE_PLAN_NEW_STORE`, `_MARGIN` | Each store's monthly like-for-like and margin drivers, and the openings | | The store plan is built from these |
| `HEAD_OF_PLANNING.STORE_PLAN_ACTUAL`, `CURATED.FACT_TRANSACTION_LINES` | Last year's and this year's actuals | | Like-for-like is measured on matched stores |
| `HEAD_OF_PLANNING.FACT_MFP_PRODUCT_PLAN` | The product plan by division and department, by measure | | Loaded by upload; the latest current row wins |
| `HEAD_OF_PLANNING.FACT_WSSI_WEEKLY` | Weekly sales, stock, intake and markdown, by version | | Stock is modelled here; use your stock ledger |
| `HEAD_OF_PLANNING.PLAN_APPROVAL`, `PLAN_APPROVAL_SNAPSHOT` | The approved plan and its frozen copy | | One approval ships |
| `HEAD_OF_PLANNING.PLAN_CELL_OVERRIDE`, `PLAN_REASON_CODE`, `MEASURE_OWNERSHIP` | Every edit, the allowed reasons, and who owns each measure | | Compliance reads these |
| `HEAD_OF_PLANNING.PLANNING_SETTING` | Thresholds and assumptions | | Edit these, not the views |

## 6. Validate

- Reconcile plan sales and like-for-like for two states with the planning workbook you trust.
- Check `VW_STORE_PLAN_RECON`, `VW_PLANNING_CHAIN` and `VW_MFP_WSSI_RECON` show the gaps you expect, and no others.
- Make an edit after approval without an escalation note and check Approve & lock flags it; add one and check it clears.
- Build a sandbox, open it, and check the live plan didn't change.
- Before anyone acts on it, confirm every AI answer and insight shows **figures verified**.
