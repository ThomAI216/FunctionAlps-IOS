-- Local proof of migrations/20261224130000_orbi_contexts.sql on a throwaway PostgreSQL 16. Never run it on CM OS: it creates stubs.
--   createdb orbi && psql -X -v ON_ERROR_STOP=1 -d orbi -v migration=<path> -f supabase/tests/orbi_contexts_local.sql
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
create table member_data_classification (table_name text primary key, patient_column text not null default 'patient_id', data_class text not null, rationale text, classified_by text, classified_at timestamptz);
create function current_member_patient_id() returns uuid language sql stable security definer set search_path = public, pg_catalog as $$ select id from public.patients where auth_user_id = auth.uid() limit 1 $$;
create function can_access_patient(p uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from patients x join users u on u.clinic_id = x.clinic_id where x.id = p and u.auth_user_id = auth.uid()) $$;
create function patient_local_today(p_patient uuid) returns date language sql stable as $$ select (now() at time zone 'Europe/Zurich')::date $$;
create function is_expert_session() returns boolean language sql stable as $$ select coalesce(current_setting('test.expert', true), '') = 'yes' $$;
create function set_updated_at() returns trigger language plpgsql as $$ begin new.updated_at := now(); return new; end $$;

-- ── The migration, twice: the second run changes nothing and fails nowhere ──
begin; \i :migration
commit;
begin; \i :migration
commit;

-- ── People: A and B are members of two clinics, D is the practitioner of A ──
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

create function _mon(d date) returns date language sql immutable as $$ select d - (extract(isodow from d)::int - 1) $$;

-- ── Member A ──
set role authenticated;
set test.uid = '00000000-0000-0000-0000-00000000000a';
select _ok('nothing at first', member_orbi_contexts() = '[]');
select _ok('three periods written', member_orbi_facts_put(jsonb_build_array(jsonb_build_object('scope','day','period_start',current_date,'facts','{"rested":70}'::jsonb),
  jsonb_build_object('scope','week','period_start',_mon(current_date),'facts','{"days":3}'::jsonb), '{"scope":"general","period_start":"1970-01-01","facts":{}}'::jsonb)) = 3);
select _ok('the same again changes nothing', member_orbi_facts_put(jsonb_build_array(jsonb_build_object('scope','day','period_start',current_date,'facts','{"rested":70}'::jsonb))) = 0);
select _ok('general first, then week, then day', (select array_agg(x ->> 'scope') from jsonb_array_elements(member_orbi_contexts()) x) = array['general','week','day']);
select _ok('a note', member_orbi_note_put('general','1970-01-01','{"id":"n-0001","kind":"goal","text":" Run ten kilometres in May ","on":"2026-12-24","evil":"x"}') = '{"id":"n-0001","kind":"goal","text":"Run ten kilometres in May","on":"2026-12-24"}');
select _ok('the figures come again, the note stays', member_orbi_facts_put('[{"scope":"general","period_start":"1970-01-01","facts":{"months":1}}]') = 1);
select _ok('it does', member_orbi_contexts() -> 0 -> 'notes' -> 0 ->> 'id' = 'n-0001');
select _ok('corrected under the same id', member_orbi_note_put('general','1970-01-01','{"id":"n-0001","kind":"goal","text":"Run a half marathon","on":"2026-12-25"}') is not null);
select _ok('one note, the new words', jsonb_array_length(member_orbi_contexts() -> 0 -> 'notes') = 1 and member_orbi_contexts() -> 0 -> 'notes' -> 0 ->> 'text' = 'Run a half marathon');
select _ok('another takes its place', member_orbi_note_put('general','1970-01-01','{"id":"n-0002","kind":"goal","text":"No more running","on":"2026-12-26"}','n-0001') is not null);
select _ok('the old one is gone', member_orbi_contexts() -> 0 -> 'notes' @> '[{"id":"n-0002"}]' and jsonb_array_length(member_orbi_contexts() -> 0 -> 'notes') = 1);
select _ok('forgotten, and it says what it was', member_orbi_note_forget('n-0002') -> 'note' ->> 'text' = 'No more running');
select _ok('it is', member_orbi_contexts() -> 0 -> 'notes' = '[]');
select _ok('forgotten twice is nothing', member_orbi_note_forget('n-0002') is null);
select member_orbi_note_put('week', _mon(current_date), jsonb_build_object('id','w-000'||g,'kind','event','text','thing '||g,'on','2026-12-1'||g)) from generate_series(1,8) g \g /dev/null
select _ok('six a week at most, the oldest left', (select count(*) = 6 and min(n ->> 'on') = '2026-12-13' from jsonb_array_elements(member_orbi_contexts()) c, jsonb_array_elements(c -> 'notes') n where c ->> 'scope' = 'week'));
select _fails('a kind that is not on the list', $$select member_orbi_note_put('general','1970-01-01','{"id":"n-0009","kind":"diagnosis","text":"x y","on":"2026-12-24"}')$$, '22023');
select _fails('a text too long', $$select member_orbi_note_put('general','1970-01-01',jsonb_build_object('id','n-0009','kind','goal','text',repeat('a',161),'on','2026-12-24'))$$, '22023');
select _fails('a week that begins on a Tuesday', $$select member_orbi_note_put('week',_mon(current_date)+1,'{"id":"n-0009","kind":"goal","text":"x y","on":"2026-12-24"}')$$, '23514');
select _fails('a scope of their own', $$select member_orbi_facts_put(jsonb_build_array(jsonb_build_object('scope','year','period_start',current_date,'facts','{}'::jsonb)))$$, '23514');
select _fails('years ago', $$select member_orbi_facts_put('[{"scope":"day","period_start":"2020-01-01","facts":{}}]')$$, '22023');
select _fails('figures as a list', $$select member_orbi_facts_put(jsonb_build_array(jsonb_build_object('scope','day','period_start',current_date,'facts','[]'::jsonb)))$$, '23514');
select _fails('a row for somebody else', $$insert into orbi_contexts (patient_id, scope, period_start) values ('00000000-0000-0000-0000-0000000000b1','day',current_date)$$, '42501');
select _fails('their row handed to somebody else', $$update orbi_contexts set patient_id = '00000000-0000-0000-0000-0000000000b1'$$, '42501');

