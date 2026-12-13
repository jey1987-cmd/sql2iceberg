"""Deterministic synthetic finance data. Only random.Random(seed) is used; no network, no clock."""
from __future__ import annotations

import datetime as dt
import itertools
import json
import random
from decimal import ROUND_HALF_UP, Decimal

import corpus_lib as L

D = Decimal
CENT = D("0.01")

SIZES = {
    "ci": {"customers": 150, "dup_customers": 15, "accounts": 220, "merchants": 60, "txns": 3000,
           "snap_accounts": 40, "corrections": 70},
    "full": {"customers": 8000, "dup_customers": 800, "accounts": 12000, "merchants": 3000, "txns": 85000,
             "snap_accounts": 1400, "corrections": 2000},
}

WINDOW_START, WINDOW_END = dt.date(2025, 5, 1), dt.date(2025, 6, 30)
CCY = ["USD", "EUR", "GBP", "JPY", "CAD", "AUD", "CHF"]
CCY_W = [50, 20, 10, 8, 6, 4, 2]
BASE_RATE = {"EUR": D("1.08"), "GBP": D("1.27"), "JPY": D("0.0067"), "CAD": D("0.74"), "AUD": D("0.66"), "CHF": D("1.12")}
FIRST = ["Alma", "Boris", "Chiara", "Dev", "Esme", "Fynn", "Greta", "Hamid", "Ilse", "Jorge", "Kaito", "Lucía",
         "Maëlle", "Nils", "Odile", "Pavel", "Rosa", "Sven", "Tomás", "Ursula", "Yara", "Zoë"]
LAST = ["Almeida", "Bergström", "Castillo", "D'Angelo", "Eriksen", "Fofana", "Grünewald", "Haas", "Ivanović", "Jäger",
        "Kim", "Łukasik", "Moreau", "Nakamura", "Ortiz", "Petrova", "Quispe", "Rinaldi"]
MERCH = ["Café Lumière", "Ñandú Market", "Blue Harbor Books", "Zürich Tools", "Nordlys Outdoor", "Sakura Ramen",
         "Corner Pharmacy", "Pixel Garage", "Olive & Oak", "Maple Fuel", "Rapid Rail Pass", "Tulip Florist"]
MCATS = ["grocery", "dining", "fuel", "travel", "health", "retail", "software", "utilities"]
CHANNELS = ["card", "online", "atm", "branch", "wire"]
TYPES = ["purchase", "refund", "fee", "transfer_in", "transfer_out", "interest", "reversal"]
TYPE_W = [56, 5, 8, 8, 8, 7, 4]
FEE_RATES = [D("0.00125"), D("0.00250"), D("0.00000"), D("0.00375"), D("0.01500")]


def _zipf(rng, n, s=1.1):
    cum = list(itertools.accumulate(1.0 / (i ** s) for i in range(1, n + 1)))
    return lambda: rng.choices(range(n), cum_weights=cum, k=1)[0]


def _money(x) -> Decimal:
    q = D(x).quantize(CENT, rounding=ROUND_HALF_UP)
    return D("0.00") if q == 0 else q


def _messy(rng, s: str) -> str:
    r = rng.random()
    if r < 0.08:
        return "  " + s + " "
    if r < 0.15:
        return s.upper() if s.isascii() else s.lower()
    if r < 0.2:
        return s.lower()
    return s


def _effective(rows: list[dict]) -> dict[int, dict]:
    """Latest row per txn_id, kept when posted and not soft-deleted (same rule the queries use)."""
    latest: dict[int, dict] = {}
    for r in rows:
        k = r["txn_id"]
        if k not in latest or (r["loaded_at"], r["txn_row_id"]) > (latest[k]["loaded_at"], latest[k]["txn_row_id"]):
            latest[k] = r
    return {k: r for k, r in latest.items() if r["status"] == "posted" and not r["is_deleted"]}


