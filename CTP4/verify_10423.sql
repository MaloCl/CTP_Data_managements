-- CTP 4 - Ex 4 - VERIFICATION (run before AND after erase_10423.sql; paste both outputs in runbook section 4)
-- docker exec -i shopfast-db psql -U shopfast_admin -d shopfast -v ids="'10423','11233'" -v email="'camille.rousseau@orange.fr'" < verify_10423.sql
-- Expected after erasure: every "must_be_0" = 0; orders_kept = her number of orders; archive row(s) present.
-- BEFORE erasure only the first query is meaningful (the archive/governance tables do not exist yet -> errors are normal).

SELECT 'raw.customers (id or email)'        AS check_, count(*) AS must_be_0 FROM raw.customers
 WHERE trim(customer_id) IN (:ids) OR lower(trim(email)) = :email
UNION ALL SELECT 'raw.customers (name)', count(*) FROM raw.customers
 WHERE lower(trim(first_name)) = 'camille' AND lower(trim(last_name)) = 'rousseau'
UNION ALL SELECT 'raw.support_tickets (her tickets)', count(*) FROM raw.support_tickets
 WHERE trim(customer_id) IN (:ids)
UNION ALL SELECT 'raw.support_tickets (text mentions)', count(*) FROM raw.support_tickets
 WHERE message ~* 'camille\s+rousseau|rousseau@' OR agent_notes ~* 'camille\s+rousseau|rousseau@'
UNION ALL SELECT 'raw.marketing_campaign_export', count(*) FROM raw.marketing_campaign_export
 WHERE lower(trim(email)) = :email OR trim(customer_id) IN (:ids)
UNION ALL SELECT 'raw.payments card_last4 on her orders', count(*) FROM raw.payments p
 JOIN raw.orders o ON trim(o.order_id) = trim(p.order_id)
 WHERE trim(o.customer_id) IN (:ids) AND p.card_last4 IS NOT NULL
UNION ALL SELECT 'analytics.customers', count(*) FROM analytics.customers WHERE customer_id::text IN (:ids)
UNION ALL SELECT 'analytics.orders (linked to her)', count(*) FROM analytics.orders WHERE customer_id::text IN (:ids)
UNION ALL SELECT 'analytics.v_marketing_audience', count(*) FROM analytics.v_marketing_audience v
 WHERE position(:email in lower(v::text)) > 0;   -- her email, not her surname (Margot Rousseau 10538 is someone else)

-- Kept on purpose, legal obligation - NOT failures (run AFTER erasure; suppression check uses the training key - use your real key)
SELECT 'raw.orders kept (accounting)' AS kept, count(*) FROM raw.orders WHERE trim(customer_id) IN (:ids)
UNION ALL SELECT 'archive.invoice_identity', count(*) FROM archive.invoice_identity WHERE request_id = 'DSAR-2026-014'
UNION ALL SELECT 'governance.marketing_suppression (hash)', count(*) FROM governance.marketing_suppression
 WHERE email_hmac = encode(hmac(:email, 'training-only-key-change-me', 'sha256'), 'hex');

-- The log must not contain personal data: expect 0
SELECT 'erasure_log rows containing PII' AS check_, count(*) AS must_be_0 FROM governance.erasure_log l
 WHERE lower(l::text) ~ 'rousseau|camille|orange\.fr|10423';