select _ok('habits are counted', member_orbi_facts_put('[{"scope":"habits","period_start":"1970-01-01","facts":{"list":[{"k":"drink|coffee|morning","id":"espresso","n":9}]}}]') = 1);
select _ok('one is forgotten', member_orbi_note_forget('habit:drink|coffee|morning') -> 'note' ->> 'kind' = 'habit');
select _ok('an unknown one is not', member_orbi_note_forget('habit:nothing') is null);
select member_orbi_facts_put('[{"scope":"habits","period_start":"1970-01-01","facts":{"list":[{"k":"drink|coffee|morning","id":"latte","n":10}]}}]') \g /dev/null
select _ok('counted again, still forgotten', (select c -> 'facts' -> 'off' ? 'drink|coffee|morning' and c -> 'facts' -> 'list' -> 0 ->> 'id' = 'latte' from jsonb_array_elements(member_orbi_contexts()) c where c ->> 'scope' = 'habits'));
select _ok('Undo', member_orbi_habit_back('habit:drink|coffee|morning'));
select _ok('it counts again', (select not (c -> 'facts' -> 'off' ? 'drink|coffee|morning') from jsonb_array_elements(member_orbi_contexts()) c where c ->> 'scope' = 'habits'));
select _fails('a habit cannot be written as a note', $$select member_orbi_note_put('habits','1970-01-01','{"id":"n-0009","kind":"goal","text":"x y","on":"2026-12-24"}')$$, '22023');

-- ── Too old goes ──
reset role;
insert into orbi_contexts (patient_id, scope, period_start) values (:a, 'day', current_date - 20), (:a, 'day', current_date - 10), (:b, 'day', current_date - 20);
set role authenticated;
select member_orbi_facts_put('[]') \g /dev/null
select _ok('a day of three weeks ago is gone, ten days ago stays', not exists (select 1 from orbi_contexts where scope = 'day' and period_start < current_date - 14) and exists (select 1 from orbi_contexts where period_start = current_date - 10 and scope = 'day'));

-- ── Member B, the practitioner, an expert, nobody, the service key ──
set test.uid = '00000000-0000-0000-0000-00000000000b';
select _ok('B sees one row, their own', (select count(*) = 1 and bool_and(patient_id = '00000000-0000-0000-0000-0000000000b1') from orbi_contexts));
select _ok('B forgets nothing of A', member_orbi_note_forget('w-0008') is null);
delete from orbi_contexts where patient_id = '00000000-0000-0000-0000-0000000000a1';
update orbi_contexts set facts = '{"x":1}' where patient_id = '00000000-0000-0000-0000-0000000000a1';
select _ok('B forgets all of B', member_orbi_forget_all() = 1);
set test.uid = '00000000-0000-0000-0000-00000000000d';
select _ok('the practitioner of A sees nothing', (select count(*) = 0 from orbi_contexts) and can_access_patient('00000000-0000-0000-0000-0000000000a1') and member_orbi_contexts() = '[]');
select _fails('and writes nothing', $$select member_orbi_facts_put('[]')$$, '42501');
set test.uid = '00000000-0000-0000-0000-00000000000a';
set test.expert = 'yes';
select _ok('an expert session sees nothing', (select count(*) = 0 from orbi_contexts));
set test.expert = '';
reset role; set role anon;
select _fails('anon reads nothing', $$select * from orbi_contexts$$, '42501');
select _fails('anon calls nothing', $$select member_orbi_contexts()$$, '42501');
reset role; set role service_role;
select _fails('the service key reads nothing', $$select * from orbi_contexts$$, '42501');
reset role; set role authenticated;
select _ok('all of A is still there', (select count(*) >= 4 from orbi_contexts) and (select count(*) = 6 from orbi_contexts c, jsonb_array_elements(c.notes) n));
select _ok('all of it forgotten', member_orbi_forget_all() >= 4);
select _ok('nothing is left', member_orbi_contexts() = '[]');
reset role;
insert into orbi_contexts (patient_id, scope, period_start) values (:a, 'day', current_date);
delete from patients where id = :a;
select _ok('gone with the member', (select count(*) = 0 from orbi_contexts));
select _ok('it has an erasure class', exists (select 1 from member_data_classification where table_name = 'orbi_contexts' and data_class = 'operational'));
select 'all passed';
