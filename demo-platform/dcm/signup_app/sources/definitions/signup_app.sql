-- =============================================================================
-- The sign-up app. Embedded in an external page for people without a Snowflake
-- login yet (the "viewers without a Snowflake account" model): a small backend
-- holding the SIGNUP_SVC credential mints a one-time embed URL per visit under
-- SIGNUP_APP_ROLE (see apps/embed-host). The app can only call REQUEST_ACCESS.
-- DEFINE STREAMLIT can't set ARTIFACT_REPOSITORIES yet: post_deploy.sql attaches
-- Snowflake's PyPI mirror, which installs Streamlit 1.53+ (needed to embed).
-- =============================================================================

DEFINE SCHEMA PLATFORM.SIGNUP
    COMMENT = 'The embedded sign-up app, owned by SIGNUP_APP_ROLE.';

DEFINE STREAMLIT PLATFORM.SIGNUP.SIGNUP_APP
    FROM 'asset://signup_app/'
    MAIN_FILE = 'streamlit_app.py'
    QUERY_WAREHOUSE = {{ admin_wh }}
    COMPUTE_POOL = {{ compute_pool }}
    RUNTIME_NAME = 'SYSTEM$ST_CONTAINER_RUNTIME_PY3_11'
    TITLE = 'Baby Mart demo platform: sign up'
    COMMENT = 'Embedded sign-up page for account teams. Can only call PLATFORM.ADMIN.REQUEST_ACCESS.';

-- Owning an app does not include EMBED: grant it explicitly, so this role can
-- mint embed URLs for its own app and nothing else.
GRANT EMBED ON STREAMLIT PLATFORM.SIGNUP.SIGNUP_APP TO ROLE SIGNUP_APP_ROLE;

-- Platform admins can open the app in Snowsight to test it.
GRANT USAGE ON SCHEMA PLATFORM.SIGNUP TO ROLE PROVISIONER;
GRANT USAGE ON STREAMLIT PLATFORM.SIGNUP.SIGNUP_APP TO ROLE PROVISIONER;
