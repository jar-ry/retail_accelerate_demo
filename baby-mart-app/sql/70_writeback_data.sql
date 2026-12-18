-- ============================================================
-- Unhealthy Stock Management — write-back to Snowflake: tables, governed lists and seed data
--
-- An unhealthy stock worklist for category and supply chain: DC load units of
-- Baby Mart's Nappies & Wipes articles (the classes that carry an expiry date)
-- with expiry, MLOD (minimum
-- life on dispatch), OSR / Reserve / Active units and cover. Users set each load
-- unit's action from the app -- a two-level status from a governed list, an
-- owner, the category manager, notes, a write-off request and a due date -- and
-- the app writes it back here through WRITEBACK.SAVE_STOCK_ACTION (sql/71).
--
--   STATUS_LIST         the 21 Level 2 statuses and the Level 1 each sits under
--   OWNER_LIST          the teams an action can be owned by
--   STOCK_HEALTH        about 900 load units (read-only in the app)
--   STOCK_ACTION        the editable part, one row per load unit, versioned
--   STOCK_ACTION_SEED   the seeded actions RESET_STOCK_ACTIONS restores
--   STOCK_ACTION_AUDIT  one row per changed field, append-only
--   V_STOCK_WORKLIST    what the app reads: health + action + derived Level 1
--
-- Re-running this file rebuilds everything, the audit trail included.
-- Stock is as at Monday 14 Dec 2026. Every value comes from a hash of its keys,
-- so the data is the same on every run. Snowhouse only (sh_run.sh retargets
-- BABY_MART_DEMO.WRITEBACK to TEMP.JARCHEN_WRITEBACK).
-- ============================================================

USE ROLE ACCOUNTADMIN;
USE WAREHOUSE DEMO_LOAD_WH;
CREATE SCHEMA IF NOT EXISTS BABY_MART_DEMO.WRITEBACK
  COMMENT = 'UI Demo persona: write-back from the app to Snowflake (synthetic stock health)';
USE SCHEMA BABY_MART_DEMO.WRITEBACK;

-- ── Governed lists: the dropdowns come from these tables ─────────────────────
CREATE OR REPLACE TABLE BABY_MART_DEMO.WRITEBACK.STATUS_LIST (
  LEVEL2_STATUS VARCHAR NOT NULL PRIMARY KEY COMMENT 'The status a user picks',
  LEVEL1_STATUS VARCHAR NOT NULL COMMENT 'The group it sits under; derived, never typed',
  SORT_ORDER NUMBER NOT NULL,
  ACTIVE BOOLEAN NOT NULL DEFAULT TRUE COMMENT 'Only active statuses can be saved'
) COMMENT = 'Governed list: Level 2 action statuses and their Level 1 group. The app reads its dropdown from here.'
AS
SELECT l2, l1, ord, TRUE
FROM VALUES
  ('API Write Off: In progress at DC', 'Write offs already approved', 1),
  ('API Write Off: Inventory Team Submit Online Write Off Form', 'Write offs already approved', 2),
  ('Brand Deal/Sales Deal/Markdown Loaded in System', 'TBC', 3),
  ('Claimed half the value on Link', 'TBC', 4),
  ('Commercial Finance to review provision & pricing', 'TBC', 5),
  ('DC action on Expired tab', 'TBC', 6),
  ('DC LPN LOC code - further information required (refer to notes)', 'Supply Chain LOC code', 7),
  ('DC LPN LOC code - with Supply Chain to action', 'Supply Chain LOC code', 8),
  ('FY27 SEASONAL RANGE - SELL THROUGH END OF DEC 26', 'TBC', 9),
  ('Merchandise Central review product Pricing, Governance & Compliance for the view to onsell', 'TBC', 10),
  ('No action - Sell Through Rate Indicates No Risk', 'TBC', 11),
  ('Range Review RTV Approved previously not actioned in DC - reconfirm with brand', 'Waiting for Supplier to confirm', 12),
  ('Reduce MLOD (refer to governance process)', 'TBC', 13),
  ('RTV Claim Online form Submitted - in progress at DC', 'RTV/ supplier funding confirmed', 14),
  ('RTV Funded carry over action (select new status option)', 'RTV/ supplier funding confirmed', 15),
  ('Supplier Funded Sales Deal Loaded', 'RTV/ supplier funding confirmed', 16),
  ('Supplier RTV claim pending', 'RTV/ supplier funding confirmed', 17),
  ('Vendor Support Push Stock to Stores', 'Waiting for Supplier to confirm', 18),
  ('With Category Manager to Confirm', 'Waiting for Supplier to confirm', 19),
  ('Write Off Supplier Funded Submitted - in progress at DC', 'Waiting for Supplier to confirm', 20)
  AS t(l2, l1, ord)
