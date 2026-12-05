# Reply to the payments team: shipping amounts in cents safely

Hi Paul, your PR (`payments_contract_v2_PROPOSED.yaml`) was blocked by CI. It removes `amount`, which breaks fct_orders and the Finance reports. It is also labelled 1.1.0 when it is really a 2.0.0 change, and its quality rules still query `amount`.

1. **v1.1.0, ship by 9 Dec 2026:** add `amount_cents` (integer, **optional**) next to `amount`, filled in every batch. `datacontract breaking` returns exit code 0 on this change. A rule checks `amount_cents = amount × 100`.
2. **Migration, 9 Dec 2026 – 31 Jan 2027:** the data team (fct_orders) and Finance switch to `amount_cents`. From 9 Dec, `amount` is marked DEPRECATED in the contract.
3. **Deprecation notice:** we announce the end date now. Each consumer confirms the switch in the PR by 31 Jan 2027.
4. **v2.0.0, released 1 Mar 2027:** remove `amount`, make `amount_cents` required, and move the 2,000 EUR max and 50–500 EUR average rules onto `amount_cents` (×100). The PR needs approval from the payments-team and the finance-data.
5. **Until then,** any batch with cents in `amount` fails the contract test and is not loaded.
