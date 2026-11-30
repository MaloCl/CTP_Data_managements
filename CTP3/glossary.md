{% docs gross_revenue %}
**Gross revenue (EUR)** 

Total amount paid by the customer for an order, VAT included, shipping included, before refunds.  
Owner: Head of Sales · Steward: Karim Benali · Status: approved (2026-11-10)
{% enddocs %}

{% docs net_revenue %}
**Net revenue (EUR)** 

What ShopFast really earns on an order: gross revenue minus refunds, excluding VAT, shipping fees included.  
Formula: `(gross revenue − refunds) ÷ 1.20`, rounded to 2 decimals.  
Example: customer pays €120, no refund → €100. Customer pays €120 and gets €30 refunded → (120 − 30) ÷ 1.20 = €75.  
If a team needs the amount including VAT (e.g. sales commissions), use the separate term *net sales incl. VAT*.
Owner: Head of Finance (Paul Girard) · Steward: Karim Benali · Status: approved (2026-11-25)
{% enddocs %}

{% docs net_sales_incl_vat %}
**Net sales incl. VAT (EUR)** — what the customer paid minus refunds, VAT included. Basis of the sales commissions. Not to be mixed with *net revenue*.
Formula: `gross revenue − refunds`.   
Example: customer pays €120 and gets €30 refunded → €90.
Owner: Head of Sales (Sara Martin) · Steward: Karim Benali · Status: approved (2026-11-25)
{% enddocs %}

{% docs active_customer %}
**Active customer** — a customer with at least one non-cancelled order in the last 12 months. This is the only company-wide definition (board report, annual accounts, dashboards).
Formula: `max(order_date of non-cancelled orders) >= today − 12 months`.
Example (reference date 25 Nov 2026): last non-cancelled order on 15 Mar 2026 → active; last one on 10 Sep 2025 → not active.
For the 6-month view used by Sales and marketing campaigns, see recently active customer.  
Owner: Head of Finance (Paul Girard) · Steward: Karim Benali · Status: approved (2026-11-25)
{% enddocs %}

{% docs recently_active_customer %}
**Recently active customer (6 months)**

A customer with at least one non-cancelled order in the last 6 months. Used for marketing campaigns and seasonal collections. It is a subset of active customer, never called "active" on its own.  
Formula: `max(order_date of non-cancelled orders) >= today − 6 months`.
Example (reference date 25 Nov 2026): last non-cancelled order on 1 Jul 2026 → recently active (and active); on 15 Mar 2026 → active but not recently active.
Owner: Head of Sales (Sara Martin) · Steward: Karim Benali · Status: approved (2026-11-25)
{% enddocs %}

{% docs churned_customer %}
**Churned customer** 
A customer who has bought at least once but is no longer an active customer, i.e. has had no non-cancelled order for more than 12 months. A person who never bought is a prospect, not a churned customer.  
Formula: `count(non-cancelled orders) >= 1 AND max(order_date of non-cancelled orders) < today − 12 months`.  
Example (reference date 25 Nov 2026): last non-cancelled order on 10 Sep 2025 → churned.  
Owner: Head of Sales (Sara Martin) · Steward: Karim Benali · Status: draft  
{% enddocs %}

{% docs customer %}
**Customer** 

A person who holds a ShopFast customer account, whether or not they have ordered yet. One row of dim_customers = one customer account (customer_id). Known limit: one person can have several accounts, so the number of accounts can exceed the number of real people.  
Formula: `count(distinct customer_id)` after removal of exact duplicate rows.  
Example: account 1001 created in March 2025 with no order yet is a customer (but not an active one).  
Owner: Head of Sales (Sara Martin) · Steward: Karim Benali · Status: approved (2026-11-25)  
{% enddocs %}

{% docs order %}
**Order** 
A purchase request placed once by a customer through a sales channel, made of one or more product lines, with a unique order_id. A cancelled order stays an order but is not counted as a purchase for active/churned customer and net revenue.  
Formula: one row of stg_orders / fct_orders (duplicate order_ids removed).  
Example: order 5001 with 2 product lines, total €120 paid on 12 Nov 2026.  
Owner: Head of Sales (Sara Martin) · Steward: Karim Benali · Status: approved (2026-11-25)  
{% enddocs %}
