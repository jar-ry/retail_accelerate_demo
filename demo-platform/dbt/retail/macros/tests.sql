{#- Passes when no combination of the given columns appears more than once.
    (A local stand-in for dbt_utils.unique_combination_of_columns, so the
    project needs no packages and no external access integration.) -#}
{% test dbt_utils_free_unique_combination(model, columns) %}
SELECT {{ columns | join(', ') }}, COUNT(*) AS N
FROM {{ model }}
GROUP BY {{ columns | join(', ') }}
HAVING COUNT(*) > 1
{% endtest %}
