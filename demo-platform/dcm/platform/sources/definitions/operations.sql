-- =============================================================================
-- Operations dashboard and alerting for the platform owner.
-- =============================================================================

-- Daily credits by warehouse, with the cost centre each warehouse is tagged with.
DEFINE VIEW PLATFORM.OPS.COST_BY_WAREHOUSE_DAILY
    COMMENT = 'Credits used per warehouse per day (last 90 days), with its PLATFORM.GOVERNANCE.COST_CENTER tag. ACCOUNT_USAGE lags up to 3 hours.'
AS
SELECT
    m.START_TIME::DATE AS USAGE_DATE,
    m.WAREHOUSE_NAME,
    DECODE(m.WAREHOUSE_NAME, 'LOAD_WH', 'core', 'TRANSFORM_WH', 'core', 'SERVE_WH', 'serve',
           'SANDBOX_WH', 'sandbox', 'ADMIN_WH', 'platform', 'other') AS COST_CENTER,
    SUM(m.CREDITS_USED) AS CREDITS_USED,
    SUM(m.CREDITS_USED_COMPUTE) AS CREDITS_COMPUTE,
    SUM(m.CREDITS_USED_CLOUD_SERVICES) AS CREDITS_CLOUD_SERVICES
FROM SNOWFLAKE.ACCOUNT_USAGE.WAREHOUSE_METERING_HISTORY m
WHERE m.START_TIME >= DATEADD('day', -90, CURRENT_DATE())
GROUP BY ALL;

-- Daily credits by service (warehouses, serverless tasks, AI, search, DMFs, ...).
DEFINE VIEW PLATFORM.OPS.COST_BY_SERVICE_DAILY
    COMMENT = 'Credits billed per service type per day (last 90 days): warehouses, serverless tasks, Cortex AI, search, data quality. ACCOUNT_USAGE lags up to 3 hours.'
AS
SELECT USAGE_DATE, SERVICE_TYPE, SUM(CREDITS_BILLED) AS CREDITS_BILLED, SUM(CREDITS_USED) AS CREDITS_USED
FROM SNOWFLAKE.ACCOUNT_USAGE.METERING_DAILY_HISTORY
WHERE USAGE_DATE >= DATEADD('day', -90, CURRENT_DATE())
GROUP BY ALL;

-- The pipeline should finish green once a day. Every 6 hours, email the owner
-- if there has been no successful run for 26 hours.
DEFINE ALERT PLATFORM.OPS.PIPELINE_STALE
    WAREHOUSE = {{ admin_wh }}
    SCHEDULE = 'USING CRON 15 */6 * * * {{ timezone }}'
    COMMENT = 'Emails the owner when the core pipeline has not succeeded for 26 hours.'
    STARTED
    IF (EXISTS (
        SELECT 1 WHERE NOT EXISTS (
            SELECT 1 FROM PLATFORM.OPS.PIPELINE_RUN
            WHERE STATUS = 'SUCCEEDED' AND FINISHED_AT > DATEADD('hour', -26, CURRENT_TIMESTAMP()))))
    THEN
        CALL SYSTEM$SEND_EMAIL(
            'PLATFORM_EMAIL_INT', '{{ owner_email }}',
            '[RETAIL_APJ_AWS] Core pipeline has not succeeded for 26 hours',
            'No successful run of PLATFORM.PIPELINE.DRIP_GRAPH in the last 26 hours. Check PLATFORM.OPS.PIPELINE_HEALTH and SHOW TASK GRAPHS IN SCHEMA PLATFORM.PIPELINE (it may be suspended after repeated failures).');

-- The owner's dashboard: pipeline health, data quality, cost, sandboxes.
DEFINE STREAMLIT PLATFORM.OPS.PLATFORM_DASHBOARD
    FROM 'asset://platform_dashboard/'
    MAIN_FILE = 'streamlit_app.py'
    QUERY_WAREHOUSE = {{ admin_wh }}
    RUNTIME_NAME = 'SYSTEM$WAREHOUSE_RUNTIME'
    TITLE = 'Demo platform: operations'
    COMMENT = 'Pipeline runs, data-quality gates, credits by warehouse and service, sandboxes and sign-ups.';
