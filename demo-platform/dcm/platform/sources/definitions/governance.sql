-- =============================================================================
-- Governance: tags, masking policies and the row access policy that the core
-- (and every sandbox clone of it) is governed by. Policies live here, outside
-- the data databases, so a cloned table keeps pointing at the same policy and
-- personal data stays masked in sandboxes.
-- =============================================================================

DEFINE SCHEMA PLATFORM.GOVERNANCE
    WITH MANAGED ACCESS
    COMMENT = 'Tags, masking and row access policies for the core layers and sandbox clones.';

-- ---- Tags -------------------------------------------------------------------
DEFINE TAG PLATFORM.GOVERNANCE.DATA_DOMAIN
    ALLOWED_VALUES 'sales', 'customer', 'merch', 'supply', 'voice', 'enterprise', 'platform', 'sandbox'
    COMMENT = 'Business domain that owns the object.';

DEFINE TAG PLATFORM.GOVERNANCE.DATA_LAYER
    ALLOWED_VALUES 'bronze', 'silver', 'gold', 'control', 'scratch'
    COMMENT = 'Medallion layer: bronze (as landed), silver (cleaned, conformed), gold (data products).';

DEFINE TAG PLATFORM.GOVERNANCE.SENSITIVITY
    ALLOWED_VALUES 'public', 'internal', 'confidential', 'personal'
    COMMENT = 'Data classification. personal = identifies a person; masked outside the pipeline.';

DEFINE TAG PLATFORM.GOVERNANCE.PII_TYPE
    ALLOWED_VALUES 'email', 'phone', 'name', 'postcode', 'birth_year'
    COMMENT = 'Kind of personal data in a column.';

DEFINE TAG PLATFORM.GOVERNANCE.COST_CENTER
    ALLOWED_VALUES 'core', 'serve', 'sandbox', 'platform'
    COMMENT = 'Who pays: the core pipeline, consumption on the core, account-team sandboxes, or the platform.';

DEFINE TAG PLATFORM.GOVERNANCE.DATA_OWNER
    COMMENT = 'Accountable owner (email) of the object.';

-- ---- Masking policies -------------------------------------------------------
-- Clear text only for the pipeline role and the admins that inherit it; the
-- check is on the role hierarchy, so it holds for tasks, dbt and DMFs too.
DEFINE MASKING POLICY PLATFORM.GOVERNANCE.MASK_EMAIL
    AS (VAL STRING) RETURNS STRING ->
    CASE
      {% for r in pii_reader_roles %}WHEN IS_ROLE_IN_SESSION('{{ r }}') THEN VAL
      {% endfor %}WHEN VAL IS NULL THEN NULL
      ELSE REGEXP_REPLACE(VAL, '^[^@]+', '*****')
    END
    COMMENT = 'Email: clear for the pipeline and admins; local part masked otherwise (domain kept).';

DEFINE MASKING POLICY PLATFORM.GOVERNANCE.MASK_PHONE
    AS (VAL STRING) RETURNS STRING ->
    CASE
      {% for r in pii_reader_roles %}WHEN IS_ROLE_IN_SESSION('{{ r }}') THEN VAL
      {% endfor %}WHEN VAL IS NULL THEN NULL
      ELSE CONCAT('**** *** ', RIGHT(REGEXP_REPLACE(VAL, '[^0-9]', ''), 3))
    END
    COMMENT = 'Phone: clear for the pipeline and admins; last three digits only otherwise.';

DEFINE MASKING POLICY PLATFORM.GOVERNANCE.MASK_NAME
    AS (VAL STRING) RETURNS STRING ->
    CASE
      {% for r in pii_reader_roles %}WHEN IS_ROLE_IN_SESSION('{{ r }}') THEN VAL
      {% endfor %}WHEN VAL IS NULL THEN NULL
      ELSE CONCAT(LEFT(VAL, 1), '****')
    END
    COMMENT = 'Personal name: clear for the pipeline and admins; initial only otherwise.';

-- ---- Row access policy ------------------------------------------------------
-- Customers by state. A role with no rows in ROLE_STATE_ACCESS sees every
-- state; mapping a role to states limits it to those. Add a mapping to demo it.
DEFINE TABLE PLATFORM.GOVERNANCE.ROLE_STATE_ACCESS (
    ROLE_NAME VARCHAR NOT NULL COMMENT 'Account role the restriction applies to (CURRENT_ROLE()).',
    STATE     VARCHAR NOT NULL COMMENT 'Australian state the role may see, e.g. NSW.',
    GRANTED_BY VARCHAR DEFAULT CURRENT_USER(),
    GRANTED_AT TIMESTAMP_LTZ DEFAULT CURRENT_TIMESTAMP()
)
COMMENT = 'Row access mapping for RAP_CUSTOMER_STATE. No rows for a role = all states.';

DEFINE ROW ACCESS POLICY PLATFORM.GOVERNANCE.RAP_CUSTOMER_STATE
    AS (STATE_VAL STRING) RETURNS BOOLEAN ->
    {% for r in pii_reader_roles %}IS_ROLE_IN_SESSION('{{ r }}') OR
    {% endfor %}NOT EXISTS (SELECT 1 FROM PLATFORM.GOVERNANCE.ROLE_STATE_ACCESS m WHERE m.ROLE_NAME = CURRENT_ROLE())
    OR EXISTS (SELECT 1 FROM PLATFORM.GOVERNANCE.ROLE_STATE_ACCESS m
               WHERE m.ROLE_NAME = CURRENT_ROLE() AND m.STATE = STATE_VAL)
    COMMENT = 'Customers by state: roles mapped in ROLE_STATE_ACCESS see only their states.';

-- ---- Tags on the platform's own objects -------------------------------------
ATTACH TAG PLATFORM.GOVERNANCE.DATA_LAYER = 'control' TO DATABASE PLATFORM;
ATTACH TAG PLATFORM.GOVERNANCE.DATA_DOMAIN = 'platform' TO DATABASE PLATFORM;
ATTACH TAG PLATFORM.GOVERNANCE.DATA_OWNER = 'jarry.chen@snowflake.com' TO DATABASE PLATFORM;

ATTACH TAG PLATFORM.GOVERNANCE.COST_CENTER = 'core'
    TO WAREHOUSE LOAD_WH, WAREHOUSE TRANSFORM_WH;
ATTACH TAG PLATFORM.GOVERNANCE.COST_CENTER = 'serve' TO WAREHOUSE SERVE_WH;
ATTACH TAG PLATFORM.GOVERNANCE.COST_CENTER = 'sandbox' TO WAREHOUSE SANDBOX_WH;
ATTACH TAG PLATFORM.GOVERNANCE.COST_CENTER = 'platform' TO WAREHOUSE ADMIN_WH;

-- The core deployer applies these policies and tags to the core layers.
GRANT USAGE ON SCHEMA PLATFORM.GOVERNANCE TO ROLE CORE_DEPLOYER;
GRANT USAGE ON SCHEMA PLATFORM.GOVERNANCE TO ROLE PROVISIONER;
GRANT SELECT ON TABLE PLATFORM.GOVERNANCE.ROLE_STATE_ACCESS TO ROLE CORE_DEPLOYER;
