{{ config(unique_key=['TXN_ID', 'LINE_NO'],
          cluster_by=['BUSINESS_DATE']) }}

-- POS till lines, typed and deduplicated. Stores sometimes re-send lines; the
-- latest copy of each (TXN_ID, LINE_NO) wins. Unknown store codes and missing
-- SKUs are kept: the silver data-quality gate stops the pipeline on them.
WITH src AS (
    SELECT *
    FROM {{ source('pos', 'sales_line') }}
    {% if is_incremental() %}
    WHERE _LOADED_AT > (SELECT COALESCE(MAX(_LOADED_AT), '1900-01-01'::TIMESTAMP_LTZ) FROM {{ this }})
    {% endif %}
)
SELECT
    TXN_ID,
    LINE_NO,
    BUSINESS_DATE,
    TXN_TS,
    UPPER(TRIM(STORE_CODE))  AS STORE_CODE,
    REGISTER_NO,
    UPPER(TRIM(SKU))         AS SKU,
    NULLIF(TRIM(MEMBER_ID), '') AS MEMBER_ID,
    NULLIF(TRIM(PROMO_CODE), '') AS PROMO_CODE,
    QTY,
    UNIT_PRICE,
    COALESCE(DISCOUNT_AMT, 0) AS DISCOUNT_AMT,
    NET_AMOUNT,
    TENDER_TYPE,
    _BATCH_ID,
    _LOADED_AT
FROM src
QUALIFY ROW_NUMBER() OVER (PARTITION BY TXN_ID, LINE_NO ORDER BY _LOADED_AT DESC) = 1
