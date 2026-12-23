-- Local proof of migrations/20261223122000_member_drinks.sql on a throwaway PostgreSQL 16. Never run it on CM OS: it creates stubs.
--   createdb drinks && psql -X -v ON_ERROR_STOP=1 -d drinks -v migration=<path to the migration> -f supabase/tests/member_drinks_local.sql
-- Every check raises when it fails; the last line says "all passed".
\set QUIET on
\pset tuples_only on
set client_min_messages = warning;
do $$ begin if to_regclass('public.patients') is not null then raise exception 'this database is not empty: refusing to run'; end if; end $$;

-- ── Stubs, as in production ──
do $$ declare r text; begin
  foreach r in array array['anon','authenticated','service_role'] loop
    if not exists (select 1 from pg_roles where rolname = r) then execute format('create role %I nologin', r); end if;
  end loop;
end $$;
alter role service_role bypassrls;
grant usage on schema public to anon, authenticated, service_role;
alter default privileges in schema public grant all on tables to anon, authenticated, service_role;
alter default privileges in schema public grant all on functions to anon, authenticated, service_role;
create schema auth;
grant usage on schema auth to anon, authenticated, service_role;
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('test.uid', true), '')::uuid $$;
create table patients (id uuid primary key, auth_user_id uuid, clinic_id uuid);
create table users (id uuid primary key default gen_random_uuid(), auth_user_id uuid, clinic_id uuid);
create table nb_patient_app_profiles (patient_id uuid primary key references patients(id), timezone text);
create table patient_daily_checkins (id uuid primary key default gen_random_uuid(), patient_id uuid not null references patients(id) on delete cascade, checkin_date date not null,
  functional_completed_at timestamptz, completed_at timestamptz not null default now(), hydration_ml integer not null default 0 check (hydration_ml >= 0), unique (patient_id, checkin_date));
create table member_data_classification (table_name text primary key, patient_column text not null default 'patient_id', data_class text not null, rationale text, classified_by text, classified_at timestamptz);
create function current_member_patient_id() returns uuid language sql stable security definer set search_path = public, pg_catalog as $$ select id from public.patients where auth_user_id = auth.uid() limit 1 $$;
create function can_access_patient(p uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from patients x join users u on u.clinic_id = x.clinic_id where x.id = p and u.auth_user_id = auth.uid()) $$;
create function patient_timezone(p_patient_id uuid) returns text language sql stable security definer set search_path = public as $$
  select coalesce((select nullif(trim(timezone), '') from nb_patient_app_profiles where patient_id = p_patient_id), 'Europe/Zurich') $$;
create function patient_local_today(p_patient uuid) returns date language sql stable security definer set search_path = public as $$ select (now() at time zone patient_timezone(p_patient))::date $$;
create function is_expert_session() returns boolean language sql stable as $$ select false $$;
create function set_updated_at() returns trigger language plpgsql as $$ begin new.updated_at := now(); return new; end $$;
create function _food_member() returns uuid language plpgsql stable set search_path = public, pg_temp as $$
declare v uuid := public.current_member_patient_id();
begin if v is null then raise exception 'not a member session' using errcode = '42501'; end if; return v; end $$;
revoke all on function _food_member() from public, anon, authenticated;

-- ── The migration, twice: the second run changes nothing and fails nowhere ──
begin; \i :migration
commit;
begin; \i :migration
commit;

-- ── People ──
\set a '''00000000-0000-0000-0000-0000000000a1'''
\set b '''00000000-0000-0000-0000-0000000000b1'''
insert into patients values (:a, '00000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-0000000000c1'), (:b, '00000000-0000-0000-0000-00000000000b', '00000000-0000-0000-0000-0000000000c2');
insert into users (auth_user_id, clinic_id) values ('00000000-0000-0000-0000-00000000000d', '00000000-0000-0000-0000-0000000000c1');

create function _ok(what text, ok boolean) returns void language plpgsql as $$ begin if ok is not true then raise exception 'FAILED: %', what; end if; end $$;
create function _fails(what text, q text, code text) returns void language plpgsql as $$
begin
  begin execute q; exception when others then
    if sqlstate = code then return; end if;
    raise exception 'FAILED: % (got % %)', what, sqlstate, sqlerrm;
  end;
  raise exception 'FAILED: % (nothing was refused)', what;
