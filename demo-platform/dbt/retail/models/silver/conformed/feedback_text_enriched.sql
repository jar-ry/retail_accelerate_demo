{{ config(unique_key='TEXT_HASH') }}

-- AI enrichment of customer voice, once per DISTINCT text: the synthetic voice
-- reuses phrases, so a few thousand texts cover tens of thousands of items.
-- Incremental, so each text is classified once and only new texts cost credits.
-- AI_CLASSIFY reads both sentiment and theme: it is served in AWS Sydney, so the
-- text never leaves the region (AI_SENTIMENT would need cross-region inference).
WITH new_texts AS (
    SELECT TEXT_HASH, ANY_VALUE(FEEDBACK_TEXT) AS FEEDBACK_TEXT, MIN(FEEDBACK_DATE) AS FIRST_SEEN
    FROM {{ ref('stg_feedback__customer_feedback') }}
    WHERE TEXT_HASH IS NOT NULL
    {% if is_incremental() %}
      AND TEXT_HASH NOT IN (SELECT TEXT_HASH FROM {{ this }})
    {% endif %}
    GROUP BY TEXT_HASH
)
SELECT
    TEXT_HASH,
    FEEDBACK_TEXT,
    FIRST_SEEN,
    AI_CLASSIFY(
        FEEDBACK_TEXT,
        ['positive', 'negative', 'neutral', 'mixed'],
        {'task_description': 'The overall sentiment of a customer comment about a baby-products retailer.'}
    ):labels[0]::VARCHAR AS SENTIMENT,
    AI_CLASSIFY(
        FEEDBACK_TEXT,
        ['Out of stock', 'Price and value', 'Staff and expert advice', 'Product quality and safety',
         'Range and choice', 'Store experience', 'Delivery and click and collect', 'App and website',
         'Returns and refunds', 'Promotions and offers'],
        {'task_description': 'Classify the main topic of a baby-products retail customer comment.'}
    ):labels[0]::VARCHAR AS THEME,
    CURRENT_TIMESTAMP() AS ENRICHED_AT
FROM new_texts
