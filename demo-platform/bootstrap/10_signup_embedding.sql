-- =============================================================================
-- Sign-up embedding: the RETAIL_APJ_AWS side of the sign-up page. NOT RUN YET.
--
-- The page (demo-platform/apps/embed-host) runs on Snowhouse as the App Runtime
-- app TEMP.JARCHEN_APP.SIGNUP_EMBED_HOST; the full order is in
-- demo-platform/docs/runbook.md, "The sign-up page on Snowhouse". Run as
-- ACCOUNTADMIN. Generate the key pair first:
--   openssl genrsa 2048 | openssl pkcs8 -topk8 -nocrypt -out signup_svc_rsa_key.p8
--   openssl rsa -in signup_svc_rsa_key.p8 -pubout -out signup_svc_rsa_key.pub
-- The .p8 goes into the Snowhouse secret TEMP.JARCHEN_APP.SIGNUP_SVC_KEY
-- (apps/embed-host/snowhouse_setup.sql); delete it locally after. Never commit it.
-- =============================================================================
USE ROLE ACCOUNTADMIN;

-- 1. The service user the embed host signs in as. It holds only SIGNUP_APP_ROLE,
--    which can mint embed URLs for the sign-up app and call REQUEST_ACCESS.
CREATE USER IF NOT EXISTS SIGNUP_SVC
    TYPE = SERVICE
    DEFAULT_ROLE = SIGNUP_APP_ROLE
    COMMENT = 'Embed host for the sign-up app (demo-platform/apps/embed-host on Snowhouse). Mints embed URLs only.';
GRANT ROLE SIGNUP_APP_ROLE TO USER SIGNUP_SVC;
ALTER USER SIGNUP_SVC SET RSA_PUBLIC_KEY = '<contents of signup_svc_rsa_key.pub, without the BEGIN/END lines>';

-- 2. Optional: only the embed host's egress IPs may use it.
-- CREATE NETWORK RULE PLATFORM.ADMIN.SIGNUP_HOST_EGRESS MODE = INGRESS TYPE = IPV4 VALUE_LIST = ('<host egress CIDR>');
-- CREATE NETWORK POLICY SIGNUP_SVC_POLICY ALLOWED_NETWORK_RULE_LIST = ('PLATFORM.ADMIN.SIGNUP_HOST_EGRESS');
-- ALTER USER SIGNUP_SVC SET NETWORK_POLICY = SIGNUP_SVC_POLICY;

-- 3. After the first Snowhouse deploy: the app's exact https origin (DESCRIBE
--    APPLICATION SERVICE on Snowhouse), the same value as PARENT_ORIGIN in
--    apps/embed-host/app.yml. localhost over http is allowed for testing.
ALTER ACCOUNT SET STREAMLIT_EMBEDDING_CONTROLS = $$
allowed_embedding_domains:
  - https://<signup-embed-host>.snowflakecomputing.app
  - http://localhost:3000
$$;
