-- RLS tests for 0002_rls_policies.sql: what each of the 5 roles can see and do.
-- Run after all migrations with: psql -v ON_ERROR_STOP=1 -f <this file>. Synthetic data, rolled back.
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

-- Sets the JWT claims for a user id (both the current and the legacy setting).
create function pg_temp.login(uid text) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', uid, true);
end $$;

-- Synthetic fixtures (as postgres) ----------------------------------------------
insert into routes (id, code) values
  ('00000000-0000-0000-0000-0000000000c1', '5A'),
  ('00000000-0000-0000-0000-0000000000c2', '7A');
insert into vehicles (id, registration, route_id) values
  ('00000000-0000-0000-0000-0000000000e1', 'WB00 0001', '00000000-0000-0000-0000-0000000000c1'),
  ('00000000-0000-0000-0000-0000000000e2', 'WB00 0002', '00000000-0000-0000-0000-0000000000c2');
insert into staff (id, name, role, vehicle_id, monthly_salary_paise) values
  ('00000000-0000-0000-0000-000000000071', 'Driver A', 'driver', '00000000-0000-0000-0000-0000000000e1', 900000),
  ('00000000-0000-0000-0000-000000000072', 'Driver B', 'driver', '00000000-0000-0000-0000-0000000000e2', 900000);
insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-0000000000a1', 'admin@example.test'),
  ('00000000-0000-0000-0000-0000000000a2', 'family@example.test'),
  ('00000000-0000-0000-0000-0000000000a3', 'school@example.test'),
  ('00000000-0000-0000-0000-0000000000a4', 'parent@example.test'),
  ('00000000-0000-0000-0000-0000000000a5', 'staff@example.test'),
  ('00000000-0000-0000-0000-0000000000a6', 'disabled@example.test');
insert into public.users (id, role, display_name, staff_id, is_active) values
  ('00000000-0000-0000-0000-0000000000a1', 'admin',  'Admin',    null, true),
  ('00000000-0000-0000-0000-0000000000a2', 'family', 'Family',   null, true),
  ('00000000-0000-0000-0000-0000000000a3', 'school', 'School',   null, true),
  ('00000000-0000-0000-0000-0000000000a4', 'parent', 'Parents',  null, true),
  ('00000000-0000-0000-0000-0000000000a5', 'staff',  'Driver A', '00000000-0000-0000-0000-000000000071', true),
  ('00000000-0000-0000-0000-0000000000a6', 'family', 'Disabled', null, false);
insert into academic_years (id, label, start_date, end_date, is_current, receipt_start_no)
  values ('00000000-0000-0000-0000-0000000000b1', '2026-27', '2026-04-01', '2027-03-31', true, 953);
insert into students (id, name_en, route_id, phone1, guardian_name, start_month) values
  ('00000000-0000-0000-0000-000000000051', 'Riya Testdas',  '00000000-0000-0000-0000-0000000000c1', '9000000001', 'Guardian One', '2026-04-01'),
  ('00000000-0000-0000-0000-000000000052', 'Rohan Testpal', '00000000-0000-0000-0000-0000000000c2', '9000000002', 'Guardian Two', '2026-04-01');
insert into fee_history (student_id, effective_month, monthly_fee_paise) values
  ('00000000-0000-0000-0000-000000000051', '2026-04-01', 140000),
  ('00000000-0000-0000-0000-000000000052', '2026-04-01', 160000);
insert into fee_dues (id, student_id, academic_year_id, month, amount_paise, status) values
  ('00000000-0000-0000-0000-0000000000d1', '00000000-0000-0000-0000-000000000051', '00000000-0000-0000-0000-0000000000b1', '2026-11-01', 140000, 'paid'),
  ('00000000-0000-0000-0000-0000000000d2', '00000000-0000-0000-0000-000000000051', '00000000-0000-0000-0000-0000000000b1', '2026-12-01', 140000, 'due'),
  ('00000000-0000-0000-0000-0000000000d3', '00000000-0000-0000-0000-000000000052', '00000000-0000-0000-0000-0000000000b1', '2026-12-01', 160000, 'due');
