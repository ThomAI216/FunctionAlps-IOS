-- Local proof of migrations/20261225100000_member_drink_habits.sql and 20261225110000_drinks_day_from_four.sql on a throwaway PostgreSQL 16. Never run it on CM OS: it creates stubs.
--   createdb habits && psql -X -v ON_ERROR_STOP=1 -d habits -v habits=<path to the first> -v four=<path to the second> -f supabase/tests/member_drink_habits_local.sql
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
create table patient_intake_questionnaire (id uuid primary key default gen_random_uuid(), patient_id uuid references patients(id) on delete cascade, answers jsonb, status text, updated_at timestamptz not null default now());
create table member_data_classification (table_name text primary key, patient_column text not null default 'patient_id', data_class text not null, rationale text, classified_by text, classified_at timestamptz);
create table member_drinks (id uuid primary key default gen_random_uuid(), patient_id uuid, day date, taken_at timestamptz, counted_ml int not null default 0);
create function current_member_patient_id() returns uuid language sql stable security definer set search_path = public, pg_catalog as $$ select id from public.patients where auth_user_id = auth.uid() limit 1 $$;
create function can_access_patient(p uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from patients x join users u on u.clinic_id = x.clinic_id where x.id = p and u.auth_user_id = auth.uid()) $$;
create function patient_timezone(p uuid) returns text language sql stable as $$ select 'Europe/Zurich' $$;
create function is_expert_session() returns boolean language sql stable as $$ select false $$;
create function set_updated_at() returns trigger language plpgsql as $$ begin new.updated_at := now(); return new; end $$;
create function _food_member() returns uuid language plpgsql stable set search_path = public, pg_temp as $$
declare v uuid := public.current_member_patient_id();
begin if v is null then raise exception 'not a member session' using errcode = '42501'; end if; return v; end $$;
revoke all on function _food_member() from public, anon, authenticated;

begin; \i :habits
commit;
begin; \i :habits
commit;

-- ── The closed rule, word by word ──
do $$ declare w text; begin
  foreach w in array array['Never','never ','NO','none','0','Jamais','non','Je ne bois pas d''alcool','je ne bois pas d’alcool','Pas d''alcool.','Nie','nein','Kein Alkohol','Ich trinke keinen Alkohol','Mai','no','Non bevo','I don''t drink','No, mai'] loop
    if public._drink_answer(w) is distinct from 'none' then raise exception '% should mean none', w; end if;
  end loop;
  foreach w in array array['Occasionally','1-2/week','3-5/week'] loop
    if public._drink_answer(w) is distinct from 'drinks' then raise exception '% should mean drinks', w; end if;
  end loop;
  -- Unclear, or a no that is about something else.
  foreach w in array array['','  ','rarely','almost never','never during the week','I never drink more than two','no more than a glass','not often','jamais plus de deux verres','presque jamais','non, sauf le week-end','nie mehr als zwei','mai più di uno','2 coffees','1','10','0-1','no coffee, but tea','none of your business','ex drinker','décaféiné','?'] loop
    if public._drink_answer(w) is not null then raise exception '% should mean nothing', w; end if;
  end loop;
end $$;

-- ── People: a says never, b something unclear, c nothing; s is of a's practice ──
\set a '''00000000-0000-0000-0000-0000000000a1'''
\set b '''00000000-0000-0000-0000-0000000000b1'''
\set c '''00000000-0000-0000-0000-0000000000c1'''
insert into patients values (:a, '00000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-0000000000f1'), (:b, '00000000-0000-0000-0000-00000000000b', '00000000-0000-0000-0000-0000000000f2'), (:c, '00000000-0000-0000-0000-00000000000c', '00000000-0000-0000-0000-0000000000f2');
insert into users (auth_user_id, clinic_id) values ('00000000-0000-0000-0000-0000000000d1', '00000000-0000-0000-0000-0000000000f1');
insert into patient_intake_questionnaire (patient_id, answers) values (:a, '{"alcohol":"Never","caffeine":"2 SECRET cups"}'), (:b, '{"alcohol":"SECRET only on Sundays","caffeine":"0"}');

create schema t;
grant usage on schema t to authenticated, anon;
create function t.want(p_what text, p_ok boolean) returns void language plpgsql as $$ begin if p_ok is distinct from true then raise exception 'failed: %', p_what; end if; end $$;

