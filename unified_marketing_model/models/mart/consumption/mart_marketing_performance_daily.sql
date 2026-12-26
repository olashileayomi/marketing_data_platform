-- models/mart/consumption/mart_marketing_performance_daily.sql
-- Grain: one row per platform x campaign x calendar date.
{{ config(materialized='table') }}

WITH daily AS (

    SELECT
        platform,
        campaign_key,
        campaign_id,
        ad_date,
        currency_code,   -- one currency per campaign; a second one would break the unique key test
        reporting_currency_code,
        SUM(spend)                    AS spend,
        SUM(spend_reporting_currency) AS spend_reporting_currency,
        SUM(impressions)              AS impressions,
        SUM(clicks)                   AS clicks
    FROM {{ ref('fact_unified_model') }}
    GROUP BY ALL

)

SELECT
    CONCAT(daily.campaign_key, '|', DATE_FORMAT(daily.ad_date, 'yyyy-MM-dd')) AS campaign_date_key,
    daily.platform,
    daily.campaign_key,
    daily.campaign_id,
    campaigns.campaign_name,   -- current name, not the fact's processing-time snapshot
    daily.ad_date,
    daily.currency_code,
    daily.spend,
    daily.reporting_currency_code,
    daily.spend_reporting_currency,
    daily.impressions,
    daily.clicks,
    daily.clicks / NULLIF(daily.impressions, 0)                          AS ctr,
    daily.spend_reporting_currency / NULLIF(daily.clicks, 0)             AS cpc,
    daily.spend_reporting_currency * 1000 / NULLIF(daily.impressions, 0) AS cpm   -- multiply first: decimal division rounds
FROM daily
LEFT JOIN {{ ref('dim_campaigns') }} AS campaigns
    ON daily.campaign_key = campaigns.campaign_key
