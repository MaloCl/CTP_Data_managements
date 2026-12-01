"""CTP 4 - Exercise 3 STARTER: pseudonymisation is not anonymisation.
Part A: an UNSALTED hash of an email can be reversed by anyone who has a list of emails.
Part B: k-anonymity of a 'harmless' export (postal code + birth year + tier).
"""
import hashlib, hmac
import pandas as pd

c = pd.read_csv("../shopfast-kit/data/customers.csv", dtype=str).drop_duplicates()
c["email"] = c["email"].str.strip().str.lower()
c = c[c["email"].notna()]

# ---------- Part A ----------
c["email_sha256"] = c["email"].map(lambda e: hashlib.sha256(e.encode()).hexdigest())          # what a junior engineer ships
# TODO A1: create c["email_hmac"] with hmac.new(SECRET, email, hashlib.sha256) - SECRET is a key kept outside Git
try:
    SECRET = open("hmac_key.txt", encoding="utf-8").read().strip().encode()
except FileNotFoundError:
    raise SystemExit("Create hmac_key.txt (one long random string, not committed to Git) and re-run")
c["email_hmac"] = c["email"].map(lambda e: hmac.new(SECRET, e.encode(), hashlib.sha256).hexdigest())

leaked = pd.read_csv("../shopfast-kit/data/marketing_campaign_export.csv", dtype=str)  # attacker has a list of emails
lookup = {hashlib.sha256(e.strip().lower().encode()).hexdigest(): e for e in leaked["email"].dropna()}
reid_plain = c["email_sha256"].map(lookup).notna().sum()
print(f"Part A - re-identified with a list of {len(lookup)} emails: plain SHA-256 = {reid_plain}")
# TODO A2: try the same attack on email_hmac. How many people can the attacker re-identify now? Why?

reid_hmac = c["email_hmac"].map(lookup).notna().sum()
print(f"Part A - same attack on HMAC = {reid_hmac}  (he would need SECRET)")
# ---------- Part B ----------
import re
c["birth_year"] = c["birth_date"].map(lambda v: int(re.search(r"(\d{4})", str(v)).group(1)) if re.search(r"(\d{4})", str(v)) else None)
qi = ["postal_code", "birth_year", "loyalty_tier"]          # quasi-identifiers of a 'harmless' export
k = c.groupby(qi)["customer_id"].transform("count")       # k = size of the group each row belongs to
print(f"Part B - {int((k == 1).sum())} of {len(c)} rows are unique (k=1) on {qi}")
# TODO B1: generalise - postal code -> 2-digit department, birth year -> decade. Recompute k. Enough?

c["department"] = c["postal_code"].str.strip().str[:2]
c["birth_decade"] = c["birth_year"] // 10 * 10
qi1 = ["department", "birth_decade", "loyalty_tier"]
k1 = c.groupby(qi1, dropna=False)["customer_id"].transform("count")
print(f"B1 - {int((k1 == 1).sum())} rows unique (k=1), {int((k1 < 5).sum())} rows with k<5 on {qi1}")

# TODO B2: generalise more (country instead of department) until k >= 5 for most rows

c["loyalty_tier"] = c["loyalty_tier"].str.strip().str.lower().replace({"platinium": "platinum"})
c["country_code"] = c["country"].str.strip().str.upper().map({
    "FR": "FR", "FRANCE": "FR", "FRA": "FR", "DE": "DE", "GERMANY": "DE", "ALLEMAGNE": "DE", "DEU": "DE",
    "ES": "ES", "SPAIN": "ES", "ESPAGNE": "ES", "BE": "BE", "BELGIUM": "BE", "BELGIQUE": "BE", "BEL": "BE"})
qi2 = ["country_code", "birth_decade", "loyalty_tier"]
k2 = c.groupby(qi2, dropna=False)["customer_id"].transform("count")
print(f"B2 - {int((k2 == 1).sum())} rows unique (k=1), {int((k2 < 5).sum())} rows with k<5 on {qi2}")

# TODO B3: suppress (remove) the remaining rows with k < 5. How many rows did you lose? Is the export still useful?

export = c[k2 >= 5][qi2]
print(f"B3 - lost {len(c) - len(export)} of {len(c)} rows ({(len(c) - len(export)) / len(c):.1%}), {len(export)} rows left")
export.to_csv("export_k_anonymous.csv", index=False)