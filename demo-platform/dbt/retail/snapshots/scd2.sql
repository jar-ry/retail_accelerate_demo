{% snapshot snp_products %}
{{ config(unique_key='SKU', strategy='check',
          check_cols=['PRODUCT_NAME', 'CATEGORY', 'CLASS', 'UNIT_COST', 'UNIT_RETAIL', 'LIFECYCLE_STAGE']) }}
-- SCD type 2 history of the product master: cost and price changes, re-ranging
-- and lifecycle moves, so a margin can be restated as of any date.
SELECT SKU, PRODUCT_NAME, BRAND_NAME, CATEGORY, CLASS, SUBCLASS, UNIT_COST, UNIT_RETAIL, SEASON, LIFECYCLE_STAGE
FROM {{ ref('stg_pim__products') }}
{% endsnapshot %}

{% snapshot snp_suppliers %}
{{ config(unique_key='SUPPLIER_CODE', strategy='check',
          check_cols=['SUPPLIER_NAME', 'PAYMENT_TERMS', 'LEAD_TIME_DAYS']) }}
SELECT SUPPLIER_CODE, SUPPLIER_NAME, PAYMENT_TERMS, LEAD_TIME_DAYS
FROM {{ ref('stg_erp__suppliers') }}
{% endsnapshot %}

{% snapshot snp_stores %}
{{ config(unique_key='STORE_CODE', strategy='check',
          check_cols=['STORE_NAME', 'REGION', 'STORE_FORMAT', 'STATUS']) }}
SELECT STORE_CODE, STORE_NAME, STATE, REGION, CITY, STORE_FORMAT, STATUS
FROM {{ ref('stg_erp__stores') }}
{% endsnapshot %}
