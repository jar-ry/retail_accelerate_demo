-- =============================================================================
-- Operations: run history, data-quality gate results, fork and cleanup logs.
-- Written by the pipeline (CORE_DEPLOYER), the fork tools (the calling user)
-- and the TMP cleanup task.
-- =============================================================================

DEFINE SCHEMA PLATFORM.OPS
    WITH MANAGED ACCESS
    COMMENT = 'Pipeline runs, data-quality gate results, fork and cleanup logs.';

DEFINE TABLE PLATFORM.OPS.PIPELINE_RUN (
    RUN_GROUP_ID  VARCHAR NOT NULL COMMENT 'Task graph run group id (one row per graph run).',
    GRAPH_NAME    VARCHAR,
    STARTED_AT    TIMESTAMP_LTZ,
    FINISHED_AT   TIMESTAMP_LTZ,
    STATUS        VARCHAR COMMENT 'SUCCEEDED or FAILED, from the latest attempt of each task.',
    FAILED_TASKS  ARRAY,
    BUSINESS_DATE DATE COMMENT 'Business date the drip added in this run.',
    DETAILS       VARIANT
)
COMMENT = 'One row per run of the core pipeline, written by its finalizer.';

DEFINE TABLE PLATFORM.OPS.PIPELINE_STEP_LOG (
    RUN_GROUP_ID  VARCHAR,
    STEP          VARCHAR,
    LOGGED_AT     TIMESTAMP_LTZ DEFAULT CURRENT_TIMESTAMP(),
    STATUS        VARCHAR,
    ROWS_AFFECTED NUMBER,
    MESSAGE       VARCHAR
)
COMMENT = 'What each pipeline step did, per run.';

DEFINE TABLE PLATFORM.OPS.DQ_RESULT (
    RUN_GROUP_ID           VARCHAR COMMENT 'Pipeline run, or MANUAL-<timestamp> for an ad-hoc check.',
    STAGE                  VARCHAR COMMENT 'BRONZE, SILVER or GOLD gate.',
    CHECKED_AT             TIMESTAMP_LTZ,
    TABLE_FQN              VARCHAR,
    METRIC_NAME            VARCHAR,
    COLUMNS                VARCHAR,
    EXPECTATION_NAME       VARCHAR,
    EXPECTATION_EXPRESSION VARCHAR,
    VALUE                  VARIANT,
    VIOLATED               BOOLEAN,
    BLOCKING               BOOLEAN COMMENT 'FALSE for expectations named WARN_*: reported, never stop the pipeline.'
)
COMMENT = 'Expectation results from the pipeline data-quality gates.';

DEFINE TABLE PLATFORM.OPS.FORK_LOG (
    FORKED_AT       TIMESTAMP_LTZ DEFAULT CURRENT_TIMESTAMP(),
    USER_NAME       VARCHAR DEFAULT CURRENT_USER(),
    ROLE_NAME       VARCHAR DEFAULT CURRENT_ROLE(),
    TARGET_DATABASE VARCHAR,
    SCOPE           VARCHAR COMMENT 'GOLD or ALL.',
    DETAILS         VARIANT
)
COMMENT = 'Every fork of the core into a sandbox (PLATFORM.TOOLS.FORK_GOLD / FORK_ALL).';

DEFINE TABLE PLATFORM.OPS.TMP_CLEANUP_LOG (
    RUN_AT        TIMESTAMP_LTZ DEFAULT CURRENT_TIMESTAMP(),
    SCHEMA_NAME   VARCHAR,
    OWNER         VARCHAR,
    LAST_ACTIVITY TIMESTAMP_LTZ,
    ACTION        VARCHAR
)
COMMENT = 'Schemas the nightly TMP cleanup dropped or kept.';

DEFINE VIEW PLATFORM.OPS.PIPELINE_HEALTH
    COMMENT = 'Last 30 pipeline runs with their gate results.'
AS
SELECT r.RUN_GROUP_ID, r.STARTED_AT, r.FINISHED_AT, r.STATUS, r.BUSINESS_DATE, r.FAILED_TASKS,
       COALESCE(q.EXPECTATIONS_CHECKED, 0) AS EXPECTATIONS_CHECKED,
       COALESCE(q.BLOCKING_FAILURES, 0) AS BLOCKING_FAILURES,
       COALESCE(q.WARNINGS, 0) AS WARNINGS
FROM PLATFORM.OPS.PIPELINE_RUN r
LEFT JOIN (
    SELECT RUN_GROUP_ID,
           COUNT(*) AS EXPECTATIONS_CHECKED,
           COUNT_IF(VIOLATED AND BLOCKING) AS BLOCKING_FAILURES,
           COUNT_IF(VIOLATED AND NOT BLOCKING) AS WARNINGS
    FROM PLATFORM.OPS.DQ_RESULT
    GROUP BY RUN_GROUP_ID
) q ON q.RUN_GROUP_ID = r.RUN_GROUP_ID
ORDER BY r.STARTED_AT DESC
LIMIT 30;

GRANT USAGE ON SCHEMA PLATFORM.OPS TO ROLE CORE_DEPLOYER;
{% for t in ['PIPELINE_RUN', 'PIPELINE_STEP_LOG', 'DQ_RESULT'] %}
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE PLATFORM.OPS.{{ t }} TO ROLE CORE_DEPLOYER;
{% endfor %}
GRANT SELECT ON VIEW PLATFORM.OPS.PIPELINE_HEALTH TO ROLE CORE_DEPLOYER;

-- Fork tools run with the caller's rights, so the user writes their own log row.
GRANT USAGE ON SCHEMA PLATFORM.OPS TO ROLE DEMO_USER;
GRANT INSERT ON TABLE PLATFORM.OPS.FORK_LOG TO ROLE DEMO_USER;
GRANT SELECT ON VIEW PLATFORM.OPS.PIPELINE_HEALTH TO ROLE DEMO_USER;

GRANT USAGE ON SCHEMA PLATFORM.OPS TO ROLE PROVISIONER;
GRANT SELECT ON TABLE PLATFORM.OPS.FORK_LOG TO ROLE PROVISIONER;
GRANT SELECT ON TABLE PLATFORM.OPS.PIPELINE_RUN TO ROLE PROVISIONER;   -- for the daily digest
