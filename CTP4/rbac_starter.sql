-- CTP 4 - Exercise 2 STARTER (run as shopfast_admin after 00_setup_analytics.sql)
-- Goal: each job sees only what it needs. Check with:  python test_access.py

-- 1. Group roles = jobs, not people (done for you)
DO $$ BEGIN
  IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'analyst')      THEN CREATE ROLE analyst NOLOGIN; END IF;
  IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'marketing')    THEN CREATE ROLE marketing NOLOGIN; END IF;
  IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'data_science') THEN CREATE ROLE data_science NOLOGIN; END IF;
  IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'support_fr')   THEN CREATE ROLE support_fr NOLOGIN; END IF;
END $$;
GRANT analyst TO ana; GRANT marketing TO mkt; GRANT data_science TO ds; GRANT support_fr TO sup_fr;

-- 2. TODO: make sure nobody but the admin can read schema raw (REVOKE ... FROM PUBLIC)
--          and give USAGE on schema analytics to the 4 group roles

REVOKE ALL ON SCHEMA raw FROM PUBLIC;
REVOKE ALL ON ALL TABLES IN SCHEMA raw FROM PUBLIC;
REVOKE ALL ON ALL TABLES IN SCHEMA analytics FROM PUBLIC;      -- no table is open by default
REVOKE CREATE ON SCHEMA public FROM PUBLIC;                    -- nobody creates objects next to our data
GRANT USAGE ON SCHEMA analytics TO analyst, marketing, data_science, support_fr;

-- 3. TODO: view analytics.v_customers_masked for analysts:
--          customer_id, first initial, email masked like c***@orange.fr (regexp_replace), country_code, loyalty_tier,
--          birth decade instead of birth year. GRANT SELECT to analyst (+ analytics.orders)

DROP VIEW IF EXISTS analytics.v_customers_masked;
CREATE VIEW analytics.v_customers_masked WITH (security_barrier = true) AS
SELECT customer_id,
       left(first_name, 1) || '.'                                   AS first_initial,
       regexp_replace(email, '^(.)[^@]*(@.*)$', '\1***\2')          AS email_masked,   -- c***@orange.fr
       country_code,
       loyalty_tier,
       (birth_year / 10 * 10)::text || 's'                          AS birth_decade    -- 1991 -> 1990s
FROM analytics.customers;
GRANT SELECT ON analytics.v_customers_masked TO analyst;
GRANT SELECT ON analytics.orders TO analyst;

-- 4. TODO: view analytics.v_marketing_audience: only customers with has_marketing_consent, only the columns
--          an email campaign needs. GRANT SELECT to marketing

DROP VIEW IF EXISTS analytics.v_marketing_audience;
CREATE VIEW analytics.v_marketing_audience WITH (security_barrier = true) AS
SELECT customer_id, first_name, email, country_code
FROM analytics.customers
WHERE has_marketing_consent;
GRANT SELECT ON analytics.v_marketing_audience TO marketing;

-- 5. TODO: view analytics.v_ds_churn_features: replace customer_id by a SALTED hash
--          encode(sha256(convert_to(customer_id::text || ':your-salt', 'UTF8')), 'hex'), add order features.
--          GRANT SELECT to data_science

DROP VIEW IF EXISTS analytics.v_ds_churn_features;
CREATE VIEW analytics.v_ds_churn_features WITH (security_barrier = true) AS
SELECT encode(sha256(convert_to(c.customer_id::text || ':change-me-salt', 'UTF8')), 'hex') AS customer_pseudo_id,
       c.country_code,
       c.loyalty_tier,
       (c.birth_year / 10 * 10)::text || 's'                         AS birth_decade,
       count(o.order_id)                                             AS orders_count,
       coalesce(sum(o.total_amount_eur), 0)                          AS total_spent_eur,
       round(avg(o.total_amount_eur), 2)                             AS avg_order_eur,
       count(*) FILTER (WHERE o.status = 'cancelled')                AS cancelled_orders,
       current_date - max(o.order_date)                              AS days_since_last_order
FROM analytics.customers c
LEFT JOIN analytics.orders o USING (customer_id)
GROUP BY c.customer_id, c.country_code, c.loyalty_tier, c.birth_year;
GRANT SELECT ON analytics.v_ds_churn_features TO data_science;

-- 6. TODO: support_fr may read customer_id, first_name, last_name, phone, country_code of FRENCH customers only:
--          column-level GRANT + ALTER TABLE ... ENABLE ROW LEVEL SECURITY + CREATE POLICY ... USING (country_code = 'FR')

GRANT SELECT (customer_id, first_name, last_name, phone, country_code) ON analytics.customers TO support_fr;
ALTER TABLE analytics.customers ENABLE ROW LEVEL SECURITY;      -- table owner (admin) and the views are not affected
DROP POLICY IF EXISTS support_fr_only ON analytics.customers;
CREATE POLICY support_fr_only ON analytics.customers FOR SELECT TO support_fr USING (country_code = 'FR');