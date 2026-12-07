-- =========================================================
-- Bit by Bit: database tests for Row Level Security
-- run with: npx supabase start && npx supabase test db
-- everything runs inside one transaction that is rolled back at the end,
-- so the test users, lay-bys and files never stay in the database
-- =========================================================

begin;
create extension if not exists pgtap with schema extensions;

select plan(40);


-- ---------- TEST DATA (made as the postgres admin, which skips RLS) ----------
-- two shops, two customers:
--   shop A (owner A): lay-by L1 for customer 1, lay-by L2 for customer 2
--   shop B (owner B): lay-by L3 for customer 2
-- so customer 1 has a "neighbour" at the same shop (customer 2)
-- and a shop they have nothing to do with (shop B)

-- the sign-up trigger makes the profiles and the owners' shops
insert into auth.users (id, email, raw_user_meta_data) values
  ('a0000000-0000-0000-0000-00000000000a', 'owner-a@test.local',  '{"role":"owner","shop_name":"Shop A"}'),
  ('b0000000-0000-0000-0000-00000000000b', 'owner-b@test.local',  '{"role":"owner","shop_name":"Shop B"}'),
  ('c1000000-0000-0000-0000-0000000000c1', 'customer1@test.local', '{"role":"customer"}'),
  ('c2000000-0000-0000-0000-0000000000c2', 'customer2@test.local', '{"role":"customer"}');

insert into public.laybys (id, shop_id, customer_id, item_name, price, deposit, term_months) values
  ('10000000-0000-0000-0000-000000000001',
   (select id from public.shops where owner_id = 'a0000000-0000-0000-0000-00000000000a'),
   'c1000000-0000-0000-0000-0000000000c1', 'School shoes', 600, 60, 3),
  ('10000000-0000-0000-0000-000000000002',
   (select id from public.shops where owner_id = 'a0000000-0000-0000-0000-00000000000a'),
   'c2000000-0000-0000-0000-0000000000c2', 'Winter jacket', 900, 90, 3),
  ('10000000-0000-0000-0000-000000000003',
   (select id from public.shops where owner_id = 'b0000000-0000-0000-0000-00000000000b'),
   'c2000000-0000-0000-0000-0000000000c2', 'Blanket', 300, 30, 1);

insert into public.instalments (layby_id, seq, due_date, amount) values
  ('10000000-0000-0000-0000-000000000001', 1, '2027-01-01', 180),
  ('10000000-0000-0000-0000-000000000002', 1, '2027-01-01', 270),
  ('10000000-0000-0000-0000-000000000003', 1, '2027-01-01', 270);

-- one pending EFT slip on each lay-by
insert into public.payments (id, layby_id, amount, method, status, proof_path, created_by) values
  ('20000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', 100, 'eft', 'pending',
   '10000000-0000-0000-0000-000000000001/slip.jpg', 'c1000000-0000-0000-0000-0000000000c1'),
  ('20000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000002', 100, 'eft', 'pending',
   '10000000-0000-0000-0000-000000000002/slip.jpg', 'c2000000-0000-0000-0000-0000000000c2'),
  ('20000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-000000000003', 100, 'eft', 'pending',
   '10000000-0000-0000-0000-000000000003/slip.jpg', 'c2000000-0000-0000-0000-0000000000c2');

-- one proof file per lay-by in the private bucket
insert into storage.objects (bucket_id, name) values
  ('proofs', '10000000-0000-0000-0000-000000000001/slip.jpg'),
  ('proofs', '10000000-0000-0000-0000-000000000002/slip.jpg'),
  ('proofs', '10000000-0000-0000-0000-000000000003/slip.jpg');


-- ---------- 1. CUSTOMER 1 ONLY SEES THEIR OWN THINGS ----------
select set_config('request.jwt.claims', '{"sub":"c1000000-0000-0000-0000-0000000000c1","role":"authenticated"}', true);
set local role authenticated;

select results_eq(
  'select id from public.laybys',
  $$values ('10000000-0000-0000-0000-000000000001'::uuid)$$,
  'customer sees only their own lay-by');

select is((select count(*)::int from public.laybys where customer_id = 'c2000000-0000-0000-0000-0000000000c2'), 0,
  'customer cannot see another customer''s lay-bys, even at the same shop');

select results_eq(
  'select layby_id from public.instalments',
  $$values ('10000000-0000-0000-0000-000000000001'::uuid)$$,
  'customer sees only their own instalments');

