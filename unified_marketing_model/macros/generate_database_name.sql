-- Keep here over utils as dbt ignores this macro from installed packages: https://docs.getdbt.com/docs/build/custom-databases

{% macro generate_database_name(custom_database_name, node) -%}
    {# ci: everything, packages included, goes into the pull request's own schema #}
    {%- if target.name == 'ci' -%}
        {{ target.database }}
    {# Allow packages (like elementary) or models with explicit custom schemas to use them #}
    {%- elif node.package_name != 'unified_marketing_model' -%}
        {{ custom_database_name | trim }}
    {%- elif custom_database_name is none or target.name not in ['production', 'staging', 'dev'] -%}
        {{ target.database }}
    {%- else -%}
        {{ custom_database_name | trim }}
    {%- endif -%}
{%- endmacro %}