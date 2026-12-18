-- ============================================================
-- Unhealthy Stock Management — write-back to Snowflake: the save and reset procedures
--
-- The app never writes the tables directly. Every save goes through
-- SAVE_STOCK_ACTION, so the rules hold whatever calls it -- the app, a script,
-- or someone in a worksheet:
--
--   1. Validated dropdowns: the Level 2 status and the owner must be active
--      values of STATUS_LIST and OWNER_LIST. Level 1 is never stored; it is
--      always looked up from the Level 2 status, so the two cannot disagree.
--      Notes are capped at 500 characters, a due date cannot be in the past.
--   2. Conflict detection: the caller names the ROW_VERSION it read. If the row
--      has moved on since, nothing is written and the reply says who saved it
--      and when, so the user can reload and try again.
--   3. Audit trail: each field that changed gets a row in STOCK_ACTION_AUDIT
--      (old value, new value, who, when, version), in the same transaction as
--      the update. Both happen or neither does.
--
-- RESET_STOCK_ACTIONS puts the actions back to the seed for a rehearsal. It is
-- audited too (source 'reset'): history is never deleted.
--
-- Run after sql/70. Snowhouse only.
-- ============================================================

USE ROLE ACCOUNTADMIN;
USE SCHEMA BABY_MART_DEMO.WRITEBACK;

CREATE OR REPLACE PROCEDURE BABY_MART_DEMO.WRITEBACK.SAVE_STOCK_ACTION(
  P_LOAD_UNIT_ID VARCHAR,
  P_EXPECTED_VERSION NUMBER,
  P_LEVEL2_STATUS VARCHAR,
  P_OWNER VARCHAR,
  P_CM VARCHAR,
  P_NOTES VARCHAR,
  P_WRITE_OFF_REQUESTED BOOLEAN,
  P_ACTION_DUE DATE,
  P_CHANGED_BY VARCHAR
)
RETURNS VARIANT
LANGUAGE SQL
COMMENT = 'Saves one load unit''s stock action: validates against the governed lists, checks the row version, writes the audit trail; returns {ok} or {ok:false, error|conflict}'
EXECUTE AS OWNER
AS
$$
DECLARE
  cur_version NUMBER;
  cur_by VARCHAR;
  cur_at VARCHAR;
  o_status VARCHAR; o_owner VARCHAR; o_cm VARCHAR; o_notes VARCHAR; o_wo BOOLEAN; o_due DATE;
  n_status VARCHAR DEFAULT NULLIF(TRIM(:P_LEVEL2_STATUS), '');
  n_owner VARCHAR DEFAULT NULLIF(TRIM(:P_OWNER), '');
  n_cm VARCHAR DEFAULT NULLIF(TRIM(:P_CM), '');
  n_notes VARCHAR DEFAULT NULLIF(TRIM(:P_NOTES), '');
  n_wo BOOLEAN DEFAULT COALESCE(:P_WRITE_OFF_REQUESTED, FALSE);
  who VARCHAR DEFAULT COALESCE(NULLIF(TRIM(:P_CHANGED_BY), ''), CURRENT_USER());
  n_ok NUMBER;
  new_version NUMBER;
  updated NUMBER;
