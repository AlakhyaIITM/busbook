-- =============================================================================
-- 0002_rls_policies.sql — P0-6: row-level security for the 5 roles
-- =============================================================================
-- Roles come from public.users.role (never from user-editable JWT metadata).
-- A login with no users row, or with is_active = false, gets nothing.
--
--   admin   everything, read and write
--   family  read everything except the audit log and the logins list
--   school  routes, stops, vehicles, academic years, dues, its own 5% ledger,
--           and students through public.student_directory (no phones/guardian/stop)
--   parent  nothing on base tables; search + dues + history only through the
--           parent_* functions below; may insert "I've paid" submissions
--   staff   own bus only: its route's students (with phones), their dues,
--           due-list issues, own staff row, own incentive ledger
--
-- Column privacy (phones, guardian, stop) cannot be done with RLS alone, because
-- every login shares the `authenticated` Postgres role. Base tables therefore stay
-- closed to school/parent, and they read through a view or functions that return
-- only safe columns (see docs/DECISIONS.md, D12).
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Lock down: anon gets nothing; private helpers are not callable by default
-- -----------------------------------------------------------------------------
revoke all on all tables in schema public from anon;
revoke all on all sequences in schema public from anon;
alter default privileges in schema public revoke all on tables from anon;
alter default privileges in schema public revoke all on sequences from anon;
alter default privileges in schema public revoke execute on functions from public;
alter default privileges in schema private revoke execute on functions from public;

-- Policies call helpers in `private`, so signed-in users need USAGE on it.
-- `private` is not exposed through the Data API, so this does not publish anything.
grant usage on schema private to authenticated;

-- -----------------------------------------------------------------------------
-- 2. Role helpers (SECURITY DEFINER so they can read users/staff without
--    recursing through RLS; they only ever return facts about the caller)
-- -----------------------------------------------------------------------------
create function private.my_role()
returns public.user_role
language sql
stable
security definer
set search_path = ''
as $$
  select u.role from public.users u where u.id = auth.uid() and u.is_active
$$;

create function private.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(private.my_role() = 'admin', false)
$$;

-- admin + family: the "see everything" roles
create function private.reads_all()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(private.my_role() in ('admin', 'family'), false)
$$;

create function private.has_role(r public.user_role)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(private.my_role() = r, false)
$$;

-- Staff login → staff row → current bus → that bus's route
create function private.my_staff_id()
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select u.staff_id from public.users u
  where u.id = auth.uid() and u.is_active and u.role = 'staff'
$$;

create function private.my_vehicle_id()
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select s.vehicle_id from public.staff s
  where s.id = private.my_staff_id() and s.is_active
$$;

create function private.my_route_id()
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select v.route_id from public.vehicles v where v.id = private.my_vehicle_id()
$$;

revoke all on function
  private.my_role(), private.is_admin(), private.reads_all(), private.has_role(public.user_role),
  private.my_staff_id(), private.my_vehicle_id(), private.my_route_id()
from public, anon;
grant execute on function
  private.my_role(), private.is_admin(), private.reads_all(), private.has_role(public.user_role),
  private.my_staff_id(), private.my_vehicle_id(), private.my_route_id()
to authenticated;

-- -----------------------------------------------------------------------------
-- 3. Admin: full access on every table. Family: read every table except
--    users and audit_log. (Hard deletes are still blocked by triggers.)
--    Helpers are wrapped in (select …) so Postgres evaluates them once per query.
-- -----------------------------------------------------------------------------
do $$
declare
  t text;
  all_tables text[] := array[
    'academic_years', 'routes', 'stops', 'vehicles', 'staff', 'users', 'expenses',
    'vehicle_documents', 'vehicle_logs', 'incentive_receivers', 'students', 'fee_history',
    'fee_dues', 'payments', 'payment_allocations', 'receipts', 'parent_submissions',
    'due_list_issues', 'staff_incentives', 'school_incentives', 'fuel_logs',
    'salary_payments', 'reminders'
  ];
