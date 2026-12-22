# supabase

- `migrations/`: SQL schema and row-level security policies, applied in order.
- `seed.sql`: synthetic seed data only (P0-8). Never real student or parent data.

## Migrations

| File | Issue | What |
|---|---|---|
| `0001_initial_schema.sql` | P0-5 | The 24 tables from SPEC → Data model, enums, indexes, constraints, `updated_at` + audit triggers, no-delete triggers. RLS **enabled** on every table, **no policies yet**. |

Until P0-6 adds per-role policies, the API roles (`anon`, `authenticated`) can read and write nothing: only the
service role / SQL editor can. That is intentional.

### Rules baked into the schema

- Money is integer paise (`bigint`, columns end in `_paise`); months are a `month_date` domain (first of month).
- Duplicate UTRs are rejected (case- and space-insensitive; a voided payment frees its UTR).
- One incentive receiver per bus at any date (exclusion constraint).
- One current version per receipt number; revisions keep the number.
- Students, dues, payments, receipts, submissions, incentives, expenses, fuel and salary rows cannot be hard-deleted.
- `audit_log` is append-only; every other table writes to it on insert/update/delete.

### Apply

Supabase dashboard → SQL Editor → paste and run each file in order, or with the Supabase CLI:

```sh
supabase link --project-ref <ref>
supabase db push
```