def generate(size: str, seed: int) -> dict[str, list[tuple]]:
    cfg = SIZES[size]
    rng = random.Random(seed)
    schema = L.load_schema("finance")["tables"]
    T: dict[str, list[tuple]] = {}

    def pack(name, rows):
        cols = list(schema[name]["columns"])
        return [tuple(r[c] for c in cols) for r in rows]

    # ---- dim_date
    rows, d = [], dt.date(2023, 1, 1)
    while d <= dt.date(2025, 12, 31):
        nxt = d + dt.timedelta(days=1)
        rows.append((int(d.strftime("%Y%m%d")), d, d.year, (d.month - 1) // 3 + 1, d.month, d.strftime("%B"), d.day,
                     d.isoweekday(), d.isoweekday() >= 6, nxt.month != d.month))
        d = nxt
    T["dim_date"] = rows

    # ---- customers (+ late-arriving rows, soft deletes)
    base_load = dt.datetime(2025, 7, 1)
    custs = []
    for cid in range(1, cfg["customers"] + 1):
        fn, ln = rng.choice(FIRST), rng.choice(LAST)
        r = rng.random()
        phone = None if r < 0.15 else ("" if r < 0.22 else f"+44-7700-{rng.randint(0, 999999):06d}")
        email = f"{fn}.{ln}{cid}@example.test".lower().replace(" ", "").replace("'", "")
        custs.append({
            "customer_row_id": cid, "customer_id": cid, "first_name": _messy(rng, fn), "last_name": ln, "email": _messy(rng, email),
            "phone": phone, "country_code": rng.choice(["US", "GB", "DE", "FR", "JP", "CA", "AU", "CH"]),
            "segment": rng.choice(["mass", "premium", "business"]) if rng.random() < 0.8 else None,
            "kyc_level": rng.choice([1, 2, 2, 3]), "risk_rating": rng.choice(["low", "low", "medium", "high"]),
            "birth_date": dt.date(1945, 1, 1) + dt.timedelta(days=rng.randint(0, 20000)),
            "signup_ts": dt.datetime(2021, 1, 1) + dt.timedelta(seconds=rng.randint(0, 900 * 86400)),
            "loaded_at": base_load - dt.timedelta(days=rng.randint(60, 400)), "is_deleted": False})
    for c in rng.sample(custs, max(1, len(custs) // 30)):
        c["is_deleted"] = True
    for k in range(cfg["dup_customers"]):
        orig = custs[rng.randrange(cfg["customers"])]
        new = dict(orig)
        new["customer_row_id"] = cfg["customers"] + 1 + k
        new["risk_rating"] = rng.choice(["low", "medium", "high"])
        new["email"] = orig["email"].strip() if rng.random() < 0.5 else orig["email"]
        new["loaded_at"] = base_load + dt.timedelta(days=rng.randint(0, 20))
        new["is_deleted"] = rng.random() < 0.1
        custs.append(new)
    T["customers"] = pack("customers", custs)

    # ---- accounts + status history
    n_acc = cfg["accounts"]
    accounts, history = [], []
    for aid in range(1, n_acc + 1):
        cur = rng.choices(CCY, weights=CCY_W, k=1)[0]
        opened = dt.date(2022, 1, 1) + dt.timedelta(days=rng.randint(0, 700))
        scale = 100 if cur == "JPY" else 1
        r = rng.random()
        iban = None if r < 0.2 else ("" if r < 0.3 else f"XX{rng.randint(10, 99)}FAKE{aid:08d}")
        r = rng.random()
        nick = None if r < 0.4 else ("" if r < 0.5 else rng.choice(["rainy day", "Holiday ", "bills", "  joint"]))
        accounts.append({
            "account_id": aid, "customer_id": rng.randint(1, cfg["customers"]),
            "account_type": rng.choice(["checking", "checking", "savings", "credit", "brokerage"]), "currency": cur,
            "opened_on": opened, "closed_on": None, "opening_balance": _money(D(rng.randint(0, 5000000)) / 100 * scale),
            "interest_rate": D(rng.choice(["0.0000", "0.0125", "0.0250", "0.0375", "0.0450"])), "iban": iban,
            "nickname": nick, "is_joint": rng.random() < 0.2, "branch_code": f"BR{rng.randint(1, 30):03d}"})
        r = rng.random()
        if r < 0.65:
            history.append((aid, "active", opened, dt.date(9999, 12, 31), True))
        else:
            d1 = dt.date(2024, 1, 1) + dt.timedelta(days=rng.randint(0, 480))
            history.append((aid, "active", opened, d1 - dt.timedelta(days=1), False))
            if r < 0.9:
                d2 = d1 + dt.timedelta(days=rng.randint(20, 90))
                history.append((aid, "frozen", d1, d2 - dt.timedelta(days=1), False))
                history.append((aid, "active", d2, dt.date(9999, 12, 31), True))
            else:
                history.append((aid, "closed", d1, dt.date(9999, 12, 31), True))
                accounts[-1]["closed_on"] = d1
    T["accounts"] = pack("accounts", accounts)
    T["account_status_history"] = history

    # ---- merchants
    merchants = []
    for mid in range(1, cfg["merchants"] + 1):
        r = rng.random()
        merchants.append({
            "merchant_id": mid, "name": _messy(rng, f"{rng.choice(MERCH)} {mid}"), "category": rng.choice(MCATS),
            "country_code": rng.choice(["US", "GB", "DE", "FR", "JP", "CA"]),
            "risk_tier": None if r < 0.15 else ("" if r < 0.25 else rng.choice(["A", "B", "C"])),
            "onboarded_on": dt.date(2020, 1, 1) + dt.timedelta(days=rng.randint(0, 1500)), "is_active": rng.random() > 0.08})
    T["merchants"] = pack("merchants", merchants)

    # ---- fx rates: weekdays 2023-12-25 .. 2025-07-01, a few weekdays missing per currency
    fx = []
    days = [dt.date(2023, 12, 25) + dt.timedelta(days=i) for i in range(556)]
    weekdays = [x for x in days if x.isoweekday() <= 5 and x <= dt.date(2025, 7, 1)]
    rates: dict[str, dict[dt.date, Decimal]] = {}
    for ccy, base in BASE_RATE.items():
        missing = set(rng.sample(weekdays, 10))
        val = float(base)
        rates[ccy] = {}
        for x in weekdays:
            val *= 1 + rng.gauss(0, 0.002)
            if x in missing:
                continue
            q = D(repr(val)).quantize(D("0.0001") if ccy == "JPY" else D("0.000001"), rounding=ROUND_HALF_UP)
            q = q.quantize(D("0.000001"))
            rates[ccy][x] = q
            fx.append((x, ccy, "USD", q, rng.choice(["ref_feed", "ref_feed", "manual"])))
    T["fx_rates"] = fx

    # ---- transactions
    pick_acc, pick_m = _zipf(rng, n_acc), _zipf(rng, cfg["merchants"])
    start, span = dt.datetime(2024, 1, 1), 546 * 86400
    specials = [dt.datetime(2024, 2, 29, 23, 59, 59), dt.datetime(2024, 1, 31, 12, 0, 0), dt.datetime(2024, 12, 31, 0, 0, 0),
                dt.datetime(2025, 1, 1, 0, 0, 0), dt.datetime(2025, 6, 30, 23, 59, 59), dt.datetime(2024, 3, 31, 23, 0, 0)]
    purchases_by_acc: dict[int, list[dict]] = {}
    txns: list[dict] = []
    for tid in range(1, cfg["txns"] + 1):
        ts = specials[tid - 1] if tid <= len(specials) else start + dt.timedelta(seconds=int(rng.random() ** 1.2 * span))
        a = accounts[pick_acc()]
        cur, jpy = a["currency"], a["currency"] == "JPY"
        typ = rng.choices(TYPES, weights=TYPE_W, k=1)[0]
        orig = None
        if typ == "reversal":
            prev = purchases_by_acc.get(a["account_id"])
            if prev:
                orig = rng.choice(prev)
            else:
                typ = "purchase"
        merchant = None
        fee_rate = fee_amount = None
        if typ == "reversal":
            amount, merchant = -orig["amount"], orig["merchant_id"]
        else:
            mag = D(rng.random() ** 3 * 400 + 1)
            if jpy:
                mag = D(max(1, round(float(mag) * 100 / 50)) * 50)
            if typ == "purchase":
                amount, merchant = -_money(mag), pick_m() + 1
                fee_rate = rng.choice(FEE_RATES)
                fee_amount = _money(abs(amount) * fee_rate)
            elif typ == "refund":
                amount, merchant = _money(mag), pick_m() + 1
            elif typ == "fee":
                amount = D("0.00") if rng.random() < 0.2 else -_money(mag / 12)
            elif typ == "transfer_in":
                amount = _money(mag * 6)
            elif typ == "transfer_out":
                amount = -_money(mag * 6)
            else:
                amount = _money(mag / 40)
        if typ in ("reversal",):
            status = "posted"
        else:
            status = rng.choices(["posted", "pending", "declined"], weights=[86, 8, 6], k=1)[0]
        pdate = ts.date() + dt.timedelta(days=rng.choice([0, 0, 0, 1, 2]))
        created = ts + dt.timedelta(seconds=rng.randint(1, 3600))
        r = rng.random()
        meta = None
        if r < 0.7:
            m: dict = {}
            if rng.random() < 0.8:
                m["device"] = {"os": rng.choice(["ios", "android", "web"]), "ver": str(rng.randint(10, 18))}
                if rng.random() < 0.3:
                    del m["device"]["ver"]
            if rng.random() < 0.6:
                m["batch_ref"] = f"B{rng.randint(1, 400):04d}"
            if rng.random() < 0.3:
                m["tags"] = [rng.choice(["promo", "recurring", "travel", "gift"]) for _ in range(rng.randint(0, 3))]
            meta = json.dumps(m, ensure_ascii=False, separators=(",", ":"))
        r = rng.random()
        ref = None if r < 0.2 else ("" if r < 0.3 else f"REF{rng.randint(0, 999999):06d}")
        row = {
            "txn_row_id": tid, "txn_id": tid, "account_id": a["account_id"], "merchant_id": merchant, "txn_ts": ts,
            "posting_date": pdate, "settlement_date": (pdate + dt.timedelta(days=rng.randint(0, 2))) if status == "posted" else None,
            "txn_type": typ, "status": status, "channel": rng.choice(CHANNELS), "currency": cur, "amount": amount,
            "fee_rate": fee_rate, "fee_amount": fee_amount, "description": _messy(rng, rng.choice(["Groceries", "Coffee run", "Monthly plan", "Transfer", "Fuel stop", "Café Noël"])),
            "reference_code": ref, "memo": "customer asked to retry" if rng.random() < 0.04 else None,
            "auth_code": f"{rng.randint(0, 999999):06d}" if typ in ("purchase", "refund") else None,
            "card_last4": f"{rng.randint(0, 9999):04d}" if rng.random() < 0.6 else None,
            "mcc": f"{rng.choice([5411, 5812, 5541, 4511, 8011, 5999, 5734, 4900])}" if merchant else None,
            "is_international": rng.random() < 0.1, "risk_score": round(rng.random(), 4), "is_flagged": rng.random() < 0.03,
            "batch_id": rng.randint(1, 400), "source_system": rng.choice(["core", "cards", "wire_hub"]), "created_at": created,
            "loaded_at": created + dt.timedelta(hours=rng.randint(1, 20)), "is_deleted": rng.random() < 0.015,
            "metadata_json": meta, "tags_json": json.dumps(["x", "y"][: rng.randint(0, 2)]) if rng.random() < 0.15 else None,
            "counterparty_account_id": rng.randint(1, n_acc) if typ.startswith("transfer") else None,
            "original_txn_id": orig["txn_id"] if orig else None,
            "geo_lat": round(rng.uniform(-60, 60), 4) if rng.random() < 0.2 else None,
            "geo_lon": round(rng.uniform(-120, 120), 4) if rng.random() < 0.2 else None,
            "device_id": f"dev-{rng.randint(1, 9999):04d}" if rng.random() < 0.3 else None,
            "ip_country": rng.choice(["US", "GB", "DE", "FR", "JP"]) if rng.random() < 0.3 else None,
            "exchange_rate_used": (D(str(round(rng.uniform(0.5, 1.5), 6))).quantize(D("0.000001")) if rng.random() < 0.08 else None)}
        txns.append(row)
        if typ == "purchase":
            purchases_by_acc.setdefault(a["account_id"], []).append(row)

    # late-arriving rows: retransmit, status upgrade, amount correction, soft delete
    late = []
    for row in rng.sample(txns, len(txns) // 11):
        kind = rng.choice(["retransmit", "upgrade", "amount", "delete"])
        new = dict(row)
        new["loaded_at"] = row["loaded_at"] + dt.timedelta(days=rng.randint(1, 5), minutes=rng.randint(0, 600))
        if kind == "upgrade":
            row["status"] = "pending"
            new["status"] = "posted"
            if new["settlement_date"] is None:
                new["settlement_date"] = new["posting_date"] + dt.timedelta(days=1)
        elif kind == "amount" and row["txn_type"] in ("purchase", "refund", "fee", "transfer_in", "transfer_out"):
            new["amount"] = _money(row["amount"] + (D("1.00") if row["amount"] >= 0 else D("-1.00")) * D(rng.randint(1, 900)) / 100)
        elif kind == "delete":
            new["is_deleted"] = True
        late.append(new)
    for i, new in enumerate(late, start=1):
        new["txn_row_id"] = cfg["txns"] + i
    txns += late
    T["transactions"] = pack("transactions", txns)

    # ---- balances: daily snapshots for the first snap_accounts accounts over the window
    eff = _effective(txns)
    by_acc: dict[int, list[dict]] = {}
    for r in eff.values():
        by_acc.setdefault(r["account_id"], []).append(r)
    snap = []
    window = [WINDOW_START + dt.timedelta(days=i) for i in range((WINDOW_END - WINDOW_START).days + 1)]
    truth: dict[tuple[int, dt.date], Decimal] = {}
    for a in accounts[: cfg["snap_accounts"]]:
        items = by_acc.get(a["account_id"], [])
        for day in window:
            truth[(a["account_id"], day)] = a["opening_balance"] + sum((r["amount"] for r in items if r["posting_date"] <= day), D("0.00"))
    keys = sorted(truth)
    picks = rng.sample(keys, 6 + 5 + 8)
    corrected, wrong, missing = picks[:6], picks[6:11], set(picks[11:])
    rid = 0
    for key in keys:
        if key in missing:
            continue
        acct, day = key
        eod_at = dt.datetime.combine(day, dt.time(23, 0)) + dt.timedelta(hours=3)
        val = truth[key]
        if key in corrected:
            rid += 1
            snap.append((rid, acct, day, val + D("12.34"), eod_at, "eod"))
            rid += 1
            snap.append((rid, acct, day, val, eod_at + dt.timedelta(days=3), "correction"))
            continue
        if key in wrong:
            val = val - D("250.00") if rng.random() < 0.5 else val + D("0.01")
        rid += 1
        snap.append((rid, acct, day, val, eod_at, "eod"))
        if rng.random() < 0.01:                                  # exact retransmit
            rid += 1
            snap.append((rid, acct, day, val, eod_at + dt.timedelta(hours=2), "eod"))
    T["balances"] = snap

    # ---- corrections for the MERGE case: one row per txn_id
    n_corr = cfg["corrections"]
    ids = rng.sample(range(1, cfg["txns"] + 1), n_corr)
    n_new = n_corr // 7
    corr = []
    for k, tid in enumerate(ids):
        if k < n_corr // 5:
            corr.append((tid, "void", None, None, None, dt.datetime(2025, 7, 2, 9, 0, 0) + dt.timedelta(minutes=k)))
        elif k < n_corr - n_new:
            corr.append((tid, "adjust", None, None, _money(D(rng.randint(-50000, 50000)) / 100), dt.datetime(2025, 7, 2, 10, 0, 0) + dt.timedelta(minutes=k)))
        else:
            corr.append((cfg["txns"] * 2 + k, "new", rng.randint(1, n_acc), WINDOW_END - dt.timedelta(days=rng.randint(0, 30)),
                         _money(D(rng.randint(-20000, 20000)) / 100), dt.datetime(2025, 7, 2, 11, 0, 0) + dt.timedelta(minutes=k)))
    # fill account_id / posting_date for voids and adjusts from the base row so inserts (adjust of unseen rows) are complete
    base = {r["txn_id"]: r for r in txns}
    fixed = []
    for tid, action, acct, pdate, amt, recv in corr:
        if action != "new":
            b = base[tid]
            acct, pdate = b["account_id"], b["posting_date"]
        fixed.append((tid, action, acct, pdate, amt, recv))
    T["txn_corrections"] = fixed
    return T
