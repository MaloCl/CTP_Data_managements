# Erasure runbook — request DSAR-2026-014 (Camille Rousseau)

**Formal deadline if counted from the email:** 1 Jan 2027 (not to be relied on).
**Owner of the decision:**  (Head of Customer Data)   **DPO informed on:** 1 Dec 2026  **Executed by (custodian):**    **Steward:**



## 1. Identify the person (all accounts!)
| System / table | How we searched | IDs found |
|---|---|---|
| raw.customers | `find_10423.sql`: R1 same normalised email (`lower(trim(email))`), R2 same first + last name + birth year (birth_date has mixed formats → year extracted with regex), R3 same phone, last 9 digits (handles `06…` vs `+33 6…`) | **10423** (signup 2022-05-17) + **11233** (signup 2025-06-20). 11233 matches on all 3 rules (same email, name in other case `camille ROUSSEAU`, same birth date 1991-03-08, same phone, same address). Confirmed by the steward. |
| raw.marketing_campaign_export | `customer_id` of both accounts **or** normalised email | 1 row (10423, campaign spring_2026) |
| raw.support_tickets | `customer_id` of both accounts + free-text search (name, both emails, phone in any format) in *other* customers' tickets | 2 own tickets (30421, 30422 — both under 10423); 0 mentions in other customers' tickets |


## 2. Inventory of her data (use lineage from CTP 3 + your inventory from the CM 2 lab)
| Where | What | Action: DELETE / ANONYMISE / KEEP | Legal reason if kept | Rows |
|---|---|---|---|---|
| raw.customers | Both accounts: name, email, phone, birth date, address, consent, loyalty tier | **DELETE** (after copying invoice identity to the archive, see orders) | — art. 17(1)(a), contract ended at her request | 2 |
| raw.orders (+ raw.order_items: 15 lines, products & prices, no direct PII) | Order id, date, status, channel, shipping country, amount | **KEEP** unchanged | Art. 17(3)(b) legal obligation: accounting records 10 years (French Code de commerce art. L123-22) | 9 (7 on 10423, 2 on 11233); last orders 2026-10-20 / 2026-06-27 |
| archive.invoice_identity (new, finance only) | Only what an invoice needs: name + billing address + order ids, with `retain_until` = last order + 10 years | **KEEP (archive)** | Same as above. Restricted schema, no analyst/marketing access, purged by the retention job at `retain_until` | 2 (10423 until 2036-10-20, 11233 until 2036-06-27) |
| raw.payments | Amount + `card_last4` | **ANONYMISE**: `card_last4` → NULL, amount kept | Amount: accounting (L123-22). Card digits are needed for nothing once the payment is settled (note: 902529 was *refunded* 21 Oct 2026 — refund already done, nothing pending) | 9 payments, card_last4 cleared on 5 |
| raw.support_tickets | Her tickets (message, agent_notes) | **DELETE** | — purpose (answer her) fulfilled; no open dispute | 2 (30421 deletion request, 30422 address change — contains her full address) |
| raw.support_tickets (other customers) | Her name / email / phone quoted in someone else's ticket | **ANONYMISE**: regex-redact to `<PERSON>`, `<EMAIL>`, `<PHONE>`; ticket kept for the other customer | — | 0 (none found) |
| raw.marketing_campaign_export | Her email(s) in campaign lists | **DELETE** | — art. 17(1)(b)/(c) + art. 21(3) | 1 |
| governance.marketing_suppression (new) | **Keyed hash (HMAC-SHA256)** of her emails, no clear email | **KEEP** | Art. 21(3) + 6(1)(c): we must be able to block her email if a future import brings it back. 3 years (CNIL guidance for objection lists). This is pseudonymised data, said honestly in the reply | 1 (both accounts share one email) |
| analytics.customers, analytics.v_* views | Copy of the customer rows; views follow automatically | **DELETE** | — derived copy | 2 (she was in `v_marketing_audience` twice, consent = true on both accounts) |
| analytics.orders | Revenue lines with `customer_id` | **ANONYMISE**: `customer_id` → NULL, amounts kept for aggregates | — | 9 |
| dbt DuckDB file (`shopfast.duckdb`), ML features | Models built from raw | **DELETE** by rebuild: `dbt build --full-refresh` after the SQL (incremental models would otherwise keep her). Retrain / recompute the churn features table | — | rebuilt |
| CSV files, exports, OpenRefine projects | `shopfast-kit/data/customers.csv`, `support_tickets.csv`, `marketing_campaign_export.csv`; `pii_findings.csv` (Ex 1b — contains **raw PII snippets**); any OpenRefine project made from these files | **DELETE** her rows from the CSVs (if dbt seeds read them, *before* the rebuild); delete & regenerate `pii_findings.csv`; delete OpenRefine projects built from the old files; ask colleagues to delete local copies (email to the team, logged) | — | per file |
| Email tool (campaign platform) | Her address in the mailing tool's own audience | **DELETE** in the tool + add to its unsubscribe/suppression list | — art. 21 | 1 |
| Backups and logs | DB backups (contain her until they expire); PostgreSQL logs may hold query text with her email | **KEEP until expiry, "beyond use"**: backups are not edited; they expire after __ days; **if a backup is restored, `erase_10423.sql` is re-applied immediately** (the DSAR register keeps the list of erasures to replay). Logs rotated within 30 days | Technical impossibility to edit selectively; access restricted (CNIL-accepted practice) | — |

