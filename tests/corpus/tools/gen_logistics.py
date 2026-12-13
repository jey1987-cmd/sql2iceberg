"""Deterministic synthetic logistics data. Only random.Random(seed) is used; no network, no clock, no tzdata.

All timestamps are built as UTC instants. The daylight-saving and local-midnight edge cases are planted as explicit
UTC instants (derived by hand from the zone rules), so generation does not depend on the machine's time zone database.
"""
from __future__ import annotations

import datetime as dt
import itertools
import json
import random
from decimal import ROUND_HALF_UP, Decimal

D = Decimal
CENT = D("0.01")
UTC = dt.timezone.utc

SIZES = {
    "ci": {"shipments": 900, "routes_extra": 30, "devices": 60},
    "full": {"shipments": 15000, "routes_extra": 60, "devices": 400},
}

DEPOTS = [  # code, name, city, country, tz, hub
    ("NYC1", "Demo Depot New York", "New York", "US", "America/New_York", True),
    ("CHI1", "Demo Depot Chicago", "Chicago", "US", "America/Chicago", True),
    ("LAX1", "Demo Depot Los Angeles", "Los Angeles", "US", "America/Los_Angeles", False),
    ("LON1", "Demo Depot London", "London", "GB", "Europe/London", True),
    ("BER1", "Demo Depot Berlin", "Berlin", "DE", "Europe/Berlin", True),
    ("MUC1", "Demo Depot München", "München", "DE", "Europe/Berlin", False),
    ("DEL1", "Demo Depot Delhi", "Delhi", "IN", "Asia/Kolkata", True),
    ("BOM1", "Demo Depot Mumbai", "Mumbai", "IN", "Asia/Kolkata", False),
    ("SYD1", "Demo Depot Sydney", "Sydney", "AU", "Australia/Sydney", True),
    ("MEL1", "Demo Depot Melbourne", "Melbourne", "AU", "Australia/Melbourne", False),
    ("TYO1", "Demo Depot Tokyo", "Tokyo", "JP", "Asia/Tokyo", False),
    ("GRU1", "Demo Depot São Paulo", "São Paulo", "BR", "America/Sao_Paulo", False),
]
DEPOT_ID = {d[0]: i for i, d in enumerate(DEPOTS, start=1)}
CARRIERS = [("ACM", "Acme Freight", "road", "7.25"), ("ZEN", "Zenith Air Cargo", "air", "12.50"),
            ("BLU", "Bluepine Rail", "rail", "4.75"), ("COR", "Corvid Sea Lines", "sea", "9.10"),
            ("LUM", "Lumen Express", "road", "8.35"), ("NWD", "Northwind-Demo Logistics", "air", "11.15")]
SERVICE = ["standard", "express", "economy", "freight"]
NOTES = ["damaged ", " Weather delay", "ADDRESS NOT FOUND", "Zustellung verzögert", "Customs hold", "recipient absent"]
FIRST = ["Alice", "Bob", "Chloé", "Dmitri", "Elena", "Farid", "Grace", "Hiro", "Ines", "José", "Zoë", "Łukasz"]
LAST = ["Smith", "Müller", "O'Brien", "Nguyễn", "García", "Kowalski", "Tanaka", "Silva", "Singh", "Dubois"]


def U(y, mo, d, h=0, mi=0, s=0) -> dt.datetime:
    return dt.datetime(y, mo, d, h, mi, s, tzinfo=UTC)


