{{ config(unique_key='SKU') }}

-- The PIM feed is one JSON document per SKU per publish; flatten it and keep
-- the latest publish of each SKU.
SELECT
    UPPER(TRIM(RECORD:sku::VARCHAR))        AS SKU,
    RECORD:name::VARCHAR                    AS PRODUCT_NAME,
    RECORD:brand::VARCHAR                   AS BRAND_NAME,
    UPPER(RECORD:brand_code::VARCHAR)       AS BRAND_CODE,
    UPPER(RECORD:supplier_code::VARCHAR)    AS SUPPLIER_CODE,
    RECORD:hierarchy:category::VARCHAR      AS CATEGORY,
    RECORD:hierarchy:class::VARCHAR         AS CLASS,
    RECORD:hierarchy:subclass::VARCHAR      AS SUBCLASS,
    RECORD:pricing:cost::NUMBER(10,2)       AS UNIT_COST,
    RECORD:pricing:retail::NUMBER(10,2)     AS UNIT_RETAIL,
    RECORD:season::VARCHAR                  AS SEASON,
    RECORD:lifecycle::VARCHAR               AS LIFECYCLE_STAGE,
    TRY_TO_TIMESTAMP_TZ(RECORD:published_at::VARCHAR) AS PUBLISHED_AT,
    _LOADED_AT
FROM {{ source('pim', 'product_feed') }}
QUALIFY ROW_NUMBER() OVER (PARTITION BY UPPER(TRIM(RECORD:sku::VARCHAR))
                           ORDER BY TRY_TO_TIMESTAMP_TZ(RECORD:published_at::VARCHAR) DESC NULLS LAST, _LOADED_AT DESC) = 1
