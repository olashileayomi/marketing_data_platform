# unified_marketing_model

This dbt project combines Facebook Ads and Snapchat Ads data on Databricks into one tested model of spend, impressions and clicks. Before it, each platform had to be analysed separately, with different structures and currencies.

For the source data findings, design decisions and limitations, see the [main README](../README.md).

## Where to start

Query these two models in the `marketing_spend` schema of the gold catalog:

| Model | One row per |
|---|---|
| `mart_marketing_performance_daily` | platform, campaign and date |
| `mart_marketing_performance_monthly` | platform, campaign and month |

Both include spend, impressions, clicks, CTR, CPC and CPM. When using them:

- Use `spend_reporting_currency` (EUR) for totals. `spend` is in each campaign's own currency.
- Recalculate CTR, CPC and CPM from summed values. Never average them.
- Don't compare the platforms over the same period: Snapchat data covers 2024 and Facebook covers 2025.

## What was built

| Layer | Models | Purpose |
|---|---|---|
| Staging | 9 `stg_*` views | Rename and cast each raw table |
| Intermediate | `int_*_ads_stats`, `int_*_ads_ad_details` | Put both platforms on the same columns, and link each ad to its ad group, campaign and account |
| Seed | `fx_rates_monthly` | European Central Bank monthly average USD/EUR rates for 2025 |
| Dimensions | `dim_ads`, `dim_campaigns`, `dim_adgroups`, `dim_accounts` | Current names and hierarchy for both platforms |
| Fact | `fact_unified_model` | Performance per platform, ad, date and country, loaded in monthly batches |
| Consumption | `mart_marketing_performance_*` | Ready-to-use campaign performance |

The work also covered:

- **Data quality:** 135 tests cover keys, relationships, allowed values and missing exchange rates. Two reconciliation tests check that no rows or totals are lost between layers. Elementary records the run history.
- **Environments:** development, pull request and production builds write to separate catalogs.
- **Automation:** GitHub Actions workflows test each pull request in a temporary schema and deploy `main` to production.
- **Access:** the [grants file](../governance/unity_catalog_grants.sql) gives the CI and production service principals read-only access to the raw tables.

## Status (26 December 2026)

| Area | State |
|---|---|
| Development | All models built and all tests run without errors |
| Pull request checks | Running on every pull request to `main` |
| Production | Live since 26 December 2026; redeployed on merges to `main` that change the project |

Three tests warn on every build. They all flag the same known issue: 304 Snapchat ads refer to an ad group that isn't in the source data. Those ads have no spend.

## Run it locally

You need Python 3.11 or later, [uv](https://docs.astral.sh/uv/), and a Databricks SQL warehouse with access to the development catalogs.

1. From the repository root, install the locked dependencies:

   ```
   uv sync --frozen
   source .venv/bin/activate
   cd unified_marketing_model
   ```

2. Create a `.env` file in this folder. Git ignores it, so your token stays private:

   ```
   export DEV_HOST="<workspace host, without https://>"
   export DEV_HTTP_PATH="<SQL warehouse HTTP path>"
   export DEV_CATALOG="bronze_development"
   export DEV_SCHEMA="staging"
   export DATABRICKS_PAT_TOKEN="<personal access token>"
   ```

3. Build and test:

   ```
   source .env
   dbt deps
   dbt debug
   dbt run --select package:elementary
   dbt build --select package:unified_marketing_model
   ```

   The Elementary step is only needed the first time, or after upgrading Elementary.

To build only part of the project, include the seed if you select the fact table: `dbt build --select fx_rates_monthly fact_unified_model`.

## Folders

| Folder | Contents |
|---|---|
| `models/staging`, `models/intermediate`, `models/mart` | Models, each with a YAML file for its descriptions and tests |
| `seeds` | Exchange rates |
| `tests` | Reconciliation tests |
| `macros` | Catalog and schema routing, and pull request schema cleanup |
