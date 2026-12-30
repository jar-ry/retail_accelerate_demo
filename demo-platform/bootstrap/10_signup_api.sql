-- =============================================================================
-- Sign-up API: the Vercel function behind the GitHub Pages form
-- (demo-platform/apps/signup-api). Run as ACCOUNTADMIN. No stored secret: the
-- user signs in only with the OIDC token Vercel gives that one project's
-- production deployment (workload identity federation), and its role can do
-- exactly one thing, call PLATFORM.ADMIN.REQUEST_ACCESS. The procedure grants
-- live with the procedure, in dcm/onboarding.
-- =============================================================================
USE ROLE ACCOUNTADMIN;

-- 1. Its own warehouse on a tight budget: each sign-up is one procedure call.
CREATE RESOURCE MONITOR IF NOT EXISTS SIGNUP_RM
    WITH CREDIT_QUOTA = 5 FREQUENCY = MONTHLY START_TIMESTAMP = IMMEDIATELY
    TRIGGERS ON 80 PERCENT DO NOTIFY
             ON 100 PERCENT DO SUSPEND_IMMEDIATE;
GRANT MONITOR ON RESOURCE MONITOR SIGNUP_RM TO ROLE PLATFORM_ADMIN;
CREATE WAREHOUSE IF NOT EXISTS SIGNUP_WH
    WAREHOUSE_SIZE = XSMALL AUTO_SUSPEND = 60 AUTO_RESUME = TRUE INITIALLY_SUSPENDED = TRUE
    MAX_CLUSTER_COUNT = 1 STATEMENT_TIMEOUT_IN_SECONDS = 60
    COMMENT = 'Sign-up API only: one REQUEST_ACCESS call per sign-up.';
ALTER WAREHOUSE SIGNUP_WH SET RESOURCE_MONITOR = SIGNUP_RM;
GRANT OWNERSHIP ON WAREHOUSE SIGNUP_WH TO ROLE PLATFORM_ADMIN COPY CURRENT GRANTS;

CREATE ROLE IF NOT EXISTS SIGNUP_API_ROLE COMMENT = 'Sign-up API (Vercel): can only call PLATFORM.ADMIN.REQUEST_ACCESS.';
GRANT ROLE SIGNUP_API_ROLE TO ROLE PLATFORM_ADMIN;
GRANT USAGE ON WAREHOUSE SIGNUP_WH TO ROLE SIGNUP_API_ROLE;
GRANT USAGE ON DATABASE PLATFORM TO ROLE SIGNUP_API_ROLE;

-- 2. The user, once the Vercel project exists. Vercel's token for a production
--    deployment carries iss https://oidc.vercel.com/<team> (team issuer mode),
--    sub owner:<team>:project:<project>:environment:production and aud
--    https://vercel.com/<team>; <team> is the team slug in its URL. Preview
--    deployments get a different subject, so only production can sign in.
-- CREATE USER IF NOT EXISTS SVC_SIGNUP_API
--     TYPE = SERVICE
--     DEFAULT_ROLE = SIGNUP_API_ROLE
--     DEFAULT_WAREHOUSE = SIGNUP_WH
--     COMMENT = 'Sign-up API: the Vercel function behind https://jar-ry.github.io/retail_accelerate_demo/ (OIDC)'
--     WORKLOAD_IDENTITY = (
--         TYPE = OIDC
--         ISSUER = 'https://oidc.vercel.com/<team>'
--         SUBJECT = 'owner:<team>:project:<project>:environment:production'
--         OIDC_AUDIENCE_LIST = ('https://vercel.com/<team>')
--     );
-- GRANT ROLE SIGNUP_API_ROLE TO USER SVC_SIGNUP_API;