end $$;
create function _hyd(p uuid, d date default null) returns int language sql security definer set search_path = public as $$
  select hydration_ml from patient_daily_checkins where patient_id = p and checkin_date = coalesce(d, patient_local_today(p)) $$;
create function _id(p uuid, k text) returns uuid language sql security definer set search_path = public as $$
  select id from member_drinks where patient_id = p and key = k order by created_at desc, id limit 1 $$;

-- ── The list ──
select _ok('every row has a source and is unchecked', (select bool_and(length(source) > 10 and source_url like 'https://%' and not checked) from drink_catalogue));
select _ok('EFSA: an espresso is 80 mg, a double 160', (select caffeine_mg from _drink_figures('espresso', 40)) = 80 and (select caffeine_mg from _drink_figures('espresso', 80)) = 160);
select _ok('EFSA: 200 ml of filter coffee is 90 mg', (select caffeine_mg from _drink_figures('filter_coffee', 200)) = 90);
select _ok('EFSA: a 355 ml cola is about 40 mg, a 250 ml energy drink 80, 220 ml of black tea about 50',
  (select round(caffeine_mg) from _drink_figures('cola', 355)) = 40 and (select caffeine_mg from _drink_figures('energy_drink', 250)) = 80 and (select round(caffeine_mg) from _drink_figures('black_tea', 220)) = 50);
