-- =============================================================================
-- SIGNUP_APP post-deploy: what DEFINE STREAMLIT cannot declare yet.
-- Run after each `EXECUTE DCM PROJECT PLATFORM.DCM.SIGNUP_APP DEPLOY`.
-- =============================================================================
USE ROLE SIGNUP_APP_ROLE;

-- Snowflake's PyPI mirror, so the container runtime can install Streamlit 1.53+
-- (needed to embed the app in an external page). Restarts the app.
ALTER STREAMLIT PLATFORM.SIGNUP.SIGNUP_APP SET ARTIFACT_REPOSITORIES = (snowflake.snowpark.pypi_shared_repository);