# (destination depot, delivered instant, promised instant): edges around DST changes and local midnight
SPECIAL_DELIVERIES = [
    ("DEL1", U(2024, 2, 28, 18, 30, 0), U(2024, 2, 28, 18, 29, 59)),   # local 2024-02-29 00:00:00 vs promised 02-28 23:59:59
    ("DEL1", U(2024, 2, 29, 18, 29, 59), U(2024, 2, 29, 18, 30, 0)),   # local 2024-02-29 23:59:59 vs promised 03-01 00:00:00
    ("BER1", U(2024, 3, 31, 0, 59, 59), U(2024, 3, 31, 1, 0, 0)),      # EU spring forward
    ("BER1", U(2024, 10, 27, 0, 30, 0), U(2024, 10, 27, 1, 30, 0)),    # EU fall back: 02:30 CEST vs 02:30 CET
    ("NYC1", U(2024, 3, 10, 7, 0, 0), U(2024, 3, 10, 6, 59, 59)),      # US spring forward
    ("NYC1", U(2024, 11, 3, 5, 30, 0), U(2024, 11, 3, 6, 30, 0)),      # US fall back: 01:30 EDT vs 01:30 EST
    ("SYD1", U(2024, 4, 6, 15, 30, 0), U(2024, 4, 6, 16, 30, 0)),      # Sydney DST ends
    ("SYD1", U(2024, 10, 5, 16, 0, 0), U(2024, 10, 5, 15, 59, 59)),    # Sydney DST starts
    ("LAX1", U(2024, 3, 10, 10, 0, 0), U(2024, 3, 10, 9, 59, 59)),     # US West spring forward
    ("LON1", U(2024, 3, 31, 1, 0, 0), U(2024, 3, 31, 0, 59, 59)),      # UK spring forward
]

# (depot, UTC instant of the clock change): a burst of scans is planted across each local day
TRANSITIONS = [("NYC1", U(2024, 3, 10, 7)), ("NYC1", U(2024, 11, 3, 6)), ("BER1", U(2024, 3, 31, 1)),
               ("BER1", U(2024, 10, 27, 1)), ("SYD1", U(2024, 4, 6, 16)), ("SYD1", U(2024, 10, 5, 16))]

# scans at month ends, the leap day and local midnights
EDGE_SCANS = [("DEL1", U(2024, 2, 28, 18, 29, 59)), ("DEL1", U(2024, 2, 28, 18, 30, 0)), ("DEL1", U(2024, 1, 31, 18, 29, 59)),
              ("DEL1", U(2024, 1, 31, 18, 30, 0)), ("BER1", U(2024, 2, 29, 22, 59, 59)), ("BER1", U(2024, 2, 29, 23, 0, 0)),
              ("BER1", U(2024, 12, 30, 23, 0, 0)), ("BER1", U(2024, 1, 31, 22, 59, 59)), ("BER1", U(2024, 1, 31, 23, 0, 0)),
              ("SYD1", U(2024, 3, 31, 12, 59, 59)), ("SYD1", U(2024, 3, 31, 13, 0, 0)),
              ("NYC1", U(2024, 3, 10, 6, 59, 59)), ("NYC1", U(2024, 11, 3, 5, 59, 59)), ("NYC1", U(2024, 11, 3, 6, 0, 0))]


def _money(x) -> Decimal:
    q = D(x).quantize(CENT, rounding=ROUND_HALF_UP)
    return D("0.00") if q == 0 else q


def _secs(rng, lo_h: float, hi_h: float) -> dt.timedelta:
    return dt.timedelta(seconds=rng.randint(int(lo_h * 3600), int(hi_h * 3600)))