UNION ALL
-- The 21st status, kept inactive: it shows the list can retire a value without
-- breaking the rows that already carry it.
SELECT 'Legacy - awaiting DC stocktake', 'TBC', 21, FALSE;

CREATE OR REPLACE TABLE BABY_MART_DEMO.WRITEBACK.OWNER_LIST (
  OWNER VARCHAR NOT NULL PRIMARY KEY,
  SORT_ORDER NUMBER NOT NULL,
  ACTIVE BOOLEAN NOT NULL DEFAULT TRUE
) COMMENT = 'Governed list: the teams that can own a stock action'
AS
SELECT o, ord, TRUE FROM VALUES
  ('Supply Chain', 1), ('Category', 2), ('Inventory Team', 3),
  ('Commercial Finance', 4), ('Merchandise Central', 5), ('DC', 6)
  AS t(o, ord);

-- ── Stock health: the load units (read-only in the app) ──────────────────────
CREATE OR REPLACE TABLE BABY_MART_DEMO.WRITEBACK.STOCK_HEALTH (
  LOAD_UNIT_ID VARCHAR NOT NULL PRIMARY KEY COMMENT 'DC load unit (LPN), e.g. LU-104233',
  SNAPSHOT_DATE DATE COMMENT 'Stock as at this date',
  SITE VARCHAR COMMENT 'Distribution centre: NSW DC, VIC DC or QLD DC',
  LOCATION VARCHAR COMMENT 'OSR (overstock reserve) bin, e.g. OSR-A12-03',
  DEPARTMENT VARCHAR COMMENT 'Nappies & Wipes',
  CLASS VARCHAR,
  SKU_CODE VARCHAR COMMENT 'Baby Mart article',
  ARTICLE VARCHAR,
  BRAND VARCHAR,
  SUPPLIER VARCHAR,
  EXPIRY_DATE DATE,
  MLOD_DAYS NUMBER COMMENT 'Minimum life on dispatch: stock with fewer days left cannot be sent to stores',
  DAYS_TO_MLOD NUMBER COMMENT 'EXPIRY_DATE - MLOD_DAYS - SNAPSHOT_DATE; negative = can no longer be dispatched',
  BUCKET VARCHAR COMMENT 'Days to MLOD band',
  HEALTH_STATUS VARCHAR COMMENT 'Expired, Past MLOD, At risk or Healthy',
  OSR_UNITS NUMBER, RESERVE_UNITS NUMBER, ACTIVE_UNITS NUMBER,
  AVG_GI_13WK NUMBER COMMENT '13-week average goods issue per week',
  FORECAST_WK NUMBER COMMENT 'Forecast units per week',
  COVER_WKS NUMBER(6,1) COMMENT 'OSR units / forecast per week',
  UNIT_COST NUMBER(10,2),
  VALUE_AT_COST NUMBER(14,2) COMMENT 'OSR + Reserve units at cost, AUD'
) COMMENT = 'Synthetic DC stock health for Baby Mart Nappies & Wipes articles (the classes that carry an expiry date), as at 14 Dec 2026'
AS
WITH sites AS (SELECT column1 AS site FROM VALUES ('NSW DC'), ('VIC DC'), ('QLD DC')),
base AS (
  SELECT p.SKU_CODE, p.PRODUCT_NAME, p.CATEGORY, p.CLASS, p.UNIT_COST, b.BRAND_NAME, s.SUPPLIER_NAME, x.site,
         ABS(HASH(p.SKU_CODE, x.site)) AS h
  FROM BABY_MART_DEMO.CURATED.DIM_PRODUCT p
  JOIN BABY_MART_DEMO.CURATED.DIM_BRAND b ON b.BRAND_KEY = p.BRAND_KEY
  JOIN BABY_MART_DEMO.CURATED.DIM_SUPPLIER s ON s.SUPPLIER_KEY = p.SUPPLIER_KEY
  CROSS JOIN sites x
  WHERE p.CATEGORY = 'Nappies & Wipes'
),
-- Whole-number draws from the hash (Snowflake's / returns decimals, hence FLOOR).
draws AS (
  SELECT *,
         '2026-12-14'::DATE AS snap,
         IFF(CLASS = 'Wipes', 60, 90) AS mlod,
         FLOOR(h / 100) % 100 AS r,
         FLOOR(h / 7) AS d7,
         20 + FLOOR(h / 11) % 400 AS fc,
         FLOOR(h / 13) % 6 AS aisle,
         1 + FLOOR(h / 17) % 30 AS bay,
         1 + FLOOR(h / 19) % 12 AS shelf,
         10 + FLOOR(h / 23) % 400 AS osr,
         FLOOR(h / 29) % 2500 AS reserve,
         FLOOR(h / 31) % 150 AS active,
         FLOOR(h / 37) % 25 AS gi_jitter
  FROM base
),
expiry AS (
  SELECT *,
         CASE
           WHEN r < 15 THEN DATEADD(day, -(1 + d7 % 120), snap)            -- expired
           WHEN r < 40 THEN DATEADD(day, d7 % mlod, snap)                  -- past MLOD
           WHEN r < 70 THEN DATEADD(day, mlod + d7 % 31, snap)             -- at risk
           ELSE DATEADD(day, mlod + 31 + d7 % 300, snap)                   -- healthy
         END AS exp_date
  FROM draws
)
SELECT
  'LU-' || TO_VARCHAR(100000 + ROW_NUMBER() OVER (ORDER BY site, SKU_CODE)),
  snap, site,
  'OSR-' || CHR(65 + aisle) || LPAD(TO_VARCHAR(bay), 2, '0') || '-' || LPAD(TO_VARCHAR(shelf), 2, '0'),
  CATEGORY, CLASS, SKU_CODE, PRODUCT_NAME, BRAND_NAME, SUPPLIER_NAME,
  exp_date, mlod,
  DATEDIFF(day, snap, exp_date) - mlod,
  CASE WHEN exp_date < snap THEN 'Expired'
       WHEN DATEDIFF(day, snap, exp_date) - mlod < 0 THEN '< 0 days'
       WHEN DATEDIFF(day, snap, exp_date) - mlod <= 30 THEN '0-30 days'
       WHEN DATEDIFF(day, snap, exp_date) - mlod <= 90 THEN '31-90 days'
       ELSE '90+ days' END,
  CASE WHEN exp_date < snap THEN 'Expired'
       WHEN DATEDIFF(day, snap, exp_date) - mlod < 0 THEN 'Past MLOD'
       WHEN DATEDIFF(day, snap, exp_date) - mlod <= 30 THEN 'At risk'
       ELSE 'Healthy' END,
  osr, reserve, active,
  ROUND(fc * (0.85 + gi_jitter / 100.0)),
  fc,
  ROUND(osr / fc, 1),
  UNIT_COST,
  ROUND((osr + reserve) * UNIT_COST, 2)
FROM expiry;

-- ── The editable part: one row per load unit ─────────────────────────────────
-- Seeded for about 45% of the unhealthy stock, with a status that fits it, so the
-- worklist opens part-way through a real review.
CREATE OR REPLACE TABLE BABY_MART_DEMO.WRITEBACK.STOCK_ACTION_SEED (
  LOAD_UNIT_ID VARCHAR NOT NULL PRIMARY KEY,
  LEVEL2_STATUS VARCHAR, OWNER VARCHAR, CM VARCHAR, NOTES VARCHAR(500),
  WRITE_OFF_REQUESTED BOOLEAN NOT NULL DEFAULT FALSE, ACTION_DUE DATE
) COMMENT = 'The seeded actions; RESET_STOCK_ACTIONS restores STOCK_ACTION to these'
AS
WITH h AS (
  SELECT LOAD_UNIT_ID, HEALTH_STATUS, BRAND, ABS(HASH(LOAD_UNIT_ID, 'action')) AS k FROM BABY_MART_DEMO.WRITEBACK.STOCK_HEALTH
),
pick AS (
  SELECT LOAD_UNIT_ID, BRAND, k,
         IFF((HEALTH_STATUS <> 'Healthy' AND k % 100 < 45) OR (HEALTH_STATUS = 'Healthy' AND k % 100 < 15),
             CASE HEALTH_STATUS
               WHEN 'Expired' THEN ARRAY_CONSTRUCT('DC action on Expired tab', 'API Write Off: In progress at DC',
                                                   'API Write Off: Inventory Team Submit Online Write Off Form',
                                                   'Write Off Supplier Funded Submitted - in progress at DC')[k % 4]
               WHEN 'Past MLOD' THEN ARRAY_CONSTRUCT('Supplier RTV claim pending', 'RTV Claim Online form Submitted - in progress at DC',
                                                     'Reduce MLOD (refer to governance process)', 'With Category Manager to Confirm',
                                                     'DC LPN LOC code - with Supply Chain to action')[k % 5]
               WHEN 'At risk' THEN ARRAY_CONSTRUCT('Brand Deal/Sales Deal/Markdown Loaded in System', 'Vendor Support Push Stock to Stores',
                                                   'Supplier Funded Sales Deal Loaded', 'Commercial Finance to review provision & pricing')[k % 4]
               ELSE 'No action - Sell Through Rate Indicates No Risk'
             END::VARCHAR, NULL) AS l2
  FROM h
)
SELECT LOAD_UNIT_ID, l2,
       CASE WHEN l2 IS NULL THEN NULL
            WHEN l2 ILIKE '%Write Off%' THEN 'Inventory Team'
            WHEN l2 ILIKE '%Finance%' THEN 'Commercial Finance'
            WHEN l2 ILIKE 'Merchandise Central%' THEN 'Merchandise Central'
            WHEN l2 ILIKE '%LOC code%' THEN 'Supply Chain'
            WHEN l2 ILIKE '%DC%' THEN 'DC'
            ELSE 'Category' END,
       IFF(l2 IS NULL, NULL, IFF(BRAND IN ('Huggies', 'Pampers'), 'Priya Nair', 'Tom Walsh')),
       CASE WHEN l2 IS NULL THEN NULL
            WHEN k % 5 = 0 THEN 'Raised at the weekly stock health meeting'
            WHEN k % 5 = 1 THEN 'Supplier contacted, awaiting reply'
            ELSE NULL END,
       COALESCE(l2 ILIKE '%Write Off%', FALSE),
       IFF(l2 IS NULL, NULL, DATEADD(day, 7 + k % 21, '2026-12-14'::DATE))
FROM pick
WHERE l2 IS NOT NULL;

CREATE OR REPLACE TABLE BABY_MART_DEMO.WRITEBACK.STOCK_ACTION (
  LOAD_UNIT_ID VARCHAR NOT NULL PRIMARY KEY,
  LEVEL2_STATUS VARCHAR COMMENT 'From STATUS_LIST; Level 1 is looked up, never stored',
  OWNER VARCHAR COMMENT 'From OWNER_LIST',
  CM VARCHAR COMMENT 'Category manager',
  NOTES VARCHAR(500),
  WRITE_OFF_REQUESTED BOOLEAN NOT NULL DEFAULT FALSE,
  ACTION_DUE DATE,
  ROW_VERSION NUMBER NOT NULL DEFAULT 1 COMMENT 'Bumped on every save; a save must name the version it read',
  UPDATED_BY VARCHAR,
  UPDATED_AT TIMESTAMP_LTZ
) COMMENT = 'The action on each load unit, written by the app through SAVE_STOCK_ACTION only'
AS
SELECT h.LOAD_UNIT_ID, s.LEVEL2_STATUS, s.OWNER, s.CM, s.NOTES, COALESCE(s.WRITE_OFF_REQUESTED, FALSE), s.ACTION_DUE,
       1, IFF(s.LEVEL2_STATUS IS NULL, NULL, 'seed'), IFF(s.LEVEL2_STATUS IS NULL, NULL, '2026-12-14 09:00:00'::TIMESTAMP_LTZ)
FROM BABY_MART_DEMO.WRITEBACK.STOCK_HEALTH h
LEFT JOIN BABY_MART_DEMO.WRITEBACK.STOCK_ACTION_SEED s ON s.LOAD_UNIT_ID = h.LOAD_UNIT_ID;

-- Append-only: the save procedure inserts, nothing updates or deletes.
CREATE OR REPLACE TABLE BABY_MART_DEMO.WRITEBACK.STOCK_ACTION_AUDIT (
  AUDIT_ID NUMBER AUTOINCREMENT START 1 INCREMENT 1 ORDER,
  LOAD_UNIT_ID VARCHAR NOT NULL,
  FIELD_NAME VARCHAR NOT NULL,
  OLD_VALUE VARCHAR,
  NEW_VALUE VARCHAR,
  ROW_VERSION NUMBER COMMENT 'The version the change created',
  CHANGED_BY VARCHAR NOT NULL,
  CHANGED_AT TIMESTAMP_LTZ NOT NULL DEFAULT CURRENT_TIMESTAMP(),
  SOURCE VARCHAR COMMENT 'Where the change came from'
) COMMENT = 'Every change to STOCK_ACTION, one row per field, append-only';

-- ── What the app reads ───────────────────────────────────────────────────────
CREATE OR REPLACE VIEW BABY_MART_DEMO.WRITEBACK.V_STOCK_WORKLIST
  COMMENT = 'Stock health with its current action; Level 1 derived from Level 2'
AS
SELECT h.*, a.LEVEL2_STATUS, l.LEVEL1_STATUS, a.OWNER, a.CM, a.NOTES, a.WRITE_OFF_REQUESTED, a.ACTION_DUE,
       a.ROW_VERSION, a.UPDATED_BY, a.UPDATED_AT
FROM BABY_MART_DEMO.WRITEBACK.STOCK_HEALTH h
JOIN BABY_MART_DEMO.WRITEBACK.STOCK_ACTION a ON a.LOAD_UNIT_ID = h.LOAD_UNIT_ID
LEFT JOIN BABY_MART_DEMO.WRITEBACK.STATUS_LIST l ON l.LEVEL2_STATUS = a.LEVEL2_STATUS;

-- ── Checks ───────────────────────────────────────────────────────────────────
SELECT HEALTH_STATUS, COUNT(*) AS load_units, COUNT(a.LEVEL2_STATUS) AS with_action
FROM BABY_MART_DEMO.WRITEBACK.STOCK_HEALTH h JOIN BABY_MART_DEMO.WRITEBACK.STOCK_ACTION a USING (LOAD_UNIT_ID)
GROUP BY 1 ORDER BY 1;
