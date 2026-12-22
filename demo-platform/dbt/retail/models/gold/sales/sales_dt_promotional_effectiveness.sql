{{ config(alias='DT_PROMOTIONAL_EFFECTIVENESS') }}

SELECT
    pr.PROMOTION_KEY,
    pr.PROMOTION_NAME,
    pr.MECHANIC,
    pr.DISCOUNT_PCT,
    p.PRODUCT_KEY,
    p.PRODUCT_NAME,
    b.BRAND_NAME,
    p.CATEGORY,
    SUM(f.QUANTITY)        AS PROMO_UNITS,
    SUM(f.NET_REVENUE)     AS PROMO_REVENUE,
    SUM(f.DISCOUNT_AMOUNT) AS TOTAL_DISCOUNT,
    SUM(f.MARGIN_AMOUNT)   AS PROMO_MARGIN
FROM {{ ref('sales_fact_transaction_lines') }} f
JOIN {{ ref('shared_dim_promotion') }} pr ON pr.PROMOTION_KEY = f.PROMOTION_KEY
JOIN {{ ref('shared_dim_product') }} p    ON p.PRODUCT_KEY = f.PRODUCT_KEY
JOIN {{ ref('shared_dim_brand') }} b      ON b.BRAND_KEY = p.BRAND_KEY
GROUP BY ALL
