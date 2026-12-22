{{ config(alias='FEEDBACK_WEEKLY') }}

-- Customer voice by week, state, channel and theme. NPS is promoters minus
-- detractors as a share of surveys, on a -100..100 scale.
SELECT
    WEEK_START_DATE, FISCAL_YEAR, FISCAL_WEEK, STATE, CHANNEL, THEME, SENTIMENT, BRAND_NAME, CATEGORY,
    COUNT(*)                                    AS ITEMS,
    COUNT(NPS_SCORE)                            AS SURVEYS,
    COUNT_IF(NPS_GROUP = 'Promoter')            AS PROMOTERS,
    COUNT_IF(NPS_GROUP = 'Detractor')           AS DETRACTORS,
    AVG(STAR_RATING)                            AS AVG_STAR_RATING,
    COUNT_IF(SENTIMENT = 'negative')            AS NEGATIVE_ITEMS
FROM {{ ref('voice_customer_feedback') }}
GROUP BY ALL
