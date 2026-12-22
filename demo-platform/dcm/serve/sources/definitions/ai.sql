-- =============================================================================
-- The AI layer on gold: Cortex Search services and one agent per domain, plus
-- the enterprise agent. DCM does not manage these object types yet, so this
-- procedure does: it creates missing search services and (re)creates an agent
-- only when its specification changed. The pipeline calls it after the gold
-- gate; the fork tool rebuilds the same objects in a sandbox from these.
-- =============================================================================

DEFINE PROCEDURE PLATFORM.PIPELINE.REFRESH_AI_LAYER()
RETURNS VARIANT
LANGUAGE PYTHON
RUNTIME_VERSION = '3.11'
PACKAGES = ('snowflake-snowpark-python')
HANDLER = 'run'
COMMENT = 'Creates the gold Cortex Search services if missing and keeps the domain agents in sync with their specifications.'
EXECUTE AS OWNER
AS
$$
import json

GOLD = "{{ gold }}"
WH = "{{ serve_wh }}"
DOLLARS = "$" * 2

SEARCH = {
    f"{GOLD}.VOICE.FEEDBACK_SEARCH": f"""
        CREATE CORTEX SEARCH SERVICE IF NOT EXISTS {GOLD}.VOICE.FEEDBACK_SEARCH
          ON FEEDBACK_TEXT
          ATTRIBUTES CHANNEL, STATE, BRAND_NAME, CATEGORY, THEME, SENTIMENT
          WAREHOUSE = {WH}
          TARGET_LAG = '1 day'
          COMMENT = 'What Baby Mart customers wrote: surveys, reviews, care emails and social posts.'
          AS SELECT FEEDBACK_TEXT, FEEDBACK_ID, TO_VARCHAR(FEEDBACK_DATE) AS FEEDBACK_DATE, CHANNEL, STATE, STORE_NAME,
                    BRAND_NAME, CATEGORY, THEME, SENTIMENT, NPS_SCORE, STAR_RATING
             FROM {GOLD}.VOICE.CUSTOMER_FEEDBACK WHERE FEEDBACK_TEXT IS NOT NULL""",
    f"{GOLD}.MERCH.PRODUCT_SEARCH": f"""
        CREATE CORTEX SEARCH SERVICE IF NOT EXISTS {GOLD}.MERCH.PRODUCT_SEARCH
          ON PRODUCT_DESCRIPTION
          ATTRIBUTES CATEGORY, CLASS, BRAND_NAME, PRICE_TIER, LIFECYCLE_STAGE
          WAREHOUSE = {WH}
          TARGET_LAG = '1 day'
          COMMENT = 'The Baby Mart product range: name, brand, hierarchy, price, lifecycle and recent sales.'
          AS SELECT PRODUCT_DESCRIPTION, SKU_CODE, PRODUCT_NAME, BRAND_NAME, CATEGORY, CLASS, PRICE_TIER,
                    LIFECYCLE_STAGE, UNIT_RETAIL, UNITS_13W
             FROM {GOLD}.MERCH.PRODUCT_CATALOG""",
}

RESPONSE = ("Lead with the number that answers the question, in bold, then one or two lines of context. "
            "Amounts are AUD; percentages are on a 0-100 scale. Say which period a figure covers, and when a "
            "fiscal year is incomplete, say so and compare like-for-like weeks. Never invent figures: if a "
            "tool returns nothing, say so. End with one suggested follow-up question. The data is synthetic "
            "demo data for Baby Mart, an Australian baby and nursery retailer with 60 stores.")


def analyst(name, view, description):
    return ({"tool_spec": {"type": "cortex_analyst_text_to_sql", "name": name, "description": description}},
            {name: {"semantic_view": f"{GOLD}.{view}", "execution_environment": {"type": "warehouse", "warehouse": WH}}})


def search(name, service, description):
    return ({"tool_spec": {"type": "cortex_search", "name": name, "description": description}},
            {name: {"search_service": f"{GOLD}.{service}", "max_results": 8}})


TOOLS = {
    "sales": analyst("sales_analyst", "SALES.SV_SALES",
                     "Sales: revenue, units, margin, ASP and rate of sale by brand, category, class, store, state and fiscal week; "
                     "promotion effectiveness by mechanic; competitor price gaps."),
    "customer": analyst("customer_analyst", "CUSTOMER.SV_CUSTOMER",
                        "Customers: lifetime value by brand, segment performance, brand switching, and the loyalty base by state, tier and age."),
    "supply": analyst("supply_analyst", "SUPPLY.SV_SUPPLY",
                      "Supply: supplier DIFOT % by brand, class and week (target 96), purchase orders, fill rate and open lines."),
    "merch": analyst("merch_analyst", "MERCH.SV_MERCH",
                     "Merchandise: stock on hand, weeks of cover, out-of-stock lines and stock value by store and product; the range by lifecycle."),
    "voice": analyst("voice_analyst", "VOICE.SV_VOICE",
                     "Customer voice: NPS, star ratings, sentiment and themes of surveys, reviews, care emails and social posts by store, brand and week."),
    "enterprise": analyst("enterprise_analyst", "ENTERPRISE.SV_ENTERPRISE",
                          "Every Baby Mart domain in one view, joined by brand and supplier: sales, customers, supply, stock and customer voice."),
    "product_search": search("product_search", "MERCH.PRODUCT_SEARCH",
                             "Finds products in the Baby Mart range by description: brand, category, class, price tier, lifecycle."),
    "feedback_search": search("feedback_search", "VOICE.FEEDBACK_SEARCH",
                              "Finds what customers actually wrote: complaints, praise and requests, filterable by state, brand, theme and sentiment."),
}

