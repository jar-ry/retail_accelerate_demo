-- =============================================================================
-- Snowsight Git workspace for this repository (run as ACCOUNTADMIN). Safe to re-run.
--
-- A Git workspace belongs to the user who creates it and is created in Snowsight
-- only, so this file holds the account-level half: the API integration the
-- "From Git repository" dialog needs. It uses the Snowflake GitHub App, so each
-- user signs in to GitHub from the dialog and can pull, commit and push; no token
-- is stored in Snowflake.
--
-- Then, with PLATFORM_ADMIN selected in the Snowsight user menu, open
--   https://app.snowflake.com/sfseapac/retail_apj_aws/#/workspaces?action=create_workspace_from_git_repo&remoteUrl=https%3A%2F%2Fgithub.com%2Fjar-ry%2Fretail_accelerate_demo&workspaceName=retail_accelerate_demo&apiIntegration=GITHUB_RETAIL_ACCELERATE_DEMO&authType=OAUTH
-- select Sign in, authorize the Snowflake GitHub App for this repository (read
-- and write access to code), then Create. The one workspace holds every DCM
-- project (demo-platform/dcm/*) and the dbt project (demo-platform/dbt/retail).
-- main is protected: push to a branch and open a pull request.
-- =============================================================================
USE ROLE ACCOUNTADMIN;

CREATE API INTEGRATION IF NOT EXISTS GITHUB_RETAIL_ACCELERATE_DEMO
    API_PROVIDER = git_https_api
    API_ALLOWED_PREFIXES = ('https://github.com/jar-ry/retail_accelerate_demo')
    API_USER_AUTHENTICATION = (TYPE = SNOWFLAKE_GITHUB_APP)
    ENABLED = TRUE
    COMMENT = 'Snowsight Git workspaces for github.com/jar-ry/retail_accelerate_demo (Snowflake GitHub App sign-in).';

GRANT USAGE ON INTEGRATION GITHUB_RETAIL_ACCELERATE_DEMO TO ROLE PLATFORM_ADMIN;
