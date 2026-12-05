# ShopFast — Data Quality Policy (1 page)

**Version** 1.0 (draft) · **Owner** Chief Data Officer (CDO) · **Approved by the Data Council on** ______ · **Review** every 12 months, or after any SEV-1 incident

## 1. Purpose
In November 2026 the payment feed switched from euros to cents without warning, and revenue in the Finance report and three dashboards was 100× too high before a user noticed. This policy makes sure the data ShopFast uses for decisions is owned, tested before use and protected against unannounced changes.

## 2. Scope
**In scope (year 1):** gold data — the tables behind the Finance monthly report, the Sales dashboard and executive KPIs (payments, orders, customers, products, `fct_orders`) and the source feeds that load them.
**Not in scope (year 1):** bronze/silver staging tables, ad-hoc analyst sandboxes. They follow it on a best-effort basis; silver is planned for year 2.

## 3. Principles (WHAT, not HOW)
1. Every gold dataset has a named **owner** and **steward**, recorded in the catalog.
2. The **producer** defines what good data means and publishes it as a data contract that every consumer can read.
3. Data is **tested before it is used**; data that fails is quarantined, never published.
4. A change that can break a consumer is **agreed, versioned and announced** before it ships.
5. Quality is **measured and reported**, and problems are fixed at the source, not patched downstream.

## 4. Standards (measurable rules that apply everywhere)
| Dimension | Standard | Threshold |
|---|---|---|
| Completeness | Mandatory fields are filled | ≥ 99% per batch; 100% for keys, amounts and dates |
| Uniqueness | Primary keys are unique | 100% |
| Validity | Values follow the contract: allowed lists, ranges, ISO 8601 dates, ISO 4217 currency, amounts in EUR with 2 decimals | 100% of contract rules pass, else the batch is quarantined |
| Timeliness | Gold data refreshed daily before 07:00 Europe/Paris (sources delivered by 06:00) | ≥ 95% of days on time per month |

## 5. Roles (RACI)
| Activity | Owner | Steward | Custodian | Data Council |
|---|---|---|---|---|
| Define quality rules and the data contract | A | R | C | I |
| Run automated tests (GX, contract) and quarantine failing data | I | C | A/R | – |
| Fix wrong or missing values at the source (duplicates, nulls, impossible amounts/dates) | A/R | C | I | – |
| Fix format and cross-table issues (date formats, regex, orphan keys) | I | A | R | – |
| Approve a breaking change (major version) | R | C | I | A |

*Owner = business owner of the data · Steward = day-to-day quality and links between datasets · Custodian = data platform team running the pipelines. Same split as the "who should fix" column of the CTP 2 scorecards.*

## 6. Incident handling
Severity levels are those of the CTP 2 quality scorecards.
| Severity | Example (CTP 2 scorecards) | Alerted | Response / fix |
|---|---|---|---|
| Critical | Duplicate `order_id`/`customer_id`, amounts out of range (cents incident) | Owner, steward, CDO, affected consumers | Acknowledge in 1 h · fix or roll back in 1 business day · post-mortem in 5 days |
| High | Missing `order_date`, orders with unknown `customer_id`, dates in the future | Owner, steward | Acknowledge in 4 h · fix in 3 business days |
| Medium | Invalid `status`, email or date format | Steward, custodian | Fix in the next sprint |
| Low | Missing optional field (e.g. email), rare impossible birth date | Steward | Backlog, reviewed monthly |

## 7. Procedures (HOW — links)
Data contracts: `contracts/payments.yaml` · CI gate: `.github/workflows/data-contracts.yml` + `CODEOWNERS` · GX suites: `gx/expectations/smart_payments.json`, `orders_suite.json` (run by `orders_checkpoint`) · Cleaning recipe: `openrefine_customers_recipe.json` · Scorecards: `quality_scorecard_EX1/EX3.csv` · Owners, glossary, lineage: data catalog.

## 8. Exceptions and review
A data owner can ask for an exception in writing; only the **Data Council** can grant it, for **90 days at most**, with a fix plan and an end date, logged in the exceptions register. The CDO reviews this policy every 12 months or after any SEV-1.
