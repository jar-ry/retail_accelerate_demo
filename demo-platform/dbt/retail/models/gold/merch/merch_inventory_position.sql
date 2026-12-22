{{ config(alias='INVENTORY_POSITION') }}

-- Stock position on the latest snapshot of each store and product, against the
-- last four weeks' rate of sale: weeks of cover and a stock status.
WITH latest AS (
    SELECT *
    FROM {{ ref('merch_fact_inventory') }}
    QUALIFY ROW_NUMBER() OVER (PARTITION BY STORE_KEY, PRODUCT_KEY ORDER BY DATE_KEY DESC) = 1
), sales_end AS (
    SELECT MAX(BUSINESS_DATE) AS LAST_SALE_DATE FROM {{ ref('sales_fact_transaction_lines') }}
), recent AS (
    SELECT f.STORE_KEY, f.PRODUCT_KEY, SUM(f.QUANTITY) / 4.0 AS AVG_WEEKLY_UNITS
    FROM {{ ref('sales_fact_transaction_lines') }} f, sales_end e
    WHERE f.BUSINESS_DATE > DATEADD('day', -28, e.LAST_SALE_DATE)
    GROUP BY 1, 2
)
SELECT
    l.SNAPSHOT_DATE,
    st.STORE_KEY, st.STORE_NAME, st.STATE, st.REGION,
    p.PRODUCT_KEY, p.SKU_CODE, p.PRODUCT_NAME, b.BRAND_NAME, p.CATEGORY, p.CLASS,
    l.STOCK_ON_HAND, l.STOCK_ON_ORDER, l.DAYS_SINCE_LAST_SALE,
    COALESCE(r.AVG_WEEKLY_UNITS, 0) AS AVG_WEEKLY_UNITS,
    ROUND(l.STOCK_ON_HAND / NULLIF(r.AVG_WEEKLY_UNITS, 0), 1) AS WEEKS_OF_COVER,
    ROUND(l.STOCK_ON_HAND * p.UNIT_COST, 2) AS STOCK_VALUE_AT_COST,
    CASE
        WHEN l.STOCK_ON_HAND <= 0 THEN 'OUT_OF_STOCK'
        WHEN r.AVG_WEEKLY_UNITS > 0 AND l.STOCK_ON_HAND / r.AVG_WEEKLY_UNITS < 1 THEN 'LOW'
        WHEN r.AVG_WEEKLY_UNITS IS NULL OR l.STOCK_ON_HAND / r.AVG_WEEKLY_UNITS > 12 THEN 'OVERSTOCK'
        ELSE 'HEALTHY'
    END AS STOCK_STATUS
FROM latest l
JOIN {{ ref('shared_dim_store') }} st  ON st.STORE_KEY = l.STORE_KEY
JOIN {{ ref('shared_dim_product') }} p ON p.PRODUCT_KEY = l.PRODUCT_KEY
JOIN {{ ref('shared_dim_brand') }} b   ON b.BRAND_KEY = p.BRAND_KEY
LEFT JOIN recent r ON r.STORE_KEY = l.STORE_KEY AND r.PRODUCT_KEY = l.PRODUCT_KEY