def generate(size: str, seed: int) -> dict[str, list[tuple]]:
    cfg = SIZES[size]
    rng = random.Random(seed)
    T: dict[str, list[tuple]] = {}

    # ---- dim_date
    rows, d = [], dt.date(2023, 1, 1)
    while d <= dt.date(2025, 12, 31):
        nxt = d + dt.timedelta(days=1)
        rows.append((int(d.strftime("%Y%m%d")), d, d.year, (d.month - 1) // 3 + 1, d.month, d.strftime("%B"), d.day,
                     d.isoweekday(), d.isoweekday() >= 6, nxt.month != d.month))
        d = nxt
    T["dim_date"] = rows

    # ---- carriers, depots
    T["carriers"] = [(i, c, n, m, rng.random() > 0.1, D(p)) for i, (c, n, m, p) in enumerate(CARRIERS, start=1)]
    T["depots"] = [(i, c, n, city, cc, tz, hub, dt.date(2015, 1, 1) + dt.timedelta(days=rng.randint(0, 3000)))
                   for i, (c, n, city, cc, tz, hub) in enumerate(DEPOTS, start=1)]
    hubs = [i for i, d_ in enumerate(DEPOTS, start=1) if d_[5]]

    # ---- routes: one per destination depot, then random extra lanes
    routes: list[tuple] = []

    def add_route(o, dd):
        rid = len(routes) + 1
        routes.append((rid, o, dd, rng.randint(1, len(CARRIERS)), f"{DEPOTS[o - 1][0]}>{DEPOTS[dd - 1][0]}",
                       D(rng.randint(80, 150000)) / 10, rng.choice([24, 48, 72, 96])))
    for dd in range(1, len(DEPOTS) + 1):
        o = rng.choice([x for x in range(1, len(DEPOTS) + 1) if x != dd])
        add_route(o, dd)
    for _ in range(cfg["routes_extra"]):
        o = rng.randint(1, len(DEPOTS))
        dd = rng.choice([x for x in range(1, len(DEPOTS) + 1) if x != o])
        add_route(o, dd)
    routes = [(r[0], r[1], r[2], r[3], r[4], r[5].quantize(D("0.1")), r[6]) for r in routes]
    T["routes"] = routes
    route_by_dest = {}
    for r in routes:
        route_by_dest.setdefault(r[2], r)
    cum = list(itertools.accumulate(1.0 / (i ** 1.05) for i in range(1, len(routes) + 1)))
    pick_route = lambda: routes[rng.choices(range(len(routes)), cum_weights=cum, k=1)[0]]
    fuel_pct = {c[0]: c[5] for c in T["carriers"]}

    # ---- shipments and events
    shipments, events = [], []
    ev_id = 0
    ev_row = 0
    last_ts: dict[int, dt.datetime] = {}

    def add_event(ship_id, depot, ts, etype, note, dup_ok=True):
        nonlocal ev_id, ev_row
        ev_id += 1
        late = rng.random() < 0.05
        recv = ts + (_secs(rng, 24, 144) if late else dt.timedelta(seconds=rng.randint(5, 1200)))
        ev_row += 1
        events.append((ev_row, ev_id, ship_id, depot, ts, recv, etype, note, False))
        last_ts[ship_id] = max(last_ts.get(ship_id, ts), ts)
        r = rng.random()
        if dup_ok and r < 0.03:                                    # retransmit: same event, received later
            ev_row += 1
            events.append((ev_row, ev_id, ship_id, depot, ts, recv + _secs(rng, 1, 48), etype, note, False))
        elif dup_ok and r < 0.045:                                 # retraction: a later row marks the event deleted
            ev_row += 1
            events.append((ev_row, ev_id, ship_id, depot, ts, recv + _secs(rng, 1, 72), etype, note, True))

    def plain_note():
        r = rng.random()
        return None if r < 0.7 else ("" if r < 0.8 else rng.choice(["ok", "scanned ", "SCANNED OK"]))

    n_special = len(SPECIAL_DELIVERIES)
    created_lo, created_span = U(2024, 1, 1), 455 * 86400
    for sid in range(1, cfg["shipments"] + 1):
        special = sid <= n_special
        if special:
            dest_code, delivered, promised = SPECIAL_DELIVERIES[sid - 1]
            route = route_by_dest[DEPOT_ID[dest_code]]
        else:
            route = pick_route()
        _, o_dep, d_dep, carrier, _, dist, sla = route
        mid = rng.choice([h for h in hubs if h not in (o_dep, d_dep)])
        if special:
            total = rng.randint(30, 60) * 3600
            pick = delivered - dt.timedelta(seconds=total)
            created = pick - _secs(rng, 1, 6)
        else:
            created = created_lo + dt.timedelta(seconds=int(rng.random() * created_span))
            pick = created + _secs(rng, 1, 6)
            total = int(sla * 3600 * rng.uniform(0.45, 1.25))
            delivered = pick + dt.timedelta(seconds=total)
            promised = created + dt.timedelta(hours=sla)
        t_arr = pick + dt.timedelta(seconds=int(total * 0.25) + rng.randint(0, 1800))
        t_dep = pick + dt.timedelta(seconds=int(total * 0.40) + rng.randint(0, 1800))
        t_ofd = pick + dt.timedelta(seconds=int(total * 0.85) + rng.randint(0, 1800))
        if t_ofd >= delivered:
            t_ofd = delivered - dt.timedelta(seconds=1800)
        stages = [(pick, o_dep, "picked_up"), (t_arr, mid, "arrived_hub"), (t_dep, mid, "departed_hub"),
                  (t_ofd, d_dep, "out_for_delivery"), (delivered, d_dep, "delivered")]
        status, damaged, returned = "delivered", False, False
        r = rng.random()
        if not special and r < 0.07:                                 # still in transit: events stop early
            keep = rng.randint(1, 4)
            stages = stages[:keep]
            status = "in_transit"
        elif not special and r < 0.09:
            status, returned = "returned", True
        attempts = 1
        for ts, dep, et in stages:
            add_event(sid, dep, ts, et, plain_note())
        if status != "in_transit" and rng.random() < 0.08:           # an exception somewhere along the way
            ts = pick + dt.timedelta(seconds=int(total * rng.uniform(0.2, 0.8)))
            add_event(sid, rng.choice([mid, d_dep]), ts, "exception", rng.choice(NOTES))
            attempts = rng.randint(2, 3)
            damaged = rng.random() < 0.3
        if returned:
            add_event(sid, d_dep, delivered + _secs(rng, 24, 120), "returned", "return to sender")

        weight = (D(rng.randint(50, 250000)) / 1000).quantize(D("0.001"))
        if rng.random() < 0.01:
            weight = D("0.000")                                        # documents
        volume = (D(rng.randint(1, 4000)) / 1000).quantize(D("0.001"))
        rate = D(rng.choice(["0.0004", "0.00045", "0.0005"]))
        freight = _money(weight * dist * rate + D(rng.choice(["5.00", "7.50", "12.00"])))
        r = rng.random()
        if r < 0.015:
            freight = -freight                                          # credit note
        elif r < 0.025:
            freight = D("0.00")                                         # free replacement
        fuel = _money(freight * fuel_pct[carrier] / 100)
        r = rng.random()
        phone = None if r < 0.15 else ("" if r < 0.2 else f"+{rng.randint(1, 99)}-555-{rng.randint(0, 9999999):07d}")
        fn, ln = rng.choice(FIRST), rng.choice(LAST)
        sparse = rng.random() < 0.2
        last_upd = last_ts[sid]
        shipments.append((
            sid, f"TRK{sid:08d}", carrier, route[0], o_dep, d_dep, f"CUST-{rng.randint(1, 400):04d}", rng.choice(SERVICE),
            status, created, pick, delivered if status != "in_transit" else None, promised, weight, volume,
            _money(D(rng.randint(0, 500000)) / 100), freight, fuel, "USD" if rng.random() < 0.85 else "EUR",
            rng.choice([1, 1, 1, 2, 3, 5, 12]), rng.random() < 0.1, rng.random() < 0.03, rng.random() < 0.3,
            rng.random() < 0.2, f"{fn} {ln}", DEPOTS[o_dep - 1][2], f"{rng.choice(FIRST)} {rng.choice(LAST)}",
            DEPOTS[d_dep - 1][2], f"{rng.randint(10000, 99999)}", phone,
            "leave at door" if rng.random() < 0.1 else None,
            rng.choice(["keep cold", "this side up", "Fragile "]) if rng.random() < 0.08 else None,
            json.dumps({"pallet": rng.randint(1, 4), "dock": rng.choice(["A", "B"])}) if sparse else None,
            attempts, last_upd, rng.random() < 0.02, returned, damaged, f"CUS{rng.randint(1, 99999):05d}" if rng.random() < 0.05 else None,
        ))

    # ---- planted bursts and edge scans (attached to random shipments)
    for code, T0 in TRANSITIONS:
        depot = DEPOT_ID[code]
        for k in range(24):
            add_event(rng.randint(1, cfg["shipments"]), depot, T0 - dt.timedelta(hours=13) + dt.timedelta(minutes=70 * k), "scan",
                      plain_note(), dup_ok=False)
        for off in (-1, 0):                                            # one second before and exactly at the change
            add_event(rng.randint(1, cfg["shipments"]), depot, T0 + dt.timedelta(seconds=off), "scan", plain_note(), dup_ok=False)
        for off in (-30, 30):                                          # the ambiguous / skipped half hour
            add_event(rng.randint(1, cfg["shipments"]), depot, T0 + dt.timedelta(minutes=off), "scan", plain_note(), dup_ok=False)
    for code, ts in EDGE_SCANS:
        add_event(rng.randint(1, cfg["shipments"]), DEPOT_ID[code], ts, "scan", plain_note(), dup_ok=False)
    T["shipments"], T["shipment_events"] = shipments, events

    # ---- devices, assignments (SCD2), readings
    models = ["TrackerA", "TrackerB", "TrackerC"]
    devices = []
    for i in range(1, cfg["devices"] + 1):
        serial = f"SN-{rng.randint(0, 99999999):08d}"
        r = rng.random()
        serial = serial.lower() if r < 0.1 else (f" {serial} " if r < 0.2 else serial)
        devices.append((i, serial, rng.choice(models), f"v{rng.randint(1, 4)}.{rng.randint(0, 9)}" if rng.random() < 0.5 else None,
                        dt.date(2023, 1, 1) + dt.timedelta(days=rng.randint(0, 300)), rng.random() < 0.05))
    T["devices"] = devices
    far = U(2100, 1, 1)
    free_at = [U(2000, 1, 1)] * cfg["devices"]
    assignments = []
    for s in sorted(shipments, key=lambda x: x[10]):
        if s[35] or rng.random() > 0.25:                              # skip deleted shipments
            continue
        pick = s[10]
        cands = [i for i in range(cfg["devices"]) if free_at[i] <= pick and not devices[i][5]]
        if not cands:
            continue
        i = rng.choices(cands, weights=[1.0 / (c + 1) ** 0.8 for c in cands], k=1)[0]
        end = s[11] + dt.timedelta(hours=1) if s[11] else None
        assignments.append((len(assignments) + 1, devices[i][0], s[0], pick, end, end is None))
        free_at[i] = end or far
    T["device_assignments"] = assignments

    readings, rid, rrow = [], 0, 0

    def add_reading(dev, ts, battery):
        nonlocal rid, rrow
        rid += 1
        payload: dict = {}
        r = rng.random()
        if r >= 0.08:                                                   # key missing in 8% of payloads
            payload["temps"] = [round(rng.uniform(2.0, 12.0), 1) for _ in range(rng.choice([0, 1, 1, 2, 3, 4]))]
        if rng.random() < 0.6:
            payload["geo"] = {"lat": round(rng.uniform(-60, 60), 4), "lon": round(rng.uniform(-170, 170), 4)}
        if rng.random() < 0.15:
            payload["shock"] = rng.randint(1, 9)
        if rng.random() < 0.25:
            payload["events"] = rng.choice([[], ["door_open"], ["door_open", "tilt"], ["tilt", "door_open", "low_battery"]])
        rrow += 1
        row = (rid, dev, ts, None if rng.random() < 0.03 else battery, rng.randint(-110, -60),
               json.dumps(payload, ensure_ascii=False, separators=(",", ":")))
        readings.append((rrow,) + row)
        if rng.random() < 0.02:                                         # retransmit
            rrow += 1
            readings.append((rrow,) + row)

    windows: dict[int, list[tuple]] = {}
    for a in assignments:
        end = a[4] or (a[3] + dt.timedelta(days=3))
        windows.setdefault(a[1], []).append((a[3], end))
        t = a[3] + _secs(rng, 0.1, 0.5)
        battery = rng.randint(80, 100)
        for _ in range(18):
            if t >= end:
                break
            add_reading(a[1], t, battery)
            battery = max(1, battery - rng.randint(0, 3))
            t += dt.timedelta(minutes=rng.randint(40, 100)) if rng.random() > 0.15 else _secs(rng, 2.5, 6)
    for dev in range(1, cfg["devices"] + 1):                           # idle readings outside any assignment
        for _ in range(3):
            ts = created_lo + dt.timedelta(seconds=rng.randint(0, 440 * 86400))
            if not any(a <= ts < b for a, b in windows.get(dev, [])):
                add_reading(dev, ts, rng.randint(40, 100))
    T["device_readings"] = readings
    return T
