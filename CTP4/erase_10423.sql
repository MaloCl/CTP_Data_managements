-- CTP 4 - Ex 4 - CUSTODIAN step: erase customer 10423 (request DSAR-2026-014) in ONE transaction.
-- Run:  docker exec -i shopfast-db psql -U shopfast_admin -d shopfast -v suppression_key='<secret from vault>' < erase_10423.sql
--
-- Design rules
--  * All-or-nothing: BEGIN ... COMMIT, ON_ERROR_STOP -> any error rolls everything back.
--  * Guard: aborts if the number of accounts found differs from what the steward confirmed (2).
--  * Every action is written to governance.erasure_log with the request id ONLY:
--    no customer_id, name, email or phone in the log (the log must not recreate the data we erase).
--  * Final self-check: aborts (rollback) if anything identifying is still found.
\set ON_ERROR_STOP on
\if :{?suppression_key}
\else
  \set suppression_key 'training-only-key-change-me'
\endif

BEGIN;

-- 0. Governance objects (idempotent) ---------------------------------------------------------------
CREATE SCHEMA IF NOT EXISTS governance;
CREATE SCHEMA IF NOT EXISTS archive;
REVOKE ALL ON SCHEMA governance, archive FROM PUBLIC;
CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TABLE IF NOT EXISTS governance.erasure_log (
    log_id        bigserial PRIMARY KEY,
    request_id    text        NOT NULL,          -- DSAR reference, links to the DPO register (not to the person)
    step          int         NOT NULL,
    object_name   text        NOT NULL,          -- table / system
    action        text        NOT NULL CHECK (action IN ('DELETE','ANONYMISE','KEEP','ARCHIVE','SUPPRESS','CHECK')),
    rows_affected int         NOT NULL,
    legal_basis   text        NOT NULL,
    executed_by   text        NOT NULL DEFAULT current_user,
    executed_at   timestamptz NOT NULL DEFAULT now()
);

-- Invoices must be kept 10 years (French Code de commerce art. L123-22): we keep only what an invoice needs,
-- in a restricted archive that finance alone can read, with an explicit end date.
CREATE TABLE IF NOT EXISTS archive.invoice_identity (
    request_id   text, customer_id text, first_name text, last_name text,
    address text, postal_code text, city text, country text,
    order_ids    text[], retain_until date NOT NULL
);

-- Objection (art. 21): to never mail her again we keep a keyed hash of her email, not the email itself.
CREATE TABLE IF NOT EXISTS governance.marketing_suppression (
    email_hmac text PRIMARY KEY, added_on date NOT NULL DEFAULT current_date, reason text NOT NULL
);

-- 1. Targets: all accounts of the person (same rules as find_10423.sql) -----------------------------
CREATE TEMP TABLE t_accounts ON COMMIT DROP AS
WITH c AS (
  SELECT trim(customer_id) AS customer_id, lower(trim(email)) AS email_n,
         lower(trim(first_name)) || ' ' || lower(trim(last_name)) AS name_n,
         substring(birth_date from '(\d{4})') AS birth_year,
         right(regexp_replace(coalesce(phone,''), '\D', '', 'g'), 9) AS phone9
  FROM raw.customers),
a AS (SELECT * FROM c WHERE customer_id = '10423')
SELECT DISTINCT c.customer_id FROM c, a
WHERE c.email_n = a.email_n
   OR (c.name_n = a.name_n AND c.birth_year = a.birth_year)
   OR (length(c.phone9) = 9 AND c.phone9 = a.phone9);

-- Identifiers used to find her in free text and in exports (kept in a temp table, dropped at COMMIT)
CREATE TEMP TABLE t_ident ON COMMIT DROP AS
SELECT DISTINCT lower(trim(email)) AS email_n,
       lower(trim(first_name)) || ' ' || lower(trim(last_name)) AS full_name_n,
       right(regexp_replace(coalesce(phone,''), '\D', '', 'g'), 9) AS phone9
FROM raw.customers WHERE trim(customer_id) IN (SELECT customer_id FROM t_accounts);

CREATE TEMP TABLE t_orders ON COMMIT DROP AS
SELECT DISTINCT trim(order_id) AS order_id FROM raw.orders
WHERE trim(customer_id) IN (SELECT customer_id FROM t_accounts);

DO $$
DECLARE n int := (SELECT count(*) FROM t_accounts);
BEGIN
  IF n <> 2 THEN   -- the steward confirmed 2 accounts in runbook section 1
    RAISE EXCEPTION 'Expected 2 accounts for DSAR-2026-014, found %. Re-check runbook section 1 before erasing.', n;
  END IF;
END $$;

