{#- Where models build. The core target uses the +database each layer folder sets
    (RETAIL_SILVER, RETAIL_GOLD); a sandbox builds everything in its own database. -#}
{% macro generate_database_name(custom_database_name=none, node=none) -%}
    {%- if target.name == 'sandbox' or custom_database_name is none -%}
        {{ target.database }}
    {%- else -%}
        {{ custom_database_name | trim | upper }}
    {%- endif -%}
{%- endmacro %}

{#- Schema names are used exactly as configured (no target-schema prefix). In a
    sandbox, silver schemas get a SILVER__ prefix, matching FORK_ALL's layout. -#}
{% macro generate_schema_name(custom_schema_name, node) -%}
    {%- set name = (custom_schema_name or target.schema) | trim | upper -%}
    {%- set is_silver = node.resource_type == 'snapshot' or (node.fqn | length > 1 and node.fqn[1] == 'silver') -%}
    {%- if target.name == 'sandbox' and is_silver and not name.startswith('SILVER__') -%}
        SILVER__{{ name }}
    {%- else -%}
        {{ name }}
    {%- endif -%}
{%- endmacro %}

