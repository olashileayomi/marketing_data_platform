{{ config(event_time='ad_date') }}

-- models/intermediate/snapchat_ads/int_snapchat_ads_ads_stats.sql
-- Grain: one row per ad per date per country (verified: no duplicates at this grain).
-- Do NOT dedupe on ad_id + date: rows differing only by country are distinct facts.
SELECT
    'snapchat'                                          AS platform,
    ad_detail_id                                        AS ad_id,    -- verified: ad_detail_id = ad_history.ad_id
    ad_date                                             AS ad_date,
    COALESCE(NULLIF(TRIM(ad_country), ''), 'not reported') AS country,
    ad_currency_code                                    AS currency_code,
    TRY_CAST(ad_spend AS DECIMAL(18,6))                     AS spend,
    TRY_CAST(ad_impressions AS BIGINT)                      AS impressions,
    TRY_CAST(ad_clicks AS BIGINT)                           AS clicks
FROM {{ ref('stg_snapchat_ads_ads_stats') }}
