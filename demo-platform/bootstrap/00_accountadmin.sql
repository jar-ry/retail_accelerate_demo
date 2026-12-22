-- =============================================================================
-- RETAIL_APJ_AWS demo platform: one-time account bootstrap (run as ACCOUNTADMIN)
-- =============================================================================
-- Everything here is account-level and must exist before the DCM projects can
-- deploy: the platform's roles and their hierarchy, account privileges, the
-- warehouses (tied to resource monitors, which only ACCOUNTADMIN can create or
-- assign), the email integration, the account feature flags, and the PLATFORM
-- database that hosts the DCM project objects.
--
-- Safe to re-run: every statement is IF NOT EXISTS, ALTER or an idempotent GRANT.
--
-- Left untouched on purpose: the account's existing security baseline (network
-- and authentication policies, and the service users that manage them).
--
--   snow sql -c sfseapac-retail_apj_aws -f demo-platform/bootstrap/00_accountadmin.sql
-- =============================================================================

USE ROLE ACCOUNTADMIN;

-- -----------------------------------------------------------------------------
-- 1. Roles
--
--    ACCOUNTADMIN  break-glass only
--      └─ PLATFORM_ADMIN   near-ACCOUNTADMIN for day-to-day work (Jarry only)
--           ├─ SYSADMIN, SECURITYADMIN (inherited)
--           ├─ CORE_DEPLOYER   the only role that can change the core demo assets
--           ├─ PROVISIONER     creates users, their sandbox role and database
--           │    └─ SBX_<USER>  (granted at provisioning) ── DEMO_USER
--           └─ SIGNUP_APP_ROLE the embedded sign-up app's service role
-- -----------------------------------------------------------------------------
CREATE ROLE IF NOT EXISTS PLATFORM_ADMIN  COMMENT = 'Near-ACCOUNTADMIN for running the demo platform. Granted to the platform owner only.';
CREATE ROLE IF NOT EXISTS CORE_DEPLOYER   COMMENT = 'Owns and deploys the core demo assets (RETAIL_BRONZE/SILVER/GOLD, pipeline, AI layer). The only role that can change them.';
CREATE ROLE IF NOT EXISTS PROVISIONER     COMMENT = 'Creates account-team users, their SBX_<USER> role and sandbox database. Runs the sign-up provisioning task.';
CREATE ROLE IF NOT EXISTS DEMO_USER       COMMENT = 'Base role for every account-team user: read the core layers, use SANDBOX_WH, build in TMP and their own sandbox.';
CREATE ROLE IF NOT EXISTS SIGNUP_APP_ROLE COMMENT = 'Role of the embedded sign-up app service user. Can only submit an access request.';

GRANT ROLE SYSADMIN        TO ROLE PLATFORM_ADMIN;
GRANT ROLE SECURITYADMIN   TO ROLE PLATFORM_ADMIN;
GRANT ROLE PLATFORM_ADMIN  TO ROLE ACCOUNTADMIN;
GRANT ROLE CORE_DEPLOYER   TO ROLE PLATFORM_ADMIN;
GRANT ROLE PROVISIONER     TO ROLE PLATFORM_ADMIN;
GRANT ROLE SIGNUP_APP_ROLE TO ROLE PLATFORM_ADMIN;
GRANT ROLE PLATFORM_ADMIN  TO USER JARCHEN;

-- The provisioner grants DEMO_USER to each new SBX_<USER> role, so it owns it.
GRANT OWNERSHIP ON ROLE DEMO_USER TO ROLE PROVISIONER COPY CURRENT GRANTS;

-- -----------------------------------------------------------------------------
-- 2. Account privileges
-- -----------------------------------------------------------------------------
-- PLATFORM_ADMIN: what SYSADMIN + SECURITYADMIN don't already give it.
GRANT CREATE INTEGRATION, EXECUTE TASK, EXECUTE MANAGED TASK, EXECUTE ALERT,
      APPLY MASKING POLICY, APPLY ROW ACCESS POLICY, APPLY TAG,
      EXECUTE DATA METRIC FUNCTION, MONITOR USAGE, MONITOR EXECUTION, MANAGE WAREHOUSES
  ON ACCOUNT TO ROLE PLATFORM_ADMIN;
