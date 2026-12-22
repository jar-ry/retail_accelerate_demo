-- =============================================================================
-- Sign-up embedding: the steps that need decisions first. NOT RUN YET.
--
-- Run as ACCOUNTADMIN once you have chosen where the sign-up page is hosted
-- (demo-platform/apps/embed-host/server.mjs) and generated its key pair:
--   openssl genrsa 2048 | openssl pkcs8 -topk8 -v2 aes-256-cbc -inform PEM -out signup_svc_rsa_key.p8
--   openssl rsa -in signup_svc_rsa_key.p8 -pubout -out signup_svc_rsa_key.pub
-- Keep the .p8 in the host's secret store; never commit it.
-- =============================================================================
USE ROLE ACCOUNTADMIN;

-- 1. The service user the embed host signs in as. It holds only SIGNUP_APP_ROLE,
--    which can mint embed URLs for the sign-up app and call REQUEST_ACCESS.
CREATE USER IF NOT EXISTS SIGNUP_SVC
    TYPE = SERVICE
    DEFAULT_ROLE = SIGNUP_APP_ROLE
    COMMENT = 'Embed host for the sign-up app (demo-platform/apps/embed-host). Mints embed URLs only.';
GRANT ROLE SIGNUP_APP_ROLE TO USER SIGNUP_SVC;
ALTER USER SIGNUP_SVC SET RSA_PUBLIC_KEY = '<contents of signup_svc_rsa_key.pub, without the BEGIN/END lines>';

-- 2. Optional but recommended: only the embed host's egress IPs may use it.
-- CREATE NETWORK RULE PLATFORM.ADMIN.SIGNUP_HOST_EGRESS MODE = INGRESS TYPE = IPV4 VALUE_LIST = ('<host egress CIDR>');
-- CREATE NETWORK POLICY SIGNUP_SVC_POLICY ALLOWED_NETWORK_RULE_LIST = ('PLATFORM.ADMIN.SIGNUP_HOST_EGRESS');
-- ALTER USER SIGNUP_SVC SET NETWORK_POLICY = SIGNUP_SVC_POLICY;

-- 3. The external origin the page is served from (exact https origin; localhost
--    over http is allowed for testing).
ALTER ACCOUNT SET STREAMLIT_EMBEDDING_CONTROLS = $$
allowed_embedding_domains:
  - https://<your-host>
  - http://localhost:3000
$$;
