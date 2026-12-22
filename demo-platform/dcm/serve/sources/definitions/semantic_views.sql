-- =============================================================================
-- Semantic views: one per gold domain, each importing the shared brand and
-- supplier base, and an ENTERPRISE view composed from all of them. Names are
-- unique across every view (sellthrough.category vs promotions.promo_category)
-- so the composition never collides. A metric never reuses the name of a
-- column its own facts read (that would be a cycle), hence total_revenue etc.
-- =============================================================================

{% set fiscal_rules = "Fiscal years run July to June and are named for the year they end (FY2026 = July 2025 to June 2026). fiscal_week is the ISO week number, so fiscal weeks 27-52 are July-December and 1-26 are January-June. The data runs to the latest business date, so the latest fiscal year is incomplete: never compare its total with a full year. For growth or this year vs last year, compare the same fiscal weeks of both years (the weeks the latest year has data for) and say which weeks. Amounts are AUD. Percentages are on a 0-100 scale." %}

-- ---- Shared base -----------------------------------------------------------
DEFINE SEMANTIC VIEW {{ gold }}.SHARED.SV_RETAIL_BASE
  TABLES (
    brands AS {{ gold }}.SHARED.DIM_BRAND
      PRIMARY KEY (BRAND_KEY) UNIQUE (BRAND_NAME)
      WITH SYNONYMS ('brand', 'label')
      COMMENT = 'One row per brand Baby Mart ranges (25). The shared brand every domain view joins to.',
    suppliers AS {{ gold }}.SHARED.DIM_SUPPLIER
      PRIMARY KEY (SUPPLIER_KEY)
      WITH SYNONYMS ('vendor', 'supplier')
      COMMENT = 'One row per supplier, the company Baby Mart buys a brand from.'
  )
  RELATIONSHIPS (
    brand_to_supplier AS brands (SUPPLIER_KEY) REFERENCES suppliers
  )
  FACTS (
    suppliers.lead_time_days AS LEAD_TIME_DAYS COMMENT = 'Contracted lead time from order to delivery, in days'
  )
  DIMENSIONS (
    brands.brand_name AS BRAND_NAME WITH SYNONYMS = ('brand') COMMENT = 'Brand, e.g. Huggies, Bugaboo, Rascal + Friends',
    brands.brand_origin AS BRAND_ORIGIN COMMENT = 'Country the brand comes from',
    brands.price_tier AS PRICE_TIER COMMENT = 'Brand price positioning: Premium, Mid or Value',
    suppliers.supplier_name AS SUPPLIER_NAME WITH SYNONYMS = ('vendor') COMMENT = 'Supplier company, e.g. Kimberly-Clark (Huggies)',
    suppliers.supplier_code AS SUPPLIER_CODE COMMENT = 'Supplier code, e.g. SUP011',
    suppliers.payment_terms AS PAYMENT_TERMS COMMENT = 'Agreed payment terms, e.g. Net 30'
  )
  METRICS (
    brands.brand_count AS COUNT(BRAND_KEY) COMMENT = 'Number of brands',
    suppliers.supplier_count AS COUNT(SUPPLIER_KEY) COMMENT = 'Number of suppliers',
    suppliers.avg_lead_time_days AS AVG(suppliers.lead_time_days) COMMENT = 'Average contracted lead time in days'
  )
  COMMENT = 'Baby Mart shared base: brands and their suppliers. Imported by every gold domain view.'
  AI_SQL_GENERATION 'Brand and supplier names are matched exactly; Rascal + Friends includes the plus sign.';