GRANT IMPORTED PRIVILEGES ON DATABASE SNOWFLAKE TO ROLE PLATFORM_ADMIN;
GRANT DATABASE ROLE SNOWFLAKE.CORTEX_SENSE_BUILDER TO ROLE PLATFORM_ADMIN;

-- CORE_DEPLOYER: create the layer databases, run the pipeline, govern the core,
-- and own the shared RETAIL ontology domain built over the gold semantic views.
GRANT CREATE DATABASE, EXECUTE TASK, EXECUTE MANAGED TASK,
      APPLY MASKING POLICY, APPLY ROW ACCESS POLICY, APPLY TAG,
      EXECUTE DATA METRIC FUNCTION, CREATE ONTOLOGY DOMAIN
  ON ACCOUNT TO ROLE CORE_DEPLOYER;
GRANT DATABASE ROLE SNOWFLAKE.CORTEX_SENSE_BUILDER TO ROLE CORE_DEPLOYER;

-- PROVISIONER: users, roles and sandbox databases, and nothing else. Its
-- provisioning task is serverless, and it tags the sandbox databases it creates.
GRANT CREATE USER, CREATE ROLE, CREATE DATABASE, EXECUTE TASK ON ACCOUNT TO ROLE PROVISIONER;
GRANT EXECUTE MANAGED TASK, APPLY TAG ON ACCOUNT TO ROLE PROVISIONER;

-- DEMO_USER: build data-quality checks and tasks in their own sandbox, and
-- build their own Cortex Sense context (only ACCOUNTADMIN can grant this role)
-- and ontology domain. A domain is created by the primary role, which is the
-- user's SBX_<USER> role (it inherits DEMO_USER).
GRANT EXECUTE DATA METRIC FUNCTION, EXECUTE TASK, CREATE ONTOLOGY DOMAIN ON ACCOUNT TO ROLE DEMO_USER;
GRANT DATABASE ROLE SNOWFLAKE.CORTEX_SENSE_BUILDER TO ROLE DEMO_USER;

-- -----------------------------------------------------------------------------
-- 3. Resource monitors and warehouses (only ACCOUNTADMIN can assign a monitor,
--    so the warehouses live here rather than in a DCM project). Quotas are
--    monthly credits; adjust with ALTER RESOURCE MONITOR ... SET CREDIT_QUOTA.
-- -----------------------------------------------------------------------------
CREATE RESOURCE MONITOR IF NOT EXISTS CORE_RM    WITH CREDIT_QUOTA = 300 FREQUENCY = MONTHLY START_TIMESTAMP = IMMEDIATELY;
CREATE RESOURCE MONITOR IF NOT EXISTS SERVE_RM   WITH CREDIT_QUOTA = 200 FREQUENCY = MONTHLY START_TIMESTAMP = IMMEDIATELY;
CREATE RESOURCE MONITOR IF NOT EXISTS SANDBOX_RM WITH CREDIT_QUOTA = 300 FREQUENCY = MONTHLY START_TIMESTAMP = IMMEDIATELY;
ALTER RESOURCE MONITOR CORE_RM    SET TRIGGERS ON 50 PERCENT DO NOTIFY ON 75 PERCENT DO NOTIFY ON 90 PERCENT DO NOTIFY ON 100 PERCENT DO SUSPEND ON 110 PERCENT DO SUSPEND_IMMEDIATE;
ALTER RESOURCE MONITOR SERVE_RM   SET TRIGGERS ON 50 PERCENT DO NOTIFY ON 75 PERCENT DO NOTIFY ON 90 PERCENT DO NOTIFY ON 100 PERCENT DO SUSPEND ON 110 PERCENT DO SUSPEND_IMMEDIATE;
ALTER RESOURCE MONITOR SANDBOX_RM SET TRIGGERS ON 50 PERCENT DO NOTIFY ON 75 PERCENT DO NOTIFY ON 90 PERCENT DO NOTIFY ON 100 PERCENT DO SUSPEND ON 110 PERCENT DO SUSPEND_IMMEDIATE;
-- Notifications go to account admins who enable them in Snowsight (Settings >
-- Notifications). NOTIFY_USERS can add others once their email is verified.
-- The owner's dashboard shows quota use.
GRANT MONITOR ON RESOURCE MONITOR CORE_RM    TO ROLE PLATFORM_ADMIN;
GRANT MONITOR ON RESOURCE MONITOR SERVE_RM   TO ROLE PLATFORM_ADMIN;
GRANT MONITOR ON RESOURCE MONITOR SANDBOX_RM TO ROLE PLATFORM_ADMIN;

