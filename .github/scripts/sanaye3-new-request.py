#!/usr/bin/env python3
"""Open a request as the QA customer, from outside the app. No tokens baked in.

    python3 sanaye3-new-request.py --dry   # check the login, send nothing
    python3 sanaye3-new-request.py         # send one real request (trade: plumbing)
"""
import datetime, json, sys, urllib.request, urllib.error

BASE = "https://fhtvvkfdbyezapimtfdk.supabase.co"
ANON = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImZodHZ2a2ZkYnllemFwaW10ZmRrIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTY2OTczNzEsImV4cCI6MjExMjI3MzM3MX0.xuYlEyKz5Hd2O78MzLN2_p1qGXkn8_NZHjeMWnCrdCM"
EMAIL = "qa-customer@sanaye3.test"
PASSWORD = "Sanaye3!2026"

TRADE = "\u0633\u0628\u0627\u0643"                                    # سباك
DESC = "\u062a\u0633\u0631\u064a\u0628 \u062a\u062d\u062a \u0627\u0644\u062d\u0648\u0636"   # تسريب تحت الحوض
ADDR = "\u0627\u0644\u0645\u062d\u0644\u0629"                          # المحلة


def call(method, path, body=None, token=None, prefer=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(BASE + path, data=data, method=method)
    req.add_header("apikey", ANON)
    req.add_header("Authorization", "Bearer " + (token or ANON))
    req.add_header("Content-Type", "application/json")
    if prefer:
        req.add_header("Prefer", prefer)
    try:
        with urllib.request.urlopen(req, timeout=25) as r:
            return r.status, json.loads(r.read().decode() or "{}")
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode()[:300]


def login():
    st, body = call("POST", "/auth/v1/token?grant_type=password",
                    {"email": EMAIL, "password": PASSWORD})
    if st != 200:
        print("login failed:", st, body)
        sys.exit(1)
    return body["access_token"], body["user"]["id"]


def main():
    token, uid = login()
    if "--dry" in sys.argv:
        st, body = call("GET", "/rest/v1/requests?select=id&order=created_at.desc&limit=3", token=token)
        print("login ok as", EMAIL, "| list HTTP", st, "| own rows:", body)
        return
    stamp = datetime.datetime.now().astimezone().isoformat(timespec="milliseconds")
    st, body = call("POST", "/rest/v1/requests",
                    [{"customer_id": uid, "trade": TRADE, "description": DESC, "address": ADDR}],
                    token=token, prefer="return=representation")
    if st not in (200, 201):
        print("insert FAILED", st, body)
        sys.exit(1)
    row = body[0] if isinstance(body, list) and body else body
    print("sent at     :", stamp)
    print("row id      :", row.get("id"))
    print("trade       :", TRADE)
    print("description :", DESC)


if __name__ == "__main__":
    main()
