{{ config(alias='FACT_INVENTORY', materialized='incremental', incremental_strategy='merge',
          unique_key='INVENTORY_KEY', cluster_by=['DATE_KEY']) }}

SELECT INVENTORY_KEY, DATE_KEY, STORE_KEY, PRODUCT_KEY, STOCK_ON_HAND, STOCK_ON_ORDER, RECEIPTS_QTY,
       DAYS_SINCE_LAST_SALE, SNAPSHOT_DATE, _LOADED_AT AS LOADED_AT
FROM {{ ref('fct_inventory_snapshots') }}
{% if is_incremental() %}
WHERE _LOADED_AT > (SELECT COALESCE(MAX(LOADED_AT), '1900-01-01'::TIMESTAMP_LTZ) FROM {{ this }})
{% endif %}
