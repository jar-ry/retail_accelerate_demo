# Build guide

How this pack is put together, what each layer of context carries, and how to make it your own with Cortex Code (CoCo). Commands, the object list and limitations are in the [README](README.md).

## 1. Outcome and users

A category manager's team wants an agent it can ask about brands, suppliers and promotions. The tables are clean and there's a semantic view over them, but the agent keeps getting answers subtly wrong. Three questions show why:

| Question | The rule the tables don't carry | Where it's carried |
|---|---|---|
| Which brands are growing fastest this year? | FY2026 ends on 7 May, so growth compares the same fiscal weeks of both years | The ontology's Like-for-like Period policy |
| What is the Huggies DIFOT this year, and how many orders was that? | DIFOT is weighted by orders, and the DIFOT table holds brand-total rows beside class rows, which double count | The ontology's DIFOT % formula, and Cortex Sense's page for the table |
| Which suppliers are a red flag on delivery? | Below 90% is a red flag (the target is 96%) | Both the data and the ontology's DIFOT Target policy: the control |

The audience is anyone deciding what context an agent needs: data owners, platform teams and the business users who'll trust the answers.

## 2. Architecture

```mermaid
flowchart LR
  subgraph data [Synthetic data, data/*.parquet]
    cur[CURATED dimensions]
    an[ANALYTICS sell-through, DIFOT, CLV, promotions, prices]
  end
  an --> plain[SV_CATEGORY_MANAGER_PLAIN]
  cur --> plain
  an --> comp[Six composed views: SV_CM_*, SV_CATEGORY_MANAGER]
  build[AI.BUILD_AGENT_CONTEXT] --> onto[Business Ontology domain]
  comp --> onto
  build --> sense[Cortex Sense context]
  comp --> sense
  onto --> sense
  onto --> snap[AI.ONTOLOGY_SNAPSHOT]
  snap --> ol[AI.ONTOLOGY_LOOKUP]
  sense --> sl[AI.CORTEX_SENSE_LOOKUP]
  plain --> a1[CM_COMPARE_SV_AGENT]
  plain --> a2[CM_COMPARE_ONTOLOGY_AGENT]
  plain --> a3[CM_COMPARE_SENSE_AGENT]
  ol --> a2
  ol --> a3
  sl --> a3
  a1 --> app[Next.js app]
  a2 --> app
  a3 --> app
```

| Capability | Where it's used |
|---|---|
| Semantic views and Cortex Analyst | Every agent queries the plain view; the composed views are what the ontology binds to and Cortex Sense describes |
| Cortex Agents | The same agent three times, differing only in its context tools |
| Business Ontology | 29 nodes with definitions, formulas, synonyms and policies, related to each other and bound to the views and tables |
| Cortex Sense | A context over the composed views, the ontology and query history: per-table pages with grain and caveats, ontology nodes, past queries |
| Stored procedures as agent tools | The two lookups, and the build and teardown of the ontology and the context |
| Git repository object | `sql/setup.sql` loads `data/` straight from this repository |

**Why a snapshot of the ontology.** Listing a domain's nodes can take tens of seconds, too slow for a tool an agent waits on. `AI.BUILD_AGENT_CONTEXT` copies the active nodes into `AI.ONTOLOGY_SNAPSHOT`, and `ONTOLOGY_LOOKUP` reads that copy. Run the CALL again after you edit the domain.

**Why caller's rights.** The Cortex Sense functions refuse an owner's-rights procedure, so `CORTEX_SENSE_LOOKUP`, `BUILD_AGENT_CONTEXT` and `DROP_AGENT_CONTEXT` run with the caller's rights. The lookup only reads.

**Keeping past queries relevant.** Cortex Sense's past-query documents come from the account's query history. `CORTEX_SENSE_LOOKUP` keeps only those that read this pack's own schemas.

## 3. The three layers, and the check

