-- Local proof of migrations/20261228100000_meal_words_limits.sql on a throwaway PostgreSQL 16. Never run it on CM OS: it creates stubs.
--   createdb meals && psql -X -v ON_ERROR_STOP=1 -d meals -v migration=<path> -f supabase/tests/meal_words_limits_local.sql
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
create table member_data_classification (table_name text primary key, patient_column text not null default 'patient_id', data_class text not null, rationale text, classified_by text, classified_at timestamptz);
create function current_member_patient_id() returns uuid language sql stable security definer set search_path = public, pg_catalog as $$ select id from public.patients where auth_user_id = auth.uid() limit 1 $$;
create function can_access_patient(p uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from patients x join users u on u.clinic_id = x.clinic_id where x.id = p and u.auth_user_id = auth.uid()) $$;
create function patient_local_today(p_patient uuid) returns date language sql stable as $$ select (now() at time zone 'Europe/Zurich')::date $$;
create function is_expert_session() returns boolean language sql stable as $$ select coalesce(current_setting('test.expert', true), '') = 'yes' $$;
create function set_updated_at() returns trigger language plpgsql as $$ begin new.updated_at := now(); return new; end $$;

create table member_ai_usage (patient_id uuid not null references patients(id) on delete cascade, day date not null, feature text not null check (feature in ('coach','talk','menu','supplement')), uses integer not null default 0 check (uses >= 0), primary key (patient_id, day, feature));
create function is_demo_user() returns boolean language sql stable as $$ select false $$;
create function _food_member() returns uuid language plpgsql stable set search_path = public as $$ declare v uuid := current_member_patient_id(); begin
  if v is null then raise exception 'not a member session' using errcode = '42501'; end if; return v; end $$;
begin; \i :migration
commit;
begin; \i :migration
commit;
create function _ok(what text, ok boolean) returns void language plpgsql as $$ begin if ok is not true then raise exception 'FAILED: %', what; end if; end $$;
insert into patients values ('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-00000000000a', null), ('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-00000000000b', null);
set test.uid = '00000000-0000-0000-0000-00000000000a';
select _ok('60 meals, then no more', (select count(*) filter (where member_ai_take('meal')) = 60 from generate_series(1, 70)));
select _ok('200 readings of a meal in words', (select count(*) filter (where member_ai_take('meal_words')) = 200 from generate_series(1, 210)));
select _ok('100 readings of a check-in', (select count(*) filter (where member_ai_take('checkin_words')) = 100 from generate_series(1, 110)));
select _ok('150 clips of a voice', (select count(*) filter (where member_ai_take('voice')) = 150 from generate_series(1, 160)));
select _ok('what was counted before is counted as before', (select count(*) filter (where member_ai_take('orbi')) = 60 from generate_series(1, 70))
  and (select count(*) filter (where member_ai_take('coach')) = 30 from generate_series(1, 40)) and (select count(*) filter (where member_ai_take('orbi_live')) = 400 from generate_series(1, 410)));
select _ok('and every other helper still answers', member_ai_take('talk') and member_ai_take('menu') and member_ai_take('supplement') and member_ai_take('supplement_web') and member_ai_take('kitchen') and member_ai_take('recipe') and member_ai_take('orbi_look'));

-- each total stops its own feature and nothing else
set test.uid = '00000000-0000-0000-0000-00000000000b';
update member_ai_usage set uses = 3000 where feature = 'meal';
select _ok('the total of meals is reached for everybody', not member_ai_take('meal'));
select _ok('and nothing else is', member_ai_take('meal_words') and member_ai_take('checkin_words') and member_ai_take('orbi') and member_ai_take('orbi_live'));
update member_ai_usage set uses = 6000 where feature = 'meal_words' and patient_id = '00000000-0000-0000-0000-0000000000a1';
update member_ai_usage set uses = 3000 where feature = 'checkin_words' and patient_id = '00000000-0000-0000-0000-0000000000a1';
select _ok('the totals of the two others', not member_ai_take('meal_words') and not member_ai_take('checkin_words') and member_ai_take('orbi'));
update member_ai_usage set uses = 1 where feature in ('meal', 'meal_words', 'checkin_words');
update member_ai_usage set uses = 1000 where feature = 'orbi' and patient_id = '00000000-0000-0000-0000-0000000000a1';
select _ok('the shared 1000 stops the other helpers, never a meal', not member_ai_take('coach') and member_ai_take('meal') and member_ai_take('meal_words') and member_ai_take('checkin_words') and member_ai_take('voice'));

do $$ begin perform member_ai_take('sql'); raise exception 'FAILED: an unknown feature'; exception when sqlstate '22023' then null; end $$;
set test.uid = '';
do $$ begin perform member_ai_take('meal'); raise exception 'FAILED: nobody'; exception when sqlstate '42501' then null; end $$;
select 'all passed';
