-- Silver-to-gold parity: every conformed till line, stock row and purchase
-- order reaches gold, and revenue is the same in both layers.
WITH checks AS (
    SELECT 'sales lines' AS WHAT,
           (SELECT COUNT(*) FROM {{ ref('fct_sales_lines') }}) AS SILVER,
           (SELECT COUNT(*) FROM {{ ref('sales_fact_transaction_lines') }}) AS GOLD
    UNION ALL
    SELECT 'revenue',
           (SELECT ROUND(SUM(NET_REVENUE)) FROM {{ ref('fct_sales_lines') }}),
           (SELECT ROUND(SUM(NET_REVENUE)) FROM {{ ref('sales_fact_transaction_lines') }})
    UNION ALL
    SELECT 'stock snapshots',
           (SELECT COUNT(*) FROM {{ ref('fct_inventory_snapshots') }}),
           (SELECT COUNT(*) FROM {{ ref('merch_fact_inventory') }})
    UNION ALL
    SELECT 'purchase order lines',
           (SELECT COUNT(*) FROM {{ ref('fct_purchase_order_lines') }}),
           (SELECT COUNT(*) FROM {{ ref('supply_fact_purchase_orders') }})
)
SELECT * FROM checks WHERE SILVER <> GOLD
