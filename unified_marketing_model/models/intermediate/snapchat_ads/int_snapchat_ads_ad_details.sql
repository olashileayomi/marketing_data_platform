-- models/intermediate/snapchat_ads/int_snapchat_ads_ad_details.sql
-- Grain: one row per ad_id (latest version of the ad and of its ad group).
-- Hierarchy: ad -> ad group -> campaign (the campaign carries the account_id).
WITH all_ads AS (

    SELECT *
    FROM {{ ref('stg_snapchat_ads_ad_history') }}
    QUALIFY ROW_NUMBER() OVER (
        PARTITION BY ad_id
        ORDER BY ad_detail_updated_at DESC
    ) = 1

),

ad_groups AS (

    SELECT *
    FROM {{ ref('stg_snapchat_ads_adgroup') }}
    QUALIFY ROW_NUMBER() OVER (
        PARTITION BY ad_group_id
        ORDER BY ad_group_updated_at DESC
    ) = 1

),

all_campaigns AS (   -- no update timestamp; campaign_id is covered by a unique test in staging

    SELECT * FROM {{ ref('stg_snapchat_ads_campaigns') }}

)

SELECT
    'snapchat' AS platform,
    all_ads.ad_id,

    -- FK
    all_ads.ad_group_id,
    ad_groups.campaign_id,
    all_campaigns.account_id,

    -- Details
    all_ads.ad_name,
    ad_groups.ad_group_name,
    all_campaigns.campaign_name,
    CAST(NULL AS STRING) AS account_name,   -- Snapchat has no account table
    'Paid Social' AS channel_name,

    -- Metadata
    GREATEST(all_ads.ad_detail_updated_at, ad_groups.ad_group_updated_at) AS ad_detail_updated_at,
    'snapchat_ads' AS data_src
FROM all_ads
LEFT JOIN ad_groups       -- left join: 304 known ads have no matching ad group
    ON all_ads.ad_group_id = ad_groups.ad_group_id
LEFT JOIN all_campaigns
    ON ad_groups.campaign_id = all_campaigns.campaign_id
