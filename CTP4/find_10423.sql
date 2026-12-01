-- CTP 4 - Ex 4 - STEWARD step: find EVERY account of the data subject before deleting anything.
-- Run (read-only):  docker exec -i shopfast-db psql -U shopfast_admin -d shopfast < find_10423.sql
-- Matching rules (any one is enough to list a candidate; a human confirms before erasure):
--   R1 same normalised email   R2 same first+last name + birth year   R3 same phone (last 9 digits)

-- 0. Check the column names this runbook assumes (adapt erase_10423.sql if yours differ)
SELECT table_name, string_agg(column_name, ', ' ORDER BY ordinal_position) AS columns
FROM information_schema.columns
WHERE table_schema = 'raw'
  AND table_name IN ('customers','orders','payments','support_tickets','marketing_campaign_export')
GROUP BY table_name ORDER BY table_name;

-- 1. Candidate accounts
WITH c AS (
  SELECT trim(customer_id)                                   AS customer_id,
         lower(trim(email))                                  AS email_n,
         lower(trim(first_name)) || ' ' || lower(trim(last_name)) AS name_n,
         substring(birth_date from '(\d{4})')                AS birth_year,
         right(regexp_replace(coalesce(phone,''), '\D', '', 'g'), 9) AS phone9,
         first_name, last_name, email, phone, birth_date, city, postal_code
  FROM raw.customers),
anchor AS (SELECT * FROM c WHERE customer_id = '10423')
SELECT DISTINCT c.customer_id, c.first_name, c.last_name, c.email, c.phone, c.birth_date, c.city, c.postal_code,
       concat_ws(' ',
         CASE WHEN c.email_n = a.email_n THEN 'R1-email' END,
         CASE WHEN c.name_n = a.name_n AND c.birth_year = a.birth_year THEN 'R2-name+birth' END,
         CASE WHEN length(c.phone9) = 9 AND c.phone9 = a.phone9 THEN 'R3-phone' END) AS matched_on
FROM c CROSS JOIN anchor a
WHERE c.email_n = a.email_n
   OR (c.name_n = a.name_n AND c.birth_year = a.birth_year)
   OR (length(c.phone9) = 9 AND c.phone9 = a.phone9)
ORDER BY c.customer_id;

-- 2. Rows per table for those accounts (fill runbook section 2 with these numbers)
--    -> run the same counts as in verify_10423.sql BEFORE erasure ("before" column).
