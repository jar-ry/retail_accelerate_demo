{{ config(alias='FACT_TRANSACTION_LINES', materialized='incremental', incremental_strategy='merge',
          unique_key='TRANSACTION_LINE_KEY', cluster_by=['DATE_KEY']) }}

-- Till lines on the Baby Mart keys, as the Baby Mart app's CURATED table.
SELECT TRANSACTION_LINE_KEY, TRANSACTION_ID, DATE_KEY, STORE_KEY, PRODUCT_KEY, CUSTOMER_KEY, PROMOTION_KEY,
       QUANTITY, UNIT_PRICE, DISCOUNT_AMOUNT, NET_REVENUE, COST_AMOUNT, MARGIN_AMOUNT,
       BUSINESS_DATE, _LOADED_AT AS LOADED_AT
FROM {{ ref('fct_sales_lines') }}
{% if is_incremental() %}
WHERE _LOADED_AT > (SELECT COALESCE(MAX(LOADED_AT), '1900-01-01'::TIMESTAMP_LTZ) FROM {{ this }})
{% endif %}