insert into payments (id, student_id, academic_year_id, amount_paise, method, utr, source) values
  ('00000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-000000000051', '00000000-0000-0000-0000-0000000000b1', 140000, 'upi', 'UTRTEST1', 'screenshot');
insert into payment_allocations (payment_id, fee_due_id, student_id, amount_paise) values
  ('00000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-0000000000d1', '00000000-0000-0000-0000-000000000051', 140000);
insert into receipts (payment_id, academic_year_id, receipt_no) values
  ('00000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-0000000000b1', 953);
insert into expenses (category, amount_paise) values ('Diesel', 500000);
insert into school_incentives (academic_year_id, month, entry_type, revenue_paise, rate_bp, amount_paise)
  values ('00000000-0000-0000-0000-0000000000b1', '2026-05-01', 'accrual', 2000000, 500, 100000);

-- Admin ----------------------------------------------------------------------------
select pg_temp.login('00000000-0000-0000-0000-0000000000a1');
set local role authenticated;
select pg_temp.expect((select count(*) from students) = 2, 'admin sees all students');
select pg_temp.expect((select count(*) from audit_log) > 0, 'admin reads audit_log');
select pg_temp.expect((select count(*) from users) = 6, 'admin sees all logins');
insert into routes (code) values ('11A');
select pg_temp.expect(true, 'admin can insert');
reset role;

-- Family -----------------------------------------------------------------------------
select pg_temp.login('00000000-0000-0000-0000-0000000000a2');
set local role authenticated;
select pg_temp.expect((select count(*) from students where phone1 is not null) = 2, 'family sees students with phones');
select pg_temp.expect((select count(*) from payments) = 1, 'family sees payments');
select pg_temp.expect((select count(*) from expenses) = 1, 'family sees expenses');
select pg_temp.expect((select count(*) from audit_log) = 0, 'family cannot read audit_log');
select pg_temp.expect((select count(*) from users) = 1, 'family sees only its own login');
select pg_temp.expect_error($$ insert into routes (code) values ('9Z') $$, 'family cannot insert');
do $$ declare n int; begin
  update students set notes = 'x'; get diagnostics n = row_count;
  perform pg_temp.expect(n = 0, 'family cannot update');
end $$;
reset role;

-- School -----------------------------------------------------------------------------
select pg_temp.login('00000000-0000-0000-0000-0000000000a3');
set local role authenticated;
select pg_temp.expect((select count(*) from students) = 0, 'school cannot read students table (phones)');
select pg_temp.expect((select count(*) from student_directory) = 2, 'school sees student_directory');
select pg_temp.expect((select count(*) from fee_dues) = 3, 'school sees dues');
select pg_temp.expect((select count(*) from school_incentives) = 1, 'school sees its 5% ledger');
select pg_temp.expect((select count(*) from routes) = 3, 'school sees routes');
select pg_temp.expect((select count(*) from payments) = 0, 'school cannot see payments');
select pg_temp.expect((select count(*) from expenses) = 0, 'school cannot see expenses');
select pg_temp.expect((select count(*) from staff) = 0, 'school cannot see staff/salaries');
select pg_temp.expect((select count(*) from staff_incentives) = 0, 'school cannot see staff incentives');
select pg_temp.expect((select count(*) from audit_log) = 0, 'school cannot read audit_log');
select pg_temp.expect_error($$ select * from parent_find_students('Riya') $$, 'school cannot use parent search');
reset role;
select pg_temp.expect(
  not exists (select 1 from information_schema.columns
              where table_schema = 'public' and table_name = 'student_directory'
                and column_name in ('phone1', 'phone2', 'guardian_name', 'stop_id')),
  'student_directory has no phone/guardian/stop columns');

-- Parent (shared login) -----------------------------------------------------------------
select pg_temp.login('00000000-0000-0000-0000-0000000000a4');
set local role authenticated;
select pg_temp.expect((select count(*) from students) = 0, 'parent cannot list students');
select pg_temp.expect((select count(*) from student_directory) = 0, 'parent cannot list student_directory');
select pg_temp.expect((select count(*) from fee_dues) = 0, 'parent cannot read dues table');
select pg_temp.expect((select count(*) from payments) = 0, 'parent cannot read payments table');
select pg_temp.expect_error($$ select * from parent_find_students('Ri') $$, 'parent search needs 3+ letters');
select pg_temp.expect(
  (select count(*) from parent_find_students('riya')) = 1, 'parent finds a child by name');