-- ---- Sales -----------------------------------------------------------------
DEFINE SEMANTIC VIEW {{ gold }}.SALES.SV_SALES
  IMPORTS ({{ gold }}.SHARED.SV_RETAIL_BASE)
  TABLES (
    sellthrough AS {{ gold }}.SALES.DT_SELLTHROUGH_WEEKLY
      WITH SYNONYMS ('sales', 'POS', 'tills', 'sell-through')
      COMMENT = 'POS sell-through by brand, class, store and fiscal week.',
    promotions AS {{ gold }}.SALES.DT_PROMOTIONAL_EFFECTIVENESS
      COMMENT = 'Promotion results by promotion, mechanic and product, over every promotion period.',
    competitive AS {{ gold }}.SALES.DT_COMPETITIVE_POSITION
      WITH SYNONYMS ('competitor pricing', 'price position')
      COMMENT = 'Baby Mart shelf price against each competitor by product and fiscal week (Nappies & Wipes and Feeding).'
  )
  RELATIONSHIPS (
    sales_to_brand AS sellthrough (BRAND_NAME) REFERENCES brands (BRAND_NAME),
    promotions_to_brand AS promotions (BRAND_NAME) REFERENCES brands (BRAND_NAME),
    competitive_to_brand AS competitive (BRAND_NAME) REFERENCES brands (BRAND_NAME)
  )
  FACTS (
    sellthrough.units_sold_fact AS UNITS_SOLD,
    sellthrough.revenue_fact AS REVENUE,
    sellthrough.margin_fact AS MARGIN,
    sellthrough.rate_of_sale_fact AS RATE_OF_SALE,
    promotions.promo_units_fact AS PROMO_UNITS,
    promotions.promo_revenue_fact AS PROMO_REVENUE,
    promotions.promo_discount_fact AS TOTAL_DISCOUNT,
    promotions.promo_margin_fact AS PROMO_MARGIN,
    competitive.competitor_price_fact AS AVG_COMPETITOR_PRICE,
    competitive.our_price_fact AS AVG_OUR_PRICE,
    competitive.price_gap_fact AS AVG_PRICE_GAP_PCT
  )
  DIMENSIONS (
    sellthrough.category AS CATEGORY COMMENT = 'Product category: Prams & Strollers, Car Seats, Nappies & Wipes, Clothing, Feeding',
    sellthrough.class AS CLASS COMMENT = 'Product class within the category, e.g. Crawler Nappies, Capsule Stroller, Bottles',
    sellthrough.state AS STATE COMMENT = 'Australian state of the store',
    sellthrough.region AS REGION COMMENT = 'Store region: Metro, Regional or CBD',
    sellthrough.store_name AS STORE_NAME COMMENT = 'Store name, e.g. Baby Mart Chadstone',
    sellthrough.fiscal_year AS FISCAL_YEAR COMMENT = 'Fiscal year, July to June, named for the year it ends',
    sellthrough.fiscal_week AS FISCAL_WEEK COMMENT = 'ISO week number carried with the fiscal year (27-52 = Jul-Dec, 1-26 = Jan-Jun)',
    sellthrough.fiscal_quarter AS FISCAL_QUARTER COMMENT = 'Fiscal quarter (1 = Jul-Sep)',
    sellthrough.fiscal_month AS FISCAL_MONTH COMMENT = 'Fiscal month (1 = July)',
    sellthrough.week_start_date AS WEEK_START_DATE COMMENT = 'Monday the week starts on',
    promotions.mechanic AS MECHANIC WITH SYNONYMS = ('promotion type') COMMENT = 'Promotion mechanic: % Off, BOGO, Bundle, GWP, Multi-buy',
    promotions.promotion_name AS PROMOTION_NAME COMMENT = 'Promotion name',
    promotions.promo_category AS CATEGORY COMMENT = 'Category of the promoted product',
    competitive.competitor_name AS COMPETITOR_NAME WITH SYNONYMS = ('competitor', 'retailer') COMMENT = 'Competitor: Coles, Woolworths, Amazon AU, Chemist Warehouse',
    competitive.comp_product_name AS PRODUCT_NAME COMMENT = 'Product the price is compared on',
    competitive.comp_category AS CATEGORY COMMENT = 'Category of the compared product',
    competitive.comp_fiscal_year AS FISCAL_YEAR COMMENT = 'Fiscal year of the price observation',
    competitive.comp_fiscal_week AS FISCAL_WEEK COMMENT = 'Fiscal week of the price observation'
  )
  METRICS (
    sellthrough.total_revenue AS SUM(sellthrough.revenue_fact) WITH SYNONYMS = ('sales', 'net revenue', 'turnover') COMMENT = 'Net revenue in AUD',
    sellthrough.total_units AS SUM(sellthrough.units_sold_fact) WITH SYNONYMS = ('units', 'volume') COMMENT = 'Units sold',
    sellthrough.total_margin AS SUM(sellthrough.margin_fact) WITH SYNONYMS = ('GP', 'gross margin dollars') COMMENT = 'Gross margin in AUD',
    sellthrough.margin_pct AS SUM(sellthrough.margin_fact) / NULLIF(SUM(sellthrough.revenue_fact), 0) * 100
      WITH SYNONYMS = ('GM%', 'margin rate') COMMENT = 'Gross margin % (0-100): total margin over total revenue, never an average of rows',
    sellthrough.average_selling_price AS SUM(sellthrough.revenue_fact) / NULLIF(SUM(sellthrough.units_sold_fact), 0)
      WITH SYNONYMS = ('ASP') COMMENT = 'Average selling price in AUD: total revenue over total units',
    sellthrough.avg_rate_of_sale AS AVG(sellthrough.rate_of_sale_fact) WITH SYNONYMS = ('ROS') COMMENT = 'Units per store per week',
    promotions.total_promo_revenue AS SUM(promotions.promo_revenue_fact) COMMENT = 'Revenue sold on promotion, AUD',
    promotions.total_promo_units AS SUM(promotions.promo_units_fact) COMMENT = 'Units sold on promotion',
    promotions.promo_discount AS SUM(promotions.promo_discount_fact) WITH SYNONYMS = ('markdown', 'discount cost') COMMENT = 'Discount given on promotion, AUD',
    promotions.total_promo_margin AS SUM(promotions.promo_margin_fact) COMMENT = 'Margin earned on promotion, AUD',
    promotions.promo_margin_pct AS SUM(promotions.promo_margin_fact) / NULLIF(SUM(promotions.promo_revenue_fact), 0) * 100 COMMENT = 'Promotional margin % (0-100)',
    promotions.margin_per_discount_dollar AS SUM(promotions.promo_margin_fact) / NULLIF(SUM(promotions.promo_discount_fact), 0) COMMENT = 'Promo margin returned per AUD 1 of discount',
    competitive.competitor_price AS AVG(competitive.competitor_price_fact) COMMENT = 'Average competitor shelf price, AUD',
    competitive.our_price AS AVG(competitive.our_price_fact) COMMENT = 'Average Baby Mart shelf price on the same products, AUD',
    competitive.price_gap_pct AS AVG(competitive.price_gap_fact) WITH SYNONYMS = ('price gap', 'price index')
      COMMENT = 'Average price gap to the competitor in % (0-100 scale): positive means Baby Mart is dearer'
  )
  COMMENT = 'Baby Mart sales: POS sell-through, promotion effectiveness and competitor price position, joined to the shared brand and supplier.'
  AI_SQL_GENERATION '{{ fiscal_rules }} Margin % and ASP are always rebuilt from their totals. Promotions have no time dimension: say the figures cover every promotion period. A positive price_gap_pct means Baby Mart is dearer than the competitor; a brand with no competitor rows is not tracked, not zero.';

