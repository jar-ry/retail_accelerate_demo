-- =============================================================================
-- TMP: shared scratch space. Every account-team user can create schemas here;
-- no Time Travel, and a nightly task drops schemas idle for tmp_idle_days.
-- =============================================================================

DEFINE DATABASE TMP
    DATA_RETENTION_TIME_IN_DAYS = 0
    COMMENT = 'Shared scratch space. Create your own schema; schemas idle for {{ tmp_idle_days }} days are dropped nightly. No Time Travel.';

GRANT USAGE, CREATE SCHEMA ON DATABASE TMP TO ROLE DEMO_USER;

ATTACH TAG PLATFORM.GOVERNANCE.DATA_LAYER = 'scratch' TO DATABASE TMP;
ATTACH TAG PLATFORM.GOVERNANCE.COST_CENTER = 'sandbox' TO DATABASE TMP;

-- Owner's rights (PLATFORM_ADMIN). Each SBX_<USER> role is granted to
-- PROVISIONER at sign-up, so PLATFORM_ADMIN can drop the schemas users own.
DEFINE PROCEDURE PLATFORM.OPS.CLEAN_TMP(IDLE_DAYS NUMBER, DRY_RUN BOOLEAN)
RETURNS VARIANT
LANGUAGE SQL
COMMENT = 'Drops TMP schemas with no schema or table change for IDLE_DAYS days. DRY_RUN reports without dropping.'
EXECUTE AS OWNER
AS
$$
DECLARE
    dropped NUMBER DEFAULT 0;
    schema_name VARCHAR;
    schema_owner VARCHAR;
    last_activity TIMESTAMP_LTZ;
    stmt VARCHAR;
    idle RESULTSET;
BEGIN
    idle := (
        SELECT s.SCHEMA_NAME, s.SCHEMA_OWNER,
               GREATEST(s.LAST_ALTERED, COALESCE(MAX(t.LAST_ALTERED), s.LAST_ALTERED)) AS LAST_ACTIVITY
        FROM TMP.INFORMATION_SCHEMA.SCHEMATA s
        LEFT JOIN TMP.INFORMATION_SCHEMA.TABLES t ON t.TABLE_SCHEMA = s.SCHEMA_NAME
        WHERE s.SCHEMA_NAME NOT IN ('INFORMATION_SCHEMA', 'PUBLIC')
        GROUP BY s.SCHEMA_NAME, s.SCHEMA_OWNER, s.LAST_ALTERED
        HAVING GREATEST(s.LAST_ALTERED, COALESCE(MAX(t.LAST_ALTERED), s.LAST_ALTERED))
               < DATEADD('day', -1 * :IDLE_DAYS, CURRENT_TIMESTAMP())
    );
    LET c CURSOR FOR idle;
    FOR r IN c DO
        schema_name := r.SCHEMA_NAME;
        schema_owner := r.SCHEMA_OWNER;
        last_activity := r.LAST_ACTIVITY;
        IF (NOT DRY_RUN) THEN
            stmt := 'DROP SCHEMA IF EXISTS TMP."' || REPLACE(schema_name, '"', '""') || '"';
            EXECUTE IMMEDIATE :stmt;
        END IF;
        INSERT INTO PLATFORM.OPS.TMP_CLEANUP_LOG (SCHEMA_NAME, OWNER, LAST_ACTIVITY, ACTION)
            VALUES (:schema_name, :schema_owner, :last_activity, IFF(:DRY_RUN, 'WOULD_DROP', 'DROPPED'));
        dropped := dropped + 1;
    END FOR;
    RETURN OBJECT_CONSTRUCT('schemas_idle', dropped, 'dry_run', DRY_RUN, 'idle_days', IDLE_DAYS);
END;
$$;

DEFINE TASK PLATFORM.OPS.TMP_CLEANUP
    WAREHOUSE = {{ admin_wh }}
    SCHEDULE = 'USING CRON 0 2 * * * {{ timezone }}'
    COMMENT = 'Nightly: drop TMP schemas idle for {{ tmp_idle_days }} days.'
    STARTED
AS
    CALL PLATFORM.OPS.CLEAN_TMP({{ tmp_idle_days }}, FALSE);
