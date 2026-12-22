{{ config(alias='FACT_PURCHASE_ORDERS', materialized='incremental', incremental_strategy='merge',
          unique_key='PO_KEY') }}

SELECT PO_KEY, PO_NUMBER, SUPPLIER_KEY, PRODUCT_KEY, STORE_KEY, ORDER_DATE, EXPECTED_DELIVERY, ACTUAL_DELIVERY,
       ORDER_QTY, RECEIVED_QTY, UNIT_COST, PO_STATUS, DC_CODE, IS_ON_TIME, IS_IN_FULL, IS_DIFOT,
       _LOADED_AT AS LOADED_AT
FROM {{ ref('fct_purchase_order_lines') }}
{% if is_incremental() %}
WHERE _LOADED_AT > (SELECT COALESCE(MAX(LOADED_AT), '1900-01-01'::TIMESTAMP_LTZ) FROM {{ this }})
{% endif %}
