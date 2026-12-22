{{ config(unique_key='CUSTOMER_KEY') }}

-- Conformed customer, with personal data (masked by policy) for the pipeline
-- only. Gold's CUSTOMER.DIM_CUSTOMER carries the same customer without it.
SELECT
    {{ code_key('MEMBER_ID', 4) }} AS CUSTOMER_KEY,
    MEMBER_ID                      AS CUSTOMER_ID,
    SEGMENT_CODE                   AS SEGMENT_KEY,
    JOINED_DATE                    AS FIRST_PURCHASE_DATE,
    STATE,
    AGE_BAND,
    GENDER,
    LOYALTY_TIER,
    LIFETIME_SPEND,
    TOTAL_TRANSACTIONS,
    LAST_PURCHASE_DATE,
    FIRST_NAME,
    LAST_NAME,
    EMAIL,
    MOBILE,
    POSTCODE,
    EMAIL_OPT_IN,
    _LOADED_AT
FROM {{ ref('stg_crm__members') }}
