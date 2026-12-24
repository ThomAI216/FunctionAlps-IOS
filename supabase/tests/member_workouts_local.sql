-- Local proof of migrations/20261224140000_member_workouts.sql on a throwaway PostgreSQL 16. Never run it on CM OS: it creates stubs.
--   createdb workouts && psql -X -v ON_ERROR_STOP=1 -d workouts -v migration=<path> -f supabase/tests/member_workouts_local.sql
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
create table exercises (id uuid primary key, clinic_id uuid, name text, status text);
create table exercise_variations (id uuid primary key, exercise_id uuid references exercises(id) on delete cascade, name text);
-- As in 20261222_food_life.sql
create or replace function public._food_given(p_value jsonb, p_what text, p_required boolean)
returns boolean language plpgsql immutable set search_path = public, pg_temp as $$
begin
  if p_value is not null and jsonb_typeof(p_value) <> 'null' then return true; end if;
  if p_required then raise exception '% is missing', p_what using errcode = '22023'; end if;
  return false;
end $$;
create or replace function public._food_text(p_value jsonb, p_what text, p_max int, p_required boolean default true)
returns text language plpgsql immutable set search_path = public, pg_temp as $$
declare v text;
begin
  if not public._food_given(p_value, p_what, p_required) then return null; end if;
  if jsonb_typeof(p_value) = 'string' then v := nullif(btrim(regexp_replace(p_value #>> '{}', '\s+', ' ', 'g')), ''); end if;
  if jsonb_typeof(p_value) <> 'string' or char_length(v) > p_max or (v is null and p_required) then
    raise exception '% must be a text of at most % characters', p_what, p_max using errcode = '22023';
  end if;
  return v;
end $$;
create or replace function public._food_number(p_value jsonb, p_what text, p_min numeric, p_max numeric, p_whole boolean default true, p_required boolean default true)
returns numeric language plpgsql immutable set search_path = public, pg_temp as $$
declare v numeric;
begin
  if not public._food_given(p_value, p_what, p_required) then return null; end if;
  if jsonb_typeof(p_value) = 'number' then v := (p_value #>> '{}')::numeric; end if;
  if v is null or v < p_min or v > p_max or (p_whole and v <> trunc(v)) then
    raise exception '% must be a % from % to %', p_what, case when p_whole then 'whole number' else 'number' end, p_min, p_max using errcode = '22023';
  end if;
  return trim_scale(round(v, 2));
end $$;
create or replace function public._food_list(p_value jsonb, p_what text, p_max int)
returns jsonb language plpgsql immutable set search_path = public, pg_temp as $$
begin
  if not public._food_given(p_value, p_what, false) then return '[]'::jsonb; end if;
  if jsonb_typeof(p_value) <> 'array' then raise exception '% is not a list', p_what using errcode = '22023'; end if;
  if jsonb_array_length(p_value) > p_max then raise exception '%: at most %', p_what, p_max using errcode = '22023'; end if;
  return p_value;
end $$;
create or replace function public._food_object(p_value jsonb, p_what text, p_required boolean default true)
returns jsonb language plpgsql immutable set search_path = public, pg_temp as $$
begin
  if not public._food_given(p_value, p_what, p_required) then return null; end if;
  if jsonb_typeof(p_value) <> 'object' then raise exception '% is not an object', p_what using errcode = '22023'; end if;
  return p_value;
end $$;
create or replace function public._food_member()
returns uuid language plpgsql stable set search_path = public, pg_temp as $$
declare v uuid := public.current_member_patient_id();
begin
  if v is null then raise exception 'not a member session' using errcode = '42501'; end if;
  return v;
end $$;
revoke all on function _food_member() from public, anon, authenticated;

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

insert into exercises values ('00000000-0000-0000-0000-0000000000e1','00000000-0000-0000-0000-0000000000c1','Bench press','published'), ('00000000-0000-0000-0000-0000000000e2','00000000-0000-0000-0000-0000000000c2','Squat','published'),
  ('00000000-0000-0000-0000-0000000000e3','00000000-0000-0000-0000-0000000000c1','Draft','draft');
insert into exercise_variations values ('00000000-0000-0000-0000-0000000000f1','00000000-0000-0000-0000-0000000000e1','Close grip'), ('00000000-0000-0000-0000-0000000000f2','00000000-0000-0000-0000-0000000000e2','Front');

-- ── Member A ──
set role authenticated;
set test.uid = '00000000-0000-0000-0000-00000000000a';
select _ok('none yet', member_workouts() = '[]' and member_exercise_history(null, 'x') = '{"count":0,"times":[]}');
create temp table t as select member_workout_save('{"title":" Upper body ","kind":"strength","at":"07:30","minutes":50,"effort":"hard","exercises":[
  {"name":"Bench press","exercise_id":"00000000-0000-0000-0000-0000000000e1","variation_id":"00000000-0000-0000-0000-0000000000f1","sets":3,"reps":8,"weight_kg":60},
  {"name":"Rameur","seconds":1200,"distance_m":4200},{"name":"Tirage","sets":3,"side":"each","detail":[{"reps":10,"weight_kg":20},{"reps":8,"weight_kg":22.5}]},{"name":"Planche"}]}') as w;
select _ok('kept as told, in order, with nothing made up', (select w - 'id' - 'day' = '{"at":"07:30","title":"Upper body","kind":"strength","minutes":50,"effort":"hard","exercises":[
  {"name":"Bench press","exercise_id":"00000000-0000-0000-0000-0000000000e1","variation_id":"00000000-0000-0000-0000-0000000000f1","sets":3,"reps":8,"weight_kg":60},
  {"name":"Rameur","seconds":1200,"distance_m":4200},{"name":"Tirage","sets":3,"side":"each","detail":[{"reps":10,"weight_kg":20},{"reps":8,"weight_kg":22.5}]},{"name":"Planche"}]}'::jsonb from t));
select _ok('an exercise of another clinic, or a draft, stays as its words', (select not (x ? 'exercise_id') and not (y ? 'exercise_id') and not (x ? 'variation_id') from (select member_workout_save(('{"title":"Legs","kind":"strength","day":"'||(current_date - 3)||'","exercises":[
  {"name":"Squat","exercise_id":"00000000-0000-0000-0000-0000000000e2","variation_id":"00000000-0000-0000-0000-0000000000f2","sets":5,"reps":5,"weight_kg":80},{"name":"Draft","exercise_id":"00000000-0000-0000-0000-0000000000e3"},
  {"name":"bench PRESS","sets":3,"reps":10,"weight_kg":55}]}')::jsonb) as w) s, lateral (select w -> 'exercises' -> 0 as x, w -> 'exercises' -> 1 as y) z));
select _ok('newest first', (select jsonb_array_length(l) = 2 and l -> 0 ->> 'title' = 'Upper body' from (select member_workouts() l) s));
select _ok('by its words, whatever the case: twice, the best is the heaviest', (select h ->> 'count' = '2' and h -> 'best' ->> 'weight_kg' = '60' and h -> 'times' -> 0 ->> 'reps' = '8' and h -> 'times' -> 1 ->> 'reps' = '10' from (select member_exercise_history(null, 'Bench Press') h) s));
select _ok('by the exercise and its words: each time once', (select (h ->> 'count')::int = 2 from (select member_exercise_history('00000000-0000-0000-0000-0000000000e1', 'bench press') h) s));
select _ok('the best of sets that differ', member_exercise_history(null, 'tirage') -> 'best' -> 'detail' -> 1 ->> 'weight_kg' = '22.5');
select _ok('saved again under its id: changed, not doubled', (select n -> 'exercises' = '[{"name":"Bench press","sets":4,"reps":8,"weight_kg":62.5}]' and n ->> 'id' = w ->> 'id' 
  from t, lateral (select member_workout_save(jsonb_build_object('id', w ->> 'id', 'title', 'Upper body', 'kind', 'strength', 'exercises', '[{"name":"Bench press","sets":4,"reps":8,"weight_kg":62.5}]'::jsonb)) n) s));
select _ok('still two', jsonb_array_length(member_workouts()) = 2);
select _ok('told without exercises', member_workout_save('{"title":"Run","kind":"endurance"}') -> 'exercises' = '[]');
select _fails('a kind we do not know', $$select member_workout_save('{"title":"x","kind":"sleep"}')$$, '23514');
select _fails('no title', $$select member_workout_save('{"kind":"walk"}')$$, '22023');
select _fails('two tons', $$select member_workout_save('{"title":"x","kind":"strength","exercises":[{"name":"a","weight_kg":2000}]}')$$, '22023');
select _fails('next year', $$select member_workout_save('{"title":"x","kind":"walk","day":"2099-01-01"}')$$, '22023');
select _fails('written past the functions', $$insert into member_workouts (patient_id, day, title, kind) values ('00000000-0000-0000-0000-0000000000a1', current_date, 'x', 'walk')$$, '42501');
select _fails('changed past the functions', $$update member_workout_exercises set weight_kg = 1$$, '42501');

-- ── Member B, the practitioners, an expert, nobody ──
create temp table ida as select (w ->> 'id')::uuid as id from t;
grant select on ida to authenticated, anon;
set test.uid = '00000000-0000-0000-0000-00000000000b';
select _ok('B sees nothing of A', member_workouts() = '[]' and (select count(*) = 0 from member_workouts) and (select count(*) = 0 from member_workout_exercises) and member_exercise_history(null, 'bench press') ->> 'count' = '0');
select _ok('B deletes nothing of A', member_workout_delete((select id from ida)) = '{"ok":false}');
select _fails('B rewrites nothing of A', format($$select member_workout_save(jsonb_build_object('id', %L, 'title', 'mine', 'kind', 'walk'))$$, (select id from ida)), 'P0002');
select _fails('the inner function is ours', format($$select _member_workout(%L)$$, (select id from ida)), '42501');
set test.uid = '00000000-0000-0000-0000-00000000000d';
select _ok('the practice of A reads them, as it reads the runs', (select count(*) = 3 from member_workouts) and (select count(*) >= 3 from member_workout_exercises));
select _fails('and writes nothing', $$select member_workout_save('{"title":"x","kind":"walk"}')$$, '42501');
set test.uid = '00000000-0000-0000-0000-00000000000a';
set test.expert = 'yes';
select _ok('an expert session sees nothing', (select count(*) = 0 from member_workouts));
set test.expert = '';
reset role; set role anon;
select _fails('anon reads nothing', $$select * from member_workouts$$, '42501');
select _fails('anon calls nothing', $$select member_workouts()$$, '42501');
reset role; set role authenticated;
select _ok('Undo: gone with its exercises', member_workout_delete((select id from ida)) = '{"ok":true}');
select _ok('it is gone', jsonb_array_length(member_workouts()) = 2 and not exists (select 1 from member_workout_exercises where workout_id = (select id from ida)));
reset role;
delete from exercises where id = '00000000-0000-0000-0000-0000000000e1';
delete from patients where id = :a;
select _ok('gone with the member', (select count(*) = 0 from member_workouts) and (select count(*) = 0 from member_workout_exercises));
select _ok('both have an erasure class', (select count(*) = 2 from member_data_classification));
select 'all passed';
