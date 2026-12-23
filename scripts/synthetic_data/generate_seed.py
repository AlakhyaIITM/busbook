#!/usr/bin/env python3
"""Generate supabase/seed.sql: realistic, entirely FAKE data for the BusBook demo and tests.

No real person, phone number or vehicle is used. Phone numbers start with 00000 (not valid
Indian mobiles); registrations use the WB00 series. Names are common Bengali name parts
combined at random.

The data follows the business rules in docs/SPEC.md, so the demo behaves like the real thing:
  * dues for every active student each month (Apr → as-of month), pro-rated first month, "O" months
  * amount-first allocation: payments fill the oldest open month first; Paid / Partly paid follow
  * one receipt per payment, numbered per year; a few voided payments keep their VOID receipt
  * staff incentive 10% only on the current-month portion, only after that bus's due list was issued
  * school incentive 5% of collections May→March (no April), plus a part payment
  * fuel, salary and incentive payouts each post one expense row (never typed twice)

Usage:
    python scripts/synthetic_data/generate_seed.py                 # writes supabase/seed.sql
    python scripts/synthetic_data/generate_seed.py --seed 7 --as-of 2026-12-20 --out -   # stdout

Standard library only (Python 3.10+). Output is deterministic for a given --seed and --as-of.
"""

from __future__ import annotations

import argparse
import random
import sys
import uuid
from collections import defaultdict
from dataclasses import dataclass, field
from datetime import date, datetime, time, timedelta, timezone
from pathlib import Path

IST = timezone(timedelta(hours=5, minutes=30))
NAMESPACE = uuid.UUID("6f1d3c52-2b8e-4f0a-9c51-0b7d2f9e1a00")  # fixed → stable ids

FIRST_NAMES = [
    ("Riya", "রিয়া"), ("Rohan", "রোহন"), ("Ananya", "অনন্যা"), ("Arjun", "অর্জুন"), ("Priya", "প্রিয়া"),
    ("Sourav", "সৌরভ"), ("Tania", "তানিয়া"), ("Rahul", "রাহুল"), ("Puja", "পূজা"), ("Amit", "অমিত"),
    ("Sneha", "স্নেহা"), ("Bikash", "বিকাশ"), ("Moumita", "মৌমিতা"), ("Subham", "শুভম"), ("Rupa", "রূপা"),
    ("Dipankar", "দীপঙ্কর"), ("Payel", "পায়েল"), ("Sayan", "সায়ন"), ("Ishita", "ইশিতা"), ("Arnab", "অর্ণব"),
    ("Sudipta", "সুদীপ্তা"), ("Koushik", "কৌশিক"), ("Rimpa", "রিম্পা"), ("Anirban", "অনির্বাণ"), ("Debolina", "দেবলীনা"),
    ("Pritam", "প্রীতম"), ("Mitali", "মিতালী"), ("Suman", "সুমন"), ("Ankita", "অঙ্কিতা"), ("Tanmay", "তন্ময়"),
    ("Shreya", "শ্রেয়া"), ("Abhijit", "অভিজিৎ"), ("Barsha", "বর্ষা"), ("Niladri", "নীলাদ্রি"), ("Srijita", "সৃজিতা"),
    ("Joydeep", "জয়দীপ"), ("Madhurima", "মধুরিমা"), ("Sagnik", "সাগ্নিক"), ("Trisha", "তৃষা"), ("Ayan", "অয়ন"),
]
SURNAMES = [
    ("Das", "দাস"), ("Roy", "রায়"), ("Sarkar", "সরকার"), ("Barman", "বর্মন"), ("Ghosh", "ঘোষ"),
    ("Saha", "সাহা"), ("Paul", "পাল"), ("Dey", "দে"), ("Mondal", "মণ্ডল"), ("Biswas", "বিশ্বাস"),
    ("Chakraborty", "চক্রবর্তী"), ("Bhowmik", "ভৌমিক"), ("Sen", "সেন"), ("Kundu", "কুণ্ডু"), ("Nandi", "নন্দী"),
    ("Majumder", "মজুমদার"), ("Adhikary", "অধিকারী"), ("Sutradhar", "সূত্রধর"), ("Karmakar", "কর্মকার"), ("Pramanik", "প্রামানিক"),
]
STOP_NAMES = [
    "Station Road", "Hospital More", "Bazar", "College Para", "Rail Gate", "Kali Mandir", "Bus Stand",
    "Hat Khola", "Nadi Ghat", "Post Office", "Club More", "Pukur Par", "Thana More", "Mill Gate",
    "Bank More", "Sishu Udyan", "Water Tank", "Stadium",
]
STAFF_ROLES = ["driver", "conductor", "attendant"]
EXPENSE_MANUAL = [
    ("Repair", 80000, 600000), ("Tyre", 600000, 1400000), ("Washing", 20000, 60000),
    ("Parking/Toll", 10000, 50000), ("Office", 20000, 150000), ("Fine", 50000, 300000),
]

