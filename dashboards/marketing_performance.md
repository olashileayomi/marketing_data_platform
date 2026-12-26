# Marketing performance dashboard

A Databricks dashboard for marketers, showing what was spent on each platform, what it delivered, and which campaigns drove the results.

It has one page per platform. Facebook data covers 2025 and Snapchat covers 2024, so a combined total or side-by-side chart would compare different periods.

## Datasets

The dashboard is defined in [marketing_performance.lvdash.json](marketing_performance.lvdash.json). This page explains how it is designed.

Each page uses one dataset, at campaign and day level, so its filters apply to every tile and chart.

**`facebook_performance`**

```sql
SELECT
    ad_date,
    CAST(DATE_TRUNC('month', ad_date) AS DATE) AS month_start,
    campaign_name,
    spend_reporting_currency AS spend_eur,
    impressions,
    clicks
FROM gold_production.marketing_spend.mart_marketing_performance_daily
WHERE platform = 'facebook'
```

**`snapchat_performance`**: the same query with `WHERE platform = 'snapchat'`.

## Calculated measures

Both datasets use these measures. `ctr`, `cpc` and `cpm` are custom calculations on the dataset; the totals are plain sums. The ratios divide totals, so they stay correct for any filter. Don't use the `ctr`, `cpc` and `cpm` columns from the marts here: averaging or summing them gives wrong results.

| Measure | Expression | Format |
|---|---|---|
| `total_spend` | `SUM(spend_eur)` | EUR, no decimals |
| `total_impressions` | `SUM(impressions)` | Whole number, abbreviated |
| `total_clicks` | `SUM(clicks)` | Whole number, abbreviated |
| `ctr` | `SUM(clicks) / NULLIF(SUM(impressions), 0)` | Percent, 2 decimals |
| `cpc` | `SUM(spend_eur) / NULLIF(SUM(clicks), 0)` | EUR, 2 decimals |
| `cpm` | `SUM(spend_eur) * 1000 / NULLIF(SUM(impressions), 0)` | EUR, 2 decimals |

## Layout

Both pages use the same layout:

```
+--------------------------------------------------------------+
| Facebook Ads, 2025                                           |
| Filters:  [ Date range ]  [ Campaign ]                       |
+----------+----------+----------+---------+---------+---------+
| Spend    | Impr.    | Clicks   | CTR     | CPC     | CPM     |
+----------+----------+----------+---------+---------+---------+
| Spend by month                | Clicks by month              |
+--------------------+----------+---------+--------------------+
| CTR by month       | CPC by month       | CPM by month       |
+--------------------+--------------------+--------------------+
| Campaigns, ranked by spend                                   |
+--------------------------------------------------------------+
| Notes                                                        |
+--------------------------------------------------------------+
```

| Section | Visual | Settings |
|---|---|---|
| Headline numbers | 6 counters | One measure each |
| Spend, clicks by month | 2 bar charts | X: `month_start`, as a continuous date axis. Y: `total_spend`, `total_clicks` |
| CTR, CPC, CPM by month | 3 charts: lines for Facebook, bars for Snapchat | X: `month_start`. Y: one measure each |
| Campaigns | Table, sorted by `total_spend` descending | `campaign_name` and all six measures |

Design rules:

- **One measure per chart.** Never put two scales on one chart, such as spend with CTR.
- **One color per platform**, used for every chart on its page. No legend is needed.
- **Bars on the Snapchat page.** It has no data for April, May or October 2024, and a line would draw across those gaps.
- **Start bar charts at zero.**

## Notes to show on the pages

Both pages:

> Spend is in EUR. USD spend is converted at the European Central Bank's average rate for each month. CTR = clicks / impressions. CPC = spend / clicks. CPM = spend per 1,000 impressions.

Snapchat page:

> No data for April, May or October 2024. November and December contain only one small retargeting campaign, so their higher CTR and CPM don't show a trend across all campaigns.

## Check the numbers

Compare the headline tiles, with no filters set, to this query:

```sql
SELECT
    platform,
    SUM(spend_reporting_currency)                               AS total_spend,
    SUM(impressions)                                            AS total_impressions,
    SUM(clicks)                                                 AS total_clicks,
    SUM(clicks) / SUM(impressions)                              AS ctr,
    SUM(spend_reporting_currency) / SUM(clicks)                 AS cpc,
    SUM(spend_reporting_currency) * 1000 / SUM(impressions)     AS cpm
FROM gold_production.marketing_spend.fact_unified_model
GROUP BY platform
```
