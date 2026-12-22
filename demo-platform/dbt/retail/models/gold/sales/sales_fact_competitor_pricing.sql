{{ config(alias='FACT_COMPETITOR_PRICING', materialized='incremental', incremental_strategy='merge',
          unique_key='COMPETITOR_PRICE_KEY') }}

SELECT COMPETITOR_PRICE_KEY, DATE_KEY, PRODUCT_KEY, COMPETITOR_NAME, COMPETITOR_PRICE, OUR_PRICE,
       PRICE_GAP_PCT, SCRAPE_TIMESTAMP, _LOADED_AT AS LOADED_AT
FROM {{ ref('fct_competitor_prices') }}
{% if is_incremental() %}
WHERE _LOADED_AT > (SELECT COALESCE(MAX(LOADED_AT), '1900-01-01'::TIMESTAMP_LTZ) FROM {{ this }})
{% endif %}