-- ---- Customer --------------------------------------------------------------
DEFINE SEMANTIC VIEW {{ gold }}.CUSTOMER.SV_CUSTOMER
  IMPORTS ({{ gold }}.SHARED.SV_RETAIL_BASE)
  TABLES (
    clv AS {{ gold }}.CUSTOMER.DT_CLV_BY_BRAND
      COMMENT = 'Customer lifetime value of each brand''s customers, by category.',
    segments AS {{ gold }}.CUSTOMER.DT_CUSTOMER_SEGMENT_PERFORMANCE
      COMMENT = 'Revenue and customers by customer segment, brand and fiscal quarter.',
    switching AS {{ gold }}.CUSTOMER.DT_BRAND_SWITCHING
      WITH SYNONYMS ('brand switching', 'churn to another brand')
      COMMENT = 'Customers whose next purchase in a class was another brand. Joined to the brand they switched FROM.',
    members AS {{ gold }}.CUSTOMER.DIM_CUSTOMER
      PRIMARY KEY (CUSTOMER_KEY)
      WITH SYNONYMS ('loyalty members', 'customers')
      COMMENT = 'Loyalty members (no personal data). Rows may be limited by state for some roles.'
  )
  RELATIONSHIPS (
    clv_to_brand AS clv (BRAND_NAME) REFERENCES brands (BRAND_NAME),
    segments_to_brand AS segments (BRAND_NAME) REFERENCES brands (BRAND_NAME),
    switching_to_brand AS switching (FROM_BRAND) REFERENCES brands (BRAND_NAME)
  )
  FACTS (
    clv.avg_clv_fact AS AVG_CLV,
    clv.clv_customers_fact AS CUSTOMER_COUNT,
    segments.segment_customers_fact AS CUSTOMER_COUNT,
    segments.segment_revenue_fact AS REVENUE,
    switching.switch_count_fact AS SWITCH_COUNT,
    members.lifetime_spend_fact AS LIFETIME_SPEND,
    members.member_key_fact AS CUSTOMER_KEY
  )
  DIMENSIONS (
    clv.clv_category AS CATEGORY COMMENT = 'Category the lifetime value is measured in',
    segments.segment_name AS SEGMENT_NAME WITH SYNONYMS = ('customer segment', 'shopper type')
      COMMENT = 'Segment: First-time Parents, Second-time Parents, Gift Buyers, Grandparents, Expecting, Registry Shoppers',
    segments.segment_fiscal_year AS FISCAL_YEAR COMMENT = 'Fiscal year of the segment figures',
    segments.segment_fiscal_quarter AS FISCAL_QUARTER COMMENT = 'Fiscal quarter of the segment figures',
    switching.switch_category AS CATEGORY COMMENT = 'Category the switch happened in',
    switching.switch_class AS CLASS COMMENT = 'Product class the switch happened in',
    switching.from_brand AS FROM_BRAND COMMENT = 'Brand the customers left',
    switching.to_brand AS TO_BRAND COMMENT = 'Brand the customers moved to',
    members.member_state AS STATE COMMENT = 'Member''s state',
    members.age_band AS AGE_BAND COMMENT = 'Age band, e.g. 25-34',
    members.gender AS GENDER COMMENT = 'F, M or Other',
    members.loyalty_tier AS LOYALTY_TIER COMMENT = 'Bronze, Silver, Gold or Platinum'
  )
  METRICS (
    clv.customer_lifetime_value AS SUM(clv.avg_clv_fact * clv.clv_customers_fact) / NULLIF(SUM(clv.clv_customers_fact), 0)
      WITH SYNONYMS = ('CLV', 'lifetime value') COMMENT = 'Average customer lifetime value in AUD, weighted by customers',
    clv.clv_customers AS SUM(clv.clv_customers_fact) COMMENT = 'Customers the CLV is measured over',
    segments.segment_revenue AS SUM(segments.segment_revenue_fact) COMMENT = 'Revenue from a customer segment, AUD',
    segments.segment_customers AS SUM(segments.segment_customers_fact) COMMENT = 'Customers in a segment',
    switching.total_switches AS SUM(switching.switch_count_fact) WITH SYNONYMS = ('switches', 'customers lost to another brand') COMMENT = 'Brand switches',
    members.member_count AS COUNT(members.member_key_fact) COMMENT = 'Loyalty members',
    members.avg_member_lifetime_spend AS AVG(members.lifetime_spend_fact) COMMENT = 'Average member lifetime spend, AUD'
  )
  COMMENT = 'Baby Mart customers: lifetime value, segments, brand switching and the loyalty base, joined to the shared brand.'
  AI_SQL_GENERATION '{{ fiscal_rules }} For customers a brand is losing, group total_switches by from_brand; for customers it is winning, by to_brand. customer_lifetime_value is weighted by customers; never average the per-row CLV.';

