{{ config(unique_key='TRANSACTION_LINE_KEY', cluster_by=['DATE_KEY']) }}

-- Till lines on the Baby Mart keys. Cost comes from the product master, so
-- margin = net revenue - quantity x unit cost, as in Baby Mart.
WITH lines AS (
    SELECT *
    FROM {{ ref('stg_pos__sales_lines') }}
    {% if is_incremental() %}
    WHERE _LOADED_AT > (SELECT COALESCE(MAX(_LOADED_AT), '1900-01-01'::TIMESTAMP_LTZ) FROM {{ this }})
    {% endif %}
)
SELECT
    -- Baby Mart's key: the number in the transaction id (TXN00000001 -> 1); Baby
    -- Mart's tills write one line per transaction, so line 1 keeps that key.
    IFF(l.LINE_NO = 1, TRY_TO_NUMBER(SUBSTR(l.TXN_ID, 4)), ABS(HASH(l.TXN_ID, l.LINE_NO))) AS TRANSACTION_LINE_KEY,
    l.TXN_ID                                    AS TRANSACTION_ID,
    {{ date_key('l.BUSINESS_DATE') }}           AS DATE_KEY,
    {{ code_key('l.STORE_CODE', 1) }}           AS STORE_KEY,
    {{ code_key('l.SKU', 3) }}                  AS PRODUCT_KEY,
    {{ code_key('l.MEMBER_ID', 4) }}            AS CUSTOMER_KEY,
    {{ code_key('l.PROMO_CODE', 3) }}           AS PROMOTION_KEY,
    l.QTY                                       AS QUANTITY,
    l.UNIT_PRICE,
    l.DISCOUNT_AMT                              AS DISCOUNT_AMOUNT,
    l.NET_AMOUNT                                AS NET_REVENUE,
    ROUND(l.QTY * p.UNIT_COST, 2)               AS COST_AMOUNT,
    ROUND(l.NET_AMOUNT - l.QTY * p.UNIT_COST, 2) AS MARGIN_AMOUNT,
    l.BUSINESS_DATE,
    l.TXN_TS,
    l.STORE_CODE,
    l.SKU,
    l._LOADED_AT
FROM lines l
LEFT JOIN {{ ref('dim_product') }} p ON p.SKU_CODE = l.SKU