CREATE WAREHOUSE IF NOT EXISTS ADMIN_WH     WAREHOUSE_SIZE = XSMALL AUTO_SUSPEND = 60 AUTO_RESUME = TRUE INITIALLY_SUSPENDED = TRUE
  COMMENT = 'Platform admin, provisioning and housekeeping tasks.';
CREATE WAREHOUSE IF NOT EXISTS LOAD_WH      WAREHOUSE_SIZE = XSMALL AUTO_SUSPEND = 60 AUTO_RESUME = TRUE INITIALLY_SUSPENDED = TRUE
  COMMENT = 'Bronze: data generators, COPY INTO and pipes.';
CREATE WAREHOUSE IF NOT EXISTS TRANSFORM_WH WAREHOUSE_SIZE = SMALL  AUTO_SUSPEND = 60 AUTO_RESUME = TRUE INITIALLY_SUSPENDED = TRUE
  COMMENT = 'Silver and gold: dbt runs and tests.';
CREATE WAREHOUSE IF NOT EXISTS SERVE_WH     WAREHOUSE_SIZE = XSMALL AUTO_SUSPEND = 60 AUTO_RESUME = TRUE INITIALLY_SUSPENDED = TRUE
  MIN_CLUSTER_COUNT = 1 MAX_CLUSTER_COUNT = 3 SCALING_POLICY = STANDARD
  COMMENT = 'Consumption: agents, semantic views, Cortex Search and apps on the core.';
CREATE WAREHOUSE IF NOT EXISTS SANDBOX_WH   WAREHOUSE_SIZE = XSMALL AUTO_SUSPEND = 60 AUTO_RESUME = TRUE INITIALLY_SUSPENDED = TRUE
  MIN_CLUSTER_COUNT = 1 MAX_CLUSTER_COUNT = 4 SCALING_POLICY = STANDARD
  COMMENT = 'Shared by every account-team user for their sandbox and TMP work.';

ALTER WAREHOUSE ADMIN_WH     SET RESOURCE_MONITOR = CORE_RM;
ALTER WAREHOUSE LOAD_WH      SET RESOURCE_MONITOR = CORE_RM;
ALTER WAREHOUSE TRANSFORM_WH SET RESOURCE_MONITOR = CORE_RM;
ALTER WAREHOUSE SERVE_WH     SET RESOURCE_MONITOR = SERVE_RM;
ALTER WAREHOUSE SANDBOX_WH   SET RESOURCE_MONITOR = SANDBOX_RM;

-- A statement that runs away in a sandbox is cut off after 30 minutes.
ALTER WAREHOUSE SANDBOX_WH SET STATEMENT_TIMEOUT_IN_SECONDS = 1800;

