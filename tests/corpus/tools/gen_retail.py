"""Deterministic synthetic retail data. Only random.Random(seed) is used; no network, no clock."""
from __future__ import annotations

import datetime as dt
import itertools
import json
import random
from decimal import ROUND_HALF_UP, Decimal

D = Decimal
CENT = D("0.01")

SIZES = {  # unique customers, products, orders, sessions
    "ci": {"customers": 360, "dup_customers": 40, "products": 60, "orders": 1500, "sessions": 450},
    "full": {"customers": 20000, "dup_customers": 2000, "products": 2000, "orders": 40000, "sessions": 25000},
}

FIRST = ["Alice", "Bob", "Chloé", "Dmitri", "Elena", "Farid", "Grace", "Hiro", "Ines", "José", "Kofi", "Lena",
         "Mateo", "Nora", "Omar", "Priya", "Quinn", "Renée", "Søren", "Tariq", "Uma", "Viktor", "Wen", "Zoë", "Łukasz"]
LAST = ["Smith", "Müller", "O'Brien", "Nguyễn", "García", "Kowalski", "Okafor", "Tanaka", "Silva", "Haddad",
        "Johansson", "Li", "Rossi", "Singh", "Dubois", "van der Berg"]
CITIES = [("North", "Northville", "US"), ("North", "Highmere", "CA"), ("South", "Southport", "US"),
          ("South", "Baycliff", "MX"), ("East", "Eastham", "GB"), ("East", "Rivermoor", "DE"),
          ("West", "Westfield", "US"), ("West", "Sunharbor", "AU")]
TIERS = ["bronze", "silver", "gold", "platinum"]
CATS = {"Home": ["Kitchen", "Decor", "Storage"], "Outdoor": ["Camping", "Garden"], "Toys": ["Puzzles", "Dolls", "Games"],
        "Books": ["Fiction", "Reference"], "Apparel": ["Shirts", "Shoes", "Hats"], "Electronics": ["Audio", "Cables"]}
BRANDS = ["Acme", "Zenith", "Northwind-Demo", "Bluepine", "Corvid", "Lumen"]
STATUSES = ["delivered", "shipped", "pending", "cancelled"]
REASONS = ["damaged", "wrong_size", "not_as_described", "changed_mind", "late"]


def _zipf(rng, n, s=1.1):
    cum = list(itertools.accumulate(1.0 / (i ** s) for i in range(1, n + 1)))
    return lambda: rng.choices(range(n), cum_weights=cum, k=1)[0]


def _money(x) -> Decimal:
    q = D(x).quantize(CENT, rounding=ROUND_HALF_UP)
    return D("0.00") if q == 0 else q          # no negative zero: Parquet does not keep it


def _messy(rng, s: str) -> str:
    r = rng.random()
    if r < 0.08:
        return "  " + s + " "
    if r < 0.16:
        return s.upper()
    if r < 0.22:
        return s.title()
    return s