# (code, students, base fee in rupees)
ROUTES = [("5A", 30, 1400), ("5B", 27, 1400), ("7A", 35, 1600), ("7B", 28, 1600), ("11A", 60, 1400)]


def uid(*parts: object) -> str:
    return str(uuid.uuid5(NAMESPACE, "/".join(map(str, parts))))


def month_start(d: date) -> date:
    return d.replace(day=1)


def add_months(d: date, n: int) -> date:
    y, m = divmod(d.month - 1 + n, 12)
    return date(d.year + y, m + 1, 1)


def months_between(a: date, b: date) -> list[date]:
    """First-of-month dates from a to b inclusive."""
    out, cur = [], month_start(a)
    while cur <= month_start(b):
        out.append(cur)
        cur = add_months(cur, 1)
    return out


def ts(d: date, rng: random.Random, start_hour: int = 8, end_hour: int = 20) -> datetime:
    secs = rng.randint(start_hour * 3600, end_hour * 3600)
    return datetime.combine(d, time()).replace(tzinfo=IST) + timedelta(seconds=secs)


def sql(v: object) -> str:
    if v is None:
        return "null"
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        return str(v)
    if isinstance(v, datetime):
        return f"'{v.isoformat()}'"
    if isinstance(v, date):
        return f"'{v.isoformat()}'"
    return "'" + str(v).replace("'", "''") + "'"


@dataclass
class Table:
    name: str
    cols: list[str]
    rows: list[list[object]] = field(default_factory=list)

    def add(self, **kw: object) -> None:
        unknown = set(kw) - set(self.cols)
        if unknown:
            raise KeyError(f"{self.name}: unknown columns {unknown}")
        self.rows.append([kw.get(c) for c in self.cols])

    def render(self, batch: int = 200) -> str:
        if not self.rows:
            return ""
        out = [f"-- {self.name}: {len(self.rows)} rows"]
        for i in range(0, len(self.rows), batch):
            chunk = self.rows[i : i + batch]
            values = ",\n  ".join("(" + ", ".join(sql(v) for v in r) + ")" for r in chunk)
            out.append(f"insert into public.{self.name} ({', '.join(self.cols)}) values\n  {values};")
        return "\n".join(out) + "\n"