set role authenticated;
select set_config('test.uid', '00000000-0000-0000-0000-00000000000a', false);
select t.want('a: the questionnaire', member_drink_profile() = '{"alcohol":"none","alcohol_from":"questionnaire","caffeine":null,"caffeine_from":null}');
select t.want('a: never its words', member_drink_profile()::text not ilike '%secret%');
select t.want('a: caffeine said, alcohol as it was', member_drink_profile_set(null, 'none') = '{"alcohol":"none","alcohol_from":"questionnaire","caffeine":"none","caffeine_from":"member"}');
select t.want('a: own word before the questionnaire', member_drink_profile_set('drinks') = '{"alcohol":"drinks","alcohol_from":"member","caffeine":"none","caffeine_from":"member"}');
select t.want('a: reads the own row only', (select count(*) = 1 from member_drink_habits));
do $$ begin insert into member_drink_habits (patient_id) values ('00000000-0000-0000-0000-0000000000c1'); raise exception 'a member wrote the table'; exception when insufficient_privilege then null; end $$;
do $$ begin perform member_drink_profile_set('sometimes'); raise exception 'took an answer that is none'; exception when invalid_parameter_value then null; end $$;
do $$ begin perform member_drink_profile_set(); raise exception 'took nothing'; exception when invalid_parameter_value then null; end $$;
do $$ begin perform _drink_profile('00000000-0000-0000-0000-0000000000b1'); raise exception 'asked for another member'; exception when insufficient_privilege then null; end $$;
select set_config('test.uid', '00000000-0000-0000-0000-00000000000b', false);
select t.want('b: unclear is unknown', member_drink_profile() = '{"alcohol":null,"alcohol_from":null,"caffeine":"none","caffeine_from":"questionnaire"}');
select t.want('b: sees nobody else', (select count(*) = 0 from member_drink_habits));
select set_config('test.uid', '00000000-0000-0000-0000-00000000000c', false);
select t.want('c: nobody said', member_drink_profile() = '{"alcohol":null,"alcohol_from":null,"caffeine":null,"caffeine_from":null}');
-- The practice reads its own patients.
select set_config('test.uid', '00000000-0000-0000-0000-0000000000d1', false);
select t.want('the practice of a', (select count(*) = 1 from member_drink_habits));
do $$ begin perform member_drink_profile(); raise exception 'answered who is no member'; exception when insufficient_privilege then null; end $$;
reset role;
set role anon;
do $$ begin perform 1 from member_drink_habits; raise exception 'anon reads'; exception when insufficient_privilege then null; end $$;
do $$ begin perform member_drink_profile(); raise exception 'anon calls'; exception when insufficient_privilege then null; end $$;
reset role;
-- The practice's word, by the server; an answer without who gave it is refused.
insert into member_drink_habits (patient_id, alcohol, alcohol_by, alcohol_at) values (:c, 'none', 'practice', now());
do $$ begin update member_drink_habits set alcohol_by = null where alcohol = 'none'; raise exception 'an answer without a source'; exception when check_violation then null; end $$;
set role authenticated;
select set_config('test.uid', '00000000-0000-0000-0000-00000000000c', false);
select t.want('c: from the practice', member_drink_profile() ->> 'alcohol_from' = 'practice');
reset role;

-- ── The day from four ──
insert into member_drinks (id, patient_id, day, taken_at, counted_ml) values
  ('00000000-0000-0000-0000-000000000001', :a, '2026-12-24', '2026-12-24 00:24+01', 0), ('00000000-0000-0000-0000-000000000002', :a, '2026-12-24', '2026-12-24 04:00+01', 0),
  ('00000000-0000-0000-0000-000000000003', :a, '2026-12-23', '2026-12-24 00:30+01', 0), ('00000000-0000-0000-0000-000000000004', :a, '2026-12-24', '2026-12-24 01:00+01', 250);
begin; \i :four
commit;
begin; \i :four
commit;
select t.want('00:24 moves once, 04:00 and what a check-in counted stay', (select array_agg(day::text order by id) = array['2026-12-23','2026-12-24','2026-12-23','2026-12-24'] from member_drinks));
select 'all passed';
