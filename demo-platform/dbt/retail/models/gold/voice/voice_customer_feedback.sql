{{ config(alias='CUSTOMER_FEEDBACK', materialized='incremental', incremental_strategy='merge',
          unique_key='FEEDBACK_ID') }}

-- Customer voice with its AI reading (sentiment, theme) and where it came from.
-- No personal data. Searchable through VOICE.FEEDBACK_SEARCH.
SELECT
    fb.FEEDBACK_ID, fb.CHANNEL, fb.SUBMITTED_AT, fb.FEEDBACK_DATE, fb.DATE_KEY,
    d.FISCAL_YEAR, d.FISCAL_WEEK, d.WEEK_START_DATE,
    fb.CUSTOMER_KEY, c.SEGMENT_KEY, c.LOYALTY_TIER,
    fb.STORE_KEY, st.STORE_NAME, st.STATE, st.REGION,
    fb.PRODUCT_KEY, p.PRODUCT_NAME, b.BRAND_NAME, p.CATEGORY, p.CLASS,
    fb.PLATFORM, fb.NPS_SCORE, fb.NPS_GROUP, fb.STAR_RATING,
    fb.FEEDBACK_TEXT, fb.SENTIMENT, fb.THEME,
    fb._LOADED_AT AS LOADED_AT
FROM {{ ref('fct_customer_feedback') }} fb
LEFT JOIN {{ ref('shared_dim_date') }} d       ON d.DATE_KEY = fb.DATE_KEY
LEFT JOIN {{ ref('customer_dim_customer') }} c ON c.CUSTOMER_KEY = fb.CUSTOMER_KEY
LEFT JOIN {{ ref('shared_dim_store') }} st     ON st.STORE_KEY = fb.STORE_KEY
LEFT JOIN {{ ref('shared_dim_product') }} p    ON p.PRODUCT_KEY = fb.PRODUCT_KEY
LEFT JOIN {{ ref('shared_dim_brand') }} b      ON b.BRAND_KEY = p.BRAND_KEY
{% if is_incremental() %}
WHERE fb._LOADED_AT > (SELECT COALESCE(MAX(LOADED_AT), '1900-01-01'::TIMESTAMP_LTZ) FROM {{ this }})
{% endif %}