select results_eq(
  'select id from public.payments',
  $$values ('20000000-0000-0000-0000-000000000001'::uuid)$$,
  'customer sees only their own payments');

select results_eq(
  'select owner_id from public.shops',
  $$values ('a0000000-0000-0000-0000-00000000000a'::uuid)$$,
  'customer sees only the shop where they have a lay-by');

select is((select count(*)::int from public.shops where owner_id = 'b0000000-0000-0000-0000-00000000000b'), 0,
  'customer cannot see another shop');

select results_eq(
  'select id from public.profiles',
  $$values ('c1000000-0000-0000-0000-0000000000c1'::uuid)$$,
  'customer sees only their own profile');


-- ---------- 2. A CUSTOMER CANNOT CONFIRM PAYMENTS ----------
select results_eq(
  $$with changed as (
      update public.payments set status = 'confirmed', reviewed_at = now()
      where id = '20000000-0000-0000-0000-000000000001' returning 1)
    select count(*)::int from changed$$,
  $$values (0)$$,
  'customer cannot confirm their own payment');

select results_eq(
  $$with changed as (
      update public.payments set status = 'confirmed'
      where id = '20000000-0000-0000-0000-000000000002' returning 1)
    select count(*)::int from changed$$,
  $$values (0)$$,
  'customer cannot confirm someone else''s payment');

select throws_ok(
  $$insert into public.payments (layby_id, amount, method, status, created_by)
    values ('10000000-0000-0000-0000-000000000001', 50, 'eft', 'confirmed', 'c1000000-0000-0000-0000-0000000000c1')$$,
  '42501', null,
  'customer cannot add a payment that is already confirmed');

select throws_ok(
  $$insert into public.payments (layby_id, amount, method, status, created_by)
    values ('10000000-0000-0000-0000-000000000001', 50, 'cash', 'pending', 'c1000000-0000-0000-0000-0000000000c1')$$,
  '42501', null,
  'customer cannot record a cash payment');

select throws_ok(
  $$insert into public.payments (layby_id, amount, method, status, created_by)
    values ('10000000-0000-0000-0000-000000000002', 50, 'eft', 'pending', 'c1000000-0000-0000-0000-0000000000c1')$$,
  '42501', null,
  'customer cannot add a payment to someone else''s lay-by');

select lives_ok(
  $$insert into public.payments (layby_id, amount, method, status, created_by)
    values ('10000000-0000-0000-0000-000000000001', 50, 'eft', 'pending', 'c1000000-0000-0000-0000-0000000000c1')$$,
  'customer can add a pending EFT payment to their own lay-by');

select throws_ok(
  $$update public.payments set amount = 1 where id = '20000000-0000-0000-0000-000000000001'$$,
  '42501', null,
  'customer cannot change a payment amount');


-- ---------- 3. A CUSTOMER CANNOT CHANGE A LAY-BY ----------
select throws_ok(
  $$update public.laybys set price = 1 where id = '10000000-0000-0000-0000-000000000001'$$,
  '42501', null,
  'customer cannot change a lay-by price');

select throws_ok(
  $$update public.laybys set deposit = 600 where id = '10000000-0000-0000-0000-000000000001'$$,
  '42501', null,
  'customer cannot change a lay-by deposit');

select results_eq(
  $$with changed as (
      update public.laybys set status = 'completed'
      where id = '10000000-0000-0000-0000-000000000001' returning 1)
    select count(*)::int from changed$$,
  $$values (0)$$,
  'customer cannot change a lay-by status');

select throws_ok(
  $$insert into public.laybys (shop_id, customer_id, item_name, price, deposit, term_months)
    select id, 'c1000000-0000-0000-0000-0000000000c1', 'Free TV', 100, 10, 1 from public.shops$$,
  '42501', null,
  'customer cannot create a lay-by');

select throws_ok(
  $$update public.profiles set role = 'owner' where id = 'c1000000-0000-0000-0000-0000000000c1'$$,
  '42501', null,
  'customer cannot make themselves a shop owner');


-- ---------- 4. PROOF FILES (CUSTOMER 1) ----------
select results_eq(
  $$select name from storage.objects where bucket_id = 'proofs'$$,
  $$values ('10000000-0000-0000-0000-000000000001/slip.jpg'::text)$$,
  'customer can read only the proof files of their own lay-by');

