-- models/mart/consumption/mart_marketing_performance_monthly.sql
-- Grain: one row per platform x campaign x calendar month.
{{ config(materialized='view') }}

WITH monthly AS (

    SELECT
        platform,
        campaign_key,
        campaign_id,
        campaign_name,
        CAST(DATE_TRUNC('month', ad_date) AS DATE) AS month_start,
        currency_code,
        reporting_currency_code,
        SUM(spend)                    AS spend,
        SUM(spend_reporting_currency) AS spend_reporting_currency,
        SUM(impressions)              AS impressions,
        SUM(clicks)                   AS clicks
    FROM {{ ref('mart_marketing_performance_daily') }}
    GROUP BY ALL

)

SELECT
    CONCAT(campaign_key, '|', DATE_FORMAT(month_start, 'yyyy-MM')) AS campaign_month_key,
    platform,
    campaign_key,
    campaign_id,
    campaign_name,
    month_start,
    currency_code,
    spend,
    reporting_currency_code,
    spend_reporting_currency,
    impressions,
    clicks,
    -- ratios are recomputed from the monthly sums, never averaged from daily ratios
    clicks / NULLIF(impressions, 0)                          AS ctr,
    spend_reporting_currency / NULLIF(clicks, 0)             AS cpc,
    spend_reporting_currency * 1000 / NULLIF(impressions, 0) AS cpm   -- multiply first: decimal division rounds
FROM monthly
