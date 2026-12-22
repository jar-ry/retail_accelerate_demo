-- =============================================================================
-- CI/CD: the GitHub Actions service user (OIDC, no stored secret). Run once as
-- ACCOUNTADMIN, after the GitHub environment "retail-apj-aws" exists and the
-- repository's OIDC subject is set to the repository alone:
--
--   gh api -X PUT repos/jar-ry/retail_accelerate_demo/actions/oidc/customization/sub \
--     -F use_default=false -f 'include_claim_keys[]=repo'
--
-- One user plans pull requests and deploys merges to main, so every job in the
-- repository presents the same subject. GitHub issues no OIDC token to pull
-- requests from forks; the environment's rules (main only, required reviewer)
-- gate the deploy job. It cannot deploy PLATFORM (owned by PLATFORM_ADMIN).
-- =============================================================================
USE ROLE ACCOUNTADMIN;

CREATE ROLE IF NOT EXISTS CI_DEPLOYER COMMENT = 'GitHub Actions: plans and deploys the demo platform DCM and dbt projects.';
GRANT ROLE CI_DEPLOYER TO ROLE PLATFORM_ADMIN;
-- Deploys run as each project's owner role, so CI holds them.
GRANT ROLE CORE_DEPLOYER   TO ROLE CI_DEPLOYER;
GRANT ROLE PROVISIONER     TO ROLE CI_DEPLOYER;
GRANT ROLE SIGNUP_APP_ROLE TO ROLE CI_DEPLOYER;
GRANT USAGE ON WAREHOUSE ADMIN_WH TO ROLE CI_DEPLOYER;

CREATE USER IF NOT EXISTS SVC_GITHUB_ACTIONS
    TYPE = SERVICE
    DEFAULT_ROLE = CI_DEPLOYER
    DEFAULT_WAREHOUSE = ADMIN_WH
    COMMENT = 'GitHub Actions for jar-ry/retail_accelerate_demo (OIDC)'
    WORKLOAD_IDENTITY = (
        TYPE = OIDC
        ISSUER = 'https://token.actions.githubusercontent.com'
        SUBJECT = 'repo:jar-ry/retail_accelerate_demo'
    );
GRANT ROLE CI_DEPLOYER TO USER SVC_GITHUB_ACTIONS;

-- Project sources (plans use a scratch prefix there), and PLAN on PLATFORM.
USE ROLE PLATFORM_ADMIN;
GRANT READ, WRITE ON STAGE PLATFORM.DCM.SOURCES TO ROLE CI_DEPLOYER;
GRANT PLAN ON DCM PROJECT PLATFORM.DCM.PLATFORM TO ROLE CI_DEPLOYER;