-- ---- Supply ----------------------------------------------------------------
DEFINE SEMANTIC VIEW {{ gold }}.SUPPLY.SV_SUPPLY
  IMPORTS ({{ gold }}.SHARED.SV_RETAIL_BASE)
  TABLES (
    difot AS {{ gold }}.SUPPLY.DT_SUPPLIER_DIFOT
      WITH SYNONYMS ('supplier performance', 'delivery performance')
      COMMENT = 'Delivered In Full On Time by brand and the fiscal week the delivery was due. CLASS NULL rows are brand totals.',
    purchase_orders AS {{ gold }}.SUPPLY.FACT_PURCHASE_ORDERS
      PRIMARY KEY (PO_KEY)
      WITH SYNONYMS ('POs', 'orders to suppliers')
      COMMENT = 'Purchase-order lines with their delivery outcome.'
  )
  RELATIONSHIPS (
    difot_to_brand AS difot (BRAND_NAME) REFERENCES brands (BRAND_NAME),
    po_to_supplier AS purchase_orders (SUPPLIER_KEY) REFERENCES suppliers (SUPPLIER_KEY)
  )
  FACTS (
    difot.difot_pct_fact AS DIFOT_PCT,
    difot.orders_total_fact AS ORDERS_TOTAL,
    difot.orders_on_time_fact AS ORDERS_ON_TIME,
    purchase_orders.open_line_fact AS IFF(PO_STATUS = 'OPEN', 1, 0),
    purchase_orders.delivered_qty_fact AS IFF(PO_STATUS = 'DELIVERED', RECEIVED_QTY, 0),
    purchase_orders.delivered_order_qty_fact AS IFF(PO_STATUS = 'DELIVERED', ORDER_QTY, 0),
    purchase_orders.po_value_fact AS ORDER_QTY * UNIT_COST
  )
  DIMENSIONS (
    difot.difot_category AS CATEGORY COMMENT = 'Category of the delivered brand',
    difot.difot_class AS CLASS COMMENT = 'Product class; NULL on the brand total row',
    difot.difot_fiscal_year AS FISCAL_YEAR COMMENT = 'Fiscal year the delivery was due',
    difot.difot_fiscal_week AS FISCAL_WEEK COMMENT = 'Fiscal week the delivery was due',
    difot.is_brand_total AS CLASS IS NULL
      COMMENT = 'TRUE for the brand total row. Filter to TRUE unless the question names a class, or totals are double counted.',
    purchase_orders.po_status AS PO_STATUS COMMENT = 'OPEN or DELIVERED',
    purchase_orders.dc_code AS DC_CODE COMMENT = 'Receiving distribution centre: DC-SYD, DC-MEL, DC-BNE',
    purchase_orders.po_order_date AS ORDER_DATE COMMENT = 'Date the order was raised',
    purchase_orders.po_expected_delivery AS EXPECTED_DELIVERY COMMENT = 'Date the delivery was due',
    purchase_orders.po_actual_delivery AS ACTUAL_DELIVERY COMMENT = 'Date the delivery arrived'
  )
  METRICS (
    difot.difot_rate_pct AS SUM(difot.difot_pct_fact * difot.orders_total_fact) / NULLIF(SUM(difot.orders_total_fact), 0)
      WITH SYNONYMS = ('DIFOT', 'OTIF', 'on-time in-full')
      COMMENT = 'DIFOT % (0-100) weighted by orders. The Baby Mart target is 96; below 90 is a red flag.',
    difot.total_orders AS SUM(difot.orders_total_fact) COMMENT = 'Delivered supplier orders',
    difot.on_time_orders AS SUM(difot.orders_on_time_fact) COMMENT = 'Orders delivered in full and on time',
    purchase_orders.open_po_lines AS SUM(purchase_orders.open_line_fact) COMMENT = 'Purchase-order lines not yet delivered',
    purchase_orders.fill_rate_pct AS SUM(purchase_orders.delivered_qty_fact) / NULLIF(SUM(purchase_orders.delivered_order_qty_fact), 0) * 100
      COMMENT = 'Units received over units ordered on delivered lines, % (0-100)',
    purchase_orders.po_value AS SUM(purchase_orders.po_value_fact) COMMENT = 'Ordered value at cost, AUD'
  )
  COMMENT = 'Baby Mart supply: supplier DIFOT by brand and week, and purchase orders, joined to the shared brand and supplier.'
  AI_SQL_GENERATION '{{ fiscal_rules }} Unless the question names a class, filter is_brand_total = TRUE. DIFOT % is weighted by orders and on a 0-100 scale, so DIFOT below 90% is difot_rate_pct < 90. The DIFOT target is 96.';

