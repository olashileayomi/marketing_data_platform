-- Daily and monthly mart totals must equal the fact, per platform and currency.
-- Returns a row for each mart, platform and currency that does not reconcile.
{%- set marts = ['mart_marketing_performance_daily', 'mart_marketing_performance_monthly'] %}
WITH fact_totals AS (
    SELECT
        platform,
        currency_code,
        SUM(spend) AS spend,
        SUM(spend_reporting_currency) AS spend_reporting_currency,
        SUM(impressions) AS impressions,
        SUM(clicks) AS clicks
    FROM {{ ref('fact_unified_model') }}
    GROUP BY platform, currency_code
),

mart_totals AS (
    {%- for mart in marts %}
    SELECT
        '{{ mart }}' AS mart,
        platform,
        currency_code,
        SUM(spend) AS spend,
        SUM(spend_reporting_currency) AS spend_reporting_currency,
        SUM(impressions) AS impressions,
        SUM(clicks) AS clicks
    FROM {{ ref(mart) }}
    GROUP BY platform, currency_code
    {%- if not loop.last %}
    UNION ALL
    {%- endif %}
    {%- endfor %}
),

expected AS (
    SELECT marts.mart, fact_totals.*
    FROM fact_totals
    CROSS JOIN (VALUES {% for mart in marts %}('{{ mart }}'){% if not loop.last %}, {% endif %}{% endfor %}) AS marts(mart)
)

SELECT
    COALESCE(expected.mart, mart_totals.mart) AS mart,
    COALESCE(expected.platform, mart_totals.platform) AS platform,
    COALESCE(expected.currency_code, mart_totals.currency_code) AS currency_code,
    expected.spend AS fact_spend,
    mart_totals.spend AS mart_spend
FROM expected
FULL OUTER JOIN mart_totals
    ON expected.mart = mart_totals.mart
    AND expected.platform = mart_totals.platform
    AND expected.currency_code = mart_totals.currency_code
WHERE expected.spend IS DISTINCT FROM mart_totals.spend
    OR expected.spend_reporting_currency IS DISTINCT FROM mart_totals.spend_reporting_currency
    OR expected.impressions IS DISTINCT FROM mart_totals.impressions
    OR expected.clicks IS DISTINCT FROM mart_totals.clicks
