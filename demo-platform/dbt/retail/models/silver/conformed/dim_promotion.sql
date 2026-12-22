{{ config(unique_key='PROMOTION_KEY') }}

SELECT
    {{ code_key('PROMO_CODE', 3) }} AS PROMOTION_KEY,
    PROMO_CODE,
    PROMOTION_NAME,
    MECHANIC,
    DISCOUNT_PCT,
    START_DATE,
    END_DATE,
    CHANNEL,
    _LOADED_AT
FROM {{ ref('stg_erp__promotions') }}
