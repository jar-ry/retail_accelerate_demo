{{ config(unique_key=['OBSERVED_DATE', 'SKU', 'COMPETITOR_NAME']) }}

-- Competitor shelf-price scrapes arrive as JSON; flatten and type them.
WITH src AS (
    SELECT *
    FROM {{ source('market', 'price_scrape') }}
    {% if is_incremental() %}
    WHERE _LOADED_AT > (SELECT COALESCE(MAX(_LOADED_AT), '1900-01-01'::TIMESTAMP_LTZ) FROM {{ this }})
    {% endif %}
)
SELECT
    TRY_TO_TIMESTAMP_TZ(PAYLOAD:observed_at::VARCHAR)::DATE AS OBSERVED_DATE,
    TRY_TO_TIMESTAMP_TZ(PAYLOAD:observed_at::VARCHAR)       AS OBSERVED_AT,
    UPPER(TRIM(PAYLOAD:sku::VARCHAR))                       AS SKU,
    PAYLOAD:retailer::VARCHAR                               AS COMPETITOR_NAME,
    PAYLOAD:shelf_price::NUMBER(10,2)                       AS COMPETITOR_PRICE,
    PAYLOAD:our_price::NUMBER(10,2)                         AS OUR_PRICE,
    _LOADED_AT
FROM src
WHERE PAYLOAD:sku IS NOT NULL
QUALIFY ROW_NUMBER() OVER (PARTITION BY OBSERVED_DATE, SKU, COMPETITOR_NAME ORDER BY _LOADED_AT DESC) = 1
