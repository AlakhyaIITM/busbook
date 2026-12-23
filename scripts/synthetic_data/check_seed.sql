-- Consistency checks for supabase/seed.sql. Run AFTER migrations + seed:
--   psql -v ON_ERROR_STOP=1 -f scripts/synthetic_data/check_seed.sql
-- Each check raises on failure. Read-only apart from a temporary login, all rolled back.
begin;
set client_min_messages = notice;

create function pg_temp.expect(cond boolean, label text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'FAIL %', label; end if;
  raise notice 'ok   %', label;
end $$;

-- Shape -------------------------------------------------------------------------------
select pg_temp.expect((select count(*) from students) = 180, '180 students');
select pg_temp.expect((select count(*) from routes) = 5 and (select count(*) from vehicles) = 6, '5 routes, 5 buses + stepney');
select pg_temp.expect((select count(*) from payments) > 1000, 'over 1,000 payments');
select pg_temp.expect(
  not exists (select 1 from students where phone1 !~ '^00000' or (phone2 is not null and phone2 !~ '^00000'))
  and not exists (select 1 from staff where phone1 !~ '^00000'),
  'every phone number is fake (00000…)');

-- Amount-first allocation and dues status (D2, R2) -------------------------------------
with paid as (
  select d.id, d.amount_paise, d.status,
         coalesce(sum(pa.amount_paise) filter (where p.voided_at is null), 0) as paid
  from fee_dues d
  left join payment_allocations pa on pa.fee_due_id = d.id
  left join payments p on p.id = pa.payment_id
  group by d.id)
select pg_temp.expect(not exists (
  select 1 from paid where not (
       (status = 'paid'        and paid = amount_paise and amount_paise > 0)
    or (status = 'partly_paid' and paid > 0 and paid < amount_paise)
    or (status = 'due'         and paid = 0)
    or (status = 'o'           and paid = 0 and amount_paise = 0)
    or (status = 'waived'      and paid = 0))),
  'every month''s status matches what was allocated to it');
select pg_temp.expect(not exists (
  select 1 from payments p join payment_allocations pa on pa.payment_id = p.id
  group by p.id, p.amount_paise having sum(pa.amount_paise) > p.amount_paise),
  'no payment allocates more than its amount');
select pg_temp.expect(not exists (
  select 1 from payment_allocations pa join payments p on p.id = pa.payment_id where p.voided_at is not null),
  'voided payments allocate nothing');
select pg_temp.expect(exists (
  select 1 from payments p left join payment_allocations pa on pa.payment_id = p.id
  where p.voided_at is null group by p.id, p.amount_paise having coalesce(sum(pa.amount_paise), 0) < p.amount_paise),
  'some payments leave advance credit');
select pg_temp.expect((select count(*) from fee_dues where status = 'partly_paid') > 0
  and (select count(*) from fee_dues where status = 'o') > 0, 'demo has Partly paid and O months');

-- Receipts (D8, D13) ------------------------------------------------------------------
select pg_temp.expect(not exists (
  select 1 from payments p left join receipts r on r.payment_id = p.id and r.status <> 'revised'
  group by p.id having count(r.id) <> 1), 'exactly one current receipt per payment');
select pg_temp.expect(
  (select count(distinct receipt_no) = max(receipt_no) and min(receipt_no) = 1 from receipts),
  'receipt numbers run 1..N with no gaps');
select pg_temp.expect(not exists (
  select 1 from payments p join receipts r on r.payment_id = p.id
  where (p.voided_at is null) <> (r.status = 'active')), 'void payments have VOID receipts');

-- Staff incentive 10% (F2/F3) ---------------------------------------------------------
with expected as (
  select p.id as payment_id, sum(pa.amount_paise) as base
  from payments p
  join payment_allocations pa on pa.payment_id = p.id
  join fee_dues d on d.id = pa.fee_due_id
  join students s on s.id = p.student_id
  join vehicles v on v.route_id = s.route_id and not v.is_stepney
  where p.voided_at is null
    and d.month = date_trunc('month', p.paid_at at time zone 'Asia/Kolkata')::date
    and p.paid_at >= (select min(i.issued_at) from due_list_issues i where i.vehicle_id = v.id and i.month = d.month)
  group by p.id)
select pg_temp.expect(
  not exists (select 1 from expected e full join (select * from staff_incentives where entry_type = 'earned') si
                on si.payment_id = e.payment_id
              where e.payment_id is null or si.payment_id is null
                 or si.base_paise <> e.base or si.amount_paise <> e.base / 10),
  'staff incentive = 10% of current-month part, only after due-list issue');

-- School incentive 5% (G1) -------------------------------------------------------------
select pg_temp.expect(not exists (
  select 1 from school_incentives si where si.entry_type = 'accrual' and (
    extract(month from si.month) = 4
    or si.revenue_paise <> (select coalesce(sum(p.amount_paise), 0) from payments p
                            where p.voided_at is null
                              and date_trunc('month', p.paid_at at time zone 'Asia/Kolkata')::date = si.month)
    or si.amount_paise <> si.revenue_paise * 500 / 10000)),
  'school accrual = 5% of that month''s collections, never April');

-- Money out is entered once: every payout has exactly its expense (H/I2/K2/F5/G3) --------
select pg_temp.expect(not exists (
  select 1 from fuel_logs f left join expenses e on e.id = f.expense_id
  where e.id is null or e.amount_paise <> f.amount_paise or e.source <> 'fuel'), 'each fuel log posts its expense');
select pg_temp.expect(not exists (
  select 1 from salary_payments s left join expenses e on e.id = s.expense_id
  where (s.entry_type <> 'recovery' and (e.id is null or e.amount_paise <> s.amount_paise or e.source <> 'salary'))
     or (s.entry_type = 'recovery' and s.expense_id is not null)), 'each salary payout posts its expense');
select pg_temp.expect(not exists (
  select 1 from staff_incentives si left join expenses e on e.id = si.expense_id
  where si.entry_type = 'paid' and (e.id is null or e.amount_paise <> si.amount_paise)), 'each incentive payout posts its expense');
select pg_temp.expect(
  (select count(*) from expenses where source <> 'manual')
  = (select count(*) from fuel_logs) + (select count(*) from salary_payments where entry_type <> 'recovery')
    + (select count(*) from staff_incentives where entry_type = 'paid')
    + (select count(*) from school_incentives where entry_type = 'payment'),
  'no automatic expense without its source row');

-- The parent view works on the demo data ------------------------------------------------
insert into auth.users (id, email) values ('00000000-0000-0000-0000-00000000feed', 'demo-parent@example.test');
insert into public.users (id, role, display_name) values ('00000000-0000-0000-0000-00000000feed', 'parent', 'Demo parent');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000feed","role":"authenticated"}', true);
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000feed', true);
set local role authenticated;
select pg_temp.expect((select count(*) from parent_find_students('Das')) between 1 and 10, 'parent search returns up to 10 demo students');
reset role;

rollback;
\echo 'SEED CHECKS PASSED'