-- 2. Orders & payments ----------------------------------------------------------------------------
-- 2a. ARCHIVE the minimum identity an invoice legally needs (finance only, deleted at retain_until)
WITH ins AS (
  INSERT INTO archive.invoice_identity
  SELECT 'DSAR-2026-014', trim(c.customer_id), c.first_name, c.last_name, c.address, c.postal_code, c.city, c.country,
         ARRAY(SELECT o.order_id FROM t_orders o JOIN raw.orders r ON trim(r.order_id) = o.order_id
               WHERE trim(r.customer_id) = trim(c.customer_id)),
         (SELECT coalesce(max(order_date), current_date) + interval '10 years'     -- 10 y after her last order
            FROM analytics.orders WHERE customer_id::text = trim(c.customer_id))::date
  FROM (SELECT DISTINCT ON (trim(customer_id)) * FROM raw.customers
        WHERE trim(customer_id) IN (SELECT customer_id FROM t_accounts)) c
  WHERE EXISTS (SELECT 1 FROM raw.orders r WHERE trim(r.customer_id) = trim(c.customer_id))
  RETURNING 1)
INSERT INTO governance.erasure_log (request_id, step, object_name, action, rows_affected, legal_basis)
SELECT 'DSAR-2026-014', 21, 'archive.invoice_identity', 'ARCHIVE', count(*),
       'Art.17(3)(b) legal obligation: invoices 10 y (C. com. L123-22), finance access only'
FROM ins;

-- 2b. KEEP order lines (amounts, dates) for accounting - logged, not modified
INSERT INTO governance.erasure_log (request_id, step, object_name, action, rows_affected, legal_basis)
SELECT 'DSAR-2026-014', 22, 'raw.orders', 'KEEP', count(*),
       'Art.17(3)(b) legal obligation: accounting records 10 y (C. com. L123-22)'
FROM raw.orders WHERE trim(order_id) IN (SELECT order_id FROM t_orders);

-- 2c. Payments: keep the amount (accounting), drop the card digits (not needed for any legal purpose)
WITH u AS (
  UPDATE raw.payments SET card_last4 = NULL
  WHERE trim(order_id) IN (SELECT order_id FROM t_orders) AND coalesce(card_last4, '') <> ''
  RETURNING 1)
INSERT INTO governance.erasure_log (request_id, step, object_name, action, rows_affected, legal_basis)
SELECT 'DSAR-2026-014', 23, 'raw.payments.card_last4', 'ANONYMISE', count(*),
       'Art.17(1)(a) no longer necessary; amount kept under art.17(3)(b)'
FROM u;

-- 3. Support tickets --------------------------------------------------------------------------------
-- 3a. Her own tickets: purpose (handle her requests) is over -> delete
WITH d AS (
  DELETE FROM raw.support_tickets
  WHERE trim(customer_id) IN (SELECT customer_id FROM t_accounts)
  RETURNING 1)
INSERT INTO governance.erasure_log (request_id, step, object_name, action, rows_affected, legal_basis)
SELECT 'DSAR-2026-014', 31, 'raw.support_tickets', 'DELETE', count(*), 'Art.17(1)(a) purpose fulfilled'
FROM d;

-- 3b. Other people's tickets that mention her (email, full name, phone in any format) -> redact only her
CREATE TEMP TABLE t_patterns ON COMMIT DROP AS
SELECT regexp_replace(email_n, '([.+])', '\\\1', 'g')                      AS pat, '<EMAIL>'  AS tag FROM t_ident
UNION SELECT regexp_replace(full_name_n, '\s+', '\\s+', 'g'),                 '<PERSON>'          FROM t_ident
UNION SELECT '(\+?33[ .-]?|0)' || regexp_replace(phone9, '(\d)', '\1[ .-]?', 'g'), '<PHONE>'      FROM t_ident
      WHERE length(phone9) = 9;

DO $$
DECLARE p record; n int; total int := 0;
BEGIN
  FOR p IN SELECT pat, tag FROM t_patterns LOOP
    UPDATE raw.support_tickets
       SET message     = regexp_replace(message,     p.pat, p.tag, 'gi'),
           agent_notes = regexp_replace(agent_notes, p.pat, p.tag, 'gi')
     WHERE message ~* p.pat OR agent_notes ~* p.pat;
    GET DIAGNOSTICS n = ROW_COUNT; total := total + n;
  END LOOP;
  INSERT INTO governance.erasure_log (request_id, step, object_name, action, rows_affected, legal_basis)
  VALUES ('DSAR-2026-014', 32, 'raw.support_tickets (other customers'' tickets)', 'ANONYMISE', total,
          'Art.17(1)(a); ticket kept for the other customer, her identifiers redacted');
END $$;

