{{ config(unique_key='FEEDBACK_ID') }}

WITH fb AS (
    SELECT *
    FROM {{ ref('stg_feedback__customer_feedback') }}
    {% if is_incremental() %}
    WHERE _LOADED_AT > (SELECT COALESCE(MAX(_LOADED_AT), '1900-01-01'::TIMESTAMP_LTZ) FROM {{ this }})
    {% endif %}
)
SELECT
    fb.FEEDBACK_ID,
    fb.CHANNEL,
    fb.SUBMITTED_AT,
    fb.FEEDBACK_DATE,
    {{ date_key('fb.FEEDBACK_DATE') }}     AS DATE_KEY,
    {{ code_key('fb.MEMBER_ID', 4) }}      AS CUSTOMER_KEY,
    {{ code_key('fb.STORE_CODE', 1) }}     AS STORE_KEY,
    {{ code_key('fb.SKU', 3) }}            AS PRODUCT_KEY,
    fb.PLATFORM,
    fb.NPS_SCORE,
    CASE WHEN fb.NPS_SCORE >= 9 THEN 'Promoter' WHEN fb.NPS_SCORE >= 7 THEN 'Passive'
         WHEN fb.NPS_SCORE IS NOT NULL THEN 'Detractor' END AS NPS_GROUP,
    fb.STAR_RATING,
    fb.FEEDBACK_TEXT,
    fb.TEXT_HASH,
    e.SENTIMENT,
    e.THEME,
    fb._LOADED_AT
FROM fb
LEFT JOIN {{ ref('feedback_text_enriched') }} e ON e.TEXT_HASH = fb.TEXT_HASH
