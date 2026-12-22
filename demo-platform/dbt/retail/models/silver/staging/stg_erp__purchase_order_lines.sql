{{ config(unique_key=['PO_NUMBER', 'PO_LINE']) }}

-- The ERP re-sends a PO line when it is received, so bronze holds change
-- records. Silver keeps the latest state of each line.
WITH src AS (
    SELECT *
    FROM {{ source('erp', 'purchase_order_line') }}
    {% if is_incremental() %}
    WHERE _LOADED_AT > (SELECT COALESCE(MAX(_LOADED_AT), '1900-01-01'::TIMESTAMP_LTZ) FROM {{ this }})
    {% endif %}
)
SELECT
    PO_NUMBER,
    PO_LINE,
    UPPER(TRIM(SUPPLIER_CODE)) AS SUPPLIER_CODE,
    UPPER(TRIM(SKU))           AS SKU,
    DC_CODE,
    ORDER_DATE,
    EXPECTED_DELIVERY_DATE,
    ACTUAL_DELIVERY_DATE,
    ORDER_QTY,
    RECEIVED_QTY,
    UNIT_COST,
    STATUS,
    _LOADED_AT
FROM src
QUALIFY ROW_NUMBER() OVER (PARTITION BY PO_NUMBER, PO_LINE ORDER BY _LOADED_AT DESC) = 1