| Layer | What the agent knows | Tools |
|---|---|---|
| Semantic view | Tables, joins, dimensions, facts and metrics; plain totals; no business rules | Cortex Analyst over `SV_CATEGORY_MANAGER_PLAIN` |
| + Business Ontology | What each term means, its approved formula, synonyms, policies, and how concepts relate | + `OntologyLookup` |
| + Cortex Sense | Each table's grain and caveats, the ontology in context, past queries | + `CortexSenseLookup` |

The reference answers (`/api/agent-context/reference`) are SQL over the base tables, one per preset. A column **matches** when its answer carries every reference figure, at the reference's rounding.

What the recorded runs show (sample mode replays these):

| Preset | Semantic view | + Ontology | + Cortex Sense | Reference |
|---|---|---|---|---|
| Growth | No brand grew; Nuna -11.0% | Nuna +2.9% | Nuna +2.9%, 5 of 25 grew | Nuna +2.9% like-for-like |
| Huggies DIFOT | 92.8% on 8,822 orders | 93.1% on 8,822 orders | 93.7% on 5,222 orders | 93.7% on 5,222 orders |
| Red flags | The same 7 suppliers | The same 7 | The same 7 | 7 below 90%, Infasecure lowest at 82.3% |

## 4. Build it with CoCo

| Phase | Prompt to CoCo | Done when |
|---|---|---|
| Understand | "Read this repository and explain what each compare agent's tools return for the Huggies DIFOT question. Don't change anything." | You can say which layer carries the class-row caveat |
| Deploy as-is | "Run sql/setup.sql against my account, then start the app in Live mode with .env.local." | The growth preset shows the semantic view column differing and the other two matching |
| Extend the ontology | "Add a policy node to the Baby Mart Category Manager domain, bind it to SV_CM_SALES, and rerun AI.BUILD_AGENT_CONTEXT." | The node shows in the explorer, and the ontology agent quotes it |
| Your own data | "Point the three agents at my semantic view, and propose the ontology nodes and Cortex Sense scope it needs. Propose first, change nothing." | The proposal names each business rule your tables don't carry |
| Add a preset | "Add a fourth preset with a reference query in /api/agent-context/reference." | The new preset is checked like the other three |
| Govern | "Show me who can edit the ontology domain and the Cortex Sense context, and create a read-only role for the app." | The app runs on a role that can't change either |
| Validate | "For each preset, show the reference SQL and its result next to what each agent ran." | You agree with every reference figure |

## 5. Map your data

| Pack object | What it is | Your equivalent | Notes |
|---|---|---|---|
| `ANALYTICS.SV_CATEGORY_MANAGER_PLAIN` | The semantic view every agent queries, with no business rules | Your semantic view | Keep it plain, so the layers show what they add |
| `ANALYTICS.SV_CM_*`, `SV_CATEGORY_MANAGER` | Composed views the ontology binds to and Cortex Sense describes | Your governed views | Cortex Sense's scope lists them by name |
| The "Baby Mart Category Manager" domain | 29 nodes: entities, dimensions, metrics, policies, a term | Your business glossary and rules | Defined in `scripts/build_category_ontology.py` in the source demo; built here by `AI.BUILD_AGENT_CONTEXT` |
| `ANALYTICS.BABY_MART_CATEGORY_MANAGER` | The Cortex Sense context | Your context | Scope: the composed views, the ontology domain, query history |
| `ANALYTICS.DT_SUPPLIER_DIFOT` | Weekly DIFOT by brand, with brand-total and class rows | Your supplier delivery fact | The double count the third preset tests |

## 6. Validate

- Run each preset and check the reference answer against your own SQL over the base tables.
- Open the explorer's Cortex Sense tab once the context is ready: the Huggies question should return the DIFOT table's page, with its grain and class rows.
- Edit an ontology node's definition, rerun `CALL AI.BUILD_AGENT_CONTEXT()`, and check the explorer's Business Ontology tab shows the change.
- Before anyone trusts an answer, check the column says **Matches reference**, and read the SQL it ran.
