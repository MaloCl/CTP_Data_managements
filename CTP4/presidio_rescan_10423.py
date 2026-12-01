"""CTP 4 - Ex 4 - proof step: re-scan the support tickets with Presidio AFTER erase_10423.sql.

Reads the tickets still in the database (and optionally any CSV export), runs the same Presidio
analyzer as Ex 1b, and reports every PERSON / EMAIL / PHONE finding that matches the erased person.
Her identifiers are passed on the command line, never written to disk or to the output.

Run:  python presidio_rescan_10423.py --name "Camille Rousseau" \
          --email camille.rousseau@orange.fr --phone "+33 6 12 48 93 27" --address "14 rue Paul Bert" \
          [--csv support_tickets_redacted.csv --csv ../shopfast-kit/data/support_tickets.csv]
Exit code 0 = nothing found (paste the output in runbook section 4), 1 = something left.
"""
import argparse, os, re, sys
import pandas as pd
import psycopg2
from presidio_analyzer import AnalyzerEngine
from presidio_analyzer.nlp_engine import NlpEngineProvider
from presidio_analyzer.predefined_recognizers import PhoneRecognizer

ap = argparse.ArgumentParser()
ap.add_argument("--name", required=True)
ap.add_argument("--email", action="append", default=[])
ap.add_argument("--phone", action="append", default=[])
ap.add_argument("--address", action="append", default=[], help="street address, e.g. '14 rue Paul Bert'")
ap.add_argument("--csv", action="append", default=[], help="extra CSV files with message/agent_notes columns")
args = ap.parse_args()

nlp = NlpEngineProvider(nlp_configuration={"nlp_engine_name": "spacy",
                                           "models": [{"lang_code": "en", "model_name": "en_core_web_sm"}]}).create_engine()
analyzer = AnalyzerEngine(nlp_engine=nlp, supported_languages=["en"])
analyzer.registry.add_recognizer(PhoneRecognizer(supported_regions=["FR", "BE", "ES", "DE"]))
ENTITIES = ["PERSON", "EMAIL_ADDRESS", "PHONE_NUMBER"]

norm = lambda s: re.sub(r"\s+", " ", s.strip().lower())
digits9 = lambda s: re.sub(r"\D", "", s)[-9:]
name_n, last_n = norm(args.name), norm(args.name).split()[-1]
emails = {norm(e) for e in args.email}
phones = {digits9(p) for p in args.phone if len(digits9(p)) == 9}
addresses = {norm(a) for a in args.address}


def is_her(entity, value):
    v = norm(value)
    if entity == "EMAIL_ADDRESS":
        return v in emails
    if entity == "PHONE_NUMBER":
        return digits9(v) in phones
    if entity == "PERSON":                      # full name, or her (rarer) last name alone
        return v == name_n or last_n in v.split()
    return False


sources = []
con = psycopg2.connect(host="localhost", port=int(os.environ.get("SHOPFAST_PG_PORT", "5432")),
                       dbname="shopfast", user="shopfast_admin",
                       password=os.environ.get("SHOPFAST_ADMIN_PASSWORD", ""))
sources.append(("raw.support_tickets (DB)",
                pd.read_sql("select ticket_id, message, agent_notes from raw.support_tickets", con).fillna("")))
con.close()
for path in args.csv:
    sources.append((path, pd.read_csv(path, dtype=str).fillna("")))

left = 0
for label, df in sources:
    scanned = hits = 0
    for _, row in df.iterrows():
        for col in ("message", "agent_notes"):
            text = row.get(col, "")
            if not text:
                continue
            scanned += 1
            findings = analyzer.analyze(text=text, language="en", entities=ENTITIES, score_threshold=0.4)
            # Belt and braces: exact search too, in case the model misses her name
            # (a first name + street address is enough to identify her, e.g. "deliver to 14 rue Paul Bert ... Camille")
            t_n = norm(text)
            exact = (name_n in t_n or any(e in t_n for e in emails) or any(a in t_n for a in addresses)
                     or any(p in re.sub(r"\D", "", text) for p in phones))
            if exact or any(is_her(r.entity_type, text[r.start:r.end]) for r in findings):
                hits += 1
                print(f"  LEFT  {label}  ticket {row.get('ticket_id', '?')}  column {col}")
    left += hits
    print(f"{label}: {scanned} texts scanned, {hits} possible mention(s) - review")

print("\nPRESIDIO RE-SCAN:", "CLEAN - nothing identifies the person" if left == 0 else f"{left} text(s) to fix")
sys.exit(0 if left == 0 else 1)
