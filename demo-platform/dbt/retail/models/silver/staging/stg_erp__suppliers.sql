{{ config(unique_key='SUPPLIER_CODE') }}

-- Contact name and email are personal data: masked by PLATFORM.GOVERNANCE
-- policies, which the RETAIL_GOVERN project attaches to this table.
SELECT
    UPPER(TRIM(SUPPLIER_CODE)) AS SUPPLIER_CODE,
    SUPPLIER_NAME,
    CONTACT_NAME,
    LOWER(TRIM(CONTACT_EMAIL)) AS CONTACT_EMAIL,
    PAYMENT_TERMS,
    LEAD_TIME_DAYS,
    _LOADED_AT
FROM {{ source('erp', 'supplier_master') }}
QUALIFY ROW_NUMBER() OVER (PARTITION BY UPPER(TRIM(SUPPLIER_CODE)) ORDER BY _LOADED_AT DESC) = 1
