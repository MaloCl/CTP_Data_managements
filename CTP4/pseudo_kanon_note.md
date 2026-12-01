# Ex 3 - when is an export anonymous enough to leave ShopFast?

1. Every combination of quasi-identifiers (here country + birth decade + loyalty tier) must be shared by at least 10. Check it by recomputing k on the final file and remove the groups below the threshold .
2. No direct identifier or token stays in the file: not the email, not an unsalted hash, not even an HMAC, because an HMAC is only pseudonymisation: it is still personal data and whoever has the key can link the rows.
3. k-anonymity is a minimum, not a proof: what else the receiver could join with the file (other datasets, rare values such as a single platinum customer in a small country), and when in doubt publish aggregates instead of rows.
