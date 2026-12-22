{{ config(alias='PRODUCT_CATALOG', materialized='incremental', incremental_strategy='merge',
          unique_key='PRODUCT_KEY') }}

-- One searchable description per product (Cortex Search MERCH.PRODUCT_SEARCH).
-- Incremental so the table persists and the search service keeps tracking it.
WITH sales_end AS (
    SELECT MAX(BUSINESS_DATE) AS LAST_SALE_DATE FROM {{ ref('sales_fact_transaction_lines') }}
), recent AS (
    SELECT f.PRODUCT_KEY, SUM(f.QUANTITY) AS UNITS_13W, SUM(f.NET_REVENUE) AS REVENUE_13W
    FROM {{ ref('sales_fact_transaction_lines') }} f, sales_end e
    WHERE f.BUSINESS_DATE > DATEADD('week', -13, e.LAST_SALE_DATE)
    GROUP BY 1
)
SELECT
    p.PRODUCT_KEY, p.SKU_CODE, p.PRODUCT_NAME, b.BRAND_NAME, b.PRICE_TIER, b.BRAND_ORIGIN, s.SUPPLIER_NAME,
    p.CATEGORY, p.CLASS, p.SUBCLASS, p.UNIT_RETAIL, p.MARGIN_PCT, p.SEASON, p.LIFECYCLE_STAGE,
    COALESCE(r.UNITS_13W, 0) AS UNITS_13W,
    COALESCE(r.REVENUE_13W, 0) AS REVENUE_13W,
    p.PRODUCT_NAME || ': ' || p.CATEGORY || ' > ' || p.CLASS || ' (' || p.SUBCLASS || '). '
        || b.BRAND_NAME || ' is a ' || LOWER(b.PRICE_TIER) || '-tier brand from ' || b.BRAND_ORIGIN
        || ', supplied by ' || s.SUPPLIER_NAME || '. Retail AUD ' || TO_CHAR(p.UNIT_RETAIL, '999,990.00')
        || ', lifecycle ' || p.LIFECYCLE_STAGE || ', season ' || p.SEASON || '. '
        || COALESCE(r.UNITS_13W, 0) || ' units sold in the last 13 weeks.' AS PRODUCT_DESCRIPTION
FROM {{ ref('shared_dim_product') }} p
JOIN {{ ref('shared_dim_brand') }} b    ON b.BRAND_KEY = p.BRAND_KEY
JOIN {{ ref('shared_dim_supplier') }} s ON s.SUPPLIER_KEY = p.SUPPLIER_KEY
LEFT JOIN recent r ON r.PRODUCT_KEY = p.PRODUCT_KEY
