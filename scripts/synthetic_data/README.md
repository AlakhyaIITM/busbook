# scripts/synthetic_data

Generates `supabase/seed.sql`: realistic but entirely **fake** data for the demo deployment and tests.
No real people, phone numbers or vehicles: phones start `00000`, registrations are `WB00 D xxxx`.

```sh
python scripts/synthetic_data/generate_seed.py                    # writes supabase/seed.sql
python scripts/synthetic_data/generate_seed.py --seed 7 --as-of 2026-12-20 --out -   # to stdout
```

Standard library only (Python 3.10+). The same `--seed` and `--as-of` always give the same file; CI fails if
`supabase/seed.sql` is out of date, so rerun the script after changing it.

## What it contains (seed 42, as of 2026-12-20)

180 students on 5 routes (5A, 5B, 7A, 7B, 11A), 5 buses + a stepney, 10 staff, about 1,200 payments
(Apr → Dec) and about 420 expenses. Payment habits are mixed (punctual, two months at a time, late, partial,
defaulters), so the demo has Paid, Partly paid, Due, O and Waived months, advance credit and void receipts.

The data obeys the business rules in `docs/SPEC.md`, and `check_seed.sql` proves it after loading:

- payments fill the oldest open month first; every month's status matches its allocations
- one receipt per payment, numbered 1..N; voided payments keep a VOID receipt and allocate nothing
- staff incentive = 10% of the current-month part, only after that bus's due list was issued
- school incentive = 5% of each month's collections, May → March
- every fuel, salary and incentive payout has exactly one matching expense

## Loading

`seed.sql` refuses to run if `public.students` already has rows. Load it only into a **local or demo**
database, never the production project:

```sh
psql "$DEMO_DB_URL" -v ON_ERROR_STOP=1 -f supabase/seed.sql
psql "$DEMO_DB_URL" -v ON_ERROR_STOP=1 -f scripts/synthetic_data/check_seed.sql   # SEED CHECKS PASSED
```

It creates no logins: add demo users in Supabase Auth, then a matching `public.users` row with a role.
