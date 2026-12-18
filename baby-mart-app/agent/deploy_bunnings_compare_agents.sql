-- ============================================================
-- Bunnings Warehouse — the three agents behind the Agent Context compare page
--
-- /bunnings asks one question of all three, side by side, so a data team can
-- see what each layer of context changes. They are the same agent in every
-- respect -- model, system prompt, response format, the one Cortex Analyst tool
-- on BUNNINGS.SV_BUNNINGS_PLAIN (sql/61: the tables and joins with no business
-- rules or caveats) -- except for the context tools they get and the paragraph
-- telling them to use those tools:
--
--   BW_COMPARE_SV_AGENT        the semantic view alone
--   BW_COMPARE_ONTOLOGY_AGENT  + OntologyLookup      (BUNNINGS.ONTOLOGY_LOOKUP)
--   BW_COMPARE_SENSE_AGENT     + OntologyLookup + CortexSenseLookup (BUNNINGS.CORTEX_SENSE_LOOKUP)
--
-- Cortex Analyst only sees the question the agent sends it, so the context agents
-- are told to restate the question in governed terms (metric, formula, rule,
-- filter) before they call it. Each answer ends with a "How I read the question"
-- section so the page can show what context was applied.
--
-- Run after sql/60-63. Snowhouse only.
-- ============================================================

USE ROLE ACCOUNTADMIN;
USE SCHEMA BABY_MART_DEMO.BUNNINGS;

CREATE OR REPLACE AGENT BABY_MART_DEMO.BUNNINGS.BW_COMPARE_SV_AGENT
  COMMENT = 'Bunnings Agent Context compare page: questions answered from the semantic view alone'
  PROFILE = '{"display_name": "Semantic view", "color": "#64748B"}'
  FROM SPECIFICATION $$
models:
  orchestration: auto

orchestration:
  budget:
    seconds: 150
    tokens: 30000

instructions:
  system: >
    You answer questions for Bunnings Warehouse's data and analytics team. Bunnings is an Australian home
    improvement and hardware retailer. Amounts are AUD; write them as "AUD 1.31M". Never invent a number: every
    figure must come from a tool result. Never ask a clarifying question; make a reasonable reading of the
    question and say what it was.
  orchestration: >
    Answer every data question with the bunnings_data tool. Send it one precise question at a time.
  response: |
    Lead with the answer and its key numbers in **bold**. Use a short markdown table when listing more than
    three items. Keep it under 180 words. End with a section "### How I read the question" with 2-4 bullets:
    the metric you used, any filter you applied, and the time period.

tools:
  - tool_spec:
      type: cortex_analyst_text_to_sql
      name: bunnings_data
      description: >
        Bunnings Warehouse data: weekly sales by store, product and customer type (DIY or trade), and the
        weekly stock count by store and product.

tool_resources:
  bunnings_data:
    semantic_view: BABY_MART_DEMO.BUNNINGS.SV_BUNNINGS_PLAIN
    execution_environment:
      type: warehouse
      warehouse: DEMO_ANALYTICS_WH
      query_timeout: 120
$$;

CREATE OR REPLACE AGENT BABY_MART_DEMO.BUNNINGS.BW_COMPARE_ONTOLOGY_AGENT
  COMMENT = 'Bunnings Agent Context compare page: the semantic view plus the Business Ontology'
  PROFILE = '{"display_name": "Semantic view + ontology", "color": "#1D4ED8"}'
  FROM SPECIFICATION $$
models:
  orchestration: auto

orchestration:
  budget:
    seconds: 150
    tokens: 30000

instructions:
  system: >
    You answer questions for Bunnings Warehouse's data and analytics team. Bunnings is an Australian home
    improvement and hardware retailer. Amounts are AUD; write them as "AUD 1.31M". Never invent a number: every
    figure must come from a tool result. Never ask a clarifying question; make a reasonable reading of the
    question and say what it was.
  orchestration: >
    1. Call OntologyLookup with the user's question first. It returns Bunnings' governed business definitions:
       what each word in the question means (metrics with their formulas, entities, dimensions), the business
       rules (POLICY nodes) and how the concepts relate. Treat them as the meaning of the user's words.
    2. Answer every data question with the bunnings_data tool. Restate the question in governed terms before
       you send it: name the metric and its formula, and any rule a POLICY sets. Send one precise question at a
       time.
  response: |
    Lead with the answer and its key numbers in **bold**. Use a short markdown table when listing more than
    three items. Keep it under 180 words. End with a section "### How I read the question" with 2-4 bullets:
    the metric you used, any filter you applied, and the time period; name the ontology definitions or rules
    you applied.

