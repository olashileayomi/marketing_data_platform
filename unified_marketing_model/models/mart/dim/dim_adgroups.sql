-- models/mart/dim/dim_adgroups.sql
-- Grain: one row per platform x ad_group_id (latest version).
{{ config(materialized='table') }}

WITH snapchat_latest AS (   -- only Snapchat has versions (verified); Facebook is unique at source and covered by a unique test
    SELECT *
    FROM {{ ref('stg_snapchat_ads_adgroup') }}
    QUALIFY ROW_NUMBER() OVER (PARTITION BY ad_group_id ORDER BY ad_group_updated_at DESC) = 1
)

SELECT CONCAT('facebook', '|', CAST(ad_group_id AS STRING)) AS ad_group_key,
       'facebook' AS platform,
       CAST(ad_group_id AS STRING) AS ad_group_id,
       ad_group_name,
       ad_group_updated_at
FROM {{ ref('stg_facebook_ads_adgroup') }}
UNION ALL
SELECT CONCAT('snapchat', '|', CAST(ad_group_id AS STRING)),
       'snapchat',
       CAST(ad_group_id AS STRING),
       ad_group_name,
       ad_group_updated_at
FROM snapchat_latest