def generate(seed: int, as_of: date) -> str:
    rng = random.Random(seed)
    year_start = date(as_of.year if as_of.month >= 4 else as_of.year - 1, 4, 1)
    year_end = date(year_start.year + 1, 3, 31)
    label = f"{year_start.year}-{str(year_start.year + 1)[-2:]}"
    months = months_between(year_start, as_of)
    year_id = uid("year", label)

    T = {
        "academic_years": Table("academic_years", ["id", "label", "start_date", "end_date", "is_current", "receipt_prefix", "receipt_start_no"]),
        "routes": Table("routes", ["id", "code", "name"]),
        "stops": Table("stops", ["id", "route_id", "name", "seq", "pickup_time", "drop_time", "lat", "lng"]),
        "vehicles": Table("vehicles", ["id", "registration", "chassis_no", "engine_no", "model", "seats", "route_id", "is_stepney"]),
        "vehicle_documents": Table("vehicle_documents", ["id", "vehicle_id", "doc_type", "doc_number", "issued_on", "expires_on"]),
        "staff": Table("staff", ["id", "name", "name_bn", "role", "phone1", "monthly_salary_paise", "vehicle_id", "route_id", "licence_no", "licence_expires_on", "joined_on"]),
        "incentive_receivers": Table("incentive_receivers", ["id", "vehicle_id", "staff_id", "valid_from", "valid_to"]),
        "students": Table("students", ["id", "name_en", "name_bn", "class", "section", "roll_no", "guardian_name", "phone1", "phone2", "route_id", "stop_id", "service_type", "status", "start_month", "prorate_first_month_paise", "left_from_month", "left_reason"]),
        "fee_history": Table("fee_history", ["id", "student_id", "effective_month", "monthly_fee_paise", "reason"]),
        "fee_dues": Table("fee_dues", ["id", "student_id", "academic_year_id", "month", "amount_paise", "status", "status_reason"]),
        "payments": Table("payments", ["id", "student_id", "academic_year_id", "paid_at", "amount_paise", "method", "utr", "reference", "source", "note", "voided_at", "void_reason"]),
        "payment_allocations": Table("payment_allocations", ["id", "payment_id", "fee_due_id", "student_id", "amount_paise"]),
        "receipts": Table("receipts", ["id", "payment_id", "academic_year_id", "receipt_no", "version", "status", "issued_at", "void_reason"]),
        "parent_submissions": Table("parent_submissions", ["id", "student_id", "amount_paise", "utr", "note", "submitted_at"]),
        "due_list_issues": Table("due_list_issues", ["id", "vehicle_id", "month", "issued_at"]),
        "expenses": Table("expenses", ["id", "expense_date", "category", "amount_paise", "method", "vehicle_id", "staff_id", "note", "source"]),
        "staff_incentives": Table("staff_incentives", ["id", "incentive_receiver_id", "month", "entry_type", "payment_id", "base_paise", "amount_paise", "expense_id", "reason"]),
        "school_incentives": Table("school_incentives", ["id", "academic_year_id", "month", "entry_type", "revenue_paise", "rate_bp", "amount_paise", "expense_id", "note"]),
        "fuel_logs": Table("fuel_logs", ["id", "vehicle_id", "route_id", "fill_date", "litres", "rate_paise", "amount_paise", "odometer_km", "pump_name", "method", "expense_id"]),
        "salary_payments": Table("salary_payments", ["id", "staff_id", "salary_month", "entry_type", "amount_paise", "paid_on", "method", "expense_id", "note"]),
        "reminders": Table("reminders", ["id", "student_id", "sent_at", "channel", "due_paise_at_send", "message"]),
    }

    T["academic_years"].add(id=year_id, label=label, start_date=year_start, end_date=year_end,
                            is_current=True, receipt_prefix="SA", receipt_start_no=1)

    phone_counter = iter(range(10000, 99999))

    def fake_phone() -> str:
        return f"00000{next(phone_counter):05d}"

    # Routes, stops, vehicles (one bus per route + a stepney) ---------------------------
    route_ids, route_stops, route_bus = {}, {}, {}
    for r_i, (code, _, _) in enumerate(ROUTES):
        rid = uid("route", code)
        route_ids[code] = rid
        T["routes"].add(id=rid, code=code, name=f"Route {code}")
        names = rng.sample(STOP_NAMES, 7)
        route_stops[code] = []
        for seq, name in enumerate(names, start=1):
            sid = uid("stop", code, seq)
            route_stops[code].append(sid)
            pickup = time(6, 30 + seq * 4) if 30 + seq * 4 < 60 else time(7, (30 + seq * 4) - 60)
            T["stops"].add(id=sid, route_id=rid, name=name, seq=seq, pickup_time=pickup.isoformat(),
                           drop_time=time(14, 10 + seq * 4).isoformat(),
                           lat=round(26.50 + r_i * 0.02 + seq * 0.004, 6), lng=round(89.20 + seq * 0.005, 6))
        vid = uid("vehicle", code)
        route_bus[code] = vid
        T["vehicles"].add(id=vid, registration=f"WB00 D {1001 + r_i}", chassis_no=f"DEMOCH{r_i:05d}",
                          engine_no=f"DEMOEN{r_i:05d}", model="School bus 40-seater", seats=40,
                          route_id=rid, is_stepney=False)
    stepney = uid("vehicle", "stepney")
    T["vehicles"].add(id=stepney, registration="WB00 D 1099", chassis_no="DEMOCH99999", engine_no="DEMOEN99999",
                      model="School bus 32-seater", seats=32, route_id=None, is_stepney=True)

    for v_i, vid in enumerate([*route_bus.values(), stepney]):
        for doc in ["tax", "insurance", "pucc", "fitness", "permit"]:
            issued = year_start - timedelta(days=rng.randint(0, 200))
            # a few documents expire within the next month so the demo shows alerts
            expires = as_of + timedelta(days=rng.choice([3, 12, 25])) if rng.random() < 0.15 else issued + timedelta(days=365)
            T["vehicle_documents"].add(id=uid("doc", vid, doc), vehicle_id=vid, doc_type=doc,
                                       doc_number=f"DEMO-{doc.upper()}-{v_i:02d}", issued_on=issued, expires_on=expires)

    # Staff: driver + conductor per bus; incentive receiver = conductor --------------------
    used_names: set[str] = set()

    def person() -> tuple[str, str]:
        while True:
            (f, fb), (s, sb) = rng.choice(FIRST_NAMES), rng.choice(SURNAMES)
            if f"{f} {s}" not in used_names:
                used_names.add(f"{f} {s}")
                return f"{f} {s}", f"{fb} {sb}"

    staff_rows: list[dict] = []
    receivers: dict[str, list[tuple[str, date, date | None]]] = defaultdict(list)  # vehicle → [(receiver_id, from, to)]
    for code, vid in route_bus.items():
        for role, salary in [("driver", 900000), ("conductor", 550000)]:
            name, name_bn = person()
            sid = uid("staff", code, role)
            staff_rows.append({"id": sid, "role": role, "salary": salary, "vehicle": vid})
            T["staff"].add(id=sid, name=name, name_bn=name_bn, role=role, phone1=fake_phone(),
                           monthly_salary_paise=salary, vehicle_id=vid, route_id=route_ids[code],
                           licence_no=f"DEMO-DL-{code}" if role == "driver" else None,
                           licence_expires_on=as_of + timedelta(days=rng.randint(10, 700)) if role == "driver" else None,
                           joined_on=date(2022, rng.randint(1, 12), 1))
        conductor = uid("staff", code, "conductor")
        driver = uid("staff", code, "driver")
        if code == "7B":  # one bus changes its receiver mid-year (F1 dated receivers)
            change = date(year_start.year, 9, 1)
            a, b = uid("recv", code, 1), uid("recv", code, 2)
            T["incentive_receivers"].add(id=a, vehicle_id=vid, staff_id=driver, valid_from=year_start, valid_to=change - timedelta(days=1))
            T["incentive_receivers"].add(id=b, vehicle_id=vid, staff_id=conductor, valid_from=change, valid_to=None)
            receivers[vid] += [(a, year_start, change - timedelta(days=1)), (b, change, None)]
        else:
            r = uid("recv", code, 1)
            T["incentive_receivers"].add(id=r, vehicle_id=vid, staff_id=conductor, valid_from=year_start, valid_to=None)
            receivers[vid].append((r, year_start, None))

    def receiver_on(vid: str, d: date) -> str | None:
        for rid, f, t in receivers[vid]:
            if f <= d and (t is None or d <= t):
                return rid
        return None

    # Due lists: issued for each bus each month between the 10th and 13th ------------------
    first_issue: dict[tuple[str, date], datetime] = {}
    for m in months:
        for code, vid in route_bus.items():
            day = m + timedelta(days=rng.randint(9, 12))
            if day > as_of:
                continue
            at = ts(day, rng, 9, 11)
            first_issue[(vid, m)] = at
            T["due_list_issues"].add(id=uid("dli", vid, m), vehicle_id=vid, month=m, issued_at=at)
            if rng.random() < 0.3 and day + timedelta(days=8) <= as_of:  # E6 re-issue mid-month
                T["due_list_issues"].add(id=uid("dli", vid, m, 2), vehicle_id=vid, month=m,
                                         issued_at=ts(day + timedelta(days=8), rng, 9, 11))

    # Students, fees and dues ---------------------------------------------------------------
    receipt_no = 0
    payments_by_month: dict[date, int] = defaultdict(int)
    events: list[tuple[datetime, int, dict]] = []  # (paid_at, tiebreak, payment) processed in time order
    student_info: dict[str, dict] = {}
    dues: dict[str, list[dict]] = {}

    s_counter = 0
    for code, count, base_rupees in ROUTES:
        for _ in range(count):
            s_counter += 1
            sid = uid("student", s_counter)
            name, name_bn = person()
            service = rng.choices(["both", "pickup", "drop"], weights=[88, 6, 6])[0]
            fee_rupees = base_rupees if service == "both" else base_rupees // 2
            if rng.random() < 0.05:
                fee_rupees = 2300  # far stops cost more
            fee = fee_rupees * 100

            start = year_start
            prorate = None
            if rng.random() < 0.08:  # B3 joined mid-year, pro-rated first month
                start = rng.choice(months[1:-1]) if len(months) > 2 else year_start
                prorate = (fee // 2) // 100 * 100
            status, left_from, left_reason = "active", None, None
            if rng.random() < 0.04 and len(months) > 3:  # B4 left from a month
                left_from = rng.choice([m for m in months[2:] if m > start] or [months[-1]])
                status, left_reason = "left", rng.choice(["Moved away", "Changed school", "Own transport"])

            T["students"].add(
                id=sid, name_en=name, name_bn=name_bn, **{"class": str(rng.randint(1, 12))},
                section=rng.choice("ABC"), roll_no=str(rng.randint(1, 45)),
                guardian_name=f"{rng.choice(FIRST_NAMES)[0]} {name.split()[1]}",
                phone1=fake_phone(), phone2=fake_phone() if rng.random() < 0.4 else None,
                route_id=route_ids[code], stop_id=rng.choice(route_stops[code]), service_type=service,
                status=status, start_month=start, prorate_first_month_paise=prorate,
                left_from_month=left_from, left_reason=left_reason)

            T["fee_history"].add(id=uid("fee", sid, start), student_id=sid, effective_month=start,
                                 monthly_fee_paise=fee, reason="Opening fee")
            fee_by_month = {m: fee for m in months}
            if rng.random() < 0.04 and len(months) > 6:  # N1 fare change from a month
                change = months[6]
                if change > start:
                    T["fee_history"].add(id=uid("fee", sid, change), student_id=sid, effective_month=change,
                                         monthly_fee_paise=fee + 10000, reason="Fare revision")
                    for m in months:
                        if m >= change:
                            fee_by_month[m] = fee + 10000

            # Payment habit drives how and when they pay
            habit = rng.choices(["punctual", "two_monthly", "late", "partial", "defaulter"],
                                weights=[45, 20, 17, 10, 8])[0]
            student_info[sid] = {"code": code, "bus": route_bus[code], "habit": habit, "name": name}
            o_month = rng.choice(months) if rng.random() < 0.06 else None

            dues[sid] = []
            for m in months:
                if m < start or (left_from and m >= left_from):
                    continue
                amount = prorate if (m == start and prorate) else fee_by_month[m]
                st, reason = "due", None
                if m == o_month and m != start:
                    amount, st, reason = 0, "o", rng.choice(["Not boarding (illness)", "Family travel"])
                elif m.month == 5 and code == "11A" and rng.random() < 0.02:
                    st, reason = "waived", "Hardship waiver"
                dues[sid].append({"id": uid("due", sid, m), "month": m, "amount": amount,
                                  "status": st, "reason": reason, "paid": 0})

            # Schedule payments
            payable = [d for d in dues[sid] if d["status"] == "due"]
            plan: list[tuple[date, int]] = []
            if habit == "punctual":
                for d in payable:
                    plan.append((d["month"] + timedelta(days=rng.randint(2, 20)), d["amount"]))
            elif habit == "two_monthly":
                for i in range(0, len(payable), 2):
                    pair = payable[i : i + 2]
                    plan.append((pair[-1]["month"] + timedelta(days=rng.randint(3, 22)), sum(p["amount"] for p in pair)))
            elif habit == "late":
                for d in payable:
                    plan.append((add_months(d["month"], 1) + timedelta(days=rng.randint(0, 25)), d["amount"]))
            elif habit == "partial":
                for d in payable:
                    plan.append((d["month"] + timedelta(days=rng.randint(5, 25)), (d["amount"] * rng.choice([50, 75, 100]) // 100) // 100 * 100))
            else:  # defaulter: paid early months, then stopped
                for d in payable[: max(1, len(payable) // 3)]:
                    plan.append((d["month"] + timedelta(days=rng.randint(5, 25)), d["amount"]))
            if habit == "punctual" and rng.random() < 0.1 and payable:  # advance: next month paid early
                last_d, last_amt = plan[-1]
                plan[-1] = (last_d, last_amt + fee_by_month[months[-1]])

            for k, (day, amt) in enumerate(plan):
                if day > as_of or amt <= 0:
                    continue
                events.append((ts(day, rng), s_counter * 1000 + k, {"student": sid, "amount": amt}))

    # Payments in time order: amount-first allocation, receipts, staff incentive ---------
    used_utrs: set[str] = set()
    events.sort(key=lambda e: (e[0], e[1]))
    incentive_earned: dict[tuple[str, date], int] = defaultdict(int)  # (receiver, month) → paise
    for paid_at, _, ev in events:
        sid, amount = ev["student"], ev["amount"]
        pid = uid("payment", sid, paid_at.isoformat())
        method = rng.choices(["upi", "cash", "bank"], weights=[60, 35, 5])[0]
        utr = None
        if method == "upi":
            while (utr := str(rng.randint(10**11, 10**12 - 1))) in used_utrs:
                pass
            used_utrs.add(utr)
        voided = rng.random() < 0.006
        receipt_no += 1
        T["payments"].add(
            id=pid, student_id=sid, academic_year_id=year_id, paid_at=paid_at, amount_paise=amount,
            method=method, utr=utr, reference=f"DEMO-NEFT-{receipt_no}" if method == "bank" else None,
            source="cash" if method == "cash" else "screenshot",
            note=None, voided_at=paid_at + timedelta(hours=2) if voided else None,
            void_reason="Entered for the wrong student" if voided else None)
        T["receipts"].add(id=uid("receipt", pid), payment_id=pid, academic_year_id=year_id, receipt_no=receipt_no,
                          version=1, status="void" if voided else "active", issued_at=paid_at,
                          void_reason="Entered for the wrong student" if voided else None)
        if voided:
            continue  # a voided payment allocates nothing
        payments_by_month[month_start(paid_at.date())] += amount

        remaining = amount
        current_part = 0
        pay_month = month_start(paid_at.date())
        for d in dues[sid]:  # oldest open month first (D2)
            if remaining == 0:
                break
            if d["status"] not in ("due", "partly_paid") or d["month"] > pay_month:
                continue
            take = min(remaining, d["amount"] - d["paid"])
            if take <= 0:
                continue
            d["paid"] += take
            d["status"] = "paid" if d["paid"] == d["amount"] else "partly_paid"
            remaining -= take
            T["payment_allocations"].add(id=uid("alloc", pid, d["id"]), payment_id=pid, fee_due_id=d["id"],
                                         student_id=sid, amount_paise=take)
            if d["month"] == pay_month:
                current_part += take
        # remaining > 0 stays unallocated = advance credit

        bus = student_info[sid]["bus"]
        issued = first_issue.get((bus, pay_month))
        recv = receiver_on(bus, paid_at.date())
        if current_part and issued and paid_at >= issued and recv:  # F2/F3
            earned = current_part // 10
            incentive_earned[(recv, pay_month)] += earned
            T["staff_incentives"].add(id=uid("si", pid), incentive_receiver_id=recv, month=pay_month,
                                      entry_type="earned", payment_id=pid, base_paise=current_part,
                                      amount_paise=earned)

    for sid, rows in dues.items():
        for d in rows:
            T["fee_dues"].add(id=d["id"], student_id=sid, academic_year_id=year_id, month=d["month"],
                              amount_paise=d["amount"], status=d["status"], status_reason=d["reason"])

    # Expenses that post automatically ---------------------------------------------------
    def expense(key: str, day: date, category: str, amount: int, source: str, vehicle=None, staff=None,
                note=None, method="cash") -> str:
        eid = uid("expense", key)
        T["expenses"].add(id=eid, expense_date=day, category=category, amount_paise=amount, method=method,
                          vehicle_id=vehicle, staff_id=staff, note=note, source=source)
        return eid

    # Staff incentive payouts (F5): last month's earnings, rounded down to ₹100, paid on the 5th
    for (recv_id, m), earned in sorted(incentive_earned.items()):
        day = add_months(m, 1) + timedelta(days=4)
        payout = earned // 10000 * 10000
        if day > as_of or payout <= 0:
            continue  # the current month stays as an unpaid balance
        eid = expense(f"si-pay-{recv_id}-{m}", day, "Staff incentive", payout, "staff_incentive")
        T["staff_incentives"].add(id=uid("si-pay", recv_id, m), incentive_receiver_id=recv_id, month=m,
                                  entry_type="paid", amount_paise=payout, expense_id=eid)

    # School incentive: 5% of each completed month's collections, May → March (G1)
    school_paid = 0
    for m in months:
        if m.month == 4 or add_months(m, 1) > month_start(as_of):
            continue
        revenue = payments_by_month.get(m, 0)
        T["school_incentives"].add(id=uid("school-acc", m), academic_year_id=year_id, month=m, entry_type="accrual",
                                   revenue_paise=revenue, rate_bp=500, amount_paise=revenue * 500 // 10000)
        if m.month == 9:  # G3: a part payment at Puja time
            accrued = sum(r[6] for r in T["school_incentives"].rows if r[3] == "accrual")
            pay = accrued // 2 // 100000 * 100000
            if pay:
                day = date(m.year, 10, 5)
                eid = expense("school-pay-oct", day, "School incentive", pay, "school_incentive", method="bank")
                T["school_incentives"].add(id=uid("school-pay", day), academic_year_id=year_id, month=month_start(day),
                                           entry_type="payment", amount_paise=pay, expense_id=eid,
                                           note="Part payment")
                school_paid += pay

    # Salaries (K2), one advance + recovery (K4), Puja bonus (K5)
    for s in staff_rows:
        for m in months:
            day = add_months(m, 1) + timedelta(days=rng.randint(0, 6))
            if day > as_of:
                continue
            eid = expense(f"sal-{s['id']}-{m}", day, "Salary", s["salary"], "salary", staff=s["id"])
            T["salary_payments"].add(id=uid("sal", s["id"], m), staff_id=s["id"], salary_month=m, entry_type="salary",
                                     amount_paise=s["salary"], paid_on=day, method="cash", expense_id=eid)
        if s["role"] == "driver" and date(year_start.year, 10, 10) <= as_of:
            day = date(year_start.year, 10, 10)
            eid = expense(f"bonus-{s['id']}", day, "Bonus", 300000, "salary", staff=s["id"], note="Puja bonus")
            T["salary_payments"].add(id=uid("bonus", s["id"]), staff_id=s["id"], salary_month=month_start(day),
                                     entry_type="bonus", amount_paise=300000, paid_on=day, method="cash",
                                     expense_id=eid, note="Puja bonus")
    adv_staff = staff_rows[0]
    if len(months) >= 4:
        m = months[2]
        eid = expense("advance-1", m + timedelta(days=15), "Salary advance", 500000, "salary", staff=adv_staff["id"])
        T["salary_payments"].add(id=uid("adv", 1), staff_id=adv_staff["id"], salary_month=m, entry_type="advance",
                                 amount_paise=500000, paid_on=m + timedelta(days=15), method="cash", expense_id=eid)
        T["salary_payments"].add(id=uid("rec", 1), staff_id=adv_staff["id"], salary_month=months[3], entry_type="recovery",
                                 amount_paise=500000, paid_on=add_months(months[3], 1), method="cash", expense_id=None,
                                 note="Recovered from salary")

    # Fuel every 7–10 days per bus (I1/I2), odometer increasing (Phase 4.5)
    for v_i, (code, vid) in enumerate(route_bus.items()):
        day, odo = year_start + timedelta(days=rng.randint(0, 3)), 40000 + v_i * 15000
        while day <= as_of:
            litres = round(rng.uniform(25, 40), 2)
            rate = rng.randint(9150, 9450)  # paise per litre
            amount = int(round(litres * rate))
            odo += int(litres * rng.uniform(5.5, 7.0))  # ~6 km/l
            fid = uid("fuel", vid, day)
            eid = expense(f"fuel-{vid}-{day}", day, "Fuel", amount, "fuel", vehicle=vid)
            T["fuel_logs"].add(id=fid, vehicle_id=vid, route_id=route_ids[code], fill_date=day, litres=litres,
                               rate_paise=rate, amount_paise=amount, odometer_km=odo,
                               pump_name=rng.choice(["Demo Fuels", "Sample Petro"]), method="cash", expense_id=eid)
            day += timedelta(days=rng.randint(7, 10))

    # Manual expenses (H1)
    for m in months:
        for _ in range(rng.randint(2, 5)):
            category, lo, hi = rng.choice(EXPENSE_MANUAL)
            day = m + timedelta(days=rng.randint(0, 27))
            if day > as_of:
                continue
            expense(f"manual-{m}-{len(T['expenses'].rows)}", day, category, rng.randint(lo // 100, hi // 100) * 100,
                    "manual", vehicle=rng.choice(list(route_bus.values())), note="Demo expense")

    # Reminders for students with old dues (C5/C6); parent "I've paid" waiting (D15) -------
    open_students = [sid for sid, rows in dues.items()
                     if any(d["status"] in ("due", "partly_paid") and d["month"] < month_start(as_of) for d in rows)]
    for sid in rng.sample(open_students, min(25, len(open_students))):
        owed = sum(d["amount"] - d["paid"] for d in dues[sid] if d["status"] in ("due", "partly_paid"))
        when = ts(as_of - timedelta(days=rng.randint(1, 20)), rng, 10, 19)
        T["reminders"].add(id=uid("rem", sid), student_id=sid, sent_at=when, channel="whatsapp",
                           due_paise_at_send=owed, message="Demo reminder: bus fee due")
    for k, sid in enumerate(rng.sample(open_students, min(3, len(open_students)))):
        owed = next(d["amount"] - d["paid"] for d in dues[sid] if d["status"] in ("due", "partly_paid"))
        while (utr := str(rng.randint(10**11, 10**12 - 1))) in used_utrs:
            pass
        used_utrs.add(utr)
        T["parent_submissions"].add(id=uid("sub", k), student_id=sid, amount_paise=owed, utr=utr,
                                    note="Paid by UPI", submitted_at=ts(as_of, rng, 7, 9))

    # Assemble --------------------------------------------------------------------------
    counts = ", ".join(f"{t.name} {len(t.rows)}" for t in T.values())
    header = f"""-- =============================================================================
-- supabase/seed.sql — SYNTHETIC demo data. Generated; do not edit by hand.
--   python scripts/synthetic_data/generate_seed.py --seed {seed} --as-of {as_of.isoformat()}
-- No real people, phones or vehicles. Phones start 00000; registrations WB00 D xxxx.
-- {counts}
-- =============================================================================
begin;

-- Refuse to run on a database that already has students (protects real data).
do $$
begin
  if exists (select 1 from public.students) then
    raise exception 'seed.sql: public.students is not empty; refusing to load demo data';
  end if;
end $$;

"""
    body = "\n".join(t.render() for t in T.values() if t.rows)
    return header + body + "\ncommit;\n"


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--seed", type=int, default=42)
    ap.add_argument("--as-of", type=date.fromisoformat, default=date(2026, 12, 20),
                    help="last day of data (default 2026-12-20; fixed so the output is stable)")
    ap.add_argument("--out", default=str(Path(__file__).resolve().parents[2] / "supabase" / "seed.sql"),
                    help="output path, or - for stdout")
    args = ap.parse_args()

    text = generate(args.seed, args.as_of)
    if args.out == "-":
        sys.stdout.buffer.write(text.encode("utf-8"))  # Bengali text; don't rely on the console code page
    else:
        Path(args.out).write_text(text, encoding="utf-8", newline="\n")
        print(f"wrote {args.out} ({len(text.encode()) // 1024} KiB)", file=sys.stderr)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
