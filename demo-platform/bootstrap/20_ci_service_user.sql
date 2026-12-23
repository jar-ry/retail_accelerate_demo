-- =============================================================================
-- CI/CD: two GitHub Actions service users (OIDC, no stored secret). Run once as
-- ACCOUNTADMIN, after the GitHub environment "retail-apj-aws" exists (main
-- only, required reviewer) and the repository's OIDC subject is the repository
-- plus the job's context:
--
--   gh api -X PUT repos/jar-ry/retail_accelerate_demo/actions/oidc/customization/sub \
--     -F use_default=false -f 'include_claim_keys[]=repo' -f 'include_claim_keys[]=context'
--
-- GitHub then presents repo:jar-ry/retail_accelerate_demo:pull_request to
-- pull-request jobs, and ...:environment:retail-apj-aws only to a job the
-- environment let through. A pull request, or a workflow pushed on any branch,
-- can at most plan: SVC_GITHUB_PLAN holds PLAN on each project and a scratch
-- stage of its own. SVC_GITHUB_DEPLOY holds the project owner roles. GitHub
-- issues no OIDC token to pull requests from forks. Neither user can deploy
-- PLATFORM (owned by PLATFORM_ADMIN).
-- =============================================================================
USE ROLE ACCOUNTADMIN;

-- Plans. PLAN runs with the project owner's privileges, so the planner needs
-- nothing else on the projects.
CREATE ROLE IF NOT EXISTS CI_PLANNER COMMENT = 'GitHub Actions pull requests: plans the demo platform DCM projects.';
GRANT ROLE CI_PLANNER TO ROLE PLATFORM_ADMIN;
GRANT USAGE ON WAREHOUSE ADMIN_WH TO ROLE CI_PLANNER;
GRANT USAGE ON DATABASE PLATFORM TO ROLE CI_PLANNER;
GRANT USAGE ON SCHEMA PLATFORM.DCM TO ROLE CI_PLANNER;
GRANT PLAN ON DCM PROJECT PLATFORM.DCM.PLATFORM      TO ROLE CI_PLANNER;
GRANT PLAN ON DCM PROJECT PLATFORM.DCM.RETAIL_CORE   TO ROLE CI_PLANNER;
GRANT PLAN ON DCM PROJECT PLATFORM.DCM.RETAIL_GOVERN TO ROLE CI_PLANNER;
GRANT PLAN ON DCM PROJECT PLATFORM.DCM.RETAIL_SERVE  TO ROLE CI_PLANNER;
GRANT PLAN ON DCM PROJECT PLATFORM.DCM.ONBOARDING    TO ROLE CI_PLANNER;
GRANT PLAN ON DCM PROJECT PLATFORM.DCM.SIGNUP_APP    TO ROLE CI_PLANNER;

-- Deploys run as each project's owner role, so CI holds them.
CREATE ROLE IF NOT EXISTS CI_DEPLOYER COMMENT = 'GitHub Actions deploys (environment retail-apj-aws): the demo platform DCM and dbt projects.';
GRANT ROLE CI_DEPLOYER TO ROLE PLATFORM_ADMIN;
GRANT ROLE CORE_DEPLOYER   TO ROLE CI_DEPLOYER;
GRANT ROLE PROVISIONER     TO ROLE CI_DEPLOYER;
GRANT ROLE SIGNUP_APP_ROLE TO ROLE CI_DEPLOYER;
GRANT USAGE ON WAREHOUSE ADMIN_WH TO ROLE CI_DEPLOYER;

CREATE USER IF NOT EXISTS SVC_GITHUB_PLAN
    TYPE = SERVICE
    DEFAULT_ROLE = CI_PLANNER
    DEFAULT_WAREHOUSE = ADMIN_WH
    COMMENT = 'GitHub Actions pull-request plans for jar-ry/retail_accelerate_demo (OIDC)'
    WORKLOAD_IDENTITY = (
        TYPE = OIDC
        ISSUER = 'https://token.actions.githubusercontent.com'
        SUBJECT = 'repo:jar-ry/retail_accelerate_demo:pull_request'
    );
GRANT ROLE CI_PLANNER TO USER SVC_GITHUB_PLAN;

CREATE USER IF NOT EXISTS SVC_GITHUB_DEPLOY
    TYPE = SERVICE
    DEFAULT_ROLE = CI_DEPLOYER
    DEFAULT_WAREHOUSE = ADMIN_WH
    COMMENT = 'GitHub Actions deploys (environment retail-apj-aws) for jar-ry/retail_accelerate_demo (OIDC)'
    WORKLOAD_IDENTITY = (
        TYPE = OIDC
        ISSUER = 'https://token.actions.githubusercontent.com'
        SUBJECT = 'repo:jar-ry/retail_accelerate_demo:environment:retail-apj-aws'
    );
GRANT ROLE CI_DEPLOYER TO USER SVC_GITHUB_DEPLOY;

-- Project sources. Plans go to a stage of their own, which nothing deploys
-- from, so a pull request can't change the copies the deploys and the
-- runbook's manual route use. The owners read it when PLAN runs as them.
USE ROLE PLATFORM_ADMIN;
CREATE STAGE IF NOT EXISTS PLATFORM.DCM.CI_PLANS
  DIRECTORY = (ENABLE = TRUE)
  COMMENT = 'Pull-request copies of the DCM project sources: planned, then removed. Nothing deploys from here.';
GRANT READ, WRITE ON STAGE PLATFORM.DCM.CI_PLANS TO ROLE CI_PLANNER;
GRANT READ ON STAGE PLATFORM.DCM.CI_PLANS TO ROLE CORE_DEPLOYER;
GRANT READ ON STAGE PLATFORM.DCM.CI_PLANS TO ROLE PROVISIONER;
GRANT READ ON STAGE PLATFORM.DCM.CI_PLANS TO ROLE SIGNUP_APP_ROLE;
GRANT READ, WRITE ON STAGE PLATFORM.DCM.SOURCES TO ROLE CI_DEPLOYER;
