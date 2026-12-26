# Marketing Data Platform — unified Facebook + Snapchat advertising model

A small, production-minded data platform on **Databricks (Unity Catalog)** and **dbt**. It turns raw Facebook Ads and Snapchat Ads exports into one governed, documented and tested dataset that analysts, BI tools and AI agents can query without knowing how either platform structures its data.

> Items marked **⚠ CONFIRM** hold values that depend on your workspace. Fill them in before publishing this README (see [Setup values](#setup-values-to-confirm)).

---

## 1. Business problem and what this answers

Marketers currently open each ad platform separately (or export to Excel) to see performance. There is no unified view, no shared definitions, and no automated quality checks.

The final models answer, from one place:

- How much was spent in total, per platform, per campaign, per month?
- How many impressions and clicks did each platform and campaign generate?
- CTR, CPC and CPM, per platform, campaign and period
- How performance changes over time, and how the platforms differ

**Start with `mart_marketing_performance_daily` (or `_monthly`).** They are the consumption layer.

---

## 2. Architecture

```
Facebook Ads (CSV)   Snapchat Ads (CSV)
        \                  /
         v                v
   Databricks bronze  (raw, read-only: bronze_<env>.staging)
                |
                v
   dbt staging       rename, cast, standardise per source        (view)
                |
                v
   dbt intermediate  latest-version dedupe, hierarchy joins,     (table)
                     per-platform stats at a common contract
                |
                v
   dbt marts         dim_*  +  fact_unified_model                (table / incremental)
                |
                v
   consumption       mart_marketing_performance_daily / _monthly (table / view)
                |
        +-------+--------+
        v       v        v
    Analysts  BI tool  AI agent
```

Raw data is never modified. Each layer has a single job, and only the marts are granted to consumers.

---

## 3. Source data — what was found, not assumed

Every statement below was verified with queries on the raw tables before modelling.

| Finding | Consequence |
|---|---|
| Snapchat stats are unique at **ad × date × country** (2,809 rows, no duplicates). Duplicates on ad × date are different countries, not repeated rows. | The fact keeps country. Deduplicating on ad × date would silently drop real spend. |
| Facebook stats have **no country**. Unique at ad × date (92,300 rows). | Facebook rows get `country = 'not reported'`. |
| Snapchat `ad_detail_id` equals the ad table's `ad_id` (all 2,809 stats rows match). | Renamed to `ad_id`. |
| **Currencies differ**: Snapchat is all EUR; Facebook has USD and EUR (currency lives on the account). | Spend is never summed across currencies; a converted column is provided. |
| Snapchat ad groups are **versioned** (same `ad_group_id`, different `ad_group_updated_at`). In the versions inspected only the timestamp differed. | Latest version wins (SCD type 1). |
| The Snapchat ad table has no `campaign_id`; the hierarchy goes ad → ad group → campaign. | `int_snapchat_ads_ad_details` joins through the ad group. |
| **304 of 2,513 Snapchat ads** reference an ad group that does not exist. They have no performance rows. | No spend is affected. They stay in `dim_ads` with null campaign and account; a warn-level test documents it. Root cause unknown. |
| Snapchat has no account table. | `account_name` is null for Snapchat. |
| **The platforms do not overlap in time.** Snapchat: 2024-01-01 to 2024-12-02 (133 days with data). Facebook: 2025-01-01 to 2025-12-31 (365 days). | Platform-vs-platform comparisons over the same period are impossible. "Last month" must be anchored to the latest data date, not today. |
| Snapchat `ad_country` is lowercase ISO-2 (`de`, `ch`, `at`, `us`); `us` appears on a single row. | Country is lowercased everywhere; the single `us` row is worth a business check. |

---

## 4. Models

| Layer | Model | Grain | Materialization | Why |
|---|---|---|---|---|
| staging | `stg_<platform>_ads_*` | one per source entity | view | Thin renames and casts; nothing gained by storing them. |
| intermediate | `int_facebook_ads_ad_details`, `int_snapchat_ads_ad_details` | ad_id | table | Read by two models, so the joins run once. Lookup models: no `event_time`. |
| intermediate | `int_facebook_ads_ads_stats`, `int_snapchat_ads_ads_stats` | Facebook: ad × date · Snapchat: ad × date × country | table (`event_time=ad_date`) | Put both platforms on one column contract. `event_time` lets microbatch filter them. |
| seed | `fx_rates_monthly` | month × currency | seed | Auditable FX rates; see §5. |
| mart | `dim_ads` | platform × ad_id | table | Wide dimension: whole hierarchy, one join from the fact. |
| mart | `dim_campaigns`, `dim_adgroups`, `dim_accounts` | platform × entity id | table | Thin entity dimensions (authoritative current names). |
| mart | `fact_unified_model` | **platform × ad × date × country** | incremental (microbatch) | See §5. |
| consumption | `mart_marketing_performance_daily` | platform × campaign × date | table | Full rebuild is cheap and always consistent with the fact. |
| consumption | `mart_marketing_performance_monthly` | platform × campaign × month | view | Re-aggregates the daily mart. |

---

## 5. Key design decisions

**Grain and keys.** The fact's grain is platform × ad × date × country. Keys are built by concatenating the grain columns with `|`, using `CONCAT` rather than `CONCAT_WS` on purpose: `CONCAT` returns null if any part is null, so a missing component fails the `not_null` test instead of silently producing a shorter, colliding key. Every key includes `platform`, so Facebook and Snapchat ids can never collide.

**Platform normalisation.** One `platform` column (`'facebook'`, `'snapchat'`), one set of metric names (`spend`, `impressions`, `clicks`), IDs cast to string, spend cast to `DECIMAL(18,6)` (the sources carried floating-point noise in money columns).

**Null handling.** Facebook country is the explicit string `'not reported'`, never null. Missing FX rates stay null and fail a test rather than becoming a wrong number. Ratio metrics return NULL, not 0, when the denominator is 0 (a cost per click with no clicks is undefined, not free).

**Currency.** Reporting currency is **EUR** (variable `reporting_currency`). Original `spend` and `currency_code` are always kept beside `spend_reporting_currency`, `fx_rate_to_reporting` and `reporting_currency_code` so every converted number is auditable. Rates come from the `fx_rates_monthly` seed: **one average rate per month**, stored exactly as published (foreign currency per 1 EUR) and inverted in SQL, so the seed can be checked against the source. Source: European Central Bank reference rates, monthly average, series `EXR.M.USD.EUR.SP00.A`, downloaded 2026-12-24. Assumption: a monthly average ignores intra-month movement. Only Facebook's USD rows in 2025 are actually converted.

**Why incremental.** The sources are static (~95k rows), so incremental is chosen to demonstrate and exercise the production pattern rather than for volume. The model uses dbt's `microbatch` strategy: monthly batches on `ad_date`, `lookback=1`, `on_schema_change='fail'`. A month is replaced atomically, so re-running a month never duplicates data. On a full refresh it builds as a plain table in one query. Known limits, stated openly:

- **Changing the FX seed does not rebuild old months.** A corrected rate needs a backfill of the affected months or a full refresh.
- **`fact_unified_model.campaign_name` is a snapshot** as of when the month was processed. Group by `campaign_id`; use `dim_campaigns` or the consumption marts for the current name. Not an issue with static sources.
- `begin` is `2024-01-01` on **every** target. An environment-specific `begin` would either drop Snapchat (2024) from production or leave CI with an empty fact table that passes every test vacuously. A first build runs about 34 monthly batches, most of them empty.

**Dimensions.** Latest-version-wins (SCD type 1) throughout; history of renames is not retained.

**Metrics.** CTR = clicks / impressions. CPC = spend / clicks. CPM = spend / impressions × 1,000. The fact stores only additive measures; ratios live in the consumption marts and must be recomputed from summed measures at any other grain. **Never average a ratio column.**

---

## 6. Data quality

Tests protect the model from bad data rather than ticking a box:

- **Keys:** `unique` + `not_null` on every primary key (fact, all dims, both marts).
- **Referential integrity:** fact → `dim_ads`, `dim_campaigns`; `dim_ads` → `dim_campaigns`, `dim_accounts`, `dim_adgroups` (the last is `warn` because of the 304 known orphan ads).
- **Accepted values:** `platform`, `currency_code`, `country`.
- **Metrics:** spend, impressions, clicks ≥ 0; clicks ≤ impressions (`warn`; not yet verified for Snapchat's click definition).
- **FX coverage:** `spend_reporting_currency` must be non-null, so a missing rate fails the build.
- **Reconciliation (singular tests):** fact row count equals the sum of both stats models (catches a wrong `begin`, a missing `event_time`, or a join fan-out); consumption totals equal fact totals.
- **Observability:** Elementary tracks test results, failures and run history. ⚠ CONFIRM which Elementary anomaly tests are enabled.

Source freshness is configured at `warn` level but is not part of the pipeline: the data is a static export.

---

## 7. Documentation and lineage

Every source, model and important column is described, with the grain stated on each model.

```
dbt docs generate --static      # produces target/static_index.html (self-contained)
```

CI and deploy runs upload the static docs and the Elementary report as workflow artifacts.

---

## 8. Environments

| Target | Used by | Auth | Output |
|---|---|---|---|
| `dev` | you, locally | personal access token | staging and seeds: `bronze_development.staging`; intermediate: `silver_development.preparation`; marts: `gold_development.marketing_spend` |
| `ci` | pull requests | **service principal** | `ci_development.pr_<number>`, Elementary included (dropped when the PR closes) |
| `staging` | manual deploy | **service principal** | ⚠ CONFIRM `<STAGING_CATALOG>`; schemas `staging`, `intermediate`, `mart`, `elementary` |
| `production` | merge to `main`, or manual | **service principal** | staging and seeds: `bronze_production.staging`; intermediate: `silver_production.preparation`; marts: `gold_production.marketing_spend`; Elementary: `bronze_production.elementary` |

- The `generate_database_name` and `generate_schema_name` macros use per-layer catalogs and schemas on `dev`, `staging` and `production`; on `ci` everything goes into the pull request's own schema so nothing collides.
- Raw data is read from `bronze_development` on every target except `production`, which reads `bronze_production`. Before the first production run, load the same nine raw tables into `bronze_production.staging`.

---

## 9. Authentication and permissions

- **Production uses a Databricks service principal (OAuth M2M)**, never a personal access token. `profiles.yml` contains no secrets; credentials come from environment variables supplied by GitHub Environments.
- CI and deploys also use service principals; only `dev` (local) uses a personal token.
- Permissions are in `governance/unity_catalog_grants.sql`. Principles: read-only on the raw tables; `CREATE SCHEMA` only in the target catalog; consumers get `SELECT` on the `marketing_spend` schema only; **no `CREATE CATALOG ON METASTORE`** (catalogs are created once by an admin, dbt never needs it).
- GitHub **Environments** (`ci`, `staging`, `production`) each hold their own `DBX_CLIENT_ID` / `DBX_CLIENT_SECRET`, so a pull-request workflow cannot read the production secret. The `production` environment is restricted to the `main` branch, and the deploy workflow refuses production from any other branch.

---

## 10. CI/CD

```
Developer → feature branch → pull request ─► CI ─► review + green CI ─► merge to main ─► Deploy (production)
                                             │                                           ▲
                                             └─ dbt deps · debug · build (tests) · docs   └─ or run manually
```

| Workflow | Trigger | Target | What it does |
|---|---|---|---|
| `ci.yml` / build | PR opened, updated, reopened | `ci` | Drops any old PR schema, then `dbt build --fail-fast` (models, seeds and tests) into `ci_development.pr_<n>`, generates docs and the Elementary report. A new push cancels the previous run. |
| `ci.yml` / cleanup | PR closed | `ci` | Drops the PR schema (guarded macro: refuses any schema not starting with `pr_`). |
| `deploy.yml` | push to `main` that changes the dbt project, its dependencies or the workflow | `production` | Updates Elementary normally, then a full rebuild: `dbt build --full-refresh` excluding Elementary. |
| `deploy.yml` | manual | `production` | Incremental build, or a full refresh if selected. Only from `main`. |

Design notes:

- **CI builds everything**, not just changed models. The project is small, so this is cheap and avoids storing and downloading a state manifest. At larger scale, switch to `state:modified+` with `--defer`.
- **A fresh CI schema exercises the real microbatch path**, so a missing `event_time` or a broken batch fails in the pull request, not in production.
- **Merges do a full refresh** so a schema change cannot break the incremental fact (`on_schema_change='fail'`). **Elementary models are excluded** from the full refresh because they are incremental history, and a refresh would erase it.
- **There is no schedule**, because the source data is static. Add a `schedule` trigger to `deploy.yml` when new data starts arriving.
- Deploys queue per environment and never cancel a running deploy.
- Recommended repository settings: branch protection on `main` (required CI check, required review); the `production` GitHub Environment limited to `main`.

---

## 11. Setup

**One-time, by an admin** (in this order):

1. Create the catalogs (`bronze_*`, `ci_development`, staging and production catalogs) and load the raw CSVs into `bronze_<env>.staging`.
2. Create the service principal(s) and an OAuth secret. Never commit the secret.
3. Run `governance/unity_catalog_grants.sql` with your own IDs and e-mail.
4. In GitHub: create Environments `ci`, `staging`, `production`; add secrets `DBX_CLIENT_ID` and `DBX_CLIENT_SECRET` to each; add variables `DATABRICKS_HOST`, `DATABRICKS_HTTP_PATH`, `STAGING_CATALOG`.
5. Fill `seeds/fx_rates_monthly.csv` from the cited source and record it in §5.

**Local development:**

```
pip install -r requirements.txt
cd unified_marketing_model
export DEV_HOST=... DEV_HTTP_PATH=... DATABRICKS_PAT_TOKEN=...
export DEV_CATALOG=bronze_development DEV_SCHEMA=staging
dbt deps && dbt debug && dbt build
```

For step-by-step instructions, see the [dbt project README](unified_marketing_model/README.md#run-it-locally).

---

## 12. Answering the business questions

```sql
-- Total spend by platform (reporting currency)
SELECT platform, reporting_currency_code, SUM(spend_reporting_currency) AS spend
FROM gold_production.marketing_spend.mart_marketing_performance_daily
GROUP BY platform, reporting_currency_code;

-- Campaigns with the most clicks
SELECT platform, campaign_name, SUM(clicks) AS clicks
FROM gold_production.marketing_spend.mart_marketing_performance_daily
GROUP BY platform, campaign_name
ORDER BY clicks DESC
LIMIT 10;

-- CTR, CPC, CPM by platform and month: recomputed from sums, never averaged
SELECT platform, month_start,
       SUM(clicks) / NULLIF(SUM(impressions), 0)          AS ctr,
       SUM(spend_reporting_currency) / NULLIF(SUM(clicks), 0)             AS cpc,
       SUM(spend_reporting_currency) * 1000 / NULLIF(SUM(impressions), 0) AS cpm
FROM gold_production.marketing_spend.mart_marketing_performance_monthly
GROUP BY platform, month_start
ORDER BY platform, month_start;

-- "Last month" for Facebook, anchored to the data (not to today)
SELECT SUM(spend_reporting_currency) AS spend
FROM gold_production.marketing_spend.mart_marketing_performance_monthly
WHERE platform = 'facebook'
  AND month_start = (SELECT MAX(month_start)
                     FROM gold_production.marketing_spend.mart_marketing_performance_monthly
                     WHERE platform = 'facebook');

-- Spend by country (fact grain; Facebook is 'not reported')
SELECT country, SUM(spend_reporting_currency) AS spend
FROM gold_production.marketing_spend.fact_unified_model
GROUP BY country;
```

**For AI agents and BI:** point them at the two consumption marts. Model and column descriptions carry the metric definitions, currency, coverage and the "do not average ratios" rule, so a natural-language question maps to a correct query.

---

## 13. Known limitations

- Platforms do not overlap in time (§3): cross-platform comparisons are not like-for-like.
- 304 Snapchat ads have no ad group (no spend impact; cause unknown).
- Snapchat has no account names.
- FX uses one average rate per month; an FX seed change needs a backfill.
- `campaign_name` in the fact is a processing-time snapshot.
- SCD type 1 everywhere: rename history is not kept.
- Data is static; freshness checks are not part of the pipeline.

---

## Setup values to confirm

| Item | Where it appears |
|---|---|
| dbt project folder name (`unified_marketing_model`) and that `requirements.txt` is inside it | both workflows |
| Staging and production catalog names | `profiles.yml`, grants, §8 |
| Raw tables loaded into `bronze_production.staging` | `sources.yml`, §8 |
| Elementary setup (profile, report command, enabled tests) | workflows, §6 |
| Service principal application ID(s), your e-mail, consumer group | `governance/unity_catalog_grants.sql` |