BEGIN
  -- The row must exist.
  SELECT COUNT(*) INTO :n_ok FROM STOCK_ACTION WHERE LOAD_UNIT_ID = :P_LOAD_UNIT_ID;
  IF (n_ok = 0) THEN
    RETURN OBJECT_CONSTRUCT('ok', FALSE, 'error', 'Unknown load unit ' || :P_LOAD_UNIT_ID);
  END IF;

  -- 1. Validated dropdowns.
  IF (n_status IS NOT NULL) THEN
    SELECT COUNT(*) INTO :n_ok FROM STATUS_LIST WHERE LEVEL2_STATUS = :n_status AND ACTIVE;
    IF (n_ok = 0) THEN
      RETURN OBJECT_CONSTRUCT('ok', FALSE, 'field', 'LEVEL2_STATUS',
        'error', '"' || :n_status || '" is not an active status in the governed list.');
    END IF;
  END IF;
  IF (n_owner IS NOT NULL) THEN
    SELECT COUNT(*) INTO :n_ok FROM OWNER_LIST WHERE OWNER = :n_owner AND ACTIVE;
    IF (n_ok = 0) THEN
      RETURN OBJECT_CONSTRUCT('ok', FALSE, 'field', 'OWNER',
        'error', '"' || :n_owner || '" is not an owner in the governed list.');
    END IF;
  END IF;
  IF (LENGTH(n_notes) > 500) THEN
    RETURN OBJECT_CONSTRUCT('ok', FALSE, 'field', 'NOTES', 'error', 'Notes are limited to 500 characters.');
  END IF;
  IF (LENGTH(n_cm) > 100) THEN
    RETURN OBJECT_CONSTRUCT('ok', FALSE, 'field', 'CM', 'error', 'The category manager name is limited to 100 characters.');
  END IF;
  IF (:P_ACTION_DUE IS NOT NULL AND :P_ACTION_DUE < CURRENT_DATE()) THEN
    RETURN OBJECT_CONSTRUCT('ok', FALSE, 'field', 'ACTION_DUE', 'error', 'The due date cannot be in the past.');
  END IF;

  BEGIN TRANSACTION;

  -- Sydney wall-clock time in the reply, like everything the app shows.
  SELECT ROW_VERSION, UPDATED_BY, TO_VARCHAR(CONVERT_TIMEZONE('Australia/Sydney', UPDATED_AT), 'YYYY-MM-DD HH24:MI:SS'),
         LEVEL2_STATUS, OWNER, CM, NOTES, WRITE_OFF_REQUESTED, ACTION_DUE
    INTO :cur_version, :cur_by, :cur_at, :o_status, :o_owner, :o_cm, :o_notes, :o_wo, :o_due
    FROM STOCK_ACTION WHERE LOAD_UNIT_ID = :P_LOAD_UNIT_ID;

  -- 2. Conflict detection: the version check is in the UPDATE itself, so two
  -- saves racing each other cannot both pass it.
  new_version := cur_version + 1;
  UPDATE STOCK_ACTION
     SET LEVEL2_STATUS = :n_status, OWNER = :n_owner, CM = :n_cm, NOTES = :n_notes,
         WRITE_OFF_REQUESTED = :n_wo, ACTION_DUE = :P_ACTION_DUE,
         ROW_VERSION = :new_version, UPDATED_BY = :who, UPDATED_AT = CURRENT_TIMESTAMP()
   WHERE LOAD_UNIT_ID = :P_LOAD_UNIT_ID AND ROW_VERSION = :P_EXPECTED_VERSION;
  updated := SQLROWCOUNT;
  IF (updated = 0) THEN
    ROLLBACK;
    RETURN OBJECT_CONSTRUCT('ok', FALSE, 'conflict', TRUE,
      'error', 'Someone else saved this load unit first. Reload to see their change.',
      'current_version', :cur_version, 'updated_by', :cur_by, 'updated_at', :cur_at);
  END IF;

  -- 3. Audit trail: one row per field that changed.
  INSERT INTO STOCK_ACTION_AUDIT (LOAD_UNIT_ID, FIELD_NAME, OLD_VALUE, NEW_VALUE, ROW_VERSION, CHANGED_BY, SOURCE)
  SELECT :P_LOAD_UNIT_ID, f, o, n, :new_version, :who, 'app'
  FROM (
    SELECT 'Level 2 status' AS f, :o_status AS o, :n_status AS n
    UNION ALL SELECT 'Owner', :o_owner, :n_owner
    UNION ALL SELECT 'CM', :o_cm, :n_cm
    UNION ALL SELECT 'Notes', :o_notes, :n_notes
    UNION ALL SELECT 'Write-off requested', TO_VARCHAR(:o_wo), TO_VARCHAR(:n_wo)
    UNION ALL SELECT 'Action due', TO_VARCHAR(:o_due), TO_VARCHAR(:P_ACTION_DUE)
  )
  WHERE NOT EQUAL_NULL(o, n);

  COMMIT;
  RETURN OBJECT_CONSTRUCT('ok', TRUE, 'row_version', :new_version, 'updated_by', :who);
EXCEPTION
  WHEN OTHER THEN
    ROLLBACK;
    RETURN OBJECT_CONSTRUCT('ok', FALSE, 'error', 'The save failed: ' || SQLERRM);
END;
$$;

