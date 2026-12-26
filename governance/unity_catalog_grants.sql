-- Unity Catalog grants for the dbt service principals and data consumers.
-- Run as the catalog owner. Replace before running:
--   <ci-application-id>          application ID of the CI service principal
--   <production-application-id>  application ID of the production service principal
--   <consumer-group>             account group that reads the marts
-- Each service principal also needs "Can use" on the SQL warehouse (set in the warehouse UI).

-- 1. CI: reads raw data from dev, creates one schema per pull request ------------------------
GRANT USE CATALOG, CREATE SCHEMA ON CATALOG ci_development TO `<ci-application-id>`;
GRANT USE CATALOG ON CATALOG bronze_development TO `<ci-application-id>`;
GRANT USE SCHEMA, SELECT ON SCHEMA bronze_development.staging TO `<ci-application-id>`;

-- 2. Production -----------------------------------------------------------------------------
-- dbt creates and owns its own schemas (elementary, preparation, marketing_spend).
GRANT USE CATALOG, CREATE SCHEMA ON CATALOG bronze_production TO `<production-application-id>`;
GRANT USE CATALOG, CREATE SCHEMA ON CATALOG silver_production TO `<production-application-id>`;
GRANT USE CATALOG, CREATE SCHEMA ON CATALOG gold_production TO `<production-application-id>`;
-- The raw tables share this schema with the staging views and the FX seed. Without MODIFY,
-- the service principal can read the raw tables but not change them.
GRANT USE SCHEMA, SELECT, CREATE TABLE ON SCHEMA bronze_production.staging TO `<production-application-id>`;

-- 3. Consumers: marts only. Run after the first production deploy has created the schema. ----
GRANT USE CATALOG ON CATALOG gold_production TO `<consumer-group>`;
GRANT USE SCHEMA, SELECT ON SCHEMA gold_production.marketing_spend TO `<consumer-group>`;
