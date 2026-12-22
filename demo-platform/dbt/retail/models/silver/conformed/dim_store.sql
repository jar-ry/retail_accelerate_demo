{{ config(unique_key='STORE_KEY') }}

SELECT
    {{ code_key('STORE_CODE', 1) }} AS STORE_KEY,
    STORE_CODE,
    STORE_NAME,
    STATE,
    REGION,
    CITY,
    LATITUDE,
    LONGITUDE,
    STORE_FORMAT,
    OPEN_DATE,
    _LOADED_AT
FROM {{ ref('stg_erp__stores') }}
