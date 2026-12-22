{{ config(unique_key=['SNAPSHOT_DATE', 'STORE_CODE', 'SKU'],
          cluster_by=['SNAPSHOT_DATE']) }}

-- Nightly stock snapshots. Negative stock is kept, not hidden: the silver
-- data-quality gate stops the pipeline on it.
WITH src AS (
    SELECT *
    FROM {{ source('wms', 'stock_snapshot') }}
    {% if is_incremental() %}
    WHERE _LOADED_AT > (SELECT COALESCE(MAX(_LOADED_AT), '1900-01-01'::TIMESTAMP_LTZ) FROM {{ this }})
    {% endif %}
)
SELECT
    SNAPSHOT_DATE,
    UPPER(TRIM(STORE_CODE)) AS STORE_CODE,
    UPPER(TRIM(SKU))        AS SKU,
    ON_HAND,
    COALESCE(ON_ORDER, 0)     AS ON_ORDER,
    COALESCE(RECEIVED_QTY, 0) AS RECEIVED_QTY,
    DAYS_SINCE_LAST_SALE,
    _LOADED_AT
FROM src
QUALIFY ROW_NUMBER() OVER (PARTITION BY SNAPSHOT_DATE, UPPER(TRIM(STORE_CODE)), UPPER(TRIM(SKU)) ORDER BY _LOADED_AT DESC) = 1
