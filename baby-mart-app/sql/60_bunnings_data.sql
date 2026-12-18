-- ============================================================
-- Bunnings Warehouse — Agent Context demo: the synthetic dataset
--
-- A second cut of the Agent Context compare page for a Bunnings data team. One
-- question goes to three agents over the same plain semantic view (sql/61), with
-- no context, with a Business Ontology, and with the ontology plus Cortex Sense.
-- The preset questions run left to right like the layers: the first needs the
-- semantic view only, the second the ontology too, the third all three.
--
--   1. Control: "What share of FY2026 sales came from trade customers?" A
--      plain ratio the tables already carry: every layer should agree.
--   2. Sales: "Which stores performed best in FY2026?" Bunnings compares stores
--      on sales per square metre of trading floor, not total sales, because a
--      bigger warehouse always sells more. That is a business definition (the
--      ontology's Store Performance policy) nothing in the data can reveal.
--      Planted winner: Bunnings Hawthorn, a small-format city store.
--   3. Supply chain: "How many Ryobi 18V ONE+ drill kits do we have in stock
--      right now?" FACT_STOCK_WEEKLY holds a row per store AND a subtotal row
--      per state (STORE_CODE is NULL), so adding up every row counts stock
--      twice. Only the table's own documentation says so, which is what Cortex
--      Sense reads. The ontology adds the latest-count rule.
--
-- Weekly, week ending Sunday 7 Jul 2024 to Sunday 29 Nov 2026: FY2025, FY2026
-- (July to June, as Bunnings reports) and FY2027 to date. Every value comes from
-- a hash of its keys, so the data is the same on every run.
--
-- Snowhouse only: retarget with ~/.bm_deploy/sh_run.sh (BABY_MART_DEMO.BUNNINGS
-- -> TEMP.JARCHEN_BUNNINGS). Synthetic: no figure describes the real Bunnings.
-- ============================================================

USE ROLE ACCOUNTADMIN;
USE WAREHOUSE DEMO_LOAD_WH;
CREATE SCHEMA IF NOT EXISTS BABY_MART_DEMO.BUNNINGS
  COMMENT = 'Bunnings Warehouse Agent Context demo (synthetic data)';
USE SCHEMA BABY_MART_DEMO.BUNNINGS;

-- ── Stores: 36 warehouses in four states; three opened during FY2025 ─────────
CREATE OR REPLACE TABLE BABY_MART_DEMO.BUNNINGS.DIM_STORE (
  STORE_CODE VARCHAR COMMENT 'Store code, e.g. VIC06',
  STORE_NAME VARCHAR COMMENT 'Store name, e.g. Bunnings Geelong',
  STATE VARCHAR COMMENT 'Australian state: VIC, NSW, QLD or WA',
  REGION VARCHAR COMMENT 'Metro or Regional',
  STORE_FORMAT VARCHAR COMMENT 'Warehouse (full range) or Small Format (a smaller city store)',
  OPEN_DATE DATE COMMENT 'The day the store first traded',
  TRADING_AREA_SQM NUMBER COMMENT 'Trading floor area in square metres (the shop floor and outdoor garden centre)',
  SIZE_FACTOR NUMBER(4,2) COMMENT 'Synthetic: relative store size used to generate its sales'
) COMMENT = 'One row per Bunnings store (36 warehouses across VIC, NSW, QLD and WA). Synthetic.'
AS
SELECT code, name, state, region, fmt, open_date::DATE,
       -- Small-format city stores sell far more per square metre than the big
       -- warehouses: the trap behind "which stores performed best".
       CASE code WHEN 'VIC01' THEN 2800 WHEN 'NSW01' THEN 3600
            ELSE ROUND(13000 * size_factor * (0.90 + 0.20 * (ABS(HASH(code, 'area')) % 1000) / 1000.0) / 100) * 100 END,
       size_factor
FROM VALUES
  ('VIC01', 'Bunnings Hawthorn',      'VIC', 'Metro',    'Small Format', '2012-03-10', 0.60),
  ('VIC02', 'Bunnings Box Hill',      'VIC', 'Metro',    'Warehouse',    '2009-08-15', 1.10),
  ('VIC03', 'Bunnings Nunawading',    'VIC', 'Metro',    'Warehouse',    '2006-05-20', 1.05),
  ('VIC04', 'Bunnings Port Melbourne','VIC', 'Metro',    'Warehouse',    '2011-11-12', 0.95),
  ('VIC05', 'Bunnings Frankston',     'VIC', 'Metro',    'Warehouse',    '2008-02-23', 1.00),
  ('VIC06', 'Bunnings Geelong',       'VIC', 'Regional', 'Warehouse',    '2010-06-05', 1.15),
  ('VIC07', 'Bunnings Ballarat',      'VIC', 'Regional', 'Warehouse',    '2013-09-14', 0.90),
  ('VIC08', 'Bunnings Bendigo',       'VIC', 'Regional', 'Warehouse',    '2014-04-26', 0.85),
  ('VIC09', 'Bunnings Craigieburn',   'VIC', 'Metro',    'Warehouse',    '2024-10-19', 1.05),
  ('VIC10', 'Bunnings Mentone',       'VIC', 'Metro',    'Warehouse',    '2007-07-07', 0.95),
  ('NSW01', 'Bunnings Alexandria',    'NSW', 'Metro',    'Small Format', '2015-10-03', 0.65),
  ('NSW02', 'Bunnings Ashfield',      'NSW', 'Metro',    'Warehouse',    '2010-03-20', 0.95),
  ('NSW03', 'Bunnings Belrose',       'NSW', 'Metro',    'Warehouse',    '2008-09-27', 1.00),
  ('NSW04', 'Bunnings Castle Hill',   'NSW', 'Metro',    'Warehouse',    '2007-04-14', 1.15),
  ('NSW05', 'Bunnings Penrith',       'NSW', 'Metro',    'Warehouse',    '2009-11-07', 1.10),
  ('NSW06', 'Bunnings Rouse Hill',    'NSW', 'Metro',    'Warehouse',    '2025-02-22', 1.10),
  ('NSW07', 'Bunnings Thornleigh',    'NSW', 'Metro',    'Warehouse',    '2011-05-28', 0.90),
  ('NSW08', 'Bunnings Bankstown',     'NSW', 'Metro',    'Warehouse',    '2006-08-19', 1.05),
  ('NSW09', 'Bunnings Kotara',        'NSW', 'Regional', 'Warehouse',    '2012-12-01', 0.95),
  ('NSW10', 'Bunnings Wollongong',    'NSW', 'Regional', 'Warehouse',    '2013-06-15', 0.90),
  ('QLD01', 'Bunnings Oxley',         'QLD', 'Metro',    'Warehouse',    '2008-03-08', 1.05),
  ('QLD02', 'Bunnings Rothwell',      'QLD', 'Metro',    'Warehouse',    '2012-08-25', 0.95),
  ('QLD03', 'Bunnings Underwood',     'QLD', 'Metro',    'Warehouse',    '2009-05-16', 1.00),
  ('QLD04', 'Bunnings Mount Gravatt', 'QLD', 'Metro',    'Warehouse',    '2010-10-09', 0.95),
  ('QLD05', 'Bunnings Cairns',        'QLD', 'Regional', 'Warehouse',    '2011-07-23', 0.85),
  ('QLD06', 'Bunnings Townsville',    'QLD', 'Regional', 'Warehouse',    '2013-02-02', 0.85),
  ('QLD07', 'Bunnings Toowoomba',     'QLD', 'Regional', 'Warehouse',    '2014-09-20', 0.80),
  ('QLD08', 'Bunnings Morayfield',    'QLD', 'Metro',    'Warehouse',    '2015-04-11', 0.90),
  ('WA01',  'Bunnings Joondalup',     'WA',  'Metro',    'Warehouse',    '2009-06-27', 1.05),
  ('WA02',  'Bunnings Balcatta',      'WA',  'Metro',    'Warehouse',    '2008-11-15', 0.95),
  ('WA03',  'Bunnings Cannington',    'WA',  'Metro',    'Warehouse',    '2010-02-13', 1.00),
  ('WA04',  'Bunnings Midland',       'WA',  'Metro',    'Warehouse',    '2012-05-05', 0.90),
  ('WA05',  'Bunnings Mandurah',      'WA',  'Regional', 'Warehouse',    '2013-10-26', 0.85),
  ('WA06',  'Bunnings Bibra Lake',    'WA',  'Metro',    'Warehouse',    '2011-03-19', 0.95),
  ('WA07',  'Bunnings Rockingham',    'WA',  'Metro',    'Warehouse',    '2014-07-12', 0.90),
  ('WA08',  'Bunnings Ellenbrook',    'WA',  'Metro',    'Warehouse',    '2025-04-12', 1.00)
  AS t(code, name, state, region, fmt, open_date, size_factor);

-- ── Products: 56 lines in eight departments ──────────────────────────────────
-- BASE_UNITS is the synthetic weekly rate of sale in an average store.
CREATE OR REPLACE TABLE BABY_MART_DEMO.BUNNINGS.DIM_PRODUCT (
  PRODUCT_CODE VARCHAR COMMENT 'Bunnings item number, e.g. I0001',
  PRODUCT_NAME VARCHAR COMMENT 'Product name as on the shelf ticket',
  BRAND VARCHAR COMMENT 'Brand, e.g. Ryobi, Ozito, Dulux, Weber',
  DEPARTMENT VARCHAR COMMENT 'Department: Tools, Paint, Garden, Outdoor Living, Building Materials, Plumbing, Electrical & Lighting, Storage & Cleaning',
  SHELF_PRICE_INC_GST NUMBER(10,2) COMMENT 'Shelf price, including 10% GST',
  BASE_UNITS NUMBER(6,2) COMMENT 'Synthetic: weekly units in an average store, used to generate sales and stock'
) COMMENT = 'One row per product Bunnings ranges in this demo (56). Synthetic.'
AS
SELECT code, name, brand, dept, price, base
FROM VALUES
  ('I0001', 'Ryobi 18V ONE+ Drill Driver Kit',            'Ryobi',              'Tools', 199.00, 6),
  ('I0002', 'Ozito PXC 18V Drill Driver Kit',              'Ozito',              'Tools',  99.00, 8),
  ('I0003', 'Makita 18V Brushless Hammer Drill Kit',       'Makita',             'Tools', 399.00, 3),
  ('I0004', 'DeWalt 18V XR Impact Driver Kit',             'DeWalt',             'Tools', 349.00, 3),
  ('I0005', 'Ryobi 18V ONE+ 4.0Ah Battery',                'Ryobi',              'Tools', 119.00, 7),
  ('I0006', 'Ozito 1500W 185mm Circular Saw',              'Ozito',              'Tools',  69.00, 4),
  ('I0007', 'Craftright 100 Piece Drill Bit Set',          'Craftright',         'Tools',  29.00, 10),
  ('I0101', 'Dulux Wash&Wear Low Sheen White 10L',         'Dulux',              'Paint', 239.00, 5),
  ('I0102', 'Taubmans Endure Interior Low Sheen 4L',       'Taubmans',           'Paint', 109.00, 6),
  ('I0103', 'British Paints 4 Seasons Exterior 10L',       'British Paints',     'Paint', 199.00, 3),
  ('I0104', 'Dulux Weathershield Exterior 4L',             'Dulux',              'Paint', 119.00, 4),
  ('I0105', 'Zinsser Bulls Eye 1-2-3 Primer 4L',           'Zinsser',            'Paint',  89.00, 3),
  ('I0106', 'Uni-Pro 230mm Roller Kit',                    'Uni-Pro',            'Paint',  19.00, 12),
  ('I0107', 'Monarch 50mm Paint Brush',                    'Monarch',            'Paint',  12.00, 14),
  ('I0201', 'Scotts Osmocote Premium Potting Mix 25L',     'Scotts Osmocote',    'Garden', 14.00, 40),
  ('I0202', 'Pope 12m Garden Hose Set',                    'Pope',               'Garden', 39.00, 8),
  ('I0203', 'Searles Peat 80 Plus Potting Mix 30L',        'Searles',            'Garden', 12.00, 30),
  ('I0204', 'Ozito PXC 18V Line Trimmer Kit',              'Ozito',              'Garden', 129.00, 3),
  ('I0205', 'Yates Thrive All Purpose Fertiliser 1kg',     'Yates',              'Garden', 15.00, 12),
  ('I0206', 'Rover 125cc Lawn Mower',                      'Rover',              'Garden', 379.00, 1.5),
  ('I0207', 'Scotts Lawn Builder Fertiliser 4kg',          'Scotts',             'Garden', 35.00, 8),
  ('I0301', 'Weber Baby Q Premium BBQ',                    'Weber',              'Outdoor Living', 399.00, 2),
  ('I0302', 'Jumbuck 4 Burner Hooded BBQ',                 'Jumbuck',            'Outdoor Living', 449.00, 1.5),
  ('I0303', 'Gasmate Area Patio Heater',                   'Gasmate',            'Outdoor Living', 199.00, 1),
  ('I0304', 'Marquee 3m Gazebo',                           'Marquee',            'Outdoor Living',  99.00, 2),
  ('I0305', 'Matador 2 Burner Portable BBQ',               'Matador',            'Outdoor Living', 149.00, 2),
  ('I0306', 'Mimosa Outdoor Dining Chair',                 'Mimosa',             'Outdoor Living',  39.00, 8),
  ('I0307', 'Ozpig Series 2 Cooker',                       'Ozpig',              'Outdoor Living', 379.00, 0.8),
  ('I0401', 'Cement Australia GP Cement 20kg',             'Cement Australia',   'Building Materials', 12.00, 35),
  ('I0402', 'Treated Pine 90 x 45mm 2.4m',                 'Bunnings Timber',    'Building Materials', 11.00, 60),
  ('I0403', 'Gyprock Plasterboard 2400 x 1200 x 10mm',     'Gyprock',            'Building Materials', 19.00, 25),
  ('I0404', 'Australian Builders Concrete Mix 20kg',       'Australian Builders','Building Materials',  9.00, 40),
  ('I0405', 'Bostik Liquid Nails 320g',                    'Bostik',             'Building Materials',  9.00, 20),
  ('I0406', 'Rapidset Postmix 20kg',                       'Rapidset',           'Building Materials', 15.00, 30),
  ('I0407', 'Pryda 45mm Joist Hanger',                     'Pryda',              'Building Materials',  3.00, 50),
  ('I0501', 'Holman 90mm PVC Pipe 6m',                     'Holman',             'Plumbing', 39.00, 10),
  ('I0502', 'Philmac 25mm Poly Joiner',                    'Philmac',            'Plumbing',  6.00, 25),
  ('I0503', 'Methven Satinjet Shower Rose',                'Methven',            'Plumbing', 99.00, 2),
  ('I0504', 'Caroma Luna Toilet Suite',                    'Caroma',             'Plumbing', 349.00, 1),
  ('I0505', 'Rinnai Hot Water Element',                    'Rinnai',             'Plumbing', 59.00, 1.5),
  ('I0506', 'Selleys Wet Area Silicone 300g',              'Selleys',            'Plumbing', 15.00, 12),
  ('I0507', 'Holman Tap Washer Kit',                       'Holman',             'Plumbing',  8.00, 15),
  ('I0601', 'Arlec 10m Extension Lead',                    'Arlec',              'Electrical & Lighting', 19.00, 14),
  ('I0602', 'HPM Double Power Point',                      'HPM',                'Electrical & Lighting', 12.00, 18),
  ('I0603', 'Brilliant LED Downlight 4 Pack',              'Brilliant',          'Electrical & Lighting', 39.00, 10),
  ('I0604', 'Click Smart Wi-Fi Plug',                      'Click',              'Electrical & Lighting', 25.00, 8),
  ('I0605', 'Arlec Solar Garden Light 4 Pack',             'Arlec',              'Electrical & Lighting', 29.00, 9),
  ('I0606', 'Philips 9W LED Globe 4 Pack',                 'Philips',            'Electrical & Lighting', 15.00, 16),
  ('I0607', 'Clipsal Iconic Light Switch',                 'Clipsal',            'Electrical & Lighting', 19.00, 10),
  ('I0701', 'Rack It 5 Tier Shelving Unit',                'Rack It',            'Storage & Cleaning', 49.00, 4),
  ('I0702', 'Stanley FatMax Tool Box',                     'Stanley',            'Storage & Cleaning', 59.00, 4),
  ('I0703', 'Sabco Mop and Bucket Set',                    'Sabco',              'Storage & Cleaning', 35.00, 5),
  ('I0704', 'Karcher K2 Pressure Washer',                  'Karcher',            'Storage & Cleaning', 199.00, 2),
  ('I0705', 'Gorilla 70L Storage Tub',                     'Gorilla',            'Storage & Cleaning', 19.00, 10),
  ('I0706', 'Click 20L Wet and Dry Vacuum',                'Click',              'Storage & Cleaning', 99.00, 2),
  ('I0707', 'Wet & Forget Moss Remover 2L',                'Wet & Forget',       'Storage & Cleaning', 49.00, 4)
  AS t(code, name, brand, dept, price, base);

-- ── Weekly sales by store, product and customer type ─────────────────────────
-- units = base rate x store size x season x the store's growth x the customer
-- type's share x noise, rounded by its own noise so totals stay unbiased.
-- Comparable stores grow between -3% and +6% a year; Geelong is planted at +11%.
-- A new store trades from its opening week, at 70% for its first eight weeks.
CREATE OR REPLACE TABLE BABY_MART_DEMO.BUNNINGS.FACT_SALES_WEEKLY (
  WEEK_ENDING DATE COMMENT 'Sunday the trading week ends',
  FISCAL_YEAR NUMBER COMMENT 'Bunnings financial year, July to June: FY2026 = 1 Jul 2025 to 30 Jun 2026',
  FISCAL_WEEK NUMBER COMMENT 'Week of the financial year, 1 = first week of July',
  STORE_CODE VARCHAR COMMENT 'Store that made the sale',
  PRODUCT_CODE VARCHAR COMMENT 'Product sold',
  CUSTOMER_TYPE VARCHAR COMMENT 'DIY (retail customers) or TRADE (PowerPass trade account holders)',
  UNITS_SOLD NUMBER COMMENT 'Units sold, net of returns',
  SALES_EX_GST NUMBER(14,2) COMMENT 'Sales in AUD, excluding GST, net of returns. Trade customers pay about 7% below shelf.'
) COMMENT = 'Weekly sales by store, product and customer type (DIY or TRADE), week ending 7 Jul 2024 to 29 Nov 2026. Amounts AUD ex GST. Synthetic.'
AS
WITH weeks AS (
  SELECT DATEADD(week, ROW_NUMBER() OVER (ORDER BY SEQ4()) - 1, '2024-07-07'::DATE) AS week_ending
  FROM TABLE(GENERATOR(ROWCOUNT => 126))
),
cal AS (
  SELECT week_ending,
         IFF(MONTH(week_ending) >= 7, YEAR(week_ending) + 1, YEAR(week_ending)) AS fy,
         MONTH(week_ending) AS mth
  FROM weeks
),
cal2 AS (
  SELECT week_ending, fy, mth,
         FLOOR(DATEDIFF(day, DATE_FROM_PARTS(fy - 1, 7, 1), week_ending) / 7) + 1 AS fw
  FROM cal
),
stores AS (
  SELECT s.*,
         IFF(STORE_NAME = 'Bunnings Geelong', 0.11,
             -0.03 + (ABS(HASH(STORE_CODE, 'growth')) % 9000) / 100000.0) AS g
  FROM BABY_MART_DEMO.BUNNINGS.DIM_STORE s
),
custs AS (
  SELECT column1 AS customer_type FROM VALUES ('DIY'), ('TRADE')
),
grid AS (
  SELECT c.week_ending, c.fy, c.fw, c.mth, s.STORE_CODE, s.OPEN_DATE, s.SIZE_FACTOR, s.g,
         p.PRODUCT_CODE, p.DEPARTMENT, p.SHELF_PRICE_INC_GST, p.BASE_UNITS, t.customer_type
  FROM cal2 c
  JOIN stores s ON c.week_ending >= s.OPEN_DATE
  CROSS JOIN BABY_MART_DEMO.BUNNINGS.DIM_PRODUCT p
  CROSS JOIN custs t
),
shaped AS (
  SELECT g.*,
         -- Trade's share of each department's units.
         CASE DEPARTMENT WHEN 'Building Materials' THEN 0.72 WHEN 'Plumbing' THEN 0.62
              WHEN 'Electrical & Lighting' THEN 0.50 WHEN 'Paint' THEN 0.45 WHEN 'Tools' THEN 0.40
              WHEN 'Storage & Cleaning' THEN 0.15 WHEN 'Garden' THEN 0.12 ELSE 0.08 END AS trade_share,
         -- Australian seasons: spring and summer for the garden and the BBQ.
         CASE
           WHEN DEPARTMENT = 'Garden' THEN CASE WHEN mth IN (9,10,11) THEN 1.35 WHEN mth IN (12,1,2) THEN 1.15
                                                WHEN mth IN (3,4,5) THEN 0.95 ELSE 0.70 END
           WHEN DEPARTMENT = 'Outdoor Living' THEN CASE WHEN mth IN (10,11,12) THEN 1.50 WHEN mth IN (1,2) THEN 1.20
                                                        WHEN mth IN (3,4,9) THEN 0.95 ELSE 0.60 END
           WHEN DEPARTMENT = 'Tools' AND mth = 9 THEN 1.20
           WHEN mth = 12 THEN 1.15
           WHEN mth = 1 THEN 0.90
           ELSE 1.00
         END AS season,
         -- FY2025 is the base year; FY2026 grows by g, FY2027 by a further half of g.
         CASE fy WHEN 2025 THEN 1.0 WHEN 2026 THEN 1 + g ELSE (1 + g) * (1 + g / 2) END AS growth,
         IFF(DATEDIFF(day, OPEN_DATE, week_ending) < 56 AND OPEN_DATE > '2024-07-01', 0.70, 1.0) AS ramp,
         (ABS(HASH(STORE_CODE, PRODUCT_CODE, week_ending, customer_type, 'n')) % 10000) / 10000.0 AS n1,
         (ABS(HASH(STORE_CODE, PRODUCT_CODE, week_ending, customer_type, 'r')) % 10000) / 10000.0 AS n2
  FROM grid g
),
units AS (
  SELECT week_ending, fy, fw, STORE_CODE, PRODUCT_CODE, customer_type, SHELF_PRICE_INC_GST,
         FLOOR(BASE_UNITS * SIZE_FACTOR * season * growth * ramp
               * IFF(customer_type = 'TRADE', trade_share, 1 - trade_share)
               * (0.80 + 0.40 * n1) + n2) AS u
  FROM shaped
)
SELECT week_ending, fy, fw, STORE_CODE, PRODUCT_CODE, customer_type, u,
       ROUND(u * SHELF_PRICE_INC_GST / 1.1 * IFF(customer_type = 'TRADE', 0.93, 1.0), 2)
FROM units
WHERE u > 0;

-- ── Weekly stock count, with state subtotal rows ─────────────────────────────
-- The stock system writes one row per store and product at each Sunday count,
-- and one subtotal row per state and product (STORE_CODE NULL) that adds up
-- that state's stores. 13 counts: 6 Sep to 29 Nov 2026.
CREATE OR REPLACE TABLE BABY_MART_DEMO.BUNNINGS.FACT_STOCK_WEEKLY (
  COUNT_DATE DATE COMMENT 'Sunday of the weekly stock count. Stock is a snapshot: use the latest COUNT_DATE, never add counts across weeks.',
  STATE VARCHAR COMMENT 'State of the store, or of the state subtotal row',
  STORE_CODE VARCHAR COMMENT 'Store counted. NULL on state subtotal rows, which add up all of that state''s stores: filter STORE_CODE IS NOT NULL before totalling, or stock counts twice.',
  PRODUCT_CODE VARCHAR COMMENT 'Product counted',
  UNITS_ON_HAND NUMBER COMMENT 'Units on hand at the count. On a state subtotal row (STORE_CODE NULL), the sum of that state''s stores.',
  UNITS_ON_ORDER NUMBER COMMENT 'Units ordered from the supplier or the distribution centre and not yet received'
) COMMENT = 'Weekly stock count (Sunday close), 6 Sep to 29 Nov 2026. Grain: one row per store, product and count date, PLUS one state subtotal row per state, product and count date where STORE_CODE is NULL (the sum of that state''s stores). Totalling every row counts stock twice: keep STORE_CODE IS NOT NULL. Stock is a snapshot: use the latest COUNT_DATE. Synthetic.'
AS
WITH counts AS (
  SELECT DATEADD(week, ROW_NUMBER() OVER (ORDER BY SEQ4()) - 1, '2026-09-06'::DATE) AS count_date
  FROM TABLE(GENERATOR(ROWCOUNT => 13))
),
store_rows AS (
  SELECT c.count_date, s.STATE, s.STORE_CODE, p.PRODUCT_CODE,
         -- 2 to 6 weeks of cover, moving week to week.
         FLOOR(p.BASE_UNITS * s.SIZE_FACTOR
               * (2 + 4 * (ABS(HASH(s.STORE_CODE, p.PRODUCT_CODE, c.count_date, 'cover')) % 10000) / 10000.0)
               + (ABS(HASH(s.STORE_CODE, p.PRODUCT_CODE, c.count_date, 'r')) % 10000) / 10000.0) AS on_hand,
         FLOOR(p.BASE_UNITS * s.SIZE_FACTOR
               * (2 * (ABS(HASH(s.STORE_CODE, p.PRODUCT_CODE, c.count_date, 'order')) % 10000) / 10000.0)) AS on_order
  FROM counts c
  CROSS JOIN BABY_MART_DEMO.BUNNINGS.DIM_STORE s
  CROSS JOIN BABY_MART_DEMO.BUNNINGS.DIM_PRODUCT p
)
SELECT count_date, STATE, STORE_CODE, PRODUCT_CODE, on_hand, on_order FROM store_rows
UNION ALL
SELECT count_date, STATE, NULL, PRODUCT_CODE, SUM(on_hand), SUM(on_order)
FROM store_rows GROUP BY count_date, STATE, PRODUCT_CODE;

-- ── Checks: the figures the reference answers rest on ────────────────────────
SELECT 'stores' AS what, COUNT(*) AS n FROM BABY_MART_DEMO.BUNNINGS.DIM_STORE
UNION ALL SELECT 'products', COUNT(*) FROM BABY_MART_DEMO.BUNNINGS.DIM_PRODUCT
UNION ALL SELECT 'sales rows', COUNT(*) FROM BABY_MART_DEMO.BUNNINGS.FACT_SALES_WEEKLY
UNION ALL SELECT 'stock rows', COUNT(*) FROM BABY_MART_DEMO.BUNNINGS.FACT_STOCK_WEEKLY;
