# ShopFast — Data Retention Policy (draft)

**Version:** 0.1 · **Owner:** (Head of Customer Data) · **Approved by DPO on:**  · **Review:** every 12 months, or when a law, a system or a purpose changes

## 1. Purpose and scope
GDPR art. 5.1.e ("storage limitation") says personal data may be kept no longer than needed for the purpose it was collected for. This policy fixes, for each category of ShopFast data, how long it is kept, from which event the clock starts, why, and what happens at the end. It turns that principle into dates a job can apply.

**Scope:** every copy of ShopFast customer data:
- PostgreSQL `raw.*` and `analytics.*`, the dbt DuckDB file and ML feature tables;
- CSV exports, OpenRefine projects, files on laptops;
- the email sending platform;
- database backups and logs.

A copy is never kept longer than its source.

**Principle:** at the end of the period the data is deleted, or anonymised (truly anonymous: aggregates of 10+ people, see CTP 4 Ex 3). Pseudonymised data, such as salted hashes, still counts as personal data and follows the same periods.

## 2. Retention schedule
| Data category | Example tables | Retention period | Starts from | Legal or business reason | Action at the end (delete / anonymise / archive) |
|---|---|---|---|---|---|
| Customer account | raw.customers, analytics.customers | **3 years** | **Last activity**: latest of last order, last ticket, last login or `signup_date` | Contract (art. 6.1.b) while active; then CNIL commercial guidance: 3 years after the last contact | **Delete** the account (name, email, phone, birth date, address). Keep invoice identity only in the finance archive (next row). On an erasure request: at once (art. 17) |
| Orders & invoices | raw.orders, raw.order_items, raw.payments (amount), archive.invoice_identity | **10 years** | **End of the financial year** of the order | Legal obligation (art. 6.1.c): French Code de commerce art. L123-22 (accounting documents). The tax authority's right of control (6 years, LPF L102 B) is covered by this | Year 1: in the live tables. After that: **archive** in a restricted schema (finance only). After 10 years: **delete** |
| ↳ Card data | raw.payments.card_last4 | **13 months** | Payment date | Proof in case of a card dispute or chargeback (Code monétaire et financier L133-24). Full card numbers are never stored | **Anonymise**: `card_last4` → NULL. The amount stays with the invoice |
| Support tickets | raw.support_tickets (message, agent_notes) | **3 years**, with free text **redacted after 12 months** | Ticket closed (`created_at` if there is no close date) | Contract and after-sales service; consumer claims (2-year legal warranty of conformity, C. consommation L217-3) | **Redact** message and agent_notes with Presidio after 12 months (Ex 1b). **Delete** the ticket after 3 years |
| Marketing lists | raw.marketing_campaign_export, email platform audience | **Audience:** until consent is withdrawn, max **3 years** without activity. **Campaign export files:** **30 days**. **Suppression list:** **3 years** | Audience: last activity or last click. Export: campaign send date. Suppression: date of the objection | Consent (art. 6.1.a, CPCE L34-5); CNIL: 3 years for prospects. Suppression list: we must honour objections (art. 21.3) | Audience: **delete** from the list. Export files: **delete** the file. Suppression list: **delete** the hash |
| Analytics aggregates | marts / dbt models, analytics.v_ds_churn_features | **Anonymous aggregates** (groups ≥ 10, k ≥ 5 checked): **no fixed limit**, reviewed every year. **Pseudonymised features** (salted hash per customer): **13 months** | Computation date | Business reporting (legitimate interest, art. 6.1.f). Anonymous data is outside GDPR; pseudonymised data is not | Aggregates: **keep**. Features: **delete** old snapshots. Rebuilt from raw, so an erased customer disappears at the next `dbt build --full-refresh` |
| Logs & backups | DB backups, PostgreSQL / application logs, governance.erasure_log | **Backups:** **35 days** rolling. **Technical logs:** **6 months**. **Erasure / purge log:** **5 years** | Backup or log date. Erasure log: date of the request | Security and restore (art. 32). CNIL recommends 6 months to 1 year for logs. Erasure log: proof of compliance (art. 5.2), contains no personal data | Backups and logs: **delete** by rotation. A restored backup must have all erasures since its date replayed **before use** (DSAR register). Erasure log: **delete** after 5 years |

## 3. Legal hold
A legal hold suspends deletion of specific data, and only that data, for a precise reason:
- a dispute or litigation;
- a chargeback in progress;
- a tax or URSSAF audit;
- a police or court requisition;
- a CNIL investigation.

**Who decides:**
- the DPO, together with Legal, can place or lift a hold;
- Finance can request one for an audit;
- nobody else can, and a hold "just in case" is not allowed.

**How it is recorded:** one row in `governance.legal_hold`, containing:
- `hold_id` and the external case reference;
- the scope (tables + customer ids or date range);
- the reason;
- who decided and on which date;
- a **review date** (max 6 months, renewable);
- the lifted date.

**How it works:** the purge job reads `governance.legal_hold` and skips the data covered, and every skip is logged. When the hold is lifted, the normal period applies again. If the period is already over, the data is deleted at the next run.

**Erasure requests:** a person's erasure request is refused only for data under hold, and the reply tells the person so (art. 17.3.e).

## 4. Roles (RACI)
R = runs it · A = accountable / signs off · C = consulted · I = informed

| Activity | Data Owner (Head of Customer Data) | DPO | Legal / Finance | Data Steward | Data Custodian (data engineer) | IT Ops (backups) |
|---|---|---|---|---|---|---|
| Define retention periods | **A** | C | C | **R** | C | I |
| Approve the policy | I | **A/R** | C | I | I | I |
| Run the purge job (weekly) | I | I | — | I | **A/R** | C |
| Rotate backups and logs | I | I | — | — | C | **A/R** |
| Check the purge worked (monthly report) | I | **A** | — | **R** | C | C |
| Place / lift a legal hold | I | **A/R** | **R** | I | C (applies it) | I |
| Yearly review of the policy | **A** | **R** | C | **R** | C | C |

## 5. Evidence
What proves the policy is applied:
1. **Purge log** (`governance.purge_log`, same design as `governance.erasure_log` in Ex 4). Each run of the job writes one row per table with:
   - run id and date;
   - table;
   - action;
   - rule applied (e.g. "tickets > 3 y");
   - rows affected;
   - rows skipped because of a legal hold;
   - who ran it.

   No personal data in the log.
2. **Monthly check by the Steward.** A query per category counts rows older than their limit, and it must be 0, or equal to the rows under legal hold. The result is kept in the purge report.
3. **Legal hold register** (`governance.legal_hold`): every hold, its reason, who decided, review and lift dates.
4. **DSAR register + erasure log** (Ex 4): every erasure, with its date and proof.
5. **Backup rotation report** from IT Ops: oldest backup date ≤ 35 days.
6. **Yearly review**: signed by the DPO, with the version history of this document.

**The test of the policy:** an auditor picks any category and asks "show me that nothing older than the limit is left". The Steward answers with one query and the purge log.
