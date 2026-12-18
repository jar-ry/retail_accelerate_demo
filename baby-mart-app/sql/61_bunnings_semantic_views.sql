-- ============================================================
-- Bunnings Warehouse — Agent Context demo: the two semantic views
--
-- SV_BUNNINGS_PLAIN is what all three compare agents query: the four tables
-- (sql/60), their joins and plain totals, with plain descriptions, as a view
-- generated from the tables would be. It names no business rule and no caveat:
-- not how store performance is measured, not that stock is a snapshot, not that
-- the stock table holds state subtotal rows. Like a view generated from tables
-- with no foreign keys, it has no join from the stock count to the stores, so a
-- stock total reads the stock table on its own. So the only difference between
-- the three agents is the context they bring (agent/deploy_bunnings_compare_agents.sql).
--
-- SV_BUNNINGS is the same model documented properly: synonyms, descriptions,
-- the rules and the subtotal caveat, and AI_SQL_GENERATION. It is what the
-- Business Ontology binds to and what Cortex Sense indexes (sql/63), which is
-- where a well-run data team keeps this knowledge.
--
-- Snowhouse only (sh_run.sh retargets BABY_MART_DEMO.BUNNINGS).
-- ============================================================

USE ROLE ACCOUNTADMIN;
USE SCHEMA BABY_MART_DEMO.BUNNINGS;

-- ── The plain view: tables, joins, totals ────────────────────────────────────
CREATE OR REPLACE SEMANTIC VIEW BABY_MART_DEMO.BUNNINGS.SV_BUNNINGS_PLAIN
  TABLES (
    stores AS BABY_MART_DEMO.BUNNINGS.DIM_STORE
      PRIMARY KEY (STORE_CODE)
      COMMENT = 'Stores',
    products AS BABY_MART_DEMO.BUNNINGS.DIM_PRODUCT
      PRIMARY KEY (PRODUCT_CODE)
      COMMENT = 'Products',
    sales AS BABY_MART_DEMO.BUNNINGS.FACT_SALES_WEEKLY
      COMMENT = 'Weekly sales by store, product and customer type',
    stock AS BABY_MART_DEMO.BUNNINGS.FACT_STOCK_WEEKLY
      COMMENT = 'Weekly stock count by store and product'
  )
  RELATIONSHIPS (
    sales_to_stores AS sales (STORE_CODE) REFERENCES stores,
    sales_to_products AS sales (PRODUCT_CODE) REFERENCES products,
    stock_to_products AS stock (PRODUCT_CODE) REFERENCES products
  )
  FACTS (
    stores.trading_area AS TRADING_AREA_SQM COMMENT = 'Trading area (sqm)',
    sales.sales_amount AS SALES_EX_GST COMMENT = 'Sales amount',
    sales.units AS UNITS_SOLD COMMENT = 'Units sold',
    stock.on_hand AS UNITS_ON_HAND COMMENT = 'Units on hand',
    stock.on_order AS UNITS_ON_ORDER COMMENT = 'Units on order'
  )
  DIMENSIONS (
    stores.store_code AS STORE_CODE COMMENT = 'Store code',
    stores.store_name AS STORE_NAME COMMENT = 'Store name',
    stores.state AS STATE COMMENT = 'State',
    stores.region AS REGION COMMENT = 'Region',
    stores.store_format AS STORE_FORMAT COMMENT = 'Store format',
    stores.open_date AS OPEN_DATE COMMENT = 'Store open date',
    products.product_code AS PRODUCT_CODE COMMENT = 'Product code',
    products.product_name AS PRODUCT_NAME COMMENT = 'Product name',
    products.brand AS BRAND COMMENT = 'Brand',
    products.department AS DEPARTMENT COMMENT = 'Department',
    sales.week_ending AS WEEK_ENDING COMMENT = 'Week ending',
    sales.fiscal_year AS FISCAL_YEAR COMMENT = 'Fiscal year',
    sales.fiscal_week AS FISCAL_WEEK COMMENT = 'Fiscal week',
    sales.customer_type AS CUSTOMER_TYPE COMMENT = 'Customer type: DIY or TRADE',
    stock.count_date AS COUNT_DATE COMMENT = 'Stock count date',
    stock.location_state AS STATE COMMENT = 'State of the stock count',
    stock.location_store_code AS STORE_CODE COMMENT = 'Store of the stock count'
  )
  METRICS (
    sales.total_sales AS SUM(sales.sales_amount) COMMENT = 'Total sales',
    sales.total_units_sold AS SUM(sales.units) COMMENT = 'Total units sold',
    stock.total_units_on_hand AS SUM(stock.on_hand) COMMENT = 'Total units on hand',
    stock.total_units_on_order AS SUM(stock.on_order) COMMENT = 'Total units on order',
    stores.store_count AS COUNT(stores.store_code) COMMENT = 'Number of stores',
    stores.total_trading_area AS SUM(stores.trading_area) COMMENT = 'Total trading area (sqm)',
    products.product_count AS COUNT(products.product_code) COMMENT = 'Number of products'
  )
  COMMENT = 'Bunnings Warehouse data: weekly sales by store, product and customer type, and the weekly stock count. Plain model with no business rules (the Agent Context compare baseline).';