GRANT OWNERSHIP ON WAREHOUSE ADMIN_WH     TO ROLE PLATFORM_ADMIN COPY CURRENT GRANTS;
GRANT OWNERSHIP ON WAREHOUSE LOAD_WH      TO ROLE PLATFORM_ADMIN COPY CURRENT GRANTS;
GRANT OWNERSHIP ON WAREHOUSE TRANSFORM_WH TO ROLE PLATFORM_ADMIN COPY CURRENT GRANTS;
GRANT OWNERSHIP ON WAREHOUSE SERVE_WH     TO ROLE PLATFORM_ADMIN COPY CURRENT GRANTS;
GRANT OWNERSHIP ON WAREHOUSE SANDBOX_WH   TO ROLE PLATFORM_ADMIN COPY CURRENT GRANTS;

GRANT USAGE, MONITOR ON WAREHOUSE LOAD_WH      TO ROLE CORE_DEPLOYER;
GRANT USAGE, MONITOR ON WAREHOUSE TRANSFORM_WH TO ROLE CORE_DEPLOYER;
GRANT USAGE, MONITOR ON WAREHOUSE SERVE_WH     TO ROLE CORE_DEPLOYER;
GRANT USAGE, MONITOR ON WAREHOUSE ADMIN_WH     TO ROLE CORE_DEPLOYER;
GRANT USAGE          ON WAREHOUSE ADMIN_WH     TO ROLE PROVISIONER;
GRANT USAGE          ON WAREHOUSE SANDBOX_WH   TO ROLE DEMO_USER;
GRANT USAGE          ON WAREHOUSE SERVE_WH     TO ROLE DEMO_USER;   -- shared core agents run on SERVE_WH
GRANT USAGE          ON WAREHOUSE ADMIN_WH     TO ROLE SIGNUP_APP_ROLE;

-- -----------------------------------------------------------------------------
-- 4. Email notifications (provisioning emails, pipeline failure alerts)
-- -----------------------------------------------------------------------------
CREATE NOTIFICATION INTEGRATION IF NOT EXISTS PLATFORM_EMAIL_INT TYPE = EMAIL ENABLED = TRUE
  COMMENT = 'Sign-up, provisioning and pipeline emails. Sends only to verified user addresses.';
GRANT USAGE ON INTEGRATION PLATFORM_EMAIL_INT TO ROLE PROVISIONER;
GRANT USAGE ON INTEGRATION PLATFORM_EMAIL_INT TO ROLE CORE_DEPLOYER;
GRANT USAGE ON INTEGRATION PLATFORM_EMAIL_INT TO ROLE PLATFORM_ADMIN;

-- -----------------------------------------------------------------------------
-- 5. Account parameters
-- -----------------------------------------------------------------------------
-- Inherited grants: one grant covers current and future objects in a container.
ALTER ACCOUNT SET FEATURE_RBAC_INHERITED_GRANTS = 'ENABLED';

-- Everyone's default clock. Schedules name their timezone explicitly as well.
ALTER ACCOUNT SET TIMEZONE = 'Australia/Melbourne';

-- Cortex Code daily credit caps per user (rolling 24h); only ACCOUNTADMIN can set
-- them, so the default for every user is set here and the owner is exempt.
ALTER ACCOUNT SET CORTEX_CODE_CLI_DAILY_EST_CREDIT_LIMIT_PER_USER       = 20;
ALTER ACCOUNT SET CORTEX_CODE_DESKTOP_DAILY_EST_CREDIT_LIMIT_PER_USER   = 20;
ALTER ACCOUNT SET CORTEX_CODE_SNOWSIGHT_DAILY_EST_CREDIT_LIMIT_PER_USER = 20;
ALTER USER JARCHEN SET CORTEX_CODE_CLI_DAILY_EST_CREDIT_LIMIT_PER_USER       = -1;
ALTER USER JARCHEN SET CORTEX_CODE_DESKTOP_DAILY_EST_CREDIT_LIMIT_PER_USER   = -1;
ALTER USER JARCHEN SET CORTEX_CODE_SNOWSIGHT_DAILY_EST_CREDIT_LIMIT_PER_USER = -1;

