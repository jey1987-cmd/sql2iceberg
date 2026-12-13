"""Deterministic synthetic health-claims data. All codes, names and ids are invented. Only random.Random(seed) is used."""
from __future__ import annotations

import datetime as dt
import itertools
import json
import random
from decimal import ROUND_HALF_EVEN, ROUND_HALF_UP, Decimal

D = Decimal
CENT = D("0.01")

SIZES = {  # base claims = number of original claims generated (follow-up stays, reversals, adjustments and duplicates come on top)
    "ci": {"members": 500, "dup_members": 60, "providers": 80, "claims": 1800},
    "full": {"members": 20000, "dup_members": 2000, "providers": 2000, "claims": 33000},
}

FIRST = ["Aiko", "Bruno", "Çiğdem", "Daria", "Emeka", "Fatou", "Gunnar", "Hana", "Ivo", "Jūrate", "Kwame", "Lucía",
         "Mirela", "Naoki", "Oksana", "Pavel", "Rania", "Saoirse", "Tomás", "Ulla", "Vera", "Wojtek", "Ximena", "Yusuf"]
LAST = ["Abara", "Brandão", "Čermák", "Dlamini", "Eriksen", "Fernández", "Grünewald", "Haugen", "Ilves", "Jovanović",
        "Kaczmarek", "Lindqvist", "Mbeki-Test", "Nakamura", "Ødegård", "Petrov", "Quispe", "Rinaldi", "Szabó", "Tran"]
REGIONS = ["North", "South", "East", "West"]
SPECIALTIES = ["cardiology", "dermatology", "orthopedics", "pediatrics", "oncology", "neurology", "general practice",
               "radiology"]
CLASSES = ["inpatient", "outpatient", "professional"]
CATEGORIES = ["cardio", "respiratory", "endocrine", "mental", "musculoskeletal", "injury"]
DX_CODES = [f"DX-{1000 + 10 * c + k}" for c in range(6) for k in range(1, 7)]       # 36 invented codes
PROCS = [f"PX-{2200 + i}" for i in range(40)]
DENIALS = [("DN-01", "not covered"), ("DN-02", "duplicate line"), ("DN-03", "out of network"), ("DN-04", "missing info")]

PLANS = [  # plan_id, code, name, type, coinsurance, deductible, premium, active
    (1, "PLN-HMO-A", "Harbor HMO A", "HMO", D("0.100"), D("500.00"), D("310.00"), True),
    (2, "PLN-HMO-B", "Harbor HMO B", "HMO", D("0.125"), D("750.00"), D("280.00"), True),
    (3, "PLN-PPO-A", "Summit PPO A", "PPO", D("0.200"), D("1000.00"), D("420.00"), True),
    (4, "PLN-PPO-B", "Summit PPO B", "PPO", D("0.150"), D("600.00"), D("455.00"), True),
    (5, "PLN-EPO-A", "Lakeside EPO", "EPO", D("0.000"), D("0.00"), D("520.00"), True),
    (6, "PLN-HDH-A", "Pinecrest HDHP", "HDHP", D("0.250"), D("3000.00"), D("190.00"), False),
]
RATE = {p[0]: p[4] for p in PLANS}


def _zipf(rng, n, s=1.1):
    cum = list(itertools.accumulate(1.0 / (i ** s) for i in range(1, n + 1)))
    return lambda: rng.choices(range(n), cum_weights=cum, k=1)[0]


def _money(x) -> Decimal:
    q = D(x).quantize(CENT, rounding=ROUND_HALF_UP)
    return D("0.00") if q == 0 else q


def _neg(x: Decimal) -> Decimal:
    return _money(-x)


