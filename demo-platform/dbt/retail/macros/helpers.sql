{#- Data-quality checks need a schedule on the table before a DMF can be attached
    (the RETAIL_GOVERN DCM project attaches them). Idempotent, so safe every run. -#}
{% macro set_dmf_schedule() -%}
    {%- if model.config.materialized in ('table', 'incremental') -%}
        ALTER TABLE {{ this }} SET DATA_METRIC_SCHEDULE = 'TRIGGER_ON_CHANGES'
    {%- else -%}
        SELECT 1
    {%- endif -%}
{%- endmacro %}

{#- Baby Mart's fiscal calendar: the year runs July to June and is named for the
    year it ends (Jul 2025 - Jun 2026 = FY2026); "fiscal_week" is the ISO week. -#}
{% macro fiscal_year(d) -%}(YEAR({{ d }}) + IFF(MONTH({{ d }}) >= 7, 1, 0)){%- endmacro %}
{% macro fiscal_month(d) -%}(MOD(MONTH({{ d }}) + 5, 12) + 1){%- endmacro %}
{% macro fiscal_quarter(d) -%}(FLOOR(MOD(MONTH({{ d }}) + 5, 12) / 3) + 1){%- endmacro %}
{% macro date_key(d) -%}TO_NUMBER(TO_CHAR({{ d }}, 'YYYYMMDD')){%- endmacro %}

{#- Surrogate keys are the numeric part of the source codes, as in Baby Mart
    (S001 -> 1, SKU00042 -> 42, CUST000007 -> 7, PRM0009 -> 9, SUP003 -> 3). -#}
{% macro code_key(col, prefix_len) -%}TRY_TO_NUMBER(SUBSTR({{ col }}, {{ prefix_len + 1 }})){%- endmacro %}