select throws_ok(
  $$insert into storage.objects (bucket_id, name)
    values ('proofs', '10000000-0000-0000-0000-000000000002/fake.jpg')$$,
  '42501', null,
  'customer cannot upload into someone else''s lay-by folder');

select lives_ok(
  $$insert into storage.objects (bucket_id, name)
    values ('proofs', '10000000-0000-0000-0000-000000000001/new-slip.jpg')$$,
  'customer can upload into their own lay-by folder');


-- ---------- 5. OWNER A: SEES THEIR SHOP, NOT SHOP B ----------
reset role;
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-0000-0000-00000000000a","role":"authenticated"}', true);
set local role authenticated;

select set_eq(
  'select id from public.laybys',
  $$values ('10000000-0000-0000-0000-000000000001'::uuid), ('10000000-0000-0000-0000-000000000002'::uuid)$$,
  'owner sees all lay-bys at their own shop and no others');

select is((select count(*)::int from public.payments where layby_id = '10000000-0000-0000-0000-000000000003'), 0,
  'owner cannot see another shop''s payments');

select is((select count(*)::int from public.shops where owner_id = 'b0000000-0000-0000-0000-00000000000b'), 0,
  'owner cannot see another shop');

select set_eq(
  $$select name from storage.objects where bucket_id = 'proofs'$$,
  $$values ('10000000-0000-0000-0000-000000000001/slip.jpg'), ('10000000-0000-0000-0000-000000000001/new-slip.jpg'),
           ('10000000-0000-0000-0000-000000000002/slip.jpg')$$,
  'owner can read the proof files of their own shop''s lay-bys only');

select throws_ok(
  $$update public.laybys set price = 1 where id = '10000000-0000-0000-0000-000000000001'$$,
  '42501', null,
  'even the owner cannot change a lay-by price');

select results_eq(
  $$with changed as (
      update public.payments set status = 'confirmed'
      where id = '20000000-0000-0000-0000-000000000003' returning 1)
    select count(*)::int from changed$$,
  $$values (0)$$,
  'owner cannot confirm a payment at another shop');

select results_eq(
  $$with changed as (
      update public.payments set status = 'confirmed', reviewed_at = now()
      where id = '20000000-0000-0000-0000-000000000001' returning 1)
    select count(*)::int from changed$$,
  $$values (1)$$,
  'owner can confirm a payment at their own shop');


-- ---------- 6. OWNER B: CANNOT SEE SHOP A ----------
reset role;
select set_config('request.jwt.claims', '{"sub":"b0000000-0000-0000-0000-00000000000b","role":"authenticated"}', true);
set local role authenticated;

select results_eq(
  'select id from public.laybys',
  $$values ('10000000-0000-0000-0000-000000000003'::uuid)$$,
  'other owner sees only their own shop''s lay-bys');

select results_eq(
  $$select name from storage.objects where bucket_id = 'proofs'$$,
  $$values ('10000000-0000-0000-0000-000000000003/slip.jpg'::text)$$,
  'other owner cannot read shop A''s proof files');


-- ---------- 7. ANONYMOUS USERS READ NOTHING ----------
reset role;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
set local role anon;

select is((select count(*)::int from public.profiles),    0, 'anonymous user reads no profiles');
select is((select count(*)::int from public.shops),       0, 'anonymous user reads no shops');
select is((select count(*)::int from public.laybys),      0, 'anonymous user reads no lay-bys');
select is((select count(*)::int from public.instalments), 0, 'anonymous user reads no instalments');
select is((select count(*)::int from public.payments),    0, 'anonymous user reads no payments');
select is((select count(*)::int from storage.objects where bucket_id = 'proofs'), 0,
  'anonymous user reads no proof files');


-- ---------- 8. CHECK NOTHING SLIPPED THROUGH (as admin again) ----------
reset role;

select is((select status from public.payments where id = '20000000-0000-0000-0000-000000000002'), 'pending',
  'customer 2''s payment is still pending after customer 1 tried to confirm it');

select is((select status from public.payments where id = '20000000-0000-0000-0000-000000000003'), 'pending',
  'shop B''s payment is still pending after owner A tried to confirm it');

select is((select status from public.payments where id = '20000000-0000-0000-0000-000000000001'), 'confirmed',
  'owner A''s confirm really saved');

select * from finish();
rollback;