def generate(size: str, seed: int) -> dict[str, list[tuple]]:
    cfg = SIZES[size]
    rng = random.Random(seed)
    T: dict[str, list[tuple]] = {}
    last_day = dt.date(2025, 12, 31)

    # ---- dim_date 2023-01-01 .. 2025-12-31 (includes 2024-02-29)
    rows, d = [], dt.date(2023, 1, 1)
    while d <= last_day:
        nxt = d + dt.timedelta(days=1)
        rows.append((int(d.strftime("%Y%m%d")), d, d.year, (d.month - 1) // 3 + 1, d.month, d.strftime("%B"), d.day,
                     d.isoweekday(), d.isoweekday() >= 6, nxt.month != d.month))
        d = nxt
    T["dim_date"] = rows
    T["plans"] = list(PLANS)

    # ---- dx_categories (a few invented codes are deliberately missing from claims' lookups)
    T["dx_categories"] = [(c, CATEGORIES[i // 6], 1 + (i % 5), f"Invented condition {c}") for i, c in enumerate(DX_CODES)]

    # ---- providers and the incoming update snapshot
    n_prov = cfg["providers"]
    provs = []
    for pid in range(1, n_prov + 1):
        r = rng.random()
        npi = None if r < 0.10 else ("" if r < 0.15 else f"999{rng.randint(0, 9999999):07d}")
        spec = rng.choice(SPECIALTIES)
        r = rng.random()
        spec = f"  {spec} " if r < 0.08 else (spec.upper() if r < 0.16 else (spec.title() if r < 0.22 else spec))
        provs.append((pid, f"PRV-{pid:05d}", npi, f"{rng.choice(LAST)} Clinic {pid}", spec, rng.choice(REGIONS),
                      rng.random() > 0.07, dt.date(2015, 1, 1) + dt.timedelta(days=rng.randint(0, 3000)),
                      rng.choice(["in", "in", "in", "out", None])))
    T["providers"] = provs
    upd = []
    for pid in range(1, n_prov + 21):
        cur = provs[pid - 1] if pid <= n_prov else None
        if cur is None:
            upd.append((pid, rng.choice(SPECIALTIES), rng.choice(["in", "out"]), True))
        elif rng.random() < 0.30:
            kind = rng.randrange(3)
            spec = rng.choice([s for s in SPECIALTIES if s != cur[4].strip().lower()]) if kind == 0 else cur[4]
            net = ("out" if cur[8] != "out" else "in") if kind == 1 else cur[8]
            act = (not cur[6]) if kind == 2 else cur[6]
            upd.append((pid, spec, net, act))
        elif rng.random() < 0.3:
            upd.append((pid, cur[4], cur[8], cur[6]))           # unchanged
    T["provider_updates"] = upd

    # ---- members: landing table with late-arriving updates and soft deletes
    n_mem = cfg["members"]
    base = dt.datetime(2025, 7, 1)
    members: list[list] = []
    plan_of = {}
    for mid in range(1, n_mem + 1):
        r = rng.random()
        phone = None if r < 0.12 else ("" if r < 0.18 else f"+1-555-{rng.randint(0, 9999999):07d}")
        plan_of[mid] = rng.randint(1, 6)
        ln = rng.choice(LAST)
        if rng.random() < 0.06:
            ln = f" {ln} "
        members.append([mid, mid, f"M-{mid:06d}", rng.choice(FIRST), ln,
                        dt.date(1940, 1, 1) + dt.timedelta(days=rng.randint(0, 24000)), rng.choice(["F", "M", "X", None]),
                        None if rng.random() < 0.04 else rng.choice(REGIONS), plan_of[mid],
                        rng.choice(["low", "low", "medium", "high", None]), phone,
                        dt.date(2022, 1, 1) + dt.timedelta(days=rng.randint(0, 700)),
                        base - dt.timedelta(days=rng.randint(60, 400)), False])
    for m in rng.sample(members, max(1, n_mem // 30)):
        m[13] = True
    for k in range(cfg["dup_members"]):
        orig = members[rng.randrange(n_mem)]
        new = list(orig)
        new[0] = n_mem + 1 + k
        new[9] = rng.choice(["low", "medium", "high"])
        if rng.random() < 0.3:
            new[10] = rng.choice(["", None])
        new[12] = base + dt.timedelta(days=rng.randint(0, 25))       # late arrival
        new[13] = rng.random() < 0.08
        members.append(new)
    T["members"] = [tuple(m) for m in members]

    # ---- eligibility spans (end_date inclusive)
    spans, span_id = [], 0
    no_elig = set(rng.sample(range(1, n_mem + 1), max(1, n_mem // 14)))
    for mid in range(1, n_mem + 1):
        if mid in no_elig:
            continue
        start = dt.date(2023, 1, 1) + dt.timedelta(days=rng.randint(0, 600))
        plan = plan_of[mid]
        for _ in range(rng.choice([1, 1, 2, 2, 3])):
            end = min(start + dt.timedelta(days=rng.randint(120, 500)), last_day)
            span_id += 1
            spans.append((span_id, mid, plan, start, end, rng.choice(["enroll_file", "portal", "manual", None])))
            if end >= last_day:
                break
            kind = rng.choice(["gap", "gap", "contiguous", "overlap"])
            if kind == "gap":
                start = end + dt.timedelta(days=rng.randint(2, 90))
            elif kind == "contiguous":
                start = end + dt.timedelta(days=1)
            else:
                start = end - dt.timedelta(days=rng.randint(1, 20))
            if start > last_day:
                break
            plan = rng.randint(1, 6) if rng.random() < 0.4 else plan
    T["eligibility_spans"] = spans

    # ---- claims and lines
    proc_price = {p: _money(D(rng.randint(2500, 90000)) / 100) for p in PROCS}
    pick_m, pick_p = _zipf(rng, n_mem), _zipf(rng, n_prov)
    claim_rows: dict[int, list[tuple]] = {}
    lines: list[tuple] = []
    state = {"claim": 0, "row": 0, "line": 0}

    def calc(billed, ratio, rate, copay, ded, denied):
        if denied:
            return D("0.00"), D("0.00"), D("0.00"), D("0.00"), D("0.00")
        allowed = _money(billed * ratio)
        coins = (allowed * rate).quantize(CENT, rounding=ROUND_HALF_EVEN)
        paid = max(D("0.00"), allowed - coins - copay - ded)
        return allowed, coins, copay, ded, paid

    def dx_json(cls):
        if rng.random() < 0.08:
            return json.dumps({"admit_source": "ER"} if cls == "inpatient" else {"note": "no diagnosis list"})
        n = rng.choice([0, 1, 1, 2, 2, 3, 4])
        items = []
        for i in range(n):
            code = rng.choice(DX_CODES) if rng.random() > 0.03 else "DX-9999"
            r = rng.random()
            code = code.lower() if r < 0.06 else (f" {code}" if r < 0.12 else code)
            item = {"code": code}
            if i == 0 or rng.random() > 0.15:
                item["type"] = "primary" if i == 0 else "secondary"
            items.append(item)
        doc = {"diagnoses": items}
        if cls == "inpatient":
            doc["admit_source"] = rng.choice(["ER", "referral", "transfer"])
        return json.dumps(doc, ensure_ascii=False, separators=(",", ":"))

    def add_claim(mid, prov, cls, sf, st, ctype, orig, dxj, lspecs, received, noise=True):
        """lspecs: list of dicts with the line inputs; returns claim_id. Appends header rows and lines."""
        state["claim"] += 1
        cid = state["claim"]
        pos = {"inpatient": "POS-3", "outpatient": "POS-2", "professional": rng.choice(["POS-1", "POS-4"])}[cls]
        tb = ta = tp = D("0.00")
        sign = -1 if ctype == "reversal" else 1
        for no, sp in enumerate(lspecs, start=1):
            state["line"] += 1
            denied = sp["denied"]
            allowed, coins, copay, ded, paid = calc(sp["billed"], sp["ratio"], sp["rate"], sp["copay"], sp["ded"], denied)
            billed = sp["billed"]
            if sign < 0:
                billed, allowed, coins, copay, ded, paid = (_neg(x) for x in (billed, allowed, coins, copay, ded, paid))
            adj = received + dt.timedelta(days=rng.randint(1, 3), seconds=rng.randint(0, 80000))
            lines.append(_line(rng, state["line"], cid, no, sp, sf, st, billed, allowed, paid, coins, copay, ded, pos, prov,
                               adj, False, dx_ptr=min(no, 3)))
            tb, ta, tp = tb + billed, ta + allowed, tp + paid
        if noise and rng.random() < 0.03 and lspecs:
            state["line"] += 1
            sp = dict(lspecs[0])
            lines.append(_line(rng, state["line"], cid, len(lspecs) + 1, sp, sf, st, sp["billed"], sp["billed"], sp["billed"],
                               D("0.00"), D("0.00"), D("0.00"), pos, prov, received, True, dx_ptr=1))
        status = {"reversal": "reversal", "adjustment": "adjusted"}.get(ctype) or ("paid" if tp > 0 else "denied")
        if status == "paid" and rng.random() < 0.05:
            status = "pending"
        state["row"] += 1
        loaded = received + dt.timedelta(days=1)
        claim_rows[cid] = [(state["row"], cid, mid, prov, cls, ctype, orig, sf, st, received, status, pos, dxj,
                            tb, ta, tp, loaded, False)]
        if rng.random() < 0.05:                                      # late-arriving duplicate of the same claim
            state["row"] += 1
            r0 = claim_rows[cid][0]
            claim_rows[cid].append((state["row"],) + r0[1:10] + ("paid" if r0[10] == "pending" else r0[10],) + r0[11:16]
                                   + (loaded + dt.timedelta(days=rng.randint(10, 30)), False))
        return cid

    def specs_for(cls, mid):
        n = rng.choice([3, 4, 5, 6]) if cls == "inpatient" else rng.choice([1, 2, 2, 3, 4])
        rate = RATE[plan_of[mid]]
        out = []
        for _ in range(n):
            units = rng.choice([1, 1, 1, 2, 3, 5])
            proc = rng.choice(PROCS)
            denied = rng.random() < 0.06
            out.append({"proc": proc, "units": units, "price": proc_price[proc], "billed": _money(proc_price[proc] * units),
                        "ratio": D(rng.choice(["0.55", "0.60", "0.65", "0.70", "0.75", "0.80", "0.85", "0.90"])),
                        "rate": rate, "copay": D(rng.choice(["0.00", "0.00", "20.00", "35.00"])) if cls == "professional" else D("0.00"),
                        "ded": _money(D(rng.randint(5000, 15000)) / 100) if rng.random() < 0.10 else D("0.00"),
                        "denied": denied})
        return out

    specials = [dt.date(2024, 2, 29), dt.date(2024, 1, 31), dt.date(2024, 12, 31), dt.date(2025, 2, 28),
                dt.date(2024, 6, 30), dt.date(2025, 3, 31), dt.date(2024, 1, 30)]
    window, span_days = dt.date(2024, 1, 1), 545

    def make_original(idx, forced_member=None, forced_from=None, forced_cls=None):
        mid = forced_member or (pick_m() + 1)
        prov = pick_p() + 1
        cls = forced_cls or rng.choices(CLASSES, weights=[10, 35, 55])[0]
        if forced_from:
            sf = forced_from
        elif idx < len(specials):
            sf = specials[idx]
        else:
            sf = window + dt.timedelta(days=int(rng.random() ** 1.2 * span_days))
        st = sf + dt.timedelta(days=rng.randint(1, 9)) if cls == "inpatient" else sf
        if idx == len(specials) - 1 and forced_member is None:
            cls, st = "inpatient", dt.date(2024, 2, 2)
        received = dt.datetime.combine(st, dt.time()) + dt.timedelta(days=rng.randint(1, 30), seconds=rng.randint(0, 80000))
        dxj = dx_json(cls)
        specs = specs_for(cls, mid)
        cid = add_claim(mid, prov, cls, sf, st, "original", None, dxj, specs, received)
        return cid, mid, prov, cls, sf, st, dxj, specs, received

    originals = []
    for i in range(cfg["claims"]):
        cid, mid, prov, cls, sf, st, dxj, specs, received = make_original(i)
        originals.append((cid, mid, prov, cls, sf, st, dxj, specs, received))
        if cls == "inpatient" and rng.random() < 0.28:             # readmission follow-up stay
            fsf = st + dt.timedelta(days=rng.randint(3, 45))
            fcid, *rest = make_original(10 ** 6, forced_member=mid, forced_from=fsf, forced_cls="inpatient")
            originals.append((fcid, mid) + tuple(rest[1:]))
    for cid, mid, prov, cls, sf, st, dxj, specs, received in rng.sample(originals, len(originals) * 5 // 100):
        paid_specs = [s for s in specs if not s["denied"]]
        if not paid_specs:
            continue
        rev_received = received + dt.timedelta(days=rng.randint(5, 40))
        rid = add_claim(mid, prov, cls, sf, st, "reversal", cid, dxj, specs, rev_received, noise=False)
        if rng.random() < 0.6:
            adj_specs = [dict(s, ratio=min(D("0.95"), s["ratio"] + D("0.05"))) for s in specs]
            add_claim(mid, prov, cls, sf, st, "adjustment", cid, dxj, adj_specs, rev_received + dt.timedelta(days=1), noise=False)
        del rid
    # soft-delete the latest row of ~2% of claims
    for cid in rng.sample(sorted(claim_rows), len(claim_rows) // 50):
        r = list(claim_rows[cid][-1])
        r[17] = True
        claim_rows[cid][-1] = tuple(r)
    T["claims"] = [r for cid in sorted(claim_rows) for r in claim_rows[cid]]
    T["claim_lines"] = lines
    return T


def _line(rng, line_id, cid, no, sp, sf, st, billed, allowed, paid, coins, copay, ded, pos, prov, adj, deleted, dx_ptr):
    denied = sp["denied"] and not deleted
    dn = rng.choice(DENIALS) if denied else (None, None)
    svc = sf + dt.timedelta(days=rng.randint(0, (st - sf).days))
    r = rng.random()
    return (line_id, cid, no, sp["proc"], "M-25" if r < 0.08 else None, f"REV-{rng.randint(100, 399)}" if pos == "POS-3" else None,
            svc, sp["units"], billed, allowed, paid, sp["rate"], coins, copay, ded, sp["price"],
            _money((D(1) - sp["ratio"]) * 100), D("0.00") if rng.random() < 0.9 else _money(D(rng.randint(1, 500)) / 100),
            "USD", dn[0], dn[1], denied, rng.random() > 0.12,
            f"NDC-{rng.randint(0, 99999):05d}" if rng.random() < 0.07 else None,
            prov if rng.random() < 0.9 else rng.randint(1, 50), rng.randint(1, 50) if rng.random() < 0.2 else None,
            pos, dx_ptr, adj, adj + dt.timedelta(days=rng.randint(2, 20)) if paid != 0 else None, round(rng.random(), 4),
            "denied" if denied else ("deleted" if deleted else "final"),
            json.dumps([f"E{rng.randint(1, 9)}" for _ in range(rng.randint(1, 3))]) if rng.random() < 0.08 else None,
            rng.randint(1, 200), rng.choice(["edi", "portal", "paper"]),
            "manual review" if rng.random() < 0.03 else None, deleted)
