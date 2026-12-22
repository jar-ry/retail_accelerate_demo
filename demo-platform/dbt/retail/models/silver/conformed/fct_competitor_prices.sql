{{ config(unique_key='COMPETITOR_PRICE_KEY') }}

WITH prices AS (
    SELECT *
    FROM {{ ref('stg_market__competitor_prices') }}
    {% if is_incremental() %}
    WHERE _LOADED_AT > (SELECT COALESCE(MAX(_LOADED_AT), '1900-01-01'::TIMESTAMP_LTZ) FROM {{ this }})
    {% endif %}
)
SELECT
    ABS(HASH(OBSERVED_DATE, SKU, COMPETITOR_NAME))   AS COMPETITOR_PRICE_KEY,
    {{ date_key('OBSERVED_DATE') }}                  AS DATE_KEY,
    {{ code_key('SKU', 3) }}                         AS PRODUCT_KEY,
    COMPETITOR_NAME,
    COMPETITOR_PRICE,
    OUR_PRICE,
    ROUND((OUR_PRICE - COMPETITOR_PRICE) / NULLIF(COMPETITOR_PRICE, 0) * 100, 2) AS PRICE_GAP_PCT,
    OBSERVED_AT::TIMESTAMP_NTZ                       AS SCRAPE_TIMESTAMP,
    _LOADED_AT
FROM prices