-- Daily work runs as PLATFORM_ADMIN, not ACCOUNTADMIN.
ALTER USER JARCHEN SET DEFAULT_ROLE = PLATFORM_ADMIN DEFAULT_WAREHOUSE = ADMIN_WH;

-- The platform emails its owner (pipeline failures, sign-up digest), and
-- SYSTEM$SEND_EMAIL only sends to verified addresses: start verification.
SELECT SYSTEM$START_USER_EMAIL_VERIFICATION('JARCHEN');

-- -----------------------------------------------------------------------------
-- 6. PLATFORM database and the schema that holds the DCM project objects. A DCM
--    project can't define its own parent database or schema, so they start here.
-- -----------------------------------------------------------------------------
CREATE DATABASE IF NOT EXISTS PLATFORM
  DATA_RETENTION_TIME_IN_DAYS = 7
  COMMENT = 'Demo platform control plane: DCM projects, governance, quality, provisioning, ops.';
CREATE SCHEMA IF NOT EXISTS PLATFORM.DCM COMMENT = 'DCM project objects for the platform, core and governance targets.';
GRANT OWNERSHIP ON SCHEMA PLATFORM.DCM TO ROLE PLATFORM_ADMIN COPY CURRENT GRANTS;
GRANT OWNERSHIP ON SCHEMA PLATFORM.PUBLIC TO ROLE PLATFORM_ADMIN COPY CURRENT GRANTS;
GRANT OWNERSHIP ON DATABASE PLATFORM TO ROLE PLATFORM_ADMIN COPY CURRENT GRANTS;

GRANT USAGE ON DATABASE PLATFORM TO ROLE CORE_DEPLOYER;
GRANT CREATE SCHEMA ON DATABASE PLATFORM TO ROLE CORE_DEPLOYER;   -- for PLATFORM.PIPELINE
GRANT USAGE, CREATE DCM PROJECT, CREATE STAGE ON SCHEMA PLATFORM.DCM TO ROLE CORE_DEPLOYER;
GRANT USAGE ON DATABASE PLATFORM TO ROLE PROVISIONER;
GRANT USAGE ON DATABASE PLATFORM TO ROLE DEMO_USER;
GRANT USAGE ON DATABASE PLATFORM TO ROLE SIGNUP_APP_ROLE;

-- The provisioner deploys its own DCM project (PLATFORM.ADMIN, the sign-up app),
-- so everything in it is owned by PROVISIONER without ownership hand-offs.
GRANT CREATE SCHEMA ON DATABASE PLATFORM TO ROLE PROVISIONER;
GRANT USAGE, CREATE DCM PROJECT ON SCHEMA PLATFORM.DCM TO ROLE PROVISIONER;

-- The sign-up app is owned by SIGNUP_APP_ROLE (least privilege for anonymous
-- viewers); the provisioner hands it over, so it must hold that role.
GRANT ROLE SIGNUP_APP_ROLE TO ROLE PROVISIONER;
GRANT USAGE ON COMPUTE POOL SYSTEM_COMPUTE_POOL_CPU TO ROLE SIGNUP_APP_ROLE;

-- Project sources for SQL-driven deploys (EXECUTE DCM PROJECT ... FROM '@...').
CREATE STAGE IF NOT EXISTS PLATFORM.DCM.SOURCES
  DIRECTORY = (ENABLE = TRUE)
  COMMENT = 'DCM and dbt project sources, uploaded with PUT or snow stage copy.';
GRANT OWNERSHIP ON STAGE PLATFORM.DCM.SOURCES TO ROLE PLATFORM_ADMIN COPY CURRENT GRANTS;
GRANT READ ON STAGE PLATFORM.DCM.SOURCES TO ROLE CORE_DEPLOYER;
GRANT READ ON STAGE PLATFORM.DCM.SOURCES TO ROLE PROVISIONER;

