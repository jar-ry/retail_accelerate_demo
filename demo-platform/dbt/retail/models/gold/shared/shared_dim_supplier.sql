{{ config(alias='DIM_SUPPLIER', unique_key='SUPPLIER_KEY') }}
-- Contact name and email are masked by policy (attached by RETAIL_GOVERN).
SELECT SUPPLIER_KEY, SUPPLIER_NAME, SUPPLIER_CODE, CONTACT_NAME, CONTACT_EMAIL, PAYMENT_TERMS, LEAD_TIME_DAYS
FROM {{ ref('dim_supplier') }}
