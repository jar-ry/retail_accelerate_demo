{{ config(unique_key='INVENTORY_KEY', cluster_by=['DATE_KEY']) }}

WITH snaps AS (
    SELECT *
    FROM {{ ref('stg_wms__stock_snapshots') }}
    {% if is_incremental() %}
    WHERE _LOADED_AT > (SELECT COALESCE(MAX(_LOADED_AT), '1900-01-01'::TIMESTAMP_LTZ) FROM {{ this }})
    {% endif %}
)
SELECT
    {{ date_key('s.SNAPSHOT_DATE') }} * 100000000 + {{ code_key('s.STORE_CODE', 1) }} * 100000
        + {{ code_key('s.SKU', 3) }}               AS INVENTORY_KEY,
    {{ date_key('s.SNAPSHOT_DATE') }}             AS DATE_KEY,
    {{ code_key('s.STORE_CODE', 1) }}             AS STORE_KEY,
    {{ code_key('s.SKU', 3) }}                    AS PRODUCT_KEY,
    s.ON_HAND                                     AS STOCK_ON_HAND,
    s.ON_ORDER                                    AS STOCK_ON_ORDER,
    s.RECEIVED_QTY                                AS RECEIPTS_QTY,
    s.DAYS_SINCE_LAST_SALE,
    s.SNAPSHOT_DATE,
    s._LOADED_AT
FROM snaps s
