{{ config(alias='DIM_CUSTOMER', materialized='incremental', incremental_strategy='merge',
          unique_key='CUSTOMER_KEY') }}

-- The customer without personal data: the Baby Mart app's DIM_CUSTOMER columns.
-- Rows are filtered by state with PLATFORM.GOVERNANCE.RAP_CUSTOMER_STATE.
SELECT CUSTOMER_KEY, CUSTOMER_ID, SEGMENT_KEY, FIRST_PURCHASE_DATE, STATE, AGE_BAND, GENDER, LOYALTY_TIER,
       LIFETIME_SPEND, TOTAL_TRANSACTIONS, LAST_PURCHASE_DATE
FROM {{ ref('dim_customer') }}
