-- =============================================================================
-- Snowhouse side of the sign-up page. Run on Snowhouse
-- (SFCOGSOPS-SNOWHOUSE_AWS_US_WEST_2, connection snowhouse_mfp), not on
-- RETAIL_APJ_AWS. NOT RUN YET.
--
-- Order: bootstrap/10_signup_embedding.sql step 1 on RETAIL_APJ_AWS (SIGNUP_SVC and
-- its public key), then this file, then `snow app deploy -c snowhouse_mfp` from
-- this folder, then bootstrap/10 step 3 with the app's URL.
-- =============================================================================

-- 1. Egress to RETAIL_APJ_AWS only: the app calls its REST API to mint embed URLs.
CREATE NETWORK RULE IF NOT EXISTS TEMP.JARCHEN_APP.SIGNUP_RETAIL_APJ_AWS_EGRESS
    MODE = EGRESS
    TYPE = HOST_PORT
    VALUE_LIST = ('sfseapac-retail_apj_aws.snowflakecomputing.com:443')
    COMMENT = 'Sign-up page (SIGNUP_EMBED_HOST) to SFSEAPAC-RETAIL_APJ_AWS, to mint embed URLs.';

-- 2. SIGNUP_SVC's private key (unencrypted PKCS#8; the secret is the protection).
--    Paste the whole .p8, BEGIN/END lines included, then delete the local file.
CREATE SECRET IF NOT EXISTS TEMP.JARCHEN_APP.SIGNUP_SVC_KEY
    TYPE = GENERIC_STRING
    SECRET_STRING = '<contents of signup_svc_rsa_key.p8>'
    COMMENT = 'SFSEAPAC-RETAIL_APJ_AWS user SIGNUP_SVC key pair, for SIGNUP_EMBED_HOST.';

-- 3. Needs CREATE INTEGRATION on Snowhouse, which a Snowhouse admin holds: ask
--    them to run this and grant usage to the role that deploys the app.
CREATE EXTERNAL ACCESS INTEGRATION IF NOT EXISTS SIGNUP_RETAIL_APJ_AWS_EAI
    ALLOWED_NETWORK_RULES = (TEMP.JARCHEN_APP.SIGNUP_RETAIL_APJ_AWS_EGRESS)
    ENABLED = TRUE
    COMMENT = 'Sign-up page for the Baby Mart demo platform: HTTPS to sfseapac-retail_apj_aws only.';
GRANT USAGE ON INTEGRATION SIGNUP_RETAIL_APJ_AWS_EAI TO ROLE SALES_ENGINEER;

-- 4. After the first deploy: the app's URL (set it as PARENT_ORIGIN in app.yml and
--    redeploy), and who can open it.
-- DESCRIBE APPLICATION SERVICE TEMP.JARCHEN_APP.SIGNUP_EMBED_HOST;
-- GRANT USAGE ON APPLICATION SERVICE TEMP.JARCHEN_APP.SIGNUP_EMBED_HOST TO ROLE <role every SE holds>;