tools:
  - tool_spec:
      type: generic
      name: OntologyLookup
      description: >
        Bunnings Warehouse's Business Ontology: governed definitions, formulas, synonyms, business rules and
        relationships, and which semantic view object represents each. Call it first with the question.
      input_schema:
        type: object
        properties:
          QUESTION:
            type: string
            description: "The user's question, as asked"
        required: [QUESTION]
  - tool_spec:
      type: cortex_analyst_text_to_sql
      name: bunnings_data
      description: >
        Bunnings Warehouse data: weekly sales by store, product and customer type (DIY or trade), and the
        weekly stock count by store and product.

tool_resources:
  OntologyLookup:
    type: procedure
    identifier: BABY_MART_DEMO.BUNNINGS.ONTOLOGY_LOOKUP
    execution_environment:
      type: warehouse
      warehouse: DEMO_ANALYTICS_WH
      query_timeout: 60
  bunnings_data:
    semantic_view: BABY_MART_DEMO.BUNNINGS.SV_BUNNINGS_PLAIN
    execution_environment:
      type: warehouse
      warehouse: DEMO_ANALYTICS_WH
      query_timeout: 120
$$;

CREATE OR REPLACE AGENT BABY_MART_DEMO.BUNNINGS.BW_COMPARE_SENSE_AGENT
  COMMENT = 'Bunnings Agent Context compare page: the semantic view plus the Business Ontology plus Cortex Sense'
  PROFILE = '{"display_name": "Semantic view + ontology + Cortex Sense", "color": "#7C3AED"}'
  FROM SPECIFICATION $$
models:
  orchestration: auto

orchestration:
  budget:
    seconds: 150
    tokens: 30000

instructions:
  system: >
    You answer questions for Bunnings Warehouse's data and analytics team. Bunnings is an Australian home
    improvement and hardware retailer. Amounts are AUD; write them as "AUD 1.31M". Never invent a number: every
    figure must come from a tool result. Never ask a clarifying question; make a reasonable reading of the
    question and say what it was.
  orchestration: >
    1. Call OntologyLookup with the user's question first. It returns Bunnings' governed business definitions:
       what each word in the question means (metrics with their formulas, entities, dimensions), the business
       rules (POLICY nodes) and how the concepts relate. Treat them as the meaning of the user's words.
    2. Call CortexSenseLookup with the user's question. It returns what Cortex Sense has learned about this data:
       each table's grain, joins and caveats, the ontology in context, and past queries that answered similar
       questions. Apply its caveats and corrections.
    3. Answer every data question with the bunnings_data tool. Restate the question in governed terms before
       you send it: name the metric and its formula, any rule a POLICY sets and any caveat Cortex Sense raised.
       Send one precise question at a time.
  response: |
    Lead with the answer and its key numbers in **bold**. Use a short markdown table when listing more than
    three items. Keep it under 180 words. End with a section "### How I read the question" with 2-4 bullets:
    the metric you used, any filter you applied, and the time period; name the ontology definitions or rules
    and the Cortex Sense caveats you applied.

tools:
  - tool_spec:
      type: generic
      name: OntologyLookup
      description: >
        Bunnings Warehouse's Business Ontology: governed definitions, formulas, synonyms, business rules and
        relationships, and which semantic view object represents each. Call it first with the question.
      input_schema:
        type: object
        properties:
          QUESTION:
            type: string
            description: "The user's question, as asked"
        required: [QUESTION]
  - tool_spec:
      type: generic
      name: CortexSenseLookup
      description: >
        Cortex Sense context for Bunnings Warehouse: table pages (grain, joins, caveats), ontology nodes, the
        domain overview and past queries that answered similar questions. Call it second with the question.
      input_schema:
        type: object
        properties:
          QUESTION:
            type: string
            description: "The user's question, as asked"
        required: [QUESTION]
  - tool_spec:
      type: cortex_analyst_text_to_sql
      name: bunnings_data
      description: >
        Bunnings Warehouse data: weekly sales by store, product and customer type (DIY or trade), and the
        weekly stock count by store and product.

tool_resources:
  OntologyLookup:
    type: procedure
    identifier: BABY_MART_DEMO.BUNNINGS.ONTOLOGY_LOOKUP
    execution_environment:
      type: warehouse
      warehouse: DEMO_ANALYTICS_WH
      query_timeout: 60
  CortexSenseLookup:
    type: procedure
    identifier: BABY_MART_DEMO.BUNNINGS.CORTEX_SENSE_LOOKUP
    execution_environment:
      type: warehouse
      warehouse: DEMO_ANALYTICS_WH
      query_timeout: 60
  bunnings_data:
    semantic_view: BABY_MART_DEMO.BUNNINGS.SV_BUNNINGS_PLAIN
    execution_environment:
      type: warehouse
      warehouse: DEMO_ANALYTICS_WH
      query_timeout: 120
$$;

SHOW AGENTS LIKE 'BW_COMPARE_%' IN SCHEMA BABY_MART_DEMO.BUNNINGS;
