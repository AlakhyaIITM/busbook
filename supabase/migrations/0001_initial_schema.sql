-- =============================================================================
-- 0001_initial_schema.sql — P0-5: the 24 tables from docs/SPEC.md → Data model
-- =============================================================================
-- Conventions:
--   * Money is integer paise (bigint), columns end in _paise.
--   * Months are first-of-month `date`; instants are `timestamptz` (IST in the UI).
--   * RLS is ENABLED on every table here. No policies yet, so the API roles
--     (anon, authenticated) can read/write nothing until P0-6 adds role policies.
--   * Nothing is hard-deleted: voids/soft-deletes keep rows; key tables carry a
--     no-delete trigger. Every table is audited into audit_log.
--   * Derived figures (dues grid, daily register, P&L, incentive balances,
--     advance credit) are views in later migrations, not columns typed twice.
-- =============================================================================

-- Extensions --------------------------------------------------------------------
create extension if not exists pg_trgm with schema extensions;     -- B7 spelling-tolerant search
create extension if not exists btree_gist with schema extensions;  -- F1 non-overlapping receiver dates

-- Private schema for helper functions (not exposed through the Data API) --------
create schema if not exists private;
revoke all on schema private from public;

-- Enums -------------------------------------------------------------------------
create type public.user_role         as enum ('admin', 'family', 'school', 'parent', 'staff');
create type public.month_status      as enum ('due', 'partly_paid', 'paid', 'o', 'waived');
create type public.payment_method    as enum ('cash', 'upi', 'bank', 'cheque');
create type public.payment_source    as enum ('cash', 'screenshot', 'parent', 'import');
create type public.receipt_status    as enum ('active', 'revised', 'void');
create type public.service_type      as enum ('pickup', 'drop', 'both');
create type public.student_status    as enum ('active', 'left');
create type public.submission_status as enum ('pending', 'approved', 'rejected');
create type public.staff_role        as enum ('driver', 'conductor', 'attendant', 'helper', 'other');
create type public.vehicle_doc_type  as enum ('tax', 'insurance', 'pucc', 'fitness', 'permit', 'rc', 'other');
create type public.vehicle_log_type  as enum ('service', 'tyre', 'battery', 'repair', 'breakdown', 'fine', 'odometer');
create type public.salary_entry_type as enum ('salary', 'advance', 'recovery', 'bonus');
create type public.reminder_channel  as enum ('whatsapp', 'call', 'sms');
create type public.expense_source    as enum ('manual', 'fuel', 'salary', 'staff_incentive', 'school_incentive');
create type public.incentive_entry   as enum ('earned', 'paid', 'adjustment');
create type public.school_incentive_entry as enum ('accrual', 'payment', 'adjustment');

-- Helper: first-of-month check is repeated, so a domain keeps it in one place.
create domain public.month_date as date
  check (value = date_trunc('month', value)::date);

-- =============================================================================
-- 1. academic_years
-- =============================================================================
create table public.academic_years (
  id                uuid primary key default gen_random_uuid(),
  label             text not null unique check (label ~ '^\d{4}-\d{2}$'),  -- '2026-27'
  start_date        date not null,
  end_date          date not null,
  is_current        boolean not null default false,
  receipt_prefix    text not null default 'SA',          -- Q4: SA/2026-27/NNNN
  receipt_start_no  integer not null default 1 check (receipt_start_no > 0),  -- 953 for 2026-27 import
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  check (end_date > start_date)
);
create unique index academic_years_one_current on public.academic_years (is_current) where is_current;

