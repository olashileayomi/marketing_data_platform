-- models/mart/dim/dim_campaigns.sql
-- Grain: one row per platform x campaign_id.
{{ config(materialized='table') }}

SELECT CONCAT('facebook', '|', campaign_id) AS campaign_key,
       'facebook' AS platform,
       campaign_id,
       campaign_name,
       campaign_updated_at
FROM {{ ref('stg_facebook_ads_campaign') }}
UNION ALL
SELECT CONCAT('snapchat', '|', campaign_id),
       'snapchat',
       campaign_id,
       campaign_name,
       CAST(NULL AS TIMESTAMP)        -- Snapchat campaigns carry no update timestamp
FROM {{ ref('stg_snapchat_ads_campaigns') }}