-- Schema tests for 0001_initial_schema.sql. Run with: psql -v ON_ERROR_STOP=1 -f <this file>
-- Every check raises an exception on failure. Uses synthetic data inside a transaction that is rolled back.
begin;
set client_min_messages = notice;

create function pg_temp.expect_error(stmt text, label text) returns void language plpgsql as $$
begin
  begin
    execute stmt;
  exception when others then
    raise notice 'ok   %', label;
    return;
  end;
  raise exception 'FAIL % (statement was accepted)', label;
end $$;

create function pg_temp.expect(cond boolean, label text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'FAIL %', label; end if;
  raise notice 'ok   %', label;
end $$;

-- Structure ------------------------------------------------------------------
select pg_temp.expect(
  (select count(*) from pg_class where relnamespace = 'public'::regnamespace and relkind = 'r') = 24,
  '24 tables in public');
select pg_temp.expect(
  not exists (select 1 from pg_class where relnamespace = 'public'::regnamespace and relkind = 'r' and not relrowsecurity),
  'RLS enabled on every table');

-- Synthetic fixtures -----------------------------------------------------------
insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-0000000000a1', 'admin@example.test');
insert into public.users (id, role, display_name) values
  ('00000000-0000-0000-0000-0000000000a1', 'admin', 'Test Admin');
insert into academic_years (id, label, start_date, end_date, is_current, receipt_start_no)
  values ('00000000-0000-0000-0000-0000000000b1', '2026-27', '2026-04-01', '2027-03-31', true, 953);
insert into routes (id, code) values ('00000000-0000-0000-0000-0000000000c1', '5A');
insert into vehicles (id, registration, route_id)
  values ('00000000-0000-0000-0000-0000000000e1', 'WB00 0001', '00000000-0000-0000-0000-0000000000c1');
insert into students (id, name_en, route_id, start_month) values
  ('00000000-0000-0000-0000-000000000051', 'Student One', '00000000-0000-0000-0000-0000000000c1', '2026-04-01'),
  ('00000000-0000-0000-0000-000000000052', 'Student Two', '00000000-0000-0000-0000-0000000000c1', '2026-04-01');
insert into fee_dues (id, student_id, academic_year_id, month, amount_paise) values
  ('00000000-0000-0000-0000-0000000000d1', '00000000-0000-0000-0000-000000000051', '00000000-0000-0000-0000-0000000000b1', '2026-11-01', 140000),
  ('00000000-0000-0000-0000-0000000000d2', '00000000-0000-0000-0000-000000000052', '00000000-0000-0000-0000-0000000000b1', '2026-11-01', 140000);
insert into payments (id, student_id, academic_year_id, amount_paise, method, utr, source) values
  ('00000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-000000000051', '00000000-0000-0000-0000-0000000000b1', 140000, 'upi', 'abc123', 'screenshot');

-- Business rules ---------------------------------------------------------------
select pg_temp.expect_error($$
  insert into payments (student_id, academic_year_id, amount_paise, method, utr, source)
  values ('00000000-0000-0000-0000-000000000051', '00000000-0000-0000-0000-0000000000b1', 100, 'upi', ' ABC123 ', 'screenshot') $$,
  'D6 duplicate UTR rejected (case/space-insensitive)');
select pg_temp.expect_error($$
  insert into payments (student_id, academic_year_id, amount_paise, method, source)
  values ('00000000-0000-0000-0000-000000000051', '00000000-0000-0000-0000-0000000000b1', 100, 'upi', 'cash') $$,
  'UPI payment needs a UTR or screenshot');
select pg_temp.expect_error($$
  insert into payments (student_id, academic_year_id, amount_paise, method, source)
  values ('00000000-0000-0000-0000-000000000051', '00000000-0000-0000-0000-0000000000b1', 0, 'cash', 'cash') $$,
  'zero-amount payment rejected');
select pg_temp.expect_error($$
  insert into fee_dues (student_id, academic_year_id, month, amount_paise)
  values ('00000000-0000-0000-0000-000000000051', '00000000-0000-0000-0000-0000000000b1', '2026-12-15', 140000) $$,
  'month must be first of month');
select pg_temp.expect_error($$
  insert into fee_dues (student_id, academic_year_id, month, amount_paise, status)
  values ('00000000-0000-0000-0000-000000000051', '00000000-0000-0000-0000-0000000000b1', '2026-12-01', 140000, 'o') $$,
  'O month must have zero fee');
select pg_temp.expect_error($$
  insert into payment_allocations (payment_id, fee_due_id, student_id, amount_paise)
  values ('00000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-0000000000d2', '00000000-0000-0000-0000-000000000051', 1000) $$,
  'payment cannot pay another student''s month');
insert into payment_allocations (payment_id, fee_due_id, student_id, amount_paise)
  values ('00000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-0000000000d1', '00000000-0000-0000-0000-000000000051', 140000);
select pg_temp.expect(true, 'payment can pay its own student''s month');

insert into receipts (payment_id, academic_year_id, receipt_no)
  values ('00000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-0000000000b1', 953);
select pg_temp.expect_error($$
  insert into receipts (payment_id, academic_year_id, receipt_no)
  values ('00000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-0000000000b1', 954) $$,
  'one current receipt per payment');
update receipts set status = 'revised' where receipt_no = 953;
insert into receipts (payment_id, academic_year_id, receipt_no, version)
  values ('00000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-0000000000b1', 953, 2);
select pg_temp.expect(
  (select count(*) from receipts where receipt_no = 953) = 2, 'revision keeps the receipt number');

insert into staff (id, name, role) values
  ('00000000-0000-0000-0000-000000000071', 'Driver A', 'driver'),
  ('00000000-0000-0000-0000-000000000072', 'Driver B', 'driver');
insert into incentive_receivers (vehicle_id, staff_id, valid_from)
  values ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-000000000071', '2026-04-01');
select pg_temp.expect_error($$
  insert into incentive_receivers (vehicle_id, staff_id, valid_from)
  values ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-000000000072', '2026-10-01') $$,
  'F1 one incentive receiver per bus per date');
select pg_temp.expect_error($$
  insert into school_incentives (academic_year_id, month, entry_type, revenue_paise, rate_bp, amount_paise)
  values ('00000000-0000-0000-0000-0000000000b1', '2026-04-01', 'accrual', 100, 500, 5) $$,
  'G1 no school accrual in April');

-- Nothing is hard-deleted ------------------------------------------------------
select pg_temp.expect_error($$ delete from payments $$, 'payments cannot be deleted');
select pg_temp.expect_error($$ delete from students $$, 'students cannot be deleted');
select pg_temp.expect_error($$ delete from receipts $$, 'receipts cannot be deleted');
select pg_temp.expect_error($$ update audit_log set action = 'INSERT' $$, 'audit_log cannot be edited');
select pg_temp.expect_error($$ delete from audit_log $$, 'audit_log cannot be deleted');

-- Audit + updated_at, as a logged-in user (temporary policy, rolled back) -------
create policy test_only on routes for all to authenticated using (true) with check (true);
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}';
-- Older images' auth.uid() reads the legacy per-claim setting; set both.
set local request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000a1';
insert into routes (id, code) values ('00000000-0000-0000-0000-0000000000c2', '7A');
update routes set name = 'Route 7A' where id = '00000000-0000-0000-0000-0000000000c2';
reset role;
select pg_temp.expect(
  (select count(*) from audit_log where record_id = '00000000-0000-0000-0000-0000000000c2'
     and actor = '00000000-0000-0000-0000-0000000000a1') = 2,
  'audit rows written with the user as actor');
select pg_temp.expect(
  (select new_data->>'name' from audit_log where record_id = '00000000-0000-0000-0000-0000000000c2' and action = 'UPDATE') = 'Route 7A',
  'audit row stores the new value');

-- A signed-in login with no users row sees nothing -------------------------------
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000ff","role":"authenticated"}', true);
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000ff', true);
set local role authenticated;
select pg_temp.expect((select count(*) from students) = 0, 'authenticated sees no students');
select pg_temp.expect((select count(*) from audit_log) = 0, 'authenticated sees no audit_log');
select pg_temp.expect_error($$ insert into vehicles (registration) values ('WB00 0002') $$, 'authenticated cannot insert');
reset role;
set local role anon;
select pg_temp.expect_error($$ select count(*) from payments $$, 'anon cannot read payments');
reset role;

rollback;
\echo 'ALL SCHEMA TESTS PASSED'