begin
  foreach t in array all_tables loop
    execute format(
      'create policy admin_all on public.%I for all to authenticated
         using ((select private.is_admin())) with check ((select private.is_admin()))', t);
    if t <> 'users' then
      execute format(
        'create policy family_read on public.%I for select to authenticated
           using ((select private.has_role(''family'')))', t);
    end if;
  end loop;
end;
$$;

-- audit_log: admin read only. Rows are written by the audit trigger (definer).
create policy admin_read on public.audit_log for select to authenticated
  using ((select private.is_admin()));

-- Every active login can read its own users row (to know its role in the UI).
create policy own_row_read on public.users for select to authenticated
  using (id = (select auth.uid()) and is_active);

-- -----------------------------------------------------------------------------
-- 4. School: non-sensitive reference data, dues, and its own 5% ledger
-- -----------------------------------------------------------------------------
create policy school_read on public.academic_years for select to authenticated
  using ((select private.has_role('school')));
create policy school_read on public.routes for select to authenticated
  using ((select private.has_role('school')));
create policy school_read on public.stops for select to authenticated
  using ((select private.has_role('school')));
create policy school_read on public.vehicles for select to authenticated
  using ((select private.has_role('school')));
create policy school_read on public.fee_dues for select to authenticated
  using ((select private.has_role('school')));
create policy school_read on public.school_incentives for select to authenticated
  using ((select private.has_role('school')));

-- -----------------------------------------------------------------------------
-- 5. Parent: may only INSERT a pending "I've paid" claim. It cannot read
--    submissions back (one shared login would expose other families' UTRs),
--    so the app inserts with Prefer: return=minimal.
-- -----------------------------------------------------------------------------
create policy parent_insert on public.parent_submissions for insert to authenticated
  with check (
    (select private.has_role('parent'))
    and submitted_by = (select auth.uid())
    and status = 'pending'
    and payment_id is null
    and reviewed_by is null
    and reviewed_at is null
    and reject_reason is null
  );

-- -----------------------------------------------------------------------------
-- 6. Staff (future logins): own bus only
-- -----------------------------------------------------------------------------
create policy staff_own_row on public.staff for select to authenticated
  using (id = (select private.my_staff_id()));
create policy staff_own_bus on public.vehicles for select to authenticated
  using (id = (select private.my_vehicle_id()));
create policy staff_own_route on public.routes for select to authenticated
  using (id = (select private.my_route_id()));
create policy staff_own_route on public.stops for select to authenticated
  using (route_id = (select private.my_route_id()));
create policy staff_own_route on public.students for select to authenticated
  using (route_id = (select private.my_route_id()));
create policy staff_own_route on public.fee_dues for select to authenticated
  using (student_id in (
    select s.id from public.students s where s.route_id = (select private.my_route_id())));
create policy staff_own_bus on public.due_list_issues for select to authenticated
  using (vehicle_id = (select private.my_vehicle_id()));
create policy staff_own_receiver on public.incentive_receivers for select to authenticated
  using (staff_id = (select private.my_staff_id()));
create policy staff_own_incentive on public.staff_incentives for select to authenticated
  using (incentive_receiver_id in (
    select r.id from public.incentive_receivers r where r.staff_id = (select private.my_staff_id())));

-- -----------------------------------------------------------------------------
-- 7. School's student list: safe columns only.
--    Runs with the view owner's rights (bypasses students' RLS on purpose) and
--    filters by role itself; security_barrier stops predicates leaking rows.
-- -----------------------------------------------------------------------------
create view public.student_directory
with (security_barrier = true)
as
select
  s.id, s.name_en, s.name_bn, s.class, s.section, s.roll_no,
  s.route_id, r.code as route_code, s.service_type, s.status,
  s.start_month, s.left_from_month
from public.students s
left join public.routes r on r.id = s.route_id
where (select private.my_role()) in ('admin', 'family', 'school');

revoke all on public.student_directory from public, anon;
grant select on public.student_directory to authenticated;

-- -----------------------------------------------------------------------------
-- 8. Parent functions: search-only, safe columns only.
--    SECURITY DEFINER in public = callable through the API, so each one checks
--    the caller's role itself and EXECUTE is granted to authenticated only.
-- -----------------------------------------------------------------------------

-- Current fee and amount still due for one student (internal).
create function private.student_balance(p_student_id uuid, out monthly_fee_paise bigint, out due_paise bigint)
language sql
stable
security definer
set search_path = ''
as $$
  select
    (select fh.monthly_fee_paise from public.fee_history fh
      where fh.student_id = p_student_id
        and fh.effective_month <= date_trunc('month', now() at time zone 'Asia/Kolkata')::date
      order by fh.effective_month desc limit 1),
    coalesce((
      select sum(d.amount_paise) - coalesce(sum(a.paid), 0)
      from public.fee_dues d
      left join lateral (
        select sum(pa.amount_paise) as paid
        from public.payment_allocations pa
        join public.payments p on p.id = pa.payment_id and p.voided_at is null
        where pa.fee_due_id = d.id
      ) a on true
      where d.student_id = p_student_id and d.status in ('due', 'partly_paid')
    ), 0)
$$;
revoke all on function private.student_balance(uuid) from public, anon, authenticated;

-- O1: search by name (3+ letters, spelling-tolerant), at most 10 results.
create function public.parent_find_students(q text)
returns table (
  id uuid, name_en text, name_bn text, class text, section text,
  route_code text, monthly_fee_paise bigint, due_paise bigint
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  term text := btrim(coalesce(q, ''));
begin
  if not coalesce(private.my_role() in ('parent', 'admin', 'family'), false) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if length(term) < 3 then
    raise exception 'type at least 3 letters of the name' using errcode = '22023';
  end if;

  return query
  select s.id, s.name_en, s.name_bn, s.class, s.section, r.code,
         b.monthly_fee_paise, b.due_paise
  from public.students s
  left join public.routes r on r.id = s.route_id
  cross join lateral private.student_balance(s.id) b
  where s.status = 'active'
    and (s.name_en ilike '%' || term || '%'
         or extensions.similarity(s.name_en, term) > 0.3)
  order by extensions.similarity(s.name_en, term) desc, s.name_en
  limit 10;
end;
$$;

-- O2: months for one student (no phones, guardian or stop involved).
create function public.parent_student_dues(p_student_id uuid)
returns table (month date, amount_paise bigint, paid_paise bigint, status public.month_status)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not coalesce(private.my_role() in ('parent', 'admin', 'family'), false) then
    raise exception 'not allowed' using errcode = '42501';
  end if;

  return query
  select d.month::date, d.amount_paise,
         coalesce((select sum(pa.amount_paise)
                   from public.payment_allocations pa
                   join public.payments p on p.id = pa.payment_id and p.voided_at is null
                   where pa.fee_due_id = d.id), 0)::bigint,
         d.status
  from public.fee_dues d
  where d.student_id = p_student_id
  order by d.month;
end;
$$;

-- O2/O6: payment history with receipt numbers. No UTR, screenshot or notes.
create function public.parent_student_payments(p_student_id uuid)
returns table (paid_at timestamptz, amount_paise bigint, method public.payment_method, receipt_code text)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not coalesce(private.my_role() in ('parent', 'admin', 'family'), false) then
    raise exception 'not allowed' using errcode = '42501';
  end if;

  return query
  select p.paid_at, p.amount_paise, p.method,
         y.receipt_prefix || '/' || y.label || '/' || lpad(rc.receipt_no::text, 4, '0')
  from public.payments p
  left join public.receipts rc on rc.payment_id = p.id and rc.status = 'active'
  left join public.academic_years y on y.id = rc.academic_year_id
  where p.student_id = p_student_id and p.voided_at is null
  order by p.paid_at desc;
end;
$$;

revoke all on function
  public.parent_find_students(text), public.parent_student_dues(uuid), public.parent_student_payments(uuid)
from public, anon;
grant execute on function
  public.parent_find_students(text), public.parent_student_dues(uuid), public.parent_student_payments(uuid)
to authenticated;