AGENTS = [
    ("SALES", "SALES_AGENT", "Sales Analyst", ["sales"],
     "Use sales_analyst for every question about sales, margin, promotions and competitor prices.",
     ["Which brands grew fastest this year on a like-for-like basis?", "What is our margin % by category?",
      "Where is Baby Mart dearer than Woolworths?"]),
    ("CUSTOMER", "CUSTOMER_AGENT", "Customer Analyst", ["customer"],
     "Use customer_analyst for lifetime value, segments, brand switching and the loyalty base.",
     ["Which brand has the most valuable customers?", "Which brands are losing customers to Uppababy?",
      "How do segments compare on revenue this year?"]),
    ("SUPPLY", "SUPPLY_AGENT", "Supply Analyst", ["supply"],
     "Use supply_analyst for supplier delivery (DIFOT), purchase orders and fill rate. DIFOT below 90% is a red flag.",
     ["Which suppliers are below the 96% DIFOT target?", "How has Infasecure's DIFOT trended?",
      "How many purchase-order lines are still open by DC?"]),
    ("MERCH", "MERCH_AGENT", "Merchandise Analyst", ["merch", "product_search"],
     "Use merch_analyst for stock, cover and the range; use product_search to find products by description.",
     ["Which stores have the most out-of-stock lines?", "Where are we overstocked in Prams & Strollers?",
      "Find premium travel systems in the range."]),
    ("VOICE", "VOICE_AGENT", "Customer Voice Analyst", ["voice", "feedback_search"],
     "Use voice_analyst for NPS, ratings, sentiment and theme counts; use feedback_search to quote what customers wrote. "
     "Quote at most three short comments.",
     ["What are NSW customers complaining about since April?", "How has NPS moved by state?",
      "What do customers say about car seat fitting?"]),
    ("ENTERPRISE", "ENTERPRISE_AGENT", "Baby Mart Enterprise Analyst", ["enterprise", "product_search", "feedback_search"],
     "Use enterprise_analyst for any data question, including ones that span domains (sales with supply, voice or stock). "
     "Use feedback_search to quote customers and product_search to find products. For a multi-part question make "
     "separate tool calls and combine them in one answer.",
     ["Is Rascal + Friends' sales dip a supply problem or a demand problem?",
      "Which brands combine falling DIFOT with negative customer voice?",
      "What is revenue per brand switch for the nappy brands?"]),
]


def spec_for(tools, orchestration, questions):
    spec = {"models": {"orchestration": "auto"},
            "orchestration": {"budget": {"seconds": 180, "tokens": 60000}},
            "instructions": {"response": RESPONSE, "orchestration": orchestration,
                             "sample_questions": [{"question": q} for q in questions]},
            "tools": [], "tool_resources": {}}
    for t in tools:
        tool, resource = TOOLS[t]
        spec["tools"].append(tool)
        spec["tool_resources"].update(resource)
    return spec


def canonical(spec):
    return json.dumps(spec, sort_keys=True)


def run(session):
    report = {"search_services": {}, "agents": {}}
    for fqn, ddl in SEARCH.items():
        db, schema, name = fqn.split(".")
        exists = session.sql(f"SHOW CORTEX SEARCH SERVICES LIKE '{name}' IN SCHEMA {db}.{schema}").collect()
        if exists:
            report["search_services"][fqn] = "exists"
        else:
            session.sql(ddl).collect()
            report["search_services"][fqn] = "created"
    for schema, name, title, tools, orchestration, questions in AGENTS:
        fqn = f"{GOLD}.{schema}.{name}"
        want = spec_for(tools, orchestration, questions)
        have = None
        if session.sql(f"SHOW AGENTS LIKE '{name}' IN SCHEMA {GOLD}.{schema}").collect():
            d = session.sql(f"DESCRIBE AGENT {fqn}").collect()[0].as_dict()
            try:
                have = json.loads(d.get("agent_spec") or "null")
            except ValueError:
                have = None
        if have is not None and canonical(have) == canonical(want):
            report["agents"][fqn] = "unchanged"
            continue
        body = json.dumps(want)
        profile = json.dumps({"display_name": title})
        session.sql(f"CREATE OR REPLACE AGENT {fqn} "
                    f"COMMENT = 'Baby Mart {title}: answers from {GOLD}.{schema}.' "
                    f"PROFILE = '{profile}' "
                    f"FROM SPECIFICATION {DOLLARS}{body}{DOLLARS}").collect()
        report["agents"][fqn] = "created" if have is None else "updated"
    return report
$$;
