{{ config(unique_key='FEEDBACK_ID') }}

WITH src AS (
    SELECT *
    FROM {{ source('feedback', 'customer_feedback') }}
    {% if is_incremental() %}
    WHERE _LOADED_AT > (SELECT COALESCE(MAX(_LOADED_AT), '1900-01-01'::TIMESTAMP_LTZ) FROM {{ this }})
    {% endif %}
)
SELECT
    FEEDBACK_ID,
    UPPER(CHANNEL)                          AS CHANNEL,
    SUBMITTED_AT,
    SUBMITTED_AT::DATE                      AS FEEDBACK_DATE,
    NULLIF(TRIM(MEMBER_ID), '')             AS MEMBER_ID,
    UPPER(TRIM(STORE_CODE))                 AS STORE_CODE,
    UPPER(TRIM(SKU))                        AS SKU,
    PLATFORM,
    NPS_SCORE,
    STAR_RATING,
    NULLIF(TRIM(FEEDBACK_TEXT), '')         AS FEEDBACK_TEXT,
    IFF(NULLIF(TRIM(FEEDBACK_TEXT), '') IS NULL, NULL, SHA2(TRIM(FEEDBACK_TEXT), 256)) AS TEXT_HASH,
    _LOADED_AT
FROM src
QUALIFY ROW_NUMBER() OVER (PARTITION BY FEEDBACK_ID ORDER BY _LOADED_AT DESC) = 1
