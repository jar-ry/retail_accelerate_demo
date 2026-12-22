{{ config(alias='DT_CUSTOMER_SEGMENT_PERFORMANCE') }}

SELECT
    sup.SUPPLIER_KEY,
    sup.SUPPLIER_NAME,
    b.BRAND_NAME,
    seg.SEGMENT_NAME,
    d.FISCAL_YEAR,
    d.FISCAL_QUARTER,
    COUNT(DISTINCT f.CUSTOMER_KEY)   AS CUSTOMER_COUNT,
    SUM(f.NET_REVENUE)               AS REVENUE,
    SUM(f.QUANTITY)                  AS UNITS,
    AVG(f.QUANTITY)                  AS AVG_ITEMS_PER_TXN,
    COUNT(DISTINCT f.TRANSACTION_ID) AS TRANSACTION_COUNT
FROM {{ ref('sales_fact_transaction_lines') }} f
JOIN {{ ref('shared_dim_date') }} d              ON d.DATE_KEY = f.DATE_KEY
JOIN {{ ref('shared_dim_product') }} p           ON p.PRODUCT_KEY = f.PRODUCT_KEY
JOIN {{ ref('shared_dim_brand') }} b             ON b.BRAND_KEY = p.BRAND_KEY
JOIN {{ ref('shared_dim_supplier') }} sup        ON sup.SUPPLIER_KEY = p.SUPPLIER_KEY
JOIN {{ ref('customer_dim_customer') }} c        ON c.CUSTOMER_KEY = f.CUSTOMER_KEY
JOIN {{ ref('shared_dim_customer_segment') }} seg ON seg.SEGMENT_KEY = c.SEGMENT_KEY
WHERE f.CUSTOMER_KEY IS NOT NULL
GROUP BY ALL
