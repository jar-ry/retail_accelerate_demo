{{ config(alias='DT_COMPETITIVE_POSITION') }}

SELECT
    d.FISCAL_WEEK,
    d.FISCAL_YEAR,
    p.PRODUCT_KEY,
    p.PRODUCT_NAME,
    p.CATEGORY,
    b.BRAND_NAME,
    cp.COMPETITOR_NAME,
    AVG(cp.COMPETITOR_PRICE) AS AVG_COMPETITOR_PRICE,
    AVG(cp.OUR_PRICE)        AS AVG_OUR_PRICE,
    AVG(cp.PRICE_GAP_PCT)    AS AVG_PRICE_GAP_PCT
FROM {{ ref('sales_fact_competitor_pricing') }} cp
JOIN {{ ref('shared_dim_date') }} d    ON d.DATE_KEY = cp.DATE_KEY
JOIN {{ ref('shared_dim_product') }} p ON p.PRODUCT_KEY = cp.PRODUCT_KEY
JOIN {{ ref('shared_dim_brand') }} b   ON b.BRAND_KEY = p.BRAND_KEY
GROUP BY ALL
