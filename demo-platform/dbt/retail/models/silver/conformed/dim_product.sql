{{ config(unique_key='PRODUCT_KEY') }}

SELECT
    {{ code_key('p.SKU', 3) }}                AS PRODUCT_KEY,
    p.SKU                                     AS SKU_CODE,
    p.PRODUCT_NAME,
    {{ code_key('p.BRAND_CODE', 2) }}         AS BRAND_KEY,
    {{ code_key('p.SUPPLIER_CODE', 3) }}      AS SUPPLIER_KEY,
    p.CATEGORY,
    p.CLASS,
    p.SUBCLASS,
    p.UNIT_COST,
    p.UNIT_RETAIL,
    ROUND(1 - p.UNIT_COST / NULLIF(p.UNIT_RETAIL, 0), 2) AS MARGIN_PCT,
    p.SEASON,
    p.LIFECYCLE_STAGE,
    p.BRAND_NAME,
    p._LOADED_AT
FROM {{ ref('stg_pim__products') }} p
