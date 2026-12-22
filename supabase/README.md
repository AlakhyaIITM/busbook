# supabase

- `migrations/`: SQL schema and row-level security policies, applied in order.
- `tests/`: SQL tests (raise on failure; run in a rolled-back transaction). CI runs them on every push.
- `seed.sql`: synthetic seed data only (P0-8). Never real student or parent data.

## Migrations

| File | Issue | What |
|---|---|---|
| `0001_initial_schema.sql` | P0-5 | The 24 tables from SPEC → Data model, enums, indexes, constraints, `updated_at` + audit triggers, no-delete triggers. RLS **enabled** on every table. |

| `0002_rls_policies.sql` | P0-6 | Row-level security for the 5 roles, `student_directory` view, parent search functions. |

### Who can see what (0002)

| Role | Reads | Writes |
|---|---|---|
| admin | everything | everything (hard deletes still blocked) |
| family | everything except `audit_log` and other logins | nothing |
| school | routes, stops, vehicles, academic years, `fee_dues`, `school_incentives`, `student_directory` (no phones/guardian/stop) | nothing |
| parent | only via `parent_find_students(q)` (3+ letters, max 10), `parent_student_dues(id)`, `parent_student_payments(id)` | insert a pending `parent_submissions` row (use `Prefer: return=minimal`; it can't read submissions back) |
| staff | own bus: its route's students (with phones), their dues, due-list issues, own staff row, own incentives | nothing |

`anon` has no table access at all. A login with no `users` row, or `is_active = false`, sees nothing.
Why the view/functions instead of plain policies: see `docs/DECISIONS.md` (D12).

### Rules baked into the schema

- Money is integer paise (`bigint`, columns end in `_paise`); months are a `month_date` domain (first of month).
- Duplicate UTRs are rejected (case- and space-insensitive; a voided payment frees its UTR).
- A UPI payment needs a UTR or a screenshot; a payment can only be allocated to its own student's months.
- One current receipt per payment and per receipt number; revisions keep the number.
- One incentive receiver per bus at any date (exclusion constraint).
- Students, fee history, dues, payments, receipts, submissions, due-list issues, incentives, expenses, fuel and
  salary rows cannot be hard-deleted.
- `audit_log` is append-only; every other table writes to it on insert/update/delete.

### Test locally (Docker)

```sh
docker run -d --name busbook-db -e POSTGRES_PASSWORD=postgres -p 54322:5432 supabase/postgres:17.12.0.012
export PGHOST=localhost PGPORT=54322 PGUSER=postgres PGPASSWORD=postgres
for f in supabase/migrations/*.sql; do psql -v ON_ERROR_STOP=1 -q -f "$f"; done
for f in supabase/tests/*.sql; do psql -v ON_ERROR_STOP=1 -q -f "$f"; done   # each ends with ALL ... TESTS PASSED
docker rm -f busbook-db
```

### Apply to the live project

Before applying: CI is green, and (once real data exists) a fresh backup has been taken. To roll back a
brand-new schema, drop and recreate the `public` schema objects; after real data exists, roll forward
with a new migration instead.


Supabase dashboard → SQL Editor → paste and run each file in order, or with the Supabase CLI:

```sh
supabase link --project-ref <ref>
supabase db push
```
