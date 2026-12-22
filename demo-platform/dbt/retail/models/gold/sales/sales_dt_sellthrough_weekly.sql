{{ config(alias='DT_SELLTHROUGH_WEEKLY') }}

-- POS sell-through by supplier, brand, class, store and fiscal week: the table
-- the Baby Mart app's sales pages and the category agents read.
SELECT
    p.SUPPLIER_KEY,
    sup.SUPPLIER_NAME,
    b.BRAND_KEY,
    b.BRAND_NAME,
    p.CATEGORY,
    p.CLASS,
    st.STORE_KEY,
    st.STORE_NAME,
    st.STATE,
    st.REGION,
    d.FISCAL_WEEK,
    d.FISCAL_MONTH,
    d.FISCAL_QUARTER,
    d.FISCAL_YEAR,
    SUM(f.QUANTITY)                                   AS UNITS_SOLD,
    SUM(f.NET_REVENUE)                                AS REVENUE,
    AVG(f.UNIT_PRICE)                                 AS AVG_PRICE,
    SUM(f.MARGIN_AMOUNT)                              AS MARGIN,
    NULL::NUMBER                                      AS STOCK_ON_HAND,
    NULL::FLOAT                                       AS SELL_THROUGH_RATE,
    NULL::FLOAT                                       AS WEEKS_OF_COVER,
    SUM(f.QUANTITY) / COUNT(DISTINCT d.CALENDAR_DATE) * 7 AS RATE_OF_SALE,
    MIN(d.WEEK_START_DATE)                            AS WEEK_START_DATE
FROM {{ ref('sales_fact_transaction_lines') }} f
JOIN {{ ref('shared_dim_date') }} d      ON d.DATE_KEY = f.DATE_KEY
JOIN {{ ref('shared_dim_product') }} p   ON p.PRODUCT_KEY = f.PRODUCT_KEY
JOIN {{ ref('shared_dim_brand') }} b     ON b.BRAND_KEY = p.BRAND_KEY
JOIN {{ ref('shared_dim_supplier') }} sup ON sup.SUPPLIER_KEY = p.SUPPLIER_KEY
JOIN {{ ref('shared_dim_store') }} st    ON st.STORE_KEY = f.STORE_KEY
GROUP BY ALL
