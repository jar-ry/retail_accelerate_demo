{{ config(alias='DT_BRAND_SWITCHING') }}

-- Customers whose next purchase in the same class was a different brand.
WITH history AS (
    SELECT f.CUSTOMER_KEY, p.CATEGORY, p.CLASS, b.BRAND_NAME, d.CALENDAR_DATE,
           ROW_NUMBER() OVER (PARTITION BY f.CUSTOMER_KEY, p.CATEGORY, p.CLASS
                              ORDER BY d.CALENDAR_DATE, f.TRANSACTION_LINE_KEY) AS PURCHASE_SEQ
    FROM {{ ref('sales_fact_transaction_lines') }} f
    JOIN {{ ref('shared_dim_date') }} d    ON d.DATE_KEY = f.DATE_KEY
    JOIN {{ ref('shared_dim_product') }} p ON p.PRODUCT_KEY = f.PRODUCT_KEY
    JOIN {{ ref('shared_dim_brand') }} b   ON b.BRAND_KEY = p.BRAND_KEY
    WHERE f.CUSTOMER_KEY IS NOT NULL
), switches AS (
    SELECT cur.CUSTOMER_KEY, cur.CATEGORY, cur.CLASS, prev.BRAND_NAME AS FROM_BRAND, cur.BRAND_NAME AS TO_BRAND
    FROM history cur
    JOIN history prev
      ON cur.CUSTOMER_KEY = prev.CUSTOMER_KEY AND cur.CATEGORY = prev.CATEGORY AND cur.CLASS = prev.CLASS
     AND cur.PURCHASE_SEQ = prev.PURCHASE_SEQ + 1
    WHERE cur.BRAND_NAME <> prev.BRAND_NAME
)
SELECT CATEGORY, CLASS, FROM_BRAND, TO_BRAND,
       COUNT(*) AS SWITCH_COUNT,
       COUNT(DISTINCT CUSTOMER_KEY) AS CUSTOMER_COUNT
FROM switches
GROUP BY CATEGORY, CLASS, FROM_BRAND, TO_BRAND