-- The sign-up app is its own DCM project owned by SIGNUP_APP_ROLE, in its own
-- schema (PLATFORM.SIGNUP): a Streamlit runs with its owner's rights and its
-- ownership can't be transferred, so the least-privileged role creates it.
GRANT CREATE SCHEMA ON DATABASE PLATFORM TO ROLE SIGNUP_APP_ROLE;
GRANT USAGE, CREATE DCM PROJECT ON SCHEMA PLATFORM.DCM TO ROLE SIGNUP_APP_ROLE;
GRANT READ ON STAGE PLATFORM.DCM.SOURCES TO ROLE SIGNUP_APP_ROLE;

-- -----------------------------------------------------------------------------
-- 7. The three core layer databases. Created here so CORE_DEPLOYER can be given
--    MANAGE GRANTS on exactly these containers, which inherited grants need
--    (owning a container is not enough). The CORE DCM project adopts them.
-- -----------------------------------------------------------------------------
CREATE DATABASE IF NOT EXISTS RETAIL_BRONZE DATA_RETENTION_TIME_IN_DAYS = 1
  COMMENT = 'Baby Mart raw data as each source system lands it (POS, ERP, WMS, PIM, CRM, MARKET, FEEDBACK).';
CREATE DATABASE IF NOT EXISTS RETAIL_SILVER DATA_RETENTION_TIME_IN_DAYS = 1
  COMMENT = 'Baby Mart cleaned, typed, deduplicated and conformed data, built by dbt.';
CREATE DATABASE IF NOT EXISTS RETAIL_GOLD DATA_RETENTION_TIME_IN_DAYS = 7
  COMMENT = 'Baby Mart data products: one schema per domain with its marts, semantic view, search and agent.';
GRANT OWNERSHIP ON DATABASE RETAIL_BRONZE TO ROLE CORE_DEPLOYER COPY CURRENT GRANTS;
GRANT OWNERSHIP ON DATABASE RETAIL_SILVER TO ROLE CORE_DEPLOYER COPY CURRENT GRANTS;
GRANT OWNERSHIP ON DATABASE RETAIL_GOLD   TO ROLE CORE_DEPLOYER COPY CURRENT GRANTS;
GRANT MANAGE GRANTS ON DATABASE RETAIL_BRONZE TO ROLE CORE_DEPLOYER;
GRANT MANAGE GRANTS ON DATABASE RETAIL_SILVER TO ROLE CORE_DEPLOYER;
GRANT MANAGE GRANTS ON DATABASE RETAIL_GOLD   TO ROLE CORE_DEPLOYER;

-- Data-quality results (SNOWFLAKE.LOCAL) for the scorecard and the pipeline gate.
GRANT APPLICATION ROLE SNOWFLAKE.DATA_QUALITY_MONITORING_VIEWER TO ROLE PLATFORM_ADMIN;
GRANT APPLICATION ROLE SNOWFLAKE.DATA_QUALITY_MONITORING_VIEWER TO ROLE CORE_DEPLOYER;

-- Event-table logging at INFO for the platform and the core (procedures, tasks, dbt).
-- The DCM projects declare LOG_LEVEL on their databases, so their owners need
-- the account privilege to set it.
GRANT MODIFY LOG LEVEL, MODIFY TRACE LEVEL ON ACCOUNT TO ROLE PLATFORM_ADMIN;
GRANT MODIFY LOG LEVEL, MODIFY TRACE LEVEL ON ACCOUNT TO ROLE CORE_DEPLOYER;
ALTER DATABASE PLATFORM      SET LOG_LEVEL = 'INFO';
ALTER DATABASE RETAIL_BRONZE SET LOG_LEVEL = 'INFO';
ALTER DATABASE RETAIL_SILVER SET LOG_LEVEL = 'INFO';
ALTER DATABASE RETAIL_GOLD   SET LOG_LEVEL = 'INFO';
