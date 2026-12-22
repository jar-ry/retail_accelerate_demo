-- =============================================================================
-- Bronze: Baby Mart's source systems, as each one lands its data. Append-only,
-- untyped where the source is semi-structured (JSON kept as VARIANT), and
-- every row carries its load metadata. Cleaning happens in silver (dbt).
-- =============================================================================

-- ---- Landing: where source files arrive -------------------------------------
DEFINE STAGE RETAIL_BRONZE.LANDING.INBOUND
    DIRECTORY = (ENABLE = TRUE)
    COMMENT = 'Inbound files from every source system: <source>/<YYYY-MM-DD>/<file>.';

DEFINE FILE FORMAT RETAIL_BRONZE.LANDING.CSV_WITH_HEADER
    TYPE = CSV
    PARSE_HEADER = TRUE
    FIELD_OPTIONALLY_ENCLOSED_BY = '"'
    NULL_IF = ('', 'NULL')
    COMMENT = 'CSV exports with a header row (POS, ERP, WMS).';

DEFINE FILE FORMAT RETAIL_BRONZE.LANDING.JSON_LINES
    TYPE = JSON
    STRIP_OUTER_ARRAY = TRUE
    COMMENT = 'JSON documents, one per record (PIM feed, price scrapes).';

-- ---- POS ----------------------------------------------------------------------
DEFINE TABLE RETAIL_BRONZE.POS.SALES_LINE (
    TXN_ID        VARCHAR       COMMENT 'Till transaction id.',
    LINE_NO       NUMBER        COMMENT 'Line within the transaction.',
    BUSINESS_DATE DATE          COMMENT 'Trading date the store reports the sale under.',
    TXN_TS        TIMESTAMP_NTZ COMMENT 'Till timestamp, store local time.',
    STORE_CODE    VARCHAR       COMMENT 'Store code, e.g. S001.',
    REGISTER_NO   NUMBER,
    SKU           VARCHAR       COMMENT 'Product SKU scanned.',
    MEMBER_ID     VARCHAR       COMMENT 'Loyalty member scanned at the till, if any.',
    PROMO_CODE    VARCHAR       COMMENT 'Promotion applied, if any.',
    QTY           NUMBER,
    UNIT_PRICE    NUMBER(10,2)  COMMENT 'Shelf price, AUD.',
    DISCOUNT_AMT  NUMBER(10,2)  COMMENT 'Discount on the line, AUD.',
    NET_AMOUNT    NUMBER(12,2)  COMMENT 'Line value after discount, AUD.',
    TENDER_TYPE   VARCHAR,
    _BATCH_ID     VARCHAR       COMMENT 'Load batch (BASELINE or DRIP-<date>).',
    _SOURCE_FILE  VARCHAR       COMMENT 'File the row arrived in.',
    _LOADED_AT    TIMESTAMP_LTZ COMMENT 'When the row was loaded.'
)
DATA_METRIC_SCHEDULE = 'TRIGGER_ON_CHANGES'
COMMENT = 'POS till lines, one row per line as exported nightly by each store. May contain re-sent lines.';

-- ---- ERP ----------------------------------------------------------------------
DEFINE TABLE RETAIL_BRONZE.ERP.STORE_MASTER (
    STORE_CODE   VARCHAR,
    STORE_NAME   VARCHAR,
    STATE        VARCHAR,
    REGION       VARCHAR COMMENT 'Metro, Regional or CBD.',
    CITY         VARCHAR,
    LATITUDE     FLOAT,
    LONGITUDE    FLOAT,
    STORE_FORMAT VARCHAR COMMENT 'Standard or Large Format.',
    OPEN_DATE    DATE,
    STATUS       VARCHAR,
    _BATCH_ID    VARCHAR,
    _SOURCE_FILE VARCHAR,
    _LOADED_AT   TIMESTAMP_LTZ
)
DATA_METRIC_SCHEDULE = 'TRIGGER_ON_CHANGES'
COMMENT = 'Store master from the ERP.';

DEFINE TABLE RETAIL_BRONZE.ERP.SUPPLIER_MASTER (
    SUPPLIER_CODE  VARCHAR,
    SUPPLIER_NAME  VARCHAR,
    CONTACT_NAME   VARCHAR COMMENT 'Account manager at the supplier (personal data).',
    CONTACT_EMAIL  VARCHAR COMMENT 'Account manager email (personal data).',
    PAYMENT_TERMS  VARCHAR,
    LEAD_TIME_DAYS NUMBER  COMMENT 'Contracted lead time from order to delivery.',
    _BATCH_ID      VARCHAR,
    _SOURCE_FILE   VARCHAR,
    _LOADED_AT     TIMESTAMP_LTZ
)
DATA_METRIC_SCHEDULE = 'TRIGGER_ON_CHANGES'
COMMENT = 'Supplier master from the ERP.';