-- ---- Merchandise -----------------------------------------------------------
DEFINE SEMANTIC VIEW {{ gold }}.MERCH.SV_MERCH
  IMPORTS ({{ gold }}.SHARED.SV_RETAIL_BASE)
  TABLES (
    stock AS {{ gold }}.MERCH.INVENTORY_POSITION
      WITH SYNONYMS ('stock', 'inventory', 'stock on hand')
      COMMENT = 'Latest stock position of each store and product, with weeks of cover and a stock status.',
    catalog AS {{ gold }}.MERCH.PRODUCT_CATALOG
      PRIMARY KEY (PRODUCT_KEY)
      WITH SYNONYMS ('range', 'products', 'SKUs')
      COMMENT = 'The product range with price, lifecycle and recent sales.'
  )
  RELATIONSHIPS (
    stock_to_brand AS stock (BRAND_NAME) REFERENCES brands (BRAND_NAME),
    catalog_to_brand AS catalog (BRAND_NAME) REFERENCES brands (BRAND_NAME)
  )
  FACTS (
    stock.on_hand_fact AS STOCK_ON_HAND,
    stock.on_order_fact AS STOCK_ON_ORDER,
    stock.weekly_units_fact AS AVG_WEEKLY_UNITS,
    stock.stock_value_fact AS STOCK_VALUE_AT_COST,
    stock.out_of_stock_fact AS IFF(STOCK_STATUS = 'OUT_OF_STOCK', 1, 0),
    catalog.unit_retail_fact AS UNIT_RETAIL,
    catalog.units_13w_fact AS UNITS_13W,
    catalog.revenue_13w_fact AS REVENUE_13W,
    catalog.catalog_product_fact AS PRODUCT_KEY
  )
  DIMENSIONS (
    stock.stock_store_name AS STORE_NAME COMMENT = 'Store holding the stock',
    stock.stock_state AS STATE COMMENT = 'State of the store',
    stock.stock_region AS REGION COMMENT = 'Store region',
    stock.stock_category AS CATEGORY COMMENT = 'Product category',
    stock.stock_class AS CLASS COMMENT = 'Product class',
    stock.stock_product_name AS PRODUCT_NAME COMMENT = 'Product',
    stock.stock_status AS STOCK_STATUS COMMENT = 'OUT_OF_STOCK, LOW (under 1 week of cover), HEALTHY or OVERSTOCK (over 12 weeks or no recent sales)',
    stock.snapshot_date AS SNAPSHOT_DATE COMMENT = 'Date of the stock snapshot',
    catalog.catalog_category AS CATEGORY COMMENT = 'Product category',
    catalog.catalog_class AS CLASS COMMENT = 'Product class',
    catalog.catalog_product_name AS PRODUCT_NAME COMMENT = 'Product',
    catalog.lifecycle_stage AS LIFECYCLE_STAGE COMMENT = 'New, Core, Markdown or Exit',
    catalog.season AS SEASON COMMENT = 'Season the product belongs to, e.g. SS26, Continuity'
  )
  METRICS (
    stock.total_stock_units AS SUM(stock.on_hand_fact) WITH SYNONYMS = ('SOH', 'units on hand') COMMENT = 'Units on hand',
    stock.total_stock_on_order AS SUM(stock.on_order_fact) COMMENT = 'Units on order',
    stock.stock_value AS SUM(stock.stock_value_fact) COMMENT = 'Stock value at cost, AUD',
    stock.cover_weeks AS SUM(stock.on_hand_fact) / NULLIF(SUM(stock.weekly_units_fact), 0)
      WITH SYNONYMS = ('weeks of cover', 'WOC') COMMENT = 'Weeks of cover: units on hand over the last four weeks'' average weekly units',
    stock.out_of_stock_lines AS SUM(stock.out_of_stock_fact) COMMENT = 'Store-product lines with no stock',
    stock.ranged_lines AS COUNT(stock.on_hand_fact) COMMENT = 'Store-product lines with a stock record',
    catalog.product_count AS COUNT(catalog.catalog_product_fact) COMMENT = 'Products in the range',
    catalog.avg_retail_price AS AVG(catalog.unit_retail_fact) COMMENT = 'Average shelf price, AUD',
    catalog.units_last_13_weeks AS SUM(catalog.units_13w_fact) COMMENT = 'Units sold in the last 13 weeks'
  )
  COMMENT = 'Baby Mart merchandise: stock position and cover by store and product, and the product range, joined to the shared brand.'
  AI_SQL_GENERATION 'Stock is the latest snapshot of each store and product. Weeks of cover is rebuilt from totals (cover_weeks), never averaged. Out-of-stock rate = out_of_stock_lines / ranged_lines.';

