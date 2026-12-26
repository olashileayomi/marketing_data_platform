-- models/mart/dim/dim_ads.sql
-- Grain: one row per platform x ad_id (latest version; SCD type 1).
{{ config(materialized='table') }}

WITH all_ads AS (
    SELECT 'facebook' AS platform,
           ad_id, ad_name,
           ad_group_id, ad_group_name,
           campaign_id, campaign_name,
           account_id, account_name,
           channel_name, ad_detail_updated_at
    FROM {{ ref('int_facebook_ads_ad_details') }}
    UNION ALL
    SELECT 'snapchat',
           ad_id, ad_name,
           ad_group_id, ad_group_name,
           campaign_id, campaign_name,
           account_id, account_name,
           channel_name, ad_detail_updated_at
    FROM {{ ref('int_snapchat_ads_ad_details') }}
)

SELECT
    CONCAT(platform, '|', ad_id)          AS ad_key,
    platform,
    ad_id,
    ad_name,
    CONCAT(platform, '|', ad_group_id)    AS ad_group_key,    -- null if ad_group_id is null
    ad_group_id,
    ad_group_name,
    CONCAT(platform, '|', campaign_id)    AS campaign_key,    -- null for the 304 Snapchat ads without an adgroup
    campaign_id,
    campaign_name,
    CONCAT(platform, '|', account_id)     AS account_key,
    account_id,
    account_name,                                             -- null for Snapchat (no account table)
    channel_name,
    ad_detail_updated_at
FROM all_ads 