select pg_temp.expect(
  (select count(*) from parent_find_students('Riya Tesdas')) = 1, 'parent search tolerates a misspelling');
select pg_temp.expect(
  (select due_paise from parent_find_students('Riya')) = 140000, 'parent sees total due');
select pg_temp.expect(
  (select monthly_fee_paise from parent_find_students('Riya')) = 140000, 'parent sees monthly fee');
select pg_temp.expect(
  (select count(*) from parent_student_dues('00000000-0000-0000-0000-000000000051')) = 2, 'parent sees months');
select pg_temp.expect(
  (select receipt_code from parent_student_payments('00000000-0000-0000-0000-000000000051')) = 'SA/2026-27/0953',
  'parent sees payment history with receipt number');
insert into parent_submissions (student_id, amount_paise, utr)
  values ('00000000-0000-0000-0000-000000000051', 140000, 'UTRPARENT1');
select pg_temp.expect(true, 'parent can submit "I''ve paid"');
select pg_temp.expect((select count(*) from parent_submissions) = 0, 'parent cannot read submissions back');
select pg_temp.expect_error($$
  insert into parent_submissions (student_id, amount_paise, utr, reviewed_by)
  values ('00000000-0000-0000-0000-000000000051', 100, 'X1', '00000000-0000-0000-0000-0000000000a1') $$,
  'parent cannot pre-approve a submission');
select pg_temp.expect_error($$ insert into payments (student_id, academic_year_id, amount_paise, method, source)
  values ('00000000-0000-0000-0000-000000000051', '00000000-0000-0000-0000-0000000000b1', 100, 'cash', 'cash') $$,
  'parent cannot record a payment');
reset role;

-- Staff (own bus only) -----------------------------------------------------------------
select pg_temp.login('00000000-0000-0000-0000-0000000000a5');
set local role authenticated;
select pg_temp.expect((select count(*) from students) = 1, 'staff sees only own route students');
select pg_temp.expect((select phone1 from students) = '9000000001', 'staff sees contact numbers on own bus');
select pg_temp.expect((select count(*) from fee_dues) = 2, 'staff sees own route dues only');
select pg_temp.expect((select count(*) from vehicles) = 1, 'staff sees own bus only');
select pg_temp.expect((select count(*) from staff) = 1, 'staff sees own staff row only');
select pg_temp.expect((select count(*) from payments) = 0, 'staff cannot see payments');
select pg_temp.expect((select count(*) from expenses) = 0, 'staff cannot see expenses');
select pg_temp.expect_error($$ insert into reminders (student_id) values ('00000000-0000-0000-0000-000000000051') $$,
  'staff cannot write');
reset role;

-- Disabled login and login without a users row ---------------------------------------
select pg_temp.login('00000000-0000-0000-0000-0000000000a6');
set local role authenticated;
select pg_temp.expect((select count(*) from students) = 0, 'disabled login sees nothing');
select pg_temp.expect((select count(*) from users) = 0, 'disabled login cannot read its row');
reset role;
select pg_temp.login('00000000-0000-0000-0000-0000000000ee');
set local role authenticated;
select pg_temp.expect((select count(*) from routes) = 0, 'unknown login sees nothing');
select pg_temp.expect_error($$ select * from parent_find_students('Riya') $$, 'unknown login cannot search');
reset role;

-- Anonymous (no login) -------------------------------------------------------------------
set local role anon;
select pg_temp.expect_error($$ select count(*) from students $$, 'anon cannot read tables');
select pg_temp.expect_error($$ select * from parent_find_students('Riya') $$, 'anon cannot call parent search');
select pg_temp.expect_error($$ select count(*) from student_directory $$, 'anon cannot read student_directory');
reset role;

rollback;
\echo 'ALL RLS TESTS PASSED'
