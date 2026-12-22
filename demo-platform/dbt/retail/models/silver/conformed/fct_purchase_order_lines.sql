{{ config(unique_key='PO_KEY') }}

-- Purchase-order lines with their delivery outcome. A line is on time when it
-- arrived by the expected date, in full when every unit was received, and
-- DIFOT (delivered in full, on time) when both.
WITH po AS (
    SELECT *
    FROM {{ ref('stg_erp__purchase_order_lines') }}
    {% if is_incremental() %}
    WHERE _LOADED_AT > (SELECT COALESCE(MAX(_LOADED_AT), '1900-01-01'::TIMESTAMP_LTZ) FROM {{ this }})
    {% endif %}
)
SELECT
    ABS(HASH(po.PO_NUMBER, po.PO_LINE))           AS PO_KEY,
    po.PO_NUMBER,
    po.PO_LINE,
    {{ code_key('po.SUPPLIER_CODE', 3) }}         AS SUPPLIER_KEY,
    {{ code_key('po.SKU', 3) }}                   AS PRODUCT_KEY,
    CAST(NULL AS NUMBER)                          AS STORE_KEY,
    po.DC_CODE,
    po.ORDER_DATE,
    po.EXPECTED_DELIVERY_DATE                     AS EXPECTED_DELIVERY,
    po.ACTUAL_DELIVERY_DATE                       AS ACTUAL_DELIVERY,
    po.ORDER_QTY,
    po.RECEIVED_QTY,
    po.UNIT_COST,
    po.STATUS                                     AS PO_STATUS,
    IFF(po.STATUS = 'DELIVERED', po.ACTUAL_DELIVERY_DATE <= po.EXPECTED_DELIVERY_DATE, NULL) AS IS_ON_TIME,
    IFF(po.STATUS = 'DELIVERED', po.RECEIVED_QTY >= po.ORDER_QTY, NULL)                       AS IS_IN_FULL,
    IFF(po.STATUS = 'DELIVERED', po.ACTUAL_DELIVERY_DATE <= po.EXPECTED_DELIVERY_DATE
                                 AND po.RECEIVED_QTY >= po.ORDER_QTY, NULL)                   AS IS_DIFOT,
    po._LOADED_AT
FROM po