def generate(size: str, seed: int) -> dict[str, list[tuple]]:
    cfg = SIZES[size]
    rng = random.Random(seed)
    T: dict[str, list[tuple]] = {}

    # ---- dim_date: 2023-01-01 .. 2025-12-31 (includes 2024-02-29)
    rows, d = [], dt.date(2023, 1, 1)
    while d <= dt.date(2025, 12, 31):
        nxt = d + dt.timedelta(days=1)
        rows.append((int(d.strftime("%Y%m%d")), d, d.year, (d.month - 1) // 3 + 1, d.month, d.strftime("%B"), d.day,
                     d.isoweekday(), d.isoweekday() >= 6, nxt.month != d.month))
        d = nxt
    T["dim_date"] = rows

    # ---- products
    cats = [(c, s) for c, subs in CATS.items() for s in subs]
    products = []
    for i in range(1, cfg["products"] + 1):
        c, s = cats[(i - 1) % len(cats)]
        cost = _money(D(rng.randint(150, 9000)) / 100)
        price = _money(cost * D(rng.choice(["1.25", "1.5", "1.75", "2.0", "2.4"])))
        attrs = None
        if rng.random() < 0.3:
            attrs = json.dumps({"color": rng.choice(["red", "blue", "green"]), "size": rng.choice(["S", "M", "L"])})
        products.append((i, f"SKU-{i:05d}", f"{s} item {i}", c, s, rng.choice(BRANDS), cost, price, rng.random() > 0.1,
                         dt.date(2022, 1, 1) + dt.timedelta(days=rng.randint(0, 900)), attrs))
    products[-3] = products[-3][:6] + (D("0.00"), D("0.00")) + products[-3][8:]  # a free sample: zero cost and price
    T["products"] = products

    # ---- promotions
    promos = []
    for i, pct in enumerate(["5.00", "7.50", "10.00", "12.50", "15.00", "20.00", "2.50", "30.00", "0.00", "17.50",
                             "25.00", "8.25"], start=1):
        start = dt.date(2024, 1, 1) + dt.timedelta(days=rng.randint(0, 400))
        promos.append((i, f"PROMO{i:02d}", D(pct), start, start + dt.timedelta(days=rng.randint(7, 60)),
                       rng.choice(["web", "mobile", "store", "all"])))
    T["promotions"] = promos

    # ---- customers: unique ids, then late-arriving updates (same customer_id, later loaded_at)
    base = dt.datetime(2025, 7, 1, 0, 0, 0)
    custs: list[list] = []
    for cid in range(1, cfg["customers"] + 1):
        fn, ln = rng.choice(FIRST), rng.choice(LAST)
        region, city, cc = rng.choice(CITIES)
        if rng.random() < 0.03:
            region = None
        email = f"{fn}.{ln}{cid}@example.test".lower().replace(" ", "").replace("'", "")
        r = rng.random()
        phone = None if r < 0.15 else ("" if r < 0.2 else f"+1-555-{rng.randint(0, 9999999):07d}")
        r = rng.random()
        addr2 = None if r < 0.5 else ("" if r < 0.6 else f"Apt {rng.randint(1, 99)}")
        signup = dt.datetime(2023, 1, 1) + dt.timedelta(seconds=rng.randint(0, 360 * 86400))
        sparse = rng.random() < 0.15
        custs.append([
            cid, cid, _messy(rng, email), fn, ln, f"{fn} {ln}", phone,
            dt.date(1950, 1, 1) + dt.timedelta(days=rng.randint(0, 20000)), rng.choice(["F", "M", "X", None]),
            signup, region, cc, city, f"{rng.randint(10000, 99999)}", f"{rng.randint(1, 999)} Demo Street", addr2,
            rng.choice(TIERS), rng.random() < 0.6, _money(D(rng.choice([0, 500, 1000, 5000, 10000]))),
            _money(D(rng.randint(0, 2000000)) / 100), round(rng.random() * 100, 3), rng.choice([0, 0, 1, 2, 3, None]),
            rng.choice(["en", "es", "de", "fr"]), rng.choice(["email", "sms", "push"]),
            f"REF{cid:05d}" if sparse else None, rng.randint(1, cid) if (cid > 1 and rng.random() < 0.1) else None,
            signup + dt.timedelta(days=rng.randint(0, 300)), rng.random() < 0.08,
            "prefers evening delivery" if rng.random() < 0.05 else None,
            json.dumps({"seg": rng.choice(["a", "b"]), "n": rng.randint(0, 5)}) if sparse else None,
            rng.choice(["ads", "organic", "mail"]) if rng.random() < 0.4 else None,
            rng.choice(["spring", "winter"]) if rng.random() < 0.2 else None,
            rng.choice(["ios", "android", "desktop"]), base - dt.timedelta(days=rng.randint(60, 300)), False,
        ])
    # padded/odd tail values and the soft-deleted ones
    for c in rng.sample(custs, max(1, len(custs) // 33)):
        c[-1] = True
    nxt_row = cfg["customers"] + 1
    for k in range(cfg["dup_customers"]):
        orig = custs[rng.randrange(cfg["customers"])]
        new = list(orig)
        new[0] = nxt_row + k
        new[2] = ("new." + str(orig[2]).strip()) if rng.random() < 0.5 else orig[2]
        new[16] = rng.choice(TIERS)
        new[33] = base + dt.timedelta(days=rng.randint(0, 20))   # late arrival
        new[34] = rng.random() < 0.1
        custs.append(new)
    T["customers"] = [tuple(c) for c in custs]
    cust_ids = list(range(1, cfg["customers"] + 1))

    # ---- SCD2 dimension and stage (first 120 customers; stage adds 30 new ids)
    n_dim = min(120, cfg["customers"])
    dim, current = [], {}
    for cid in range(1, n_dim + 1):
        start = dt.date(2023, 1, 1) + dt.timedelta(days=rng.randint(0, 200))
        versions = rng.choice([1, 1, 2, 3])
        tier, region = rng.choice(TIERS), rng.choice(["North", "South", "East", "West"])
        for v in range(versions):
            last = v == versions - 1
            end = dt.date(9999, 12, 31) if last else start + dt.timedelta(days=rng.randint(30, 200))
            dim.append((cid, tier, region, start, end, last))
            current[cid] = (tier, region)
            if not last:
                start = end + dt.timedelta(days=1)
                tier = rng.choice([t for t in TIERS if t != tier])
    T["customer_dim_scd2"] = dim
    stage = []
    for cid in range(1, n_dim + 31):
        cur = current.get(cid)
        if cur is None:
            stage.append((cid, rng.choice(TIERS), rng.choice(["North", "South", "East", "West"]), dt.date(2025, 7, 1)))
        elif rng.random() < 0.35:
            stage.append((cid, rng.choice([t for t in TIERS if t != cur[0]]), cur[1], dt.date(2025, 7, 1)))
        elif rng.random() < 0.3:
            stage.append((cid, cur[0], cur[1], dt.date(2025, 7, 1)))   # unchanged
    T["customer_stage"] = stage

    # ---- orders, items, returns
    pick_c, pick_p = _zipf(rng, len(cust_ids)), _zipf(rng, cfg["products"])
    special = [dt.datetime(2024, 2, 29, 23, 59, 59), dt.datetime(2024, 1, 31, 12, 0, 0), dt.datetime(2024, 12, 31, 0, 0, 0),
               dt.datetime(2023, 12, 31, 23, 59, 59), dt.datetime(2024, 3, 10, 2, 30, 0),    # US DST start (local 02:30 does not exist)
               dt.datetime(2024, 11, 3, 1, 30, 0), dt.datetime(2025, 3, 31, 0, 0, 0), dt.datetime(2025, 2, 28, 23, 0, 0)]
    start, span = dt.datetime(2024, 1, 1), 546 * 86400
    orders, items, returns = [], [], []
    item_id = ret_id = 0
    for oid in range(1, cfg["orders"] + 1):
        ts = special[oid - 1] if oid <= len(special) else start + dt.timedelta(seconds=int(rng.random() ** 1.3 * span))
        cid = cust_ids[pick_c()]
        promo = rng.randint(1, 12) if rng.random() < 0.25 else None
        fee = D("0.00") if rng.random() < 0.3 else _money(D(rng.randint(299, 1499)) / 100)
        orders.append((oid, cid, ts, rng.choice(STATUSES), rng.choice(["web", "web", "mobile", "store"]), promo, fee,
                       "USD" if rng.random() < 0.9 else "EUR", rng.random() < 0.02))
        for ln in range(1, rng.choice([1, 1, 2, 2, 3, 4, 5]) + 1):
            item_id += 1
            p = products[pick_p()]
            qty = rng.choice([1, 1, 1, 2, 2, 3, 5])
            price = p[7]
            disc = _money(price * qty * D(rng.choice(["0", "0", "0", "0.05", "0.075", "0.125"])))
            if rng.random() < 0.01:
                qty, disc = -1, D("0.00")          # adjustment line
            items.append((item_id, oid, ln, p[0], qty, price, disc, _money(price * qty - disc)))
            if qty > 0 and rng.random() < 0.07:
                ret_id += 1
                refund = _money(items[-1][7] * D(rng.choice(["1", "1", "0.5", "0.333"])))
                returns.append((ret_id, item_id, ts + dt.timedelta(days=rng.randint(3, 40), seconds=rng.randint(0, 80000)),
                                rng.choice(REASONS), refund, rng.random() < 0.6))
    T["orders"], T["order_items"], T["returns"] = orders, items, returns

    # ---- events: sessions with gaps; retransmitted duplicates; JSON payloads with missing keys
    events, ev_id, row_id = [], 0, 0
    for _ in range(cfg["sessions"]):
        cid = None if rng.random() < 0.25 else cust_ids[pick_c()]
        t = dt.datetime(2024, 1, 1) + dt.timedelta(seconds=rng.randint(0, 540 * 86400))
        for _visit in range(rng.choice([1, 1, 2, 3])):          # visits of the same customer split by long gaps
            seq = ["view"] * rng.randint(1, 4)
            if rng.random() < 0.5:
                seq.append("add_to_cart")
                if rng.random() < 0.6:
                    seq.append("checkout")
                    if rng.random() < 0.7:
                        seq.append("purchase")
            for et in seq:
                ev_id += 1
                t += dt.timedelta(seconds=rng.randint(5, 600))
                lines = [{"sku": f"SKU-{rng.randint(1, cfg['products']):05d}", "qty": rng.randint(1, 3)}
                         for _ in range(rng.choice([0, 1, 1, 2, 3]))]
                if et == "view":
                    payload = {"page": f"/p/{rng.randint(1, cfg['products'])}"}
                    if rng.random() < 0.7:
                        payload["referrer"] = rng.choice(["search", "email", "ad"])
                elif et == "add_to_cart":
                    payload = {"items": lines}
                elif et == "checkout":
                    payload = {"items": lines}
                    if rng.random() < 0.4:
                        payload["coupon"] = f"PROMO{rng.randint(1, 12):02d}"
                else:
                    payload = {"order_id": rng.randint(1, cfg["orders"]), "items": lines}
                if et != "view" and rng.random() < 0.1:
                    payload.pop("items", None)                      # missing key
                row = (ev_id, cid, t, et, json.dumps(payload, ensure_ascii=False, separators=(",", ":")))
                row_id += 1
                events.append((row_id,) + row)
                if rng.random() < 0.02:                               # retransmit: same event_id again
                    row_id += 1
                    events.append((row_id,) + row)
            t += dt.timedelta(seconds=rng.choice([3600, 7200, 86400]))   # long gap before the next visit
    T["events"] = events
    return T