-- ---- Customer voice --------------------------------------------------------
DEFINE SEMANTIC VIEW {{ gold }}.VOICE.SV_VOICE
  IMPORTS ({{ gold }}.SHARED.SV_RETAIL_BASE)
  TABLES (
    feedback AS {{ gold }}.VOICE.CUSTOMER_FEEDBACK
      PRIMARY KEY (FEEDBACK_ID)
      WITH SYNONYMS ('customer voice', 'reviews', 'surveys', 'NPS', 'complaints')
      COMMENT = 'Surveys, reviews, care emails and social posts, with their AI-read sentiment and theme.'
  )
  RELATIONSHIPS (
    feedback_to_brand AS feedback (BRAND_NAME) REFERENCES brands (BRAND_NAME)
  )
  FACTS (
    feedback.feedback_key_fact AS FEEDBACK_ID,
    feedback.nps_fact AS NPS_SCORE,
    feedback.star_fact AS STAR_RATING,
    feedback.survey_fact AS IFF(NPS_SCORE IS NOT NULL, 1, 0),
    feedback.promoter_fact AS IFF(NPS_GROUP = 'Promoter', 1, 0),
    feedback.detractor_fact AS IFF(NPS_GROUP = 'Detractor', 1, 0),
    feedback.negative_fact AS IFF(SENTIMENT = 'negative', 1, 0)
  )
  DIMENSIONS (
    feedback.channel AS CHANNEL COMMENT = 'SURVEY (post-purchase NPS), REVIEW (product review), CARE (email to customer care) or SOCIAL',
    feedback.theme AS THEME COMMENT = 'AI-read theme, e.g. Out of stock, Price and value, Staff and expert advice',
    feedback.sentiment AS SENTIMENT COMMENT = 'AI-read sentiment: positive, negative, neutral or mixed',
    feedback.voice_state AS STATE COMMENT = 'State of the store the feedback is about',
    feedback.voice_store_name AS STORE_NAME COMMENT = 'Store the feedback is about',
    feedback.voice_region AS REGION COMMENT = 'Store region',
    feedback.voice_category AS CATEGORY COMMENT = 'Category of the product bought',
    feedback.voice_class AS CLASS COMMENT = 'Class of the product bought',
    feedback.voice_product_name AS PRODUCT_NAME COMMENT = 'Product bought',
    feedback.voice_loyalty_tier AS LOYALTY_TIER COMMENT = 'Member tier of the customer',
    feedback.platform AS PLATFORM COMMENT = 'Social platform, for SOCIAL',
    feedback.feedback_date AS FEEDBACK_DATE COMMENT = 'Date the feedback was given',
    feedback.voice_fiscal_year AS FISCAL_YEAR COMMENT = 'Fiscal year of the feedback',
    feedback.voice_fiscal_week AS FISCAL_WEEK COMMENT = 'Fiscal week of the feedback',
    feedback.voice_week_start AS WEEK_START_DATE COMMENT = 'Monday of the feedback week',
    feedback.feedback_text AS FEEDBACK_TEXT COMMENT = 'What the customer wrote'
  )
  METRICS (
    feedback.feedback_items AS COUNT(feedback.feedback_key_fact) COMMENT = 'Feedback items',
    feedback.survey_count AS SUM(feedback.survey_fact) COMMENT = 'Surveys answered',
    feedback.nps AS (SUM(feedback.promoter_fact) - SUM(feedback.detractor_fact)) / NULLIF(SUM(feedback.survey_fact), 0) * 100
      WITH SYNONYMS = ('net promoter score') COMMENT = 'Net Promoter Score (-100..100): % promoters (9-10) minus % detractors (0-6) of surveys',
    feedback.avg_star_rating AS AVG(feedback.star_fact) COMMENT = 'Average star rating (1-5) of reviews',
    feedback.negative_share_pct AS SUM(feedback.negative_fact) / NULLIF(COUNT(feedback.feedback_key_fact), 0) * 100 COMMENT = 'Share of items read as negative, % (0-100)'
  )
  COMMENT = 'Baby Mart customer voice: what customers say, its sentiment and theme, and NPS, by store, product and week.'
  AI_SQL_GENERATION '{{ fiscal_rules }} NPS is only defined on surveys. A complaint can name a brand other than the product bought (brand_name): an out-of-stock complaint is about the brand the customer could not get, so read feedback_text for the brand named.';