select _ok('no figure stays null', (select caffeine_mg is null and sugar_g is null from _drink_figures('matcha', 100)));
select _ok('more milk in a cappuccino brings no more caffeine', (select caffeine_mg from _drink_figures('cappuccino', 200)) = 80);
select _ok('125 ml of red wine: 13.3 g of alcohol', (select alcohol_g from _drink_figures('red_wine', 125)) = 13.3);
select _ok('a checked row is left alone, and every usual size has its ml', (select bool_and((sizes #>> '{0,ml}')::int > 0) from drink_catalogue));

-- ── Member A ──
set role authenticated;
set test.uid = '00000000-0000-0000-0000-00000000000a';
select _ok('an empty day', member_drinks() @> '{"drinks":[],"total_ml":0,"water_ml":0,"caffeine_mg":0,"caffeine_unknown":0}');
select _ok('no favourites yet', member_drink_favourites() = '[]');
select _ok('a coffee, usual size, now', member_drink_add('espresso') @> '{"total_ml":40,"water_ml":0,"caffeine_mg":80}');
select _ok('water without a check-in: kept, no row is made', (member_drink_add('water') ->> 'water_ml')::int = 250 and _hyd(:a) is null);

-- the check-in arrives, and a glass counter of the other app
reset role;
insert into patient_daily_checkins (patient_id, checkin_date) values (:a, patient_local_today(:a));
set role authenticated;
select _ok('the waiting glass joins the total once', member_drinks() is not null and _hyd(:a) = 250);
select _ok('and only once', member_drinks() is not null and member_drinks() is not null and _hyd(:a) = 250);
select _ok('coffee does not count as water', member_drink_add('cappuccino') is not null and _hyd(:a) = 250);
reset role;
update patient_daily_checkins set hydration_ml = 500 where patient_id = :a;  -- the Expo app writes base + one glass
set role authenticated;
select _ok('sparkling water adds to what the other app counted', member_drink_add('sparkling_water', 330) is not null and _hyd(:a) = 830);
select _ok('another amount moves the total by the difference', member_drink_update(_id(:a, 'sparkling_water'), 500) is not null and _hyd(:a) = 1000);
select _ok('the same amount again moves nothing', member_drink_update(_id(:a, 'sparkling_water'), 500) is not null and _hyd(:a) = 1000);
select _ok('removed: exactly its share goes', member_drink_remove(_id(:a, 'sparkling_water')) is not null and _hyd(:a) = 500);
reset role;
update patient_daily_checkins set hydration_ml = 100 where patient_id = :a;
set role authenticated;
select _ok('the total never goes below zero', member_drink_remove(_id(:a, 'water')) is not null and _hyd(:a) = 0);

-- a glass moved to yesterday leaves today's total
reset role;
insert into patient_daily_checkins (patient_id, checkin_date, hydration_ml) values (:a, patient_local_today(:a) - 1, 1000);
set role authenticated;
select _ok('water again', member_drink_add('water', 300) is not null and _hyd(:a) = 300);
select _ok('moved to yesterday', (member_drink_update(_id(:a, 'water'), null, now() - interval '24 hours') ->> 'day')::date = patient_local_today(:a) - 1 and _hyd(:a) = 0 and _hyd(:a, patient_local_today(:a) - 1) = 1300);

-- figures follow the amount, times are kept
select _ok('a double espresso', member_drink_update(_id(:a, 'espresso'), 80) -> 'drinks' @> '[{"key":"espresso","ml":80,"caffeine_mg":160}]');
select _ok('their own drink has no figures', member_drink_add(null, 200, null, E'  Grandma''s\ntonic ') @> '{"caffeine_unknown":1,"drinks":[{"label":"Grandma''s tonic","group":"other","ml":200}]}');
select _ok('and another amount of it leaves them empty', (select not (x ? 'caffeine_mg') from jsonb_array_elements(member_drink_update((select id from member_drinks where key is null), 300) -> 'drinks') x where x ->> 'label' is not null));
select _ok('an unknown caffeine is said, not zero', (member_drink_add('matcha') ->> 'caffeine_unknown')::int = 2);
select _ok('the phone''s day, one day off, is taken', (member_drink_add('milk', null, null, null, patient_local_today(:a) + 1) ->> 'day')::date = patient_local_today(:a) + 1);
select _ok('a day far off is not', (member_drink_add('milk', null, null, null, patient_local_today(:a) + 9) ->> 'day')::date = patient_local_today(:a));
select _ok('a phone clock five minutes ahead is now', member_drink_add('oat_drink', null, now() + interval '5 minutes') is not null);
select _ok('stored as now', (select taken_at <= now() from member_drinks where key = 'oat_drink'));
select member_drink_add('espresso'), member_drink_add('espresso');
select _ok('the most used comes first, in its usual size', member_drink_favourites() -> 0 @> '{"key":"espresso","ml":40,"uses":3}' and jsonb_array_length(member_drink_favourites()) = 4);

select _fails('an unknown drink', $q$ select member_drink_add('lava') $q$, 'P0002');
select _fails('no key and no name', $q$ select member_drink_add(null, 200, null, '  ') $q$, '22023');
select _fails('too much', $q$ select member_drink_add('water', 4000) $q$, '22023');
select _fails('tomorrow', $q$ select member_drink_add('water', 200, now() + interval '1 day') $q$, '22023');
select _fails('last month', $q$ select member_drink_add('water', 200, now() - interval '30 days') $q$, '22023');
select _fails('a wrong via', $q$ select member_drink_add('water', 200, null, null, null, 'robot') $q$, '22023');
select _fails('members never write the table', $q$ insert into member_drinks (patient_id, day, taken_at, key, ml) values ('00000000-0000-0000-0000-0000000000a1', current_date, now(), 'water', 200) $q$, '42501');
select _fails('nor the list', $q$ update drink_catalogue set caffeine_mg_per_100ml = 1 $q$, '42501');
select _fails('a helper is not callable', $q$ select _drink_water('00000000-0000-0000-0000-0000000000a1') $q$, '42501');

-- ── Member B, the clinic, nobody ──
select _id(:a, 'espresso') as theirs \gset
set test.uid = '00000000-0000-0000-0000-00000000000b';
select _ok('B sees nothing of A', (select count(*) from member_drinks) = 0 and member_drinks() -> 'drinks' = '[]' and member_drink_favourites() = '[]');
select _fails('B cannot remove A''s', format('select member_drink_remove(%L)', :'theirs'), 'P0002');
select _fails('B cannot change A''s', format('select member_drink_update(%L, 100)', :'theirs'), 'P0002');
set test.uid = '00000000-0000-0000-0000-00000000000d';
select _ok('A''s clinic reads', (select count(*) from member_drinks) > 5);
select _fails('but is not a member', 'select member_drinks()', '42501');
set role anon;
select _fails('nothing for anon', 'select count(*) from member_drinks', '42501');
select _fails('not the list either', 'select count(*) from drink_catalogue', '42501');
select _fails('and no RPC', 'select member_drinks()', '42501');
reset role;

-- ── Erasure, and a day's limit ──
set role authenticated;
set test.uid = '00000000-0000-0000-0000-00000000000b';
select count(member_drink_add('espresso')) from generate_series(1, 60) \g /dev/null
select _fails('60 on one day', $q$ select member_drink_add('espresso') $q$, '22023');
reset role;
delete from patients where id = :b;
select _ok('erased with the patient', not exists (select 1 from member_drinks where patient_id = :b));
\echo all passed
