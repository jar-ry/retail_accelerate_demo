-- =============================================================================
-- The three layer databases (created by the bootstrap, adopted here), their
-- schemas, and read/write access through database roles and inherited grants.
-- =============================================================================

DEFINE DATABASE RETAIL_BRONZE
    DATA_RETENTION_TIME_IN_DAYS = 1
    LOG_LEVEL = 'INFO'
    COMMENT = 'Baby Mart raw data as each source system lands it (POS, ERP, WMS, PIM, CRM, MARKET, FEEDBACK).';

DEFINE DATABASE RETAIL_SILVER
    DATA_RETENTION_TIME_IN_DAYS = 1
    LOG_LEVEL = 'INFO'
    COMMENT = 'Baby Mart cleaned, typed, deduplicated and conformed data, built by dbt.';

DEFINE DATABASE RETAIL_GOLD
    DATA_RETENTION_TIME_IN_DAYS = 7
    LOG_LEVEL = 'INFO'
    COMMENT = 'Baby Mart data products: one schema per domain with its marts, semantic view, search and agent.';

-- ---- Schemas ----------------------------------------------------------------
{% for s in bronze_schemas %}
DEFINE SCHEMA RETAIL_BRONZE.{{ s.name }} WITH MANAGED ACCESS COMMENT = '{{ s.comment }}';
{% endfor %}
DEFINE SCHEMA RETAIL_BRONZE.LANDING WITH MANAGED ACCESS
    COMMENT = 'Inbound stage and file formats every source drops its files into.';

{% for s in silver_schemas %}
DEFINE SCHEMA RETAIL_SILVER.{{ s.name }} WITH MANAGED ACCESS COMMENT = '{{ s.comment }}';
{% endfor %}

{% for d in gold_domains %}
DEFINE SCHEMA RETAIL_GOLD.{{ d.name }} WITH MANAGED ACCESS COMMENT = '{{ d.comment }}';
{% endfor %}

-- ---- Access: READER and WRITER database roles per layer ---------------------
-- Inherited grants cover current and future objects, so a new model or table
-- is readable the moment dbt creates it.
{% for db in ['RETAIL_BRONZE', 'RETAIL_SILVER', 'RETAIL_GOLD'] %}
DEFINE DATABASE ROLE {{ db }}.READER COMMENT = 'Read every table and view in {{ db }}.';
DEFINE DATABASE ROLE {{ db }}.WRITER COMMENT = 'Read and write every table in {{ db }} (the pipeline).';
GRANT DATABASE ROLE {{ db }}.READER TO DATABASE ROLE {{ db }}.WRITER;
GRANT USAGE ON DATABASE {{ db }} TO DATABASE ROLE {{ db }}.READER;
GRANT INHERITED USAGE ON ALL SCHEMAS IN DATABASE {{ db }} TO DATABASE ROLE {{ db }}.READER;
GRANT INHERITED SELECT ON ALL TABLES IN DATABASE {{ db }} TO DATABASE ROLE {{ db }}.READER;
GRANT INHERITED SELECT ON ALL VIEWS IN DATABASE {{ db }} TO DATABASE ROLE {{ db }}.READER;
GRANT INHERITED INSERT, UPDATE, DELETE, TRUNCATE ON ALL TABLES IN DATABASE {{ db }} TO DATABASE ROLE {{ db }}.WRITER;
GRANT DATABASE ROLE {{ db }}.READER TO ROLE DEMO_USER;
{% endfor %}

-- Gold consumers also use the semantic views (REFERENCES lets the fork tool read
-- their definition), the search services and the agents.
GRANT INHERITED SELECT, REFERENCES ON ALL SEMANTIC VIEWS IN DATABASE RETAIL_GOLD TO DATABASE ROLE RETAIL_GOLD.READER;
GRANT INHERITED USAGE ON ALL CORTEX SEARCH SERVICES IN DATABASE RETAIL_GOLD TO DATABASE ROLE RETAIL_GOLD.READER;
GRANT INHERITED USAGE ON ALL AGENTS IN DATABASE RETAIL_GOLD TO DATABASE ROLE RETAIL_GOLD.READER;

-- ---- Governance tags on the containers (inherited by everything inside) -----
ATTACH TAG PLATFORM.GOVERNANCE.DATA_LAYER = 'bronze' TO DATABASE RETAIL_BRONZE;
ATTACH TAG PLATFORM.GOVERNANCE.DATA_LAYER = 'silver' TO DATABASE RETAIL_SILVER;
ATTACH TAG PLATFORM.GOVERNANCE.DATA_LAYER = 'gold' TO DATABASE RETAIL_GOLD;
ATTACH TAG PLATFORM.GOVERNANCE.COST_CENTER = 'core'
    TO DATABASE RETAIL_BRONZE, DATABASE RETAIL_SILVER, DATABASE RETAIL_GOLD;
ATTACH TAG PLATFORM.GOVERNANCE.DATA_OWNER = '{{ owner_email }}'
    TO DATABASE RETAIL_BRONZE, DATABASE RETAIL_SILVER, DATABASE RETAIL_GOLD;
ATTACH TAG PLATFORM.GOVERNANCE.SENSITIVITY = 'internal'
    TO DATABASE RETAIL_BRONZE, DATABASE RETAIL_SILVER, DATABASE RETAIL_GOLD;
{% for d in gold_domains %}
ATTACH TAG PLATFORM.GOVERNANCE.DATA_DOMAIN = '{{ d.domain }}' TO SCHEMA RETAIL_GOLD.{{ d.name }};
{% endfor %}
