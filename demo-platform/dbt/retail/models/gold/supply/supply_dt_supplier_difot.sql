{{ config(alias='DT_SUPPLIER_DIFOT') }}

-- Supplier delivery performance by brand and the fiscal week the delivery was
-- due, computed from the purchase-order receipts. Brand total rows have CLASS
-- NULL; class rows break the same orders down by product class.
WITH delivered AS (
    SELECT b.BRAND_NAME, p.CATEGORY, p.CLASS, d.FISCAL_YEAR, d.FISCAL_WEEK, po.IS_DIFOT
    FROM {{ ref('supply_fact_purchase_orders') }} po
    JOIN {{ ref('shared_dim_product') }} p ON p.PRODUCT_KEY = po.PRODUCT_KEY
    JOIN {{ ref('shared_dim_brand') }} b   ON b.BRAND_KEY = p.BRAND_KEY
    JOIN {{ ref('shared_dim_date') }} d    ON d.CALENDAR_DATE = po.EXPECTED_DELIVERY
    WHERE po.PO_STATUS = 'DELIVERED'
)
SELECT
    BRAND_NAME,
    CATEGORY,
    FISCAL_YEAR,
    FISCAL_WEEK,
    ROUND(100 * COUNT_IF(IS_DIFOT) / COUNT(*), 1)::FLOAT AS DIFOT_PCT,
    COUNT(*)                                       AS ORDERS_TOTAL,
    COUNT_IF(IS_DIFOT)                             AS ORDERS_ON_TIME,
    CLASS
FROM delivered
GROUP BY GROUPING SETS ((BRAND_NAME, CATEGORY, FISCAL_YEAR, FISCAL_WEEK),
                        (BRAND_NAME, CATEGORY, CLASS, FISCAL_YEAR, FISCAL_WEEK))
