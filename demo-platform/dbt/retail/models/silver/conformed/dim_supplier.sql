{{ config(unique_key='SUPPLIER_KEY') }}

SELECT
    {{ code_key('SUPPLIER_CODE', 3) }} AS SUPPLIER_KEY,
    SUPPLIER_NAME,
    SUPPLIER_CODE,
    CONTACT_NAME,
    CONTACT_EMAIL,
    PAYMENT_TERMS,
    LEAD_TIME_DAYS,
    _LOADED_AT
FROM {{ ref('stg_erp__suppliers') }}
