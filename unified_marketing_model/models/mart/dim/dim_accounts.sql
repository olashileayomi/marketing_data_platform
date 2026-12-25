-- models/mart/dim/dim_accounts.sql
-- Grain: one row per platform x account_id.
{{ config(materialized='table') }}

SELECT CONCAT('facebook', '|', account_id) AS account_key,
       'facebook' AS platform,
       account_id,
       account_name,
       ad_currency_code AS currency_code,
       account_created_at,
       account_updated_at
FROM {{ ref('stg_facebook_ads_accounts') }}
UNION ALL
SELECT DISTINCT                       -- Snapchat has no account table: only the ID exists, via campaigns
       CONCAT('snapchat', '|', CAST(account_id AS STRING)),
       'snapchat',
       account_id,
       CAST(NULL AS STRING),
       CAST(NULL AS STRING),
       CAST(NULL AS TIMESTAMP),
       CAST(NULL AS TIMESTAMP)
FROM {{ ref('stg_snapchat_ads_campaigns') }}
WHERE account_id IS NOT NULL