## 3. Execution (SQL file name, date, who)
- **Scripts:** `find_10423.sql` (steward, read-only) → `verify_10423.sql` (before) → `erase_10423.sql` (custodian) → `verify_10423.sql` (after) → `presidio_rescan_10423.py`.
- **Command:** `docker exec -i shopfast-db psql -U shopfast_admin -d shopfast -v suppression_key='<secret>' < erase_10423.sql`
- **Safety built into the script**
  - one transaction (BEGIN … COMMIT + ON_ERROR_STOP): all or nothing;
  - guard: aborts if it does not find exactly the 2 accounts confirmed in section 1 (also makes an accidental second run harmless);
  - self-check before COMMIT: if any row still identifies her, the whole erasure is rolled back;
  - every step writes one row to `governance.erasure_log`: request id, step, table, action, row count, legal basis, who, when. No customer id, name, email or phone in the log, the link between DSAR-2026-014 and the person lives only in the DPO's request register.
- **After the SQL:** clean the CSV/exports (section 2), `dbt build --full-refresh`, delete in the email tool.

## 4. Verification (queries proving nothing is left, Presidio re-scan)
Results of the test run on the course data (1 Dec 2026):

| Check | Before | After |
|---|---|---|
| raw.customers (id / email / name) | 2 | 0 |
| raw.support_tickets — her tickets / text mentions | 2 / 1 | 0 / 0 |
| raw.marketing_campaign_export | 1 | 0 |
| card_last4 on her payments | 5 | 0 |
| analytics.customers / analytics.orders linked / v_marketing_audience | 2 / 9 / 2 | 0 / 0 / 0 |
| Kept: raw.orders · archive.invoice_identity · suppression hash | — | 9 · 2 · 1 |
| erasure_log rows containing PII | — | 0 |
| Presidio re-scan, database | — | 0 mentions in 420 tickets |
| Presidio re-scan, original `support_tickets.csv` | — | flags 30421 and 30422 → the CSV still has to be cleaned |

1. `verify_10423.sql` after erasure every `must_be_0` line = 0 (customers by id / email / name, her tickets, mentions in other tickets, marketing export, card digits, analytics tables, marketing view). "Kept" lines show only what section 2 says we keep (orders, invoice archive, suppression hash).
2. Log contains no PII: last query of `verify_10423.sql` searches the log for her name / email / id .
3. Presidio re-scan: `python presidio_rescan_10423.py --name "Camille Rousseau" --email … --phone …  --csv support_tickets_redacted.csv` PRESIDIO RE-SCAN: CLEAN. (Run it on the original `support_tickets.csv` too: it must flag her that proves the scan works then again after the CSV is cleaned.)
4. DuckDB: `SELECT count(*) FROM <customer model> WHERE customer_id IN (…)` = 0 after the rebuild.
5. Paste the outputs here and attach the `governance.erasure_log` extract for DSAR-2026-014.

## 5. Answer to the customer (5 lines: what was deleted, what is kept and why, until when)
Dear Ms Rousseau, you first asked us to delete your data on 2 October 2026 and we did not act within the one-month legal deadline — we apologise. Following that request and your email of 1 December (ref. DSAR-2026-014), we have now deleted your two ShopFast accounts, your contact details, your messages to customer service and your address from all our marketing lists; you will receive no more promotional emails.
As the law requires us to keep invoices for 10 years (French Commercial Code, art. L123-22), we keep your order and invoice records (date, amount, name and billing address), accessible only to our finance team, until 10 years after each order; they will then be deleted.
To make sure you are never emailed again, we keep a coded (non-readable) version of your email address in our marketing block list for 3 years.
Copies in our backups disappear automatically within __ days and will never be restored for use.
You may contact our DPO at privacy@shopfast.example or complain to the CNIL (www.cnil.fr). Kind regards, ShopFast Privacy Team.
