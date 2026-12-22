{{ config(unique_key='MEMBER_ID') }}

-- Loyalty members. Personal data (names, email, mobile) stays masked by the
-- PLATFORM.GOVERNANCE policies RETAIL_GOVERN attaches here. Emails are cleaned:
-- "name at domain" typos are repaired, anything still malformed becomes NULL.
WITH src AS (
    SELECT *
    FROM {{ source('crm', 'loyalty_member') }}
    {% if is_incremental() %}
    WHERE _LOADED_AT > (SELECT COALESCE(MAX(_LOADED_AT), '1900-01-01'::TIMESTAMP_LTZ) FROM {{ this }})
    {% endif %}
), cleaned AS (
    SELECT *,
           REPLACE(REPLACE(LOWER(TRIM(EMAIL)), ' at ', '@'), ' ', '') AS EMAIL_CLEAN
    FROM src
)
SELECT
    MEMBER_ID,
    SEGMENT_CODE,
    INITCAP(TRIM(FIRST_NAME)) AS FIRST_NAME,
    INITCAP(TRIM(LAST_NAME))  AS LAST_NAME,
    IFF(REGEXP_LIKE(EMAIL_CLEAN, '^[^@ ]+@[^@ ]+[.][^@ ]+$'), EMAIL_CLEAN, NULL) AS EMAIL,
    EMAIL <> EMAIL_CLEAN AND REGEXP_LIKE(EMAIL_CLEAN, '^[^@ ]+@[^@ ]+[.][^@ ]+$') AS EMAIL_REPAIRED,
    REGEXP_REPLACE(MOBILE, '[^0-9]', '') AS MOBILE,
    POSTCODE,
    UPPER(STATE) AS STATE,
    AGE_BAND,
    GENDER,
    LOYALTY_TIER,
    JOINED_DATE,
    LAST_PURCHASE_DATE,
    LIFETIME_SPEND,
    TOTAL_TRANSACTIONS,
    EMAIL_OPT_IN,
    _LOADED_AT
FROM cleaned
QUALIFY ROW_NUMBER() OVER (PARTITION BY MEMBER_ID ORDER BY _LOADED_AT DESC) = 1