CREATE OR REPLACE PROCEDURE BABY_MART_DEMO.WRITEBACK.RESET_STOCK_ACTIONS(P_CHANGED_BY VARCHAR)
RETURNS VARIANT
LANGUAGE SQL
COMMENT = 'Puts every stock action back to the seed (for rehearsals); audits what it changed, never deletes history'
EXECUTE AS OWNER
AS
$$
DECLARE
  who VARCHAR DEFAULT COALESCE(NULLIF(TRIM(:P_CHANGED_BY), ''), CURRENT_USER());
  changed NUMBER;
BEGIN
  BEGIN TRANSACTION;
  -- The rows that differ from the seed, before they are put back.
  CREATE OR REPLACE TEMPORARY TABLE RESET_DIFF AS
  SELECT a.LOAD_UNIT_ID, a.ROW_VERSION + 1 AS NEW_VERSION,
         a.LEVEL2_STATUS AS O_STATUS, s.LEVEL2_STATUS AS N_STATUS, a.OWNER AS O_OWNER, s.OWNER AS N_OWNER,
         a.CM AS O_CM, s.CM AS N_CM, a.NOTES AS O_NOTES, s.NOTES AS N_NOTES,
         a.WRITE_OFF_REQUESTED AS O_WO, COALESCE(s.WRITE_OFF_REQUESTED, FALSE) AS N_WO,
         a.ACTION_DUE AS O_DUE, s.ACTION_DUE AS N_DUE
  FROM STOCK_ACTION a LEFT JOIN STOCK_ACTION_SEED s ON s.LOAD_UNIT_ID = a.LOAD_UNIT_ID
  WHERE NOT (EQUAL_NULL(a.LEVEL2_STATUS, s.LEVEL2_STATUS) AND EQUAL_NULL(a.OWNER, s.OWNER) AND EQUAL_NULL(a.CM, s.CM)
             AND EQUAL_NULL(a.NOTES, s.NOTES) AND a.WRITE_OFF_REQUESTED = COALESCE(s.WRITE_OFF_REQUESTED, FALSE)
             AND EQUAL_NULL(a.ACTION_DUE, s.ACTION_DUE));
  SELECT COUNT(*) INTO :changed FROM RESET_DIFF;

  INSERT INTO STOCK_ACTION_AUDIT (LOAD_UNIT_ID, FIELD_NAME, OLD_VALUE, NEW_VALUE, ROW_VERSION, CHANGED_BY, SOURCE)
  SELECT LOAD_UNIT_ID, f, o, n, NEW_VERSION, :who, 'reset'
  FROM (
    SELECT LOAD_UNIT_ID, NEW_VERSION, 'Level 2 status' AS f, O_STATUS AS o, N_STATUS AS n FROM RESET_DIFF
    UNION ALL SELECT LOAD_UNIT_ID, NEW_VERSION, 'Owner', O_OWNER, N_OWNER FROM RESET_DIFF
    UNION ALL SELECT LOAD_UNIT_ID, NEW_VERSION, 'CM', O_CM, N_CM FROM RESET_DIFF
    UNION ALL SELECT LOAD_UNIT_ID, NEW_VERSION, 'Notes', O_NOTES, N_NOTES FROM RESET_DIFF
    UNION ALL SELECT LOAD_UNIT_ID, NEW_VERSION, 'Write-off requested', TO_VARCHAR(O_WO), TO_VARCHAR(N_WO) FROM RESET_DIFF
    UNION ALL SELECT LOAD_UNIT_ID, NEW_VERSION, 'Action due', TO_VARCHAR(O_DUE), TO_VARCHAR(N_DUE) FROM RESET_DIFF
  )
  WHERE NOT EQUAL_NULL(o, n);

  UPDATE STOCK_ACTION a
     SET LEVEL2_STATUS = d.N_STATUS, OWNER = d.N_OWNER, CM = d.N_CM, NOTES = d.N_NOTES,
         WRITE_OFF_REQUESTED = d.N_WO, ACTION_DUE = d.N_DUE,
         ROW_VERSION = d.NEW_VERSION, UPDATED_BY = :who, UPDATED_AT = CURRENT_TIMESTAMP()
    FROM RESET_DIFF d
   WHERE a.LOAD_UNIT_ID = d.LOAD_UNIT_ID;
  COMMIT;
  RETURN OBJECT_CONSTRUCT('ok', TRUE, 'reset', :changed);
EXCEPTION
  WHEN OTHER THEN
    ROLLBACK;
    RETURN OBJECT_CONSTRUCT('ok', FALSE, 'error', 'The reset failed: ' || SQLERRM);
END;
$$;
