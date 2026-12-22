{{ config(unique_key='DATE_KEY') }}

-- Baby Mart calendar, July 2024 to June 2028. Covers the history and the
-- days the drip keeps adding. fiscal_week is the ISO week, as in Baby Mart.
WITH days AS (
    SELECT DATEADD('day', SEQ4(), '2024-07-01'::DATE) AS CALENDAR_DATE
    FROM TABLE(GENERATOR(ROWCOUNT => 1461))
)
SELECT
    {{ date_key('CALENDAR_DATE') }}                AS DATE_KEY,
    CALENDAR_DATE,
    DAYNAME(CALENDAR_DATE)                         AS DAY_SHORT,
    DECODE(DAYOFWEEKISO(CALENDAR_DATE), 1, 'Monday', 2, 'Tuesday', 3, 'Wednesday', 4, 'Thursday',
           5, 'Friday', 6, 'Saturday', 7, 'Sunday') AS DAY_OF_WEEK,
    WEEKISO(CALENDAR_DATE)                         AS WEEK_NUMBER,
    WEEKISO(CALENDAR_DATE)                         AS FISCAL_WEEK,
    {{ fiscal_month('CALENDAR_DATE') }}            AS FISCAL_MONTH,
    {{ fiscal_quarter('CALENDAR_DATE') }}          AS FISCAL_QUARTER,
    {{ fiscal_year('CALENDAR_DATE') }}             AS FISCAL_YEAR,
    DATE_TRUNC('week', CALENDAR_DATE)              AS WEEK_START_DATE,
    DAYOFWEEKISO(CALENDAR_DATE) >= 6               AS IS_WEEKEND,
    FALSE                                          AS IS_PUBLIC_HOLIDAY
FROM days
