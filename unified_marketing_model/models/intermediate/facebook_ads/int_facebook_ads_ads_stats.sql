{{ config(event_time='ad_date') }}

-- models/intermediate/facebook_ads/int_facebook_ads_ads_stats.sql
-- Grain: one row per ad per date (verified unique on ad_id + ad_date).
SELECT
    'facebook'                                  AS platform,
    stats.ad_id                                 AS ad_id,
    stats.ad_date                               AS ad_date,
    'not reported'                              AS country,   -- Facebook stats carry no country
    accounts.ad_currency_code                   AS currency_code,
    TRY_CAST(stats.ad_spend AS DECIMAL(18,6))       AS spend,
    TRY_CAST(stats.ad_impressions AS BIGINT)        AS impressions,
    TRY_CAST(stats.ad_clicks AS BIGINT)             AS clicks
FROM {{ ref('stg_facebook_ads_ads_stats') }} AS stats
LEFT JOIN {{ ref('stg_facebook_ads_accounts') }} AS accounts   -- left join: a missing account must show up as a null, not a dropped row
    ON stats.account_id = accounts.account_id
