-- models/mart/fact/fact_unified_model.sql
-- Grain: one row per platform x ad x calendar date x country.
{{ config(
    materialized='table' if flags.FULL_REFRESH else 'incremental',
    incremental_strategy='microbatch',
    event_time='ad_date',
    begin='2024-01-01',
    batch_size='month',
    lookback=1,
    on_schema_change='fail'
) }}

WITH unioned AS (
    SELECT platform, ad_id, ad_date, country, currency_code, spend, impressions, clicks
    FROM {{ ref('int_facebook_ads_ads_stats') }}
    UNION ALL
    SELECT platform, ad_id, ad_date, country, currency_code, spend, impressions, clicks
    FROM {{ ref('int_snapchat_ads_ads_stats') }}
),

campaigns AS (   -- lookup only: not event_time filtered, one row per platform + ad_id
    SELECT 'facebook' AS platform, ad_id,
           campaign_id, campaign_name
    FROM {{ ref('int_facebook_ads_ad_details') }}
    UNION ALL
    SELECT 'snapchat', ad_id, campaign_id, campaign_name
    FROM {{ ref('int_snapchat_ads_ad_details') }}
),

fx AS (
    SELECT rate_month, quote_currency, rate
    FROM {{ ref('fx_rates_monthly') }}
    WHERE base_currency = '{{ var("reporting_currency") }}'
),

enriched AS (
    SELECT
        u.*,
        c.campaign_id,
        c.campaign_name,
        CASE
            WHEN u.currency_code = '{{ var("reporting_currency") }}' THEN CAST(1 AS DECIMAL(18,10))
            ELSE CAST(1 / fx.rate AS DECIMAL(18,10))
        END AS fx_rate_to_reporting
    FROM unioned u
    LEFT JOIN campaigns c
        ON u.platform = c.platform AND u.ad_id = c.ad_id
    LEFT JOIN fx
        ON fx.quote_currency = u.currency_code
        AND fx.rate_month = CAST(DATE_TRUNC('month', u.ad_date) AS DATE)
)

SELECT
    CONCAT(platform, '|', ad_id, '|', DATE_FORMAT(ad_date, 'yyyy-MM-dd'), '|', country) AS ad_stats_key,
    CONCAT(platform, '|', ad_id) AS ad_key,
    platform,
    ad_id,
    campaign_id,
    CONCAT(platform, '|', campaign_id) AS campaign_key,
    campaign_name,
    ad_date,
    country,
    currency_code,
    spend,
    impressions,
    clicks,
    '{{ var("reporting_currency") }}' AS reporting_currency_code,
    fx_rate_to_reporting,
    CAST(spend * fx_rate_to_reporting AS DECIMAL(18,6)) AS spend_reporting_currency
FROM enriched