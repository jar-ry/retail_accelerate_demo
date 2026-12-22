{{ config(unique_key='BRAND_KEY') }}

SELECT
    {{ code_key('b.BRAND_CODE', 2) }}       AS BRAND_KEY,
    b.BRAND_NAME,
    {{ code_key('b.SUPPLIER_CODE', 3) }}    AS SUPPLIER_KEY,
    b.PRICE_TIER,
    b.BRAND_ORIGIN,
    b.BRAND_CODE,
    b._LOADED_AT
FROM {{ ref('stg_pim__brands') }} b
