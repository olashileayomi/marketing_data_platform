-- The fact must hold exactly one row per stats row, per platform. Catches a wrong microbatch
-- begin, a missing event_time and join fan-out. Returns a row for each mismatching platform.
WITH expected AS (
    SELECT platform, COUNT(*) AS row_count FROM {{ ref('int_facebook_ads_ads_stats') }} GROUP BY platform
    UNION ALL
    SELECT platform, COUNT(*) AS row_count FROM {{ ref('int_snapchat_ads_ads_stats') }} GROUP BY platform
),

actual AS (
    SELECT platform, COUNT(*) AS row_count FROM {{ ref('fact_unified_model') }} GROUP BY platform
)

SELECT
    COALESCE(expected.platform, actual.platform) AS platform,
    expected.row_count AS expected_rows,
    actual.row_count   AS actual_rows
FROM expected
FULL OUTER JOIN actual ON expected.platform = actual.platform
WHERE expected.row_count IS DISTINCT FROM actual.row_count