DEFINE TABLE RETAIL_BRONZE.ERP.PROMOTION (
    PROMO_CODE     VARCHAR,
    PROMOTION_NAME VARCHAR,
    MECHANIC       VARCHAR COMMENT '% Off, Multi-buy, Bundle, GWP or BOGO.',
    DISCOUNT_PCT   NUMBER(5,2),
    START_DATE     DATE,
    END_DATE       DATE,
    CHANNEL        VARCHAR COMMENT 'All, Online or Instore.',
    _BATCH_ID      VARCHAR,
    _SOURCE_FILE   VARCHAR,
    _LOADED_AT     TIMESTAMP_LTZ
)
COMMENT = 'Promotion calendar from the ERP.';

DEFINE TABLE RETAIL_BRONZE.ERP.PURCHASE_ORDER_LINE (
    PO_NUMBER              VARCHAR,
    PO_LINE                NUMBER,
    SUPPLIER_CODE          VARCHAR,
    SKU                    VARCHAR,
    DC_CODE                VARCHAR COMMENT 'Distribution centre receiving the order.',
    ORDER_DATE             DATE,
    EXPECTED_DELIVERY_DATE DATE,
    ACTUAL_DELIVERY_DATE   DATE,
    ORDER_QTY              NUMBER,
    RECEIVED_QTY           NUMBER,
    UNIT_COST              NUMBER(10,2),
    STATUS                 VARCHAR COMMENT 'OPEN or DELIVERED.',
    _BATCH_ID              VARCHAR,
    _SOURCE_FILE           VARCHAR,
    _LOADED_AT             TIMESTAMP_LTZ
)
DATA_METRIC_SCHEDULE = 'TRIGGER_ON_CHANGES'
COMMENT = 'Purchase order lines from the ERP, as change records: a delivery re-sends the line with its receipt. Latest record wins.';

-- ---- PIM ----------------------------------------------------------------------
DEFINE TABLE RETAIL_BRONZE.PIM.BRAND (
    BRAND_CODE    VARCHAR,
    BRAND_NAME    VARCHAR,
    SUPPLIER_CODE VARCHAR,
    PRICE_TIER    VARCHAR COMMENT 'Premium, Mid or Value.',
    BRAND_ORIGIN  VARCHAR,
    _BATCH_ID     VARCHAR,
    _SOURCE_FILE  VARCHAR,
    _LOADED_AT    TIMESTAMP_LTZ
)
COMMENT = 'Brand list from the product information system.';

DEFINE TABLE RETAIL_BRONZE.PIM.PRODUCT_FEED (
    RECORD       VARIANT COMMENT 'One product document: sku, name, brand, hierarchy, pricing, season, lifecycle.',
    _BATCH_ID    VARCHAR,
    _SOURCE_FILE VARCHAR,
    _LOADED_AT   TIMESTAMP_LTZ
)
DATA_METRIC_SCHEDULE = 'TRIGGER_ON_CHANGES'
COMMENT = 'Product feed from the PIM, one JSON document per SKU per publish.';

-- ---- CRM ----------------------------------------------------------------------
DEFINE TABLE RETAIL_BRONZE.CRM.SEGMENT (
    SEGMENT_CODE        NUMBER,
    SEGMENT_NAME        VARCHAR,
    SEGMENT_DESCRIPTION VARCHAR,
    _BATCH_ID           VARCHAR,
    _SOURCE_FILE        VARCHAR,
    _LOADED_AT          TIMESTAMP_LTZ
)
COMMENT = 'Customer segments defined in the CRM.';

DEFINE TABLE RETAIL_BRONZE.CRM.LOYALTY_MEMBER (
    MEMBER_ID          VARCHAR,
    SEGMENT_CODE       NUMBER,
    FIRST_NAME         VARCHAR COMMENT 'Personal data.',
    LAST_NAME          VARCHAR COMMENT 'Personal data.',
    EMAIL              VARCHAR COMMENT 'Personal data.',
    MOBILE             VARCHAR COMMENT 'Personal data.',
    POSTCODE           VARCHAR,
    STATE              VARCHAR,
    AGE_BAND           VARCHAR,
    GENDER             VARCHAR,
    LOYALTY_TIER       VARCHAR COMMENT 'Bronze, Silver, Gold or Platinum.',
    JOINED_DATE        DATE    COMMENT 'First purchase as a member.',
    LAST_PURCHASE_DATE DATE,
    LIFETIME_SPEND     NUMBER(12,2),
    TOTAL_TRANSACTIONS NUMBER,
    EMAIL_OPT_IN       BOOLEAN,
    _BATCH_ID          VARCHAR,
    _SOURCE_FILE       VARCHAR,
    _LOADED_AT         TIMESTAMP_LTZ
)
DATA_METRIC_SCHEDULE = 'TRIGGER_ON_CHANGES'
COMMENT = 'Loyalty members from the CRM. Holds personal data: masked for everyone but the pipeline.';