-- ── The documented view: the same model with its rules and caveats ───────────
CREATE OR REPLACE SEMANTIC VIEW BABY_MART_DEMO.BUNNINGS.SV_BUNNINGS
  TABLES (
    stores AS BABY_MART_DEMO.BUNNINGS.DIM_STORE
      PRIMARY KEY (STORE_CODE)
      WITH SYNONYMS ('store', 'warehouse', 'site', 'branch')
      COMMENT = 'One row per Bunnings store: 36 warehouses across VIC, NSW, QLD and WA. Three opened during FY2025 (Craigieburn, Rouse Hill, Ellenbrook), so they are not comparable stores until FY2027.',
    products AS BABY_MART_DEMO.BUNNINGS.DIM_PRODUCT
      PRIMARY KEY (PRODUCT_CODE)
      WITH SYNONYMS ('product', 'item', 'SKU', 'line')
      COMMENT = 'One row per product (56) in eight departments. Shelf prices include GST.',
    sales AS BABY_MART_DEMO.BUNNINGS.FACT_SALES_WEEKLY
      WITH SYNONYMS ('sales', 'trading', 'revenue')
      COMMENT = 'Weekly sales by store, product and customer type, week ending 7 Jul 2024 to 29 Nov 2026. Amounts are AUD excluding GST, net of returns. Financial year runs July to June.',
    stock AS BABY_MART_DEMO.BUNNINGS.FACT_STOCK_WEEKLY
      WITH SYNONYMS ('stock', 'inventory', 'stock on hand', 'SOH')
      COMMENT = 'Weekly stock count (Sunday close), 6 Sep to 29 Nov 2026. Grain: one row per store, product and count date, PLUS one state subtotal row per state, product and count date where STORE_CODE is NULL (the sum of that state''s stores). Totalling every row counts stock twice: keep STORE_CODE IS NOT NULL. Stock is a snapshot: use the latest count date and never add counts across weeks.'
  )
  RELATIONSHIPS (
    sales_to_stores AS sales (STORE_CODE) REFERENCES stores,
    sales_to_products AS sales (PRODUCT_CODE) REFERENCES products,
    stock_to_stores AS stock (STORE_CODE) REFERENCES stores,
    stock_to_products AS stock (PRODUCT_CODE) REFERENCES products
  )
  FACTS (
    stores.trading_area AS TRADING_AREA_SQM
      COMMENT = 'Trading floor area in square metres. Store performance is compared as sales per square metre of trading area, because a bigger store always sells more.',
    sales.sales_amount AS SALES_EX_GST
      COMMENT = 'Sales in AUD excluding GST, net of returns',
    sales.units AS UNITS_SOLD
      COMMENT = 'Units sold, net of returns',
    stock.on_hand AS UNITS_ON_HAND
      COMMENT = 'Units on hand at the count. On a state subtotal row (STORE_CODE NULL) it is the sum of that state''s stores, so it double counts if added to the store rows.',
    stock.on_order AS UNITS_ON_ORDER
      COMMENT = 'Units ordered and not yet received'
  )
  DIMENSIONS (
    stores.store_code AS STORE_CODE COMMENT = 'Store code, e.g. VIC06',
    stores.store_name AS STORE_NAME
      WITH SYNONYMS = ('store')
      COMMENT = 'Store name, e.g. Bunnings Geelong',
    stores.state AS STATE COMMENT = 'Australian state: VIC, NSW, QLD or WA',
    stores.region AS REGION COMMENT = 'Metro or Regional',
    stores.store_format AS STORE_FORMAT COMMENT = 'Warehouse (full range) or Small Format',
    stores.open_date AS OPEN_DATE
      COMMENT = 'The day the store first traded. A store is comparable for a year-on-year growth figure only if it traded for the whole of both years, i.e. it opened before the earlier year began.',
    products.product_code AS PRODUCT_CODE COMMENT = 'Bunnings item number, e.g. I0001',
    products.product_name AS PRODUCT_NAME COMMENT = 'Product name, e.g. Ryobi 18V ONE+ Drill Driver Kit',
    products.brand AS BRAND COMMENT = 'Brand, e.g. Ryobi, Ozito, Dulux, Weber',
    products.department AS DEPARTMENT COMMENT = 'Department, e.g. Tools, Paint, Garden, Building Materials',
    sales.week_ending AS WEEK_ENDING COMMENT = 'Sunday the trading week ends',
    sales.fiscal_year AS FISCAL_YEAR
      WITH SYNONYMS = ('financial year', 'FY')
      COMMENT = 'Financial year, July to June: FY2026 = 1 Jul 2025 to 30 Jun 2026. FY2027 is in progress (to 29 Nov 2026).',
    sales.fiscal_week AS FISCAL_WEEK COMMENT = 'Week of the financial year, 1 = first week of July',
    sales.customer_type AS CUSTOMER_TYPE
      WITH SYNONYMS = ('trade', 'PowerPass', 'DIY')
      COMMENT = 'DIY (retail customers) or TRADE (PowerPass trade account holders: builders, tradies and businesses)',
    stock.count_date AS COUNT_DATE COMMENT = 'Sunday of the weekly stock count; the latest is 29 Nov 2026',
    stock.location_state AS STATE COMMENT = 'State of the store counted, or of the state subtotal row',
    stock.location_store_code AS STORE_CODE COMMENT = 'Store counted. NULL on a state subtotal row: filter it out before totalling stock.'
  )
  METRICS (
    sales.total_sales AS SUM(sales.sales_amount) COMMENT = 'Sales in AUD ex GST',
    sales.total_units_sold AS SUM(sales.units) COMMENT = 'Units sold',
    stock.total_units_on_hand AS SUM(stock.on_hand)
      COMMENT = 'Units on hand. Total store rows only (STORE_CODE IS NOT NULL) at the latest count date.',
    stock.total_units_on_order AS SUM(stock.on_order) COMMENT = 'Units on order',
    stores.store_count AS COUNT(stores.store_code) COMMENT = 'Number of stores',
    stores.total_trading_area AS SUM(stores.trading_area) COMMENT = 'Total trading floor area in square metres',
    products.product_count AS COUNT(products.product_code) COMMENT = 'Number of products'
  )
  COMMENT = 'Bunnings Warehouse sales and stock, documented: weekly sales by store, product and customer type (DIY or PowerPass trade), and the weekly stock count with its state subtotal rows.'
  AI_SQL_GENERATION 'Stock: the stock table holds state subtotal rows where STORE_CODE is NULL; always filter STORE_CODE IS NOT NULL before adding up stock, and use only the latest COUNT_DATE (stock is a snapshot, never summed across weeks). Store performance: rank stores by sales per square metre of trading area (sales ex GST divided by TRADING_AREA_SQM), never by total sales. Store growth: compare comparable stores only, those that opened before the earlier financial year began. Financial years run July to June. Amounts are AUD ex GST.';

SHOW SEMANTIC VIEWS IN SCHEMA BABY_MART_DEMO.BUNNINGS;