-- ---- Enterprise: every domain, composed ------------------------------------
DEFINE SEMANTIC VIEW {{ gold }}.ENTERPRISE.SV_ENTERPRISE
  IMPORTS (
    {{ gold }}.SALES.SV_SALES,
    {{ gold }}.CUSTOMER.SV_CUSTOMER,
    {{ gold }}.SUPPLY.SV_SUPPLY,
    {{ gold }}.MERCH.SV_MERCH,
    {{ gold }}.VOICE.SV_VOICE
  )
  METRICS (
    revenue_per_switch AS sellthrough.total_revenue / NULLIF(switching.total_switches, 0)
      COMMENT = 'Brand revenue for each customer it lost to another brand: a cross-domain ratio only this view can answer'
  )
  COMMENT = 'Baby Mart enterprise view: sales, customers, supply, merchandise and customer voice, all joined through one shared brand and supplier.'
  AI_SQL_GENERATION '{{ fiscal_rules }}';

-- REFERENCES lets account teams read a view's definition, which the fork tool
-- rebuilds in their sandbox. GET_DDL does not yet honour the inherited
-- REFERENCES grant in RETAIL_CORE, so each view also gets a direct one.
{% for v in ['SHARED.SV_RETAIL_BASE', 'SALES.SV_SALES', 'CUSTOMER.SV_CUSTOMER', 'SUPPLY.SV_SUPPLY',
             'MERCH.SV_MERCH', 'VOICE.SV_VOICE', 'ENTERPRISE.SV_ENTERPRISE'] %}
GRANT REFERENCES ON SEMANTIC VIEW {{ gold }}.{{ v }} TO DATABASE ROLE {{ gold }}.READER;
{% endfor %}
