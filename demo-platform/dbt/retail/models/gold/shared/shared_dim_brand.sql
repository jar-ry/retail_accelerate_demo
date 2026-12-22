{{ config(alias='DIM_BRAND', unique_key='BRAND_KEY') }}
SELECT BRAND_KEY, BRAND_NAME, SUPPLIER_KEY, PRICE_TIER, BRAND_ORIGIN
FROM {{ ref('dim_brand') }}