-- ---- WMS ----------------------------------------------------------------------
DEFINE TABLE RETAIL_BRONZE.WMS.STOCK_SNAPSHOT (
    SNAPSHOT_DATE        DATE,
    STORE_CODE           VARCHAR,
    SKU                  VARCHAR,
    ON_HAND              NUMBER,
    ON_ORDER             NUMBER,
    RECEIVED_QTY         NUMBER,
    DAYS_SINCE_LAST_SALE NUMBER,
    _BATCH_ID            VARCHAR,
    _SOURCE_FILE         VARCHAR,
    _LOADED_AT           TIMESTAMP_LTZ
)
DATA_METRIC_SCHEDULE = 'TRIGGER_ON_CHANGES'
COMMENT = 'Nightly stock-on-hand snapshot by store and SKU (a sampled range each night).';

-- ---- MARKET -------------------------------------------------------------------
DEFINE TABLE RETAIL_BRONZE.MARKET.PRICE_SCRAPE (
    PAYLOAD      VARIANT COMMENT 'One observation: retailer, sku, shelf_price, our_price, observed_at.',
    _BATCH_ID    VARCHAR,
    _SOURCE_FILE VARCHAR,
    _LOADED_AT   TIMESTAMP_LTZ
)
COMMENT = 'Weekly competitor shelf-price scrapes, as JSON.';

-- ---- FEEDBACK -----------------------------------------------------------------
DEFINE TABLE RETAIL_BRONZE.FEEDBACK.CUSTOMER_FEEDBACK (
    FEEDBACK_ID   VARCHAR,
    CHANNEL       VARCHAR COMMENT 'SURVEY, REVIEW, CARE (email) or SOCIAL.',
    SUBMITTED_AT  TIMESTAMP_NTZ,
    MEMBER_ID     VARCHAR,
    STORE_CODE    VARCHAR,
    SKU           VARCHAR,
    PLATFORM      VARCHAR COMMENT 'Social platform, for SOCIAL.',
    NPS_SCORE     NUMBER  COMMENT '0-10, surveys only.',
    STAR_RATING   NUMBER  COMMENT '1-5, reviews only.',
    FEEDBACK_TEXT VARCHAR COMMENT 'What the customer wrote. NULL for a score-only survey.',
    _BATCH_ID     VARCHAR,
    _SOURCE_FILE  VARCHAR,
    _LOADED_AT    TIMESTAMP_LTZ
)
DATA_METRIC_SCHEDULE = 'TRIGGER_ON_CHANGES'
COMMENT = 'Customer voice: post-purchase surveys, product reviews, care emails and social posts (synthetic).';

-- Reference lists for the referential-integrity checks. The column names differ
-- from the checked column on purpose: DCM rejects a two-table DMF attachment
-- whose columns share a name ("ambiguous column name"), plain ALTER TABLE does not.
DEFINE VIEW RETAIL_BRONZE.ERP.KNOWN_STORE_CODES
    COMMENT = 'Store codes the ERP knows; reference for POS referential-integrity checks.'
AS SELECT DISTINCT STORE_CODE AS KNOWN_STORE_CODE FROM RETAIL_BRONZE.ERP.STORE_MASTER;

DEFINE VIEW RETAIL_BRONZE.ERP.KNOWN_SUPPLIER_CODES
    COMMENT = 'Supplier codes the ERP knows; reference for purchase-order referential-integrity checks.'
AS SELECT DISTINCT SUPPLIER_CODE AS KNOWN_SUPPLIER_CODE FROM RETAIL_BRONZE.ERP.SUPPLIER_MASTER;

-- Writers load bronze; the pipeline (CORE_DEPLOYER) owns it all.
GRANT READ, WRITE ON STAGE RETAIL_BRONZE.LANDING.INBOUND TO DATABASE ROLE RETAIL_BRONZE.WRITER;
GRANT USAGE ON FILE FORMAT RETAIL_BRONZE.LANDING.CSV_WITH_HEADER TO DATABASE ROLE RETAIL_BRONZE.READER;
GRANT USAGE ON FILE FORMAT RETAIL_BRONZE.LANDING.JSON_LINES TO DATABASE ROLE RETAIL_BRONZE.READER;