-- =============================================================================
-- 2. routes
-- =============================================================================
create table public.routes (
  id          uuid primary key default gen_random_uuid(),
  code        text not null unique check (code = upper(btrim(code)) and code <> ''),  -- 5A, 5B, 7A, 7B, 11A
  name        text,
  is_active   boolean not null default true,
  notes       text,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

-- =============================================================================
-- 3. stops
-- =============================================================================
create table public.stops (
  id           uuid primary key default gen_random_uuid(),
  route_id     uuid not null references public.routes (id),
  name         text not null check (btrim(name) <> ''),
  seq          integer not null check (seq > 0),
  pickup_time  time,
  drop_time    time,
  lat          numeric(9, 6) check (lat between -90 and 90),    -- Phase 4.7 route optimisation
  lng          numeric(9, 6) check (lng between -180 and 180),
  is_active    boolean not null default true,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  unique (route_id, seq) deferrable initially deferred,  -- lets a reorder swap seq in one transaction
  unique (route_id, name)
);

-- =============================================================================
-- 4. vehicles
-- =============================================================================
create table public.vehicles (
  id            uuid primary key default gen_random_uuid(),
  registration  text not null unique check (registration = upper(btrim(registration)) and registration <> ''),
  chassis_no    text,
  engine_no     text,
  model         text,
  seats         smallint check (seats > 0),
  route_id      uuid references public.routes (id),  -- current route; dated swaps (J6) come later
  is_stepney    boolean not null default false,
  is_active     boolean not null default true,
  notes         text,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);
create index vehicles_route_id_idx on public.vehicles (route_id);

-- =============================================================================
-- 5. staff
-- =============================================================================
create table public.staff (
  id                   uuid primary key default gen_random_uuid(),
  name                 text not null check (btrim(name) <> ''),
  name_bn              text,
  role                 public.staff_role not null,
  phone1               text,
  phone2               text,
  monthly_salary_paise bigint not null default 0 check (monthly_salary_paise >= 0),
  vehicle_id           uuid references public.vehicles (id),
  route_id             uuid references public.routes (id),
  licence_no           text,
  licence_expires_on   date,
  id_proof             text,
  police_verified_on   date,
  joined_on            date,
  left_on              date,
  is_active            boolean not null default true,
  notes                text,
  created_at           timestamptz not null default now(),
  updated_at           timestamptz not null default now(),
  check (left_on is null or joined_on is null or left_on >= joined_on)
);
create index staff_vehicle_id_idx on public.staff (vehicle_id);
create index staff_route_id_idx on public.staff (route_id);

-- =============================================================================
-- 6. users — one row per Supabase Auth login; role drives RLS (P0-6)
-- =============================================================================
create table public.users (
  id            uuid primary key references auth.users (id) on delete cascade,
  role          public.user_role not null,
  display_name  text not null,
  staff_id      uuid unique references public.staff (id),
  is_active     boolean not null default true,  -- Q5: disable a login without touching others
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  check ((role = 'staff') = (staff_id is not null))
);

-- =============================================================================
-- 7. expenses — every rupee out; fuel/salary/incentive payouts post here
--    automatically (source <> 'manual'), never typed twice.
-- =============================================================================
create table public.expenses (
  id              uuid primary key default gen_random_uuid(),
  expense_date    date not null default (now() at time zone 'Asia/Kolkata')::date,
  category        text not null check (btrim(category) <> ''),  -- H4 editable categories
  amount_paise    bigint not null check (amount_paise > 0),
  method          public.payment_method not null default 'cash',
  vehicle_id      uuid references public.vehicles (id),
  staff_id        uuid references public.staff (id),
  vendor          text,
  note            text,
  bill_photo_path text,                -- Supabase Storage object path
  source          public.expense_source not null default 'manual',
  created_by      uuid references public.users (id) default auth.uid(),
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  deleted_at      timestamptz,
  delete_reason   text
);
create index expenses_date_idx on public.expenses (expense_date) where deleted_at is null;
create index expenses_vehicle_id_idx on public.expenses (vehicle_id);
create index expenses_staff_id_idx on public.expenses (staff_id);
create index expenses_created_by_idx on public.expenses (created_by);

-- =============================================================================
-- 8. vehicle_documents
-- =============================================================================
create table public.vehicle_documents (
  id           uuid primary key default gen_random_uuid(),
  vehicle_id   uuid not null references public.vehicles (id),
  doc_type     public.vehicle_doc_type not null,
  doc_number   text,
  issued_on    date,
  expires_on   date,
  photo_path   text,
  notes        text,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  deleted_at   timestamptz,
  check (expires_on is null or issued_on is null or expires_on >= issued_on)
);
create index vehicle_documents_vehicle_id_idx on public.vehicle_documents (vehicle_id);
create index vehicle_documents_expiry_idx on public.vehicle_documents (expires_on) where deleted_at is null;

-- =============================================================================
-- 9. vehicle_logs — service, tyre, repair, breakdown, fine, odometer.
--    Any cost lives in expenses (expense_id), not here.
-- =============================================================================
create table public.vehicle_logs (
  id             uuid primary key default gen_random_uuid(),
  vehicle_id     uuid not null references public.vehicles (id),
  log_type       public.vehicle_log_type not null,
  log_date       date not null default (now() at time zone 'Asia/Kolkata')::date,
  odometer_km    integer check (odometer_km >= 0),
  description    text,
  next_due_date  date,
  next_due_km    integer check (next_due_km >= 0),
  expense_id     uuid unique references public.expenses (id),
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  deleted_at     timestamptz
);
create index vehicle_logs_vehicle_date_idx on public.vehicle_logs (vehicle_id, log_date);

-- =============================================================================
-- 10. incentive_receivers — exactly one receiver per bus at any date (F1)
-- =============================================================================
create table public.incentive_receivers (
  id          uuid primary key default gen_random_uuid(),
  vehicle_id  uuid not null references public.vehicles (id),
  staff_id    uuid not null references public.staff (id),
  valid_from  date not null,
  valid_to    date,  -- null = still current
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  check (valid_to is null or valid_to >= valid_from),
  constraint incentive_receivers_no_overlap
    exclude using gist (vehicle_id with =, daterange(valid_from, valid_to, '[]') with &&)
);
create index incentive_receivers_staff_id_idx on public.incentive_receivers (staff_id);

-- =============================================================================
-- 11. students
-- =============================================================================
create table public.students (
  id               uuid primary key default gen_random_uuid(),
  name_en          text not null check (btrim(name_en) <> ''),
  name_bn          text,
  class            text,
  section          text,
  roll_no          text,
  guardian_name    text,
  phone1           text,
  phone2           text,
  route_id         uuid references public.routes (id),
  stop_id          uuid references public.stops (id),
  service_type     public.service_type not null default 'both',
  status           public.student_status not null default 'active',
  start_month      public.month_date not null,
  prorate_first_month_paise bigint check (prorate_first_month_paise >= 0),  -- B3; null = full fee
  left_from_month  public.month_date,
  left_reason      text,  -- Phase 4 churn analysis
  notes            text,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  check ((status = 'left') = (left_from_month is not null)),
  check (left_from_month is null or left_from_month >= start_month)
);
create index students_route_id_idx on public.students (route_id);
create index students_stop_id_idx on public.students (stop_id);
create index students_name_trgm_idx on public.students using gin (name_en extensions.gin_trgm_ops);
create index students_phone1_idx on public.students (phone1);
create index students_phone2_idx on public.students (phone2);

-- =============================================================================
-- 12. fee_history — fee from a month; past months never change (N1)
-- =============================================================================
create table public.fee_history (
  id                 uuid primary key default gen_random_uuid(),
  student_id         uuid not null references public.students (id),
  effective_month    public.month_date not null,
  monthly_fee_paise  bigint not null check (monthly_fee_paise >= 0),
  reason             text,
  created_by         uuid references public.users (id) default auth.uid(),
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now(),
  unique (student_id, effective_month)
);
create index fee_history_created_by_idx on public.fee_history (created_by);

-- =============================================================================
-- 13. fee_dues — one row per student per month (R1). Paid / partly paid is
--     driven by payment_allocations; 'o' and 'waived' are set by Admin.
-- =============================================================================
create table public.fee_dues (
  id                uuid primary key default gen_random_uuid(),
  student_id        uuid not null references public.students (id),
  academic_year_id  uuid not null references public.academic_years (id),
  month             public.month_date not null,
  amount_paise      bigint not null check (amount_paise >= 0),
  status            public.month_status not null default 'due',
  status_reason     text,  -- reason code for 'o' / 'waived' (Phase 4)
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  unique (student_id, month),
  unique (id, student_id),  -- target for payment_allocations' same-student FK
  check (status <> 'o' or amount_paise = 0)
);
create index fee_dues_year_month_idx on public.fee_dues (academic_year_id, month);
create index fee_dues_open_idx on public.fee_dues (student_id, month) where status in ('due', 'partly_paid');

-- =============================================================================
-- 14. payments — THE single record of money in. Advance credit = amount minus
--     allocations (derived). Voids keep the row.
-- =============================================================================
create table public.payments (
  id                     uuid primary key default gen_random_uuid(),
  student_id             uuid not null references public.students (id),
  academic_year_id       uuid not null references public.academic_years (id),
  paid_at                timestamptz not null default now(),  -- exact time: Phase 4.3 days-late
  amount_paise           bigint not null check (amount_paise > 0),
  method                 public.payment_method not null,
  utr                    text check (utr is null or btrim(utr) <> ''),
  reference              text,             -- cheque no., bank ref
  screenshot_path        text,             -- D7 proof
  screenshot_extraction  jsonb,            -- D5/4.2: what OCR/LLM read, kept as labelled data
  source                 public.payment_source not null,
  note                   text,
  created_by             uuid references public.users (id) default auth.uid(),
  created_at             timestamptz not null default now(),
  updated_at             timestamptz not null default now(),
  voided_at              timestamptz,
  void_reason            text,
  check ((voided_at is null) = (void_reason is null)),
  check (method <> 'upi' or source = 'import' or utr is not null or screenshot_path is not null),
  unique (id, student_id)  -- target for payment_allocations' same-student FK
);
-- D6: the same UTR cannot be recorded twice (a voided payment frees its UTR for re-entry).
create unique index payments_utr_unique on public.payments (upper(btrim(utr)))
  where utr is not null and voided_at is null;
create index payments_student_paid_at_idx on public.payments (student_id, paid_at);
create index payments_paid_at_idx on public.payments (paid_at);
create index payments_year_idx on public.payments (academic_year_id);
create index payments_created_by_idx on public.payments (created_by);

-- =============================================================================
-- 15. payment_allocations — which payment paid how much of which month (D2/D3)
-- =============================================================================
create table public.payment_allocations (
  id            uuid primary key default gen_random_uuid(),
  payment_id    uuid not null,
  fee_due_id    uuid not null,
  student_id    uuid not null references public.students (id),
  amount_paise  bigint not null check (amount_paise > 0),
  is_manual     boolean not null default false,  -- D3 admin override of the split
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  unique (payment_id, fee_due_id),
  -- A payment can only pay its own student's months (siblings get separate payments, D3 decision).
  foreign key (payment_id, student_id) references public.payments (id, student_id),
  foreign key (fee_due_id, student_id) references public.fee_dues (id, student_id)
);
create index payment_allocations_fee_due_id_idx on public.payment_allocations (fee_due_id, student_id);
create index payment_allocations_student_id_idx on public.payment_allocations (student_id);

-- =============================================================================
-- 16. receipts — one series per year; edits add a 'revised' version with the
--     same number; voids are kept with a reason.
-- =============================================================================
create table public.receipts (
  id                uuid primary key default gen_random_uuid(),
  payment_id        uuid not null references public.payments (id),
  academic_year_id  uuid not null references public.academic_years (id),
  receipt_no        integer not null check (receipt_no > 0),  -- shown as SA/2026-27/0953
  version           smallint not null default 1 check (version > 0),
  status            public.receipt_status not null default 'active',
  pdf_path          text,
  issued_at         timestamptz not null default now(),
  void_reason       text,
  created_by        uuid references public.users (id) default auth.uid(),
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  unique (academic_year_id, receipt_no, version),
  check ((status = 'void') = (void_reason is not null))
);
-- At most one current (non-superseded) version per receipt number.
create unique index receipts_one_current on public.receipts (academic_year_id, receipt_no)
  where status <> 'revised';
-- One current receipt per payment (one receipt per student per payment; revisions keep history).
create unique index receipts_one_current_per_payment on public.receipts (payment_id)
  where status <> 'revised';
create index receipts_created_by_idx on public.receipts (created_by);

-- =============================================================================
-- 17. parent_submissions — "I've paid" claims awaiting approval (O5/D15)
-- =============================================================================
create table public.parent_submissions (
  id               uuid primary key default gen_random_uuid(),
  student_id       uuid not null references public.students (id),
  amount_paise     bigint not null check (amount_paise > 0),
  utr              text,
  screenshot_path  text,
  note             text,
  status           public.submission_status not null default 'pending',
  payment_id       uuid unique references public.payments (id),  -- set on approval
  submitted_by     uuid references public.users (id) default auth.uid(),
  submitted_at     timestamptz not null default now(),
  reviewed_by      uuid references public.users (id),
  reviewed_at      timestamptz,
  reject_reason    text,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  check (utr is not null or screenshot_path is not null),
  check (status <> 'approved' or payment_id is not null),
  check (status <> 'rejected' or reject_reason is not null)
);
create index parent_submissions_student_id_idx on public.parent_submissions (student_id);
create index parent_submissions_pending_idx on public.parent_submissions (submitted_at) where status = 'pending';
create index parent_submissions_submitted_by_idx on public.parent_submissions (submitted_by);
create index parent_submissions_reviewed_by_idx on public.parent_submissions (reviewed_by);

-- =============================================================================
-- 18. due_list_issues — bus + month + when issued. The FIRST issue of a month
--     starts staff-incentive eligibility; re-issues (E6) add rows.
-- =============================================================================
create table public.due_list_issues (
  id          uuid primary key default gen_random_uuid(),
  vehicle_id  uuid not null references public.vehicles (id),
  month       public.month_date not null,
  issued_at   timestamptz not null default now(),
  pdf_path    text,
  issued_by   uuid references public.users (id) default auth.uid(),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
create index due_list_issues_vehicle_month_idx on public.due_list_issues (vehicle_id, month, issued_at);
create index due_list_issues_issued_by_idx on public.due_list_issues (issued_by);

-- =============================================================================
-- 19. staff_incentives — 10% ledger: 'earned' rows per payment (current-month
--     part only), 'paid' rows post an expense, 'adjustment' with reason (F6).
--     Balance = earned + adjustments - paid (a view).
-- =============================================================================
create table public.staff_incentives (
  id                     uuid primary key default gen_random_uuid(),
  incentive_receiver_id  uuid not null references public.incentive_receivers (id),
  month                  public.month_date not null,
  entry_type             public.incentive_entry not null,
  payment_id             uuid references public.payments (id),
  base_paise             bigint check (base_paise >= 0),  -- current-month fee portion the 10% is on
  amount_paise           bigint not null,                 -- signed only for adjustments
  expense_id             uuid unique references public.expenses (id),
  reason                 text,
  created_at             timestamptz not null default now(),
  updated_at             timestamptz not null default now(),
  check (entry_type <> 'earned' or (payment_id is not null and base_paise is not null and amount_paise >= 0)),
  check (entry_type <> 'paid' or (amount_paise > 0 and payment_id is null)),
  check (entry_type <> 'adjustment' or reason is not null)
);
create unique index staff_incentives_one_earned_per_payment
  on public.staff_incentives (payment_id, incentive_receiver_id) where entry_type = 'earned';
create index staff_incentives_receiver_month_idx on public.staff_incentives (incentive_receiver_id, month);

-- =============================================================================
-- 20. school_incentives — 5% ledger, May–March. One 'accrual' per month;
--     'payment' rows post an expense. Balance carries across years (a view).
-- =============================================================================
create table public.school_incentives (
  id                uuid primary key default gen_random_uuid(),
  academic_year_id  uuid not null references public.academic_years (id),
  month             public.month_date not null,
  entry_type        public.school_incentive_entry not null,
  revenue_paise     bigint check (revenue_paise >= 0),  -- fees collected that month (accruals)
  rate_bp           integer check (rate_bp between 0 and 10000),  -- basis points; 500 = 5%
  amount_paise      bigint not null,
  expense_id        uuid unique references public.expenses (id),
  note              text,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  check (entry_type <> 'accrual' or (revenue_paise is not null and rate_bp is not null and amount_paise >= 0
                                     and extract(month from month) <> 4)),
  check (entry_type <> 'payment' or amount_paise > 0),
  check (entry_type <> 'adjustment' or note is not null)
);
create unique index school_incentives_one_accrual_per_month
  on public.school_incentives (month) where entry_type = 'accrual';
create index school_incentives_year_idx on public.school_incentives (academic_year_id);

-- =============================================================================
-- 21. fuel_logs — posts to expenses automatically (I2) via expense_id
-- =============================================================================
create table public.fuel_logs (
  id                uuid primary key default gen_random_uuid(),
  vehicle_id        uuid not null references public.vehicles (id),
  route_id          uuid references public.routes (id),
  fill_date         date not null default (now() at time zone 'Asia/Kolkata')::date,
  litres            numeric(8, 2) not null check (litres > 0),
  rate_paise        bigint not null check (rate_paise > 0),  -- per litre
  amount_paise      bigint not null check (amount_paise > 0),
  odometer_km       integer check (odometer_km >= 0),       -- Phase 4.5 anomaly detection
  pump_name         text,
  method            public.payment_method not null default 'cash',
  expense_id        uuid unique references public.expenses (id),
  note              text,
  created_by        uuid references public.users (id) default auth.uid(),
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  deleted_at        timestamptz
);
create index fuel_logs_vehicle_date_idx on public.fuel_logs (vehicle_id, fill_date);
create index fuel_logs_route_id_idx on public.fuel_logs (route_id);
create index fuel_logs_created_by_idx on public.fuel_logs (created_by);

-- =============================================================================
-- 22. salary_payments — salary / advance / recovery / bonus. Money paid out
--     (salary, advance, bonus) posts to expenses via expense_id.
-- =============================================================================
create table public.salary_payments (
  id            uuid primary key default gen_random_uuid(),
  staff_id      uuid not null references public.staff (id),
  salary_month  public.month_date not null,
  entry_type    public.salary_entry_type not null default 'salary',
  amount_paise  bigint not null check (amount_paise > 0),
  paid_on       date not null default (now() at time zone 'Asia/Kolkata')::date,
  method        public.payment_method not null default 'cash',
  expense_id    uuid unique references public.expenses (id),
  note          text,
  created_by    uuid references public.users (id) default auth.uid(),
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  deleted_at    timestamptz,
  check (entry_type <> 'recovery' or expense_id is null)  -- a recovery is money back, not an expense
);
create index salary_payments_staff_month_idx on public.salary_payments (staff_id, salary_month);
create index salary_payments_created_by_idx on public.salary_payments (created_by);

-- =============================================================================
-- 23. reminders — C5/C6, and Phase 4 "did payment follow?"
-- =============================================================================
create table public.reminders (
  id                  uuid primary key default gen_random_uuid(),
  student_id          uuid not null references public.students (id),
  sent_at             timestamptz not null default now(),
  channel             public.reminder_channel not null default 'whatsapp',
  due_paise_at_send   bigint check (due_paise_at_send >= 0),
  message             text,
  sent_by             uuid references public.users (id) default auth.uid(),
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now()
);
create index reminders_student_sent_idx on public.reminders (student_id, sent_at);
create index reminders_sent_by_idx on public.reminders (sent_by);

-- =============================================================================
-- 24. audit_log — who, what, when, old value, new value. Append-only.
--     Holds full row copies (incl. phone numbers): P0-6 must make it admin-only.
-- =============================================================================
create table public.audit_log (
  id           bigint generated always as identity primary key,
  occurred_at  timestamptz not null default now(),
  actor        uuid,  -- auth.uid(); null for jobs using the service role
  table_name   text not null,
  record_id    uuid,
  action       text not null check (action in ('INSERT', 'UPDATE', 'DELETE')),
  old_data     jsonb,
  new_data     jsonb
);
create index audit_log_record_idx on public.audit_log (table_name, record_id, occurred_at);
create index audit_log_actor_idx on public.audit_log (actor, occurred_at);

-- =============================================================================
-- Trigger functions (private schema)
-- =============================================================================
create function private.set_updated_at()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

-- Writes audit rows even though API roles get no direct INSERT on audit_log.
-- SECURITY DEFINER is deliberate and safe here: it lives in the unexposed
-- private schema, is only callable as a trigger, and only appends to audit_log.
create function private.audit_row()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.audit_log (actor, table_name, record_id, action, old_data, new_data)
  values (
    auth.uid(),
    tg_table_name,
    coalesce(new.id, old.id),
    tg_op,
    case when tg_op in ('UPDATE', 'DELETE') then to_jsonb(old) end,
    case when tg_op in ('INSERT', 'UPDATE') then to_jsonb(new) end
  );
  return coalesce(new, old);
end;
$$;

create function private.prevent_delete()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  raise exception 'Rows in %.% are never hard-deleted; void or soft-delete instead', tg_table_schema, tg_table_name
    using errcode = 'restrict_violation';
end;
$$;

create function private.prevent_audit_change()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  raise exception 'audit_log is append-only' using errcode = 'restrict_violation';
end;
$$;

revoke all on all functions in schema private from public;

-- =============================================================================
-- Attach triggers and ENABLE RLS on every table
-- =============================================================================
do $$
declare
  t text;
  business_tables text[] := array[
    'academic_years', 'routes', 'stops', 'vehicles', 'staff', 'users', 'expenses',
    'vehicle_documents', 'vehicle_logs', 'incentive_receivers', 'students', 'fee_history',
    'fee_dues', 'payments', 'payment_allocations', 'receipts', 'parent_submissions',
    'due_list_issues', 'staff_incentives', 'school_incentives', 'fuel_logs',
    'salary_payments', 'reminders'
  ];
  no_delete_tables text[] := array[
    'students', 'fee_history', 'fee_dues', 'payments', 'receipts', 'parent_submissions',
    'due_list_issues', 'staff_incentives', 'school_incentives', 'expenses', 'fuel_logs',
    'salary_payments'
  ];
begin
  foreach t in array business_tables loop
    execute format('alter table public.%I enable row level security', t);
    execute format(
      'create trigger set_updated_at before update on public.%I
         for each row execute function private.set_updated_at()', t);
    execute format(
      'create trigger audit_row after insert or update or delete on public.%I
         for each row execute function private.audit_row()', t);
  end loop;

  foreach t in array no_delete_tables loop
    execute format(
      'create trigger prevent_delete before delete on public.%I
         for each row execute function private.prevent_delete()', t);
  end loop;
end;
$$;

alter table public.audit_log enable row level security;
create trigger audit_log_append_only before update or delete on public.audit_log
  for each row execute function private.prevent_audit_change();

-- No policies are created here on purpose: with RLS enabled and no policy,
-- anon/authenticated see and change nothing. P0-6 adds per-role policies.
