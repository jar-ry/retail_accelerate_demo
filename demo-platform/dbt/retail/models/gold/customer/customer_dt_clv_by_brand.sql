{{ config(alias='DT_CLV_BY_BRAND') }}

SELECT
    p.CATEGORY,
    b.BRAND_NAME,
    b.BRAND_KEY,
    COUNT(DISTINCT c.CUSTOMER_KEY) AS CUSTOMER_COUNT,
    AVG(c.LIFETIME_SPEND)          AS AVG_CLV,
    MEDIAN(c.LIFETIME_SPEND)       AS MEDIAN_CLV,
    AVG(c.TOTAL_TRANSACTIONS)      AS AVG_TRANSACTIONS
FROM {{ ref('customer_dim_customer') }} c
JOIN {{ ref('sales_fact_transaction_lines') }} f ON f.CUSTOMER_KEY = c.CUSTOMER_KEY
JOIN {{ ref('shared_dim_product') }} p           ON p.PRODUCT_KEY = f.PRODUCT_KEY
JOIN {{ ref('shared_dim_brand') }} b             ON b.BRAND_KEY = p.BRAND_KEY
GROUP BY p.CATEGORY, b.BRAND_NAME, b.BRAND_KEY
