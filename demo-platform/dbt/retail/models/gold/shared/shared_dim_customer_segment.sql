{{ config(alias='DIM_CUSTOMER_SEGMENT', unique_key='SEGMENT_KEY') }}
SELECT SEGMENT_KEY, SEGMENT_NAME, SEGMENT_DESCRIPTION
FROM {{ ref('dim_customer_segment') }}