-- 4. Marketing --------------------------------------------------------------------------------------
-- 4a. Suppression list first (needs the email), then delete her from every marketing export
WITH ins AS (
  INSERT INTO governance.marketing_suppression (email_hmac, reason)
  SELECT DISTINCT encode(hmac(email_n, :'suppression_key', 'sha256'), 'hex'), 'art.21 objection'
  FROM t_ident WHERE email_n IS NOT NULL
  ON CONFLICT DO NOTHING RETURNING 1)
INSERT INTO governance.erasure_log (request_id, step, object_name, action, rows_affected, legal_basis)
SELECT 'DSAR-2026-014', 41, 'governance.marketing_suppression', 'SUPPRESS', count(*),
       'Art.21(3) objection must be honoured: keyed hash only, kept 3 y (CNIL guidance)'
FROM ins;

WITH d AS (
  DELETE FROM raw.marketing_campaign_export
  WHERE lower(trim(email)) IN (SELECT email_n FROM t_ident)
     OR trim(customer_id) IN (SELECT customer_id FROM t_accounts)
  RETURNING 1)
INSERT INTO governance.erasure_log (request_id, step, object_name, action, rows_affected, legal_basis)
SELECT 'DSAR-2026-014', 42, 'raw.marketing_campaign_export', 'DELETE', count(*),
       'Art.17(1)(b)+(c) consent withdrawn / objection to direct marketing'
FROM d;

-- 5. Customer accounts (both) -----------------------------------------------------------------------
WITH d AS (
  DELETE FROM raw.customers WHERE trim(customer_id) IN (SELECT customer_id FROM t_accounts)
  RETURNING 1)
INSERT INTO governance.erasure_log (request_id, step, object_name, action, rows_affected, legal_basis)
SELECT 'DSAR-2026-014', 51, 'raw.customers', 'DELETE', count(*), 'Art.17(1)(a) contract ended at her request'
FROM d;

-- 6. Derived layer (analytics) ----------------------------------------------------------------------
WITH d AS (
  DELETE FROM analytics.customers WHERE customer_id::text IN (SELECT customer_id FROM t_accounts)
  RETURNING 1)
INSERT INTO governance.erasure_log (request_id, step, object_name, action, rows_affected, legal_basis)
SELECT 'DSAR-2026-014', 61, 'analytics.customers', 'DELETE', count(*), 'Art.17(1)(a) derived copy'
FROM d;

-- Analytics keeps revenue figures but loses the link to the person
WITH u AS (
  UPDATE analytics.orders SET customer_id = NULL
  WHERE customer_id::text IN (SELECT customer_id FROM t_accounts)
  RETURNING 1)
INSERT INTO governance.erasure_log (request_id, step, object_name, action, rows_affected, legal_basis)
SELECT 'DSAR-2026-014', 62, 'analytics.orders.customer_id', 'ANONYMISE', count(*),
       'Art.17(1)(a); aggregates without link to the person'
FROM u;

-- 7. Self-check before COMMIT: anything left -> exception -> full rollback --------------------------
DO $$
DECLARE leftover int;
BEGIN
  SELECT (SELECT count(*) FROM raw.customers WHERE trim(customer_id) IN (SELECT customer_id FROM t_accounts)
             OR lower(trim(email)) IN (SELECT email_n FROM t_ident))
       + (SELECT count(*) FROM analytics.customers WHERE customer_id::text IN (SELECT customer_id FROM t_accounts))
       + (SELECT count(*) FROM analytics.orders    WHERE customer_id::text IN (SELECT customer_id FROM t_accounts))
       + (SELECT count(*) FROM raw.support_tickets WHERE trim(customer_id) IN (SELECT customer_id FROM t_accounts)
             OR EXISTS (SELECT 1 FROM t_patterns p WHERE message ~* p.pat OR agent_notes ~* p.pat))
       + (SELECT count(*) FROM raw.marketing_campaign_export WHERE lower(trim(email)) IN (SELECT email_n FROM t_ident)
             OR trim(customer_id) IN (SELECT customer_id FROM t_accounts))
       + (SELECT count(*) FROM raw.payments WHERE trim(order_id) IN (SELECT order_id FROM t_orders) AND card_last4 IS NOT NULL)
  INTO leftover;
  IF leftover > 0 THEN
    RAISE EXCEPTION 'Self-check failed: % row(s) still identify the person. Rolling back.', leftover;
  END IF;
  INSERT INTO governance.erasure_log (request_id, step, object_name, action, rows_affected, legal_basis)
  VALUES ('DSAR-2026-014', 70, 'self-check (raw + analytics)', 'CHECK', 0, 'Art.5(2) accountability');
END $$;

COMMIT;

-- What the DPO / auditor sees: proof without personal data
SELECT step, object_name, action, rows_affected, legal_basis, executed_by, executed_at
FROM governance.erasure_log WHERE request_id = 'DSAR-2026-014' ORDER BY step;
