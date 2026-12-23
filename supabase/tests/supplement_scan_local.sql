-- Local proof of migrations/20261222120000_supplement_scan.sql on a throwaway PostgreSQL 16. Never run it on CM OS: it creates stubs.
--   createdb supp && psql -v ON_ERROR_STOP=1 -d supp -f supabase/tests/supplement_scan_local.sql
-- The stubs copy the parts of production the migration leans on (clinical-dashboard migrations 091, 333, 336, 342, 348, 365,
-- 20261113_nutrient_cat_1, 20261113_member_self_erase_v2). Every check raises when it fails; the last line says "all passed".
\set QUIET on
\pset tuples_only on
set client_min_messages = warning;

-- ── Stubs ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
do $$ declare r text; begin
  foreach r in array array['anon','authenticated','service_role'] loop
    if not exists (select 1 from pg_roles where rolname = r) then execute format('create role %I nologin', r); end if;
  end loop;
end $$;
alter role service_role bypassrls;
grant usage on schema public to anon, authenticated, service_role;
-- As on Supabase: everything new is open to every role until it is revoked.
alter default privileges in schema public grant all on tables to anon, authenticated, service_role;
alter default privileges in schema public grant all on functions to anon, authenticated, service_role;

create schema auth;
grant usage on schema auth to anon, authenticated, service_role;
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('test.uid', true), '')::uuid $$;

create table clinics (id uuid primary key);
create table users (id uuid primary key default gen_random_uuid(), auth_user_id uuid, clinic_id uuid);
create table patients (id uuid primary key, auth_user_id uuid, clinic_id uuid);
create function current_member_patient_id() returns uuid language sql stable set search_path = public, pg_catalog as $$ select id from public.patients where auth_user_id = auth.uid() limit 1 $$;
create function can_access_patient(p_patient_id uuid) returns boolean language sql stable security definer set search_path = public, pg_catalog as $$
  select exists (select 1 from patients p join users u on u.clinic_id = p.clinic_id where p.id = p_patient_id and u.auth_user_id = auth.uid()) $$;
create function patient_local_today(p_patient uuid) returns date language sql stable security definer as $$ select (now() at time zone 'Europe/Zurich')::date $$;
create function is_demo_user() returns boolean language sql stable as $$ select false $$;
create function is_expert_session() returns boolean language sql stable as $$ select false $$;
create function demo_fence_on_create_table() returns event_trigger language plpgsql as $$
declare obj record;
begin
  for obj in select * from pg_event_trigger_ddl_commands() where object_type = 'table' and schema_name = 'public' loop
    if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = split_part(obj.object_identity, '.', 2) and policyname like 'demo_fence%') then
      execute format('create policy demo_fence on %s as restrictive for all to authenticated using ((select not public.is_demo_user())) with check ((select not public.is_demo_user()))', obj.object_identity);
    end if;
  end loop;
end $$;

create type supplement_plan_status as enum ('active','paused','stopped','completed');
create table care_plan_items (id uuid primary key default gen_random_uuid(), visibility_class text, status text);
create table supplement_plans (id uuid primary key default gen_random_uuid(), patient_id uuid references patients(id), care_plan_item_id uuid, status supplement_plan_status default 'active',
  moments text[], units_per_moment numeric(6,2), unit text, days_rule text default 'daily', days_of_week smallint[], start_date date default current_date - 30, created_at timestamptz default now());
create type supplement_taken as enum ('taken','skipped');
create table supplement_logs (id uuid primary key default gen_random_uuid(), patient_id uuid, supplement_plan_id uuid references supplement_plans(id), taken_date date, moment text default 'day', taken_status supplement_taken,
  unique (supplement_plan_id, taken_date, moment));
create function supplement_plan_is_due(p_days_rule text, p_days_of_week smallint[], p_anchor date, p_day date) returns boolean language sql immutable as $$
  select case when p_day < p_anchor then false when p_days_rule = 'alternate' then (p_day - p_anchor) % 2 = 0
              when p_days_rule = 'weekdays' then extract(isodow from p_day)::smallint = any(coalesce(p_days_of_week, '{}')) else true end $$;
create function supplement_plan_is_shared(p_care_plan_item_id uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from care_plan_items i where i.id = p_care_plan_item_id and i.visibility_class in ('patient_visible','patient_visible_after_approval') and i.status in ('approved','pushed_to_app')) $$;

create table manufacturers (id uuid primary key default gen_random_uuid(), name text not null unique);
create table substance_entities (id uuid primary key default gen_random_uuid(), kind text, canonical_name text, status text default 'draft', form_label text, trademark text, manufacturer_id uuid, description text,
  client_what_it_does text, client_body_areas text[], client_text_status text not null default 'none');
create table substance_aliases (id uuid primary key default gen_random_uuid(), entity_id uuid, alias text);
create table product_ingredients (id uuid primary key default gen_random_uuid(), product_entity_id uuid, ingredient_entity_id uuid, label_text text not null, amount_value numeric, amount_unit text, per_serving text,
  servings_per_day numeric, is_proprietary_blend boolean not null default false, sort int not null default 0, amount_basis text not null default 'unknown');
create table patient_substance_candidates (id uuid primary key default gen_random_uuid(), patient_id uuid not null,
  source_type text not null check (source_type in ('questionnaire_text','questionnaire_photo','intake_baseline_card','app_onboarding','manual','practice_import')),
  source_ref jsonb not null default '{}', source_excerpt text, extraction_job_id uuid, kind_guess text not null default 'unknown' check (kind_guess in ('drug','supplement','unknown')), raw_name text not null, dose text, frequency text,
  status_guess text check (status_guess in ('current','past','as_needed')), since text, reason text, prescriber text, matched_entity_id uuid, matched_product_id uuid, match_confidence numeric, confidence numeric,
  review_status text not null default 'pending' check (review_status in ('pending','accepted','edited','rejected','merged')), dedupe_hash text not null, created_at timestamptz not null default now());
create unique index uq_patient_substance_candidates_dedupe on patient_substance_candidates (patient_id, dedupe_hash);
create table nb_nutrients (id smallint generated always as identity primary key, key text not null unique, name text not null, group_code text, unit text not null, sort_order int not null);
insert into nb_nutrients (key, name, group_code, unit, sort_order) values
  ('epa_g','EPA','fatty_acid','g',51), ('dha_g','DHA','fatty_acid','g',53), ('vitamin_a_mcg','Vitamin A','vitamin','mcg',56), ('vitamin_d_mcg','Vitamin D','vitamin','mcg',58),
  ('vitamin_e_mg','Vitamin E','vitamin','mg',61), ('vitamin_c_mg','Vitamin C','vitamin','mg',72), ('b6_mg','B6','vitamin','mg',77), ('folate_mcg','Folate','vitamin','mcg',79),
  ('magnesium_mg','Magnesium','mineral','mg',86), ('omega3_total_g','Omega-3 total','omega_metric','g',135);
create table member_data_classification (table_name text primary key, patient_column text not null default 'patient_id', data_class text not null, rationale text, classified_by text, classified_at timestamptz);
alter table patient_substance_candidates enable row level security;
alter table patients enable row level security;
create policy p_self on patients for select to authenticated using (auth_user_id = (select auth.uid()));
create event trigger demo_fence_new_table on ddl_command_end when tag in ('CREATE TABLE','CREATE TABLE AS','SELECT INTO') execute function demo_fence_on_create_table();

-- ── The migration, twice: the second run must change nothing and fail nowhere ─────────────────────────────────────────
begin;
\ir ../migrations/20261222120000_supplement_scan.sql
commit;

-- ── People ────────────────────────────────────────────────────────────────────────────────────────────────────────────
insert into clinics values ('c0000000-0000-4000-8000-000000000001'), ('c0000000-0000-4000-8000-000000000002');
insert into users (auth_user_id, clinic_id) values ('5a000000-0000-4000-8000-000000000001', 'c0000000-0000-4000-8000-000000000001'), ('5a000000-0000-4000-8000-000000000002', 'c0000000-0000-4000-8000-000000000002');
insert into patients values ('aa000000-0000-4000-8000-000000000001', 'a0000000-0000-4000-8000-000000000001', 'c0000000-0000-4000-8000-000000000001'),
                            ('bb000000-0000-4000-8000-000000000002', 'b0000000-0000-4000-8000-000000000002', 'c0000000-0000-4000-8000-000000000001');

create schema t;
grant usage on schema t to public;
create table t.kept (k text primary key, v text);
grant all on t.kept to public;
create function t.is(p_what text, p_got anyelement, p_want anyelement) returns void language plpgsql as $$
begin if p_got is distinct from p_want then raise exception 'FAILED %: got %, wanted %', p_what, p_got, p_want; end if; end $$;
create function t.refuses(p_what text, p_state text, p_sql text) returns void language plpgsql as $$
begin
  begin execute p_sql; exception when others then
    if sqlstate = p_state then return; end if;
    raise exception 'FAILED %: refused with % (%), wanted %', p_what, sqlstate, sqlerrm, p_state;
  end;
  raise exception 'FAILED %: was not refused', p_what;
end $$;
create function t.keep(p_k text, p_v text) returns void language sql as $$ insert into t.kept values (p_k, p_v) on conflict (k) do update set v = excluded.v $$;
create function t.got(p_k text) returns text language sql stable as $$ select v from t.kept where k = p_k $$;
create function t.own(p_k text) returns uuid language sql stable as $$ select substr(v, 5)::uuid from t.kept where k = p_k $$;
grant execute on all functions in schema t to public;

create function t.mag(p_units text default '2', p_moments text default '["evening","morning"]', p_more text default '{}') returns jsonb language sql as $$
  select jsonb_build_object('units', p_units::jsonb, 'moments', p_moments::jsonb, 'days_rule', 'daily', 'remind', true, 'product', jsonb_build_object(
    'ref', 'label', 'name', 'Magnesium Bisglycinate', 'brand', 'Pure', 'form', 'capsules', 'unit', 'capsule', 'per', 'unit', 'units_per_serving', 2, 'source', 'label', 'sure', 'yes', 'hack', 'dropped',
    'facts', '[{"name":"Magnesium","form":"bisglycinate","amount":100,"unit":"mg","nutrient_key":"magnesium_mg"},{"name":"Vitamin D3","amount":1000,"unit":"IU","nutrient_key":"vitamin_d_mcg"},
               {"name":"Vitamin E","amount":10,"unit":"IU","nutrient_key":"vitamin_e_mg"},{"name":"Ashwagandha","amount":300,"unit":"mg"},{"name":"Mystery","amount":5,"unit":"mg","nutrient_key":"not_ours"}]'::jsonb)) || p_more::jsonb $$;
grant execute on function t.mag(text, text, text) to public;

-- ── Who may do what ───────────────────────────────────────────────────────────────────────────────────────────────────
set role anon;
select set_config('test.uid', '', false);
select t.refuses('anon: list', '42501', 'select member_own_supplements()');
select t.refuses('anon: put', '42501', 'select member_own_supplement_put(null, t.mag())');
select t.refuses('anon: status', '42501', $$select member_own_supplement_status(gen_random_uuid(), 'active')$$);
select t.refuses('anon: log', '42501', $$select member_own_supplement_log(gen_random_uuid(), 'day', true)$$);
select t.refuses('anon: nutrients', '42501', 'select member_supplement_nutrients(current_date, current_date)');
select t.refuses('anon: catalogue', '42501', $$select member_supplement_catalogue('magnesium')$$);
select t.refuses('anon: items', '42501', 'select * from member_supplement_items');
select t.refuses('anon: ticks', '42501', 'select * from member_supplement_ticks');
set role authenticated;
select t.refuses('signed in, no member: list', '42501', 'select member_own_supplements()');
select t.refuses('signed in, no member: put', '42501', 'select member_own_supplement_put(null, t.mag())');
select t.refuses('signed in, no member: catalogue', '42501', $$select member_supplement_catalogue('magnesium')$$);
do $$ declare f text; begin
  for f in select p.oid::regprocedure::text from pg_proc p where p.pronamespace = 'public'::regnamespace
             and p.proname in ('supplement_draft_text','supplement_draft_number','supplement_unit_word','supplement_in_nutrient_unit','supplement_product_clean','supplement_item_dose_text',
                               'supplement_item_frequency_text','supplement_item_to_review','supplement_item_observance','supplement_words') loop
    if has_function_privilege('authenticated', f, 'execute') or has_function_privilege('anon', f, 'execute') then raise exception 'FAILED helper % is open', f; end if;
  end loop;
end $$;

-- ── Adding ────────────────────────────────────────────────────────────────────────────────────────────────────────────
select set_config('test.uid', 'a0000000-0000-4000-8000-000000000001', false);
select t.is('empty list', member_own_supplements(), '[]'::jsonb);
select t.keep('mag', member_own_supplement_put(null, t.mag()) ->> 'id');
select t.is('id prefix', left(t.got('mag'), 4), 'own:');
select t.is('double tap', member_own_supplement_put(p_draft => t.mag()) ->> 'id', t.got('mag'));
do $$
declare r jsonb := member_own_supplements() -> 0; d date := patient_local_today(null);
begin
  perform t.is('one row', jsonb_array_length(member_own_supplements()), 1);
  perform t.is('every key of member_supplements() and ours', (select array_agg(k order by k) from jsonb_object_keys(r) k), (select array_agg(k order by k) from unnest(array[
    'id','care_plan_item_id','name','dose_text','units_per_moment','unit','moments','days_rule','days_of_week','due_today','how_to_take','why','status','since','prescriber_name','client_share','brand_label','product_url',
    'link_checked_at','today','observance','what_it_does','body_areas','composition','price_text','price_checked_at','pack_text','image_url','learn_more_url','source','remind','product','linked_plan_id']) k));
  perform t.is('moments in day order', r -> 'moments', '["morning", "evening"]'::jsonb);
  perform t.is('units', r -> 'units_per_moment', '2'::jsonb);
  perform t.is('prescriber', r -> 'prescriber_name', 'null'::jsonb);
  perform t.is('due today', r -> 'due_today', 'true'::jsonb);
  perform t.is('today', r -> 'today', '[{"moment":"morning","taken":false,"taken_at":null},{"moment":"evening","taken":false,"taken_at":null}]'::jsonb);
  perform t.is('composition', r -> 'composition' -> 0, '{"label":"Magnesium (bisglycinate)","amount":100,"unit":"mg"}'::jsonb);
  perform t.is('unknown product key dropped', r -> 'product' ? 'hack', false);
  perform t.is('nutrient key kept', r #>> '{product,facts,0,nutrient_key}', 'magnesium_mg');
  perform t.is('vitamin E in IU without its form has no key', r #> '{product,facts,2}', '{"name":"Vitamin E","amount":10,"unit":"IU"}'::jsonb);
  perform t.is('a key that is not ours is dropped', r #> '{product,facts,4}', '{"name":"Mystery","amount":5,"unit":"mg"}'::jsonb);
  perform t.is('observance: nothing due yet', (r -> 'observance') - 'strip', '{"days":14,"due":0,"taken":0,"pct":null,"band":null}'::jsonb);
  perform t.is('strip length', jsonb_array_length(r -> 'observance' -> 'strip'), 14);
  perform t.is('days before it existed are not due', r #> '{observance,strip,12}', jsonb_build_object('date', d - 1, 'due', false, 'today', false, 'moments', '[{"moment":"morning","taken":false},{"moment":"evening","taken":false}]'::jsonb));
  perform t.is('today is last', r #>> '{observance,strip,13,today}', 'true');
end $$;

-- Validation
select t.refuses('no draft', '22023', 'select member_own_supplement_put(null, null)');
select t.refuses('no product', '22023', $$select member_own_supplement_put(null, '{"units":1}')$$);
select t.refuses('no name', '22023', $$select member_own_supplement_put(null, t.mag('2','["day"]','{"product":{"name":"  ","source":"typed"}}'))$$);
select t.refuses('unknown source', '22023', $$select member_own_supplement_put(null, t.mag('2','["day"]','{"product":{"name":"X","source":"doctor"}}'))$$);
select t.refuses('a link that is not https', '22023', $$select member_own_supplement_put(null, t.mag('2','["day"]','{"product":{"name":"X","source":"web","source_url":"javascript:alert(1)"}}'))$$);
select t.refuses('amount as text', '22023', $$select member_own_supplement_put(null, t.mag('2','["day"]','{"product":{"name":"X","source":"typed","facts":[{"name":"A","amount":"5"}]}}'))$$);
select t.refuses('amount below zero', '22023', $$select member_own_supplement_put(null, t.mag('2','["day"]','{"product":{"name":"X","source":"typed","facts":[{"name":"A","amount":-5}]}}'))$$);
select t.refuses('too many facts', '22023', $$select member_own_supplement_put(null, t.mag('2','["day"]', jsonb_build_object('product', jsonb_build_object('name','X','source','typed','facts',(select jsonb_agg('{"name":"A"}'::jsonb) from generate_series(1,81))))::text))$$);
select t.refuses('name too long', '22023', $$select member_own_supplement_put(null, t.mag('2','["day"]', jsonb_build_object('product', jsonb_build_object('name', repeat('x',161),'source','typed'))::text))$$);
select t.refuses('zero units', '22023', $$select member_own_supplement_put(null, t.mag('0'))$$);
select t.refuses('almost zero units', '22023', $$select member_own_supplement_put(null, t.mag('0.001'))$$);
select t.refuses('unknown moment', '22023', $$select member_own_supplement_put(null, t.mag('1','["midnight"]'))$$);
select t.refuses('null moment', '22023', $$select member_own_supplement_put(null, t.mag('1','[null]'))$$);
select t.refuses('unknown rule', '22023', $$select member_own_supplement_put(null, t.mag('1','["day"]','{"days_rule":"monthly"}'))$$);
select t.refuses('weekdays without days', '22023', $$select member_own_supplement_put(null, t.mag('1','["day"]','{"days_rule":"weekdays"}'))$$);
select t.refuses('weekday 8', '22023', $$select member_own_supplement_put(null, t.mag('1','["day"]','{"days_rule":"weekdays","days_of_week":[8]}'))$$);
select t.refuses('no weekday', '22023', $$select member_own_supplement_put(null, t.mag('1','["day"]','{"days_rule":"weekdays","days_of_week":[]}'))$$);
select t.refuses('bad plan id', '22023', $$select member_own_supplement_put(null, t.mag('1','["day"]','{"plan_id":"abc"}'))$$);
select t.refuses('unknown plan', 'P0002', $$select member_own_supplement_put(null, t.mag('1','["day"]','{"plan_id":"aaaaaaaa-0000-4000-8000-000000000000"}'))$$);
select t.refuses('bad barcode', '22023', $$select member_own_supplement_put(null, t.mag('1','["day"]','{"barcode":"12ab"}'))$$);
select t.refuses('member writes the table directly', '42501', $$insert into member_supplement_items (patient_id, name, product) values ('aa000000-0000-4000-8000-000000000001','x','{}')$$);
select t.refuses('member deletes ticks directly', '42501', 'delete from member_supplement_ticks');

-- ── The practitioner's review list ────────────────────────────────────────────────────────────────────────────────────
reset role;
do $$ declare c patient_substance_candidates%rowtype; begin
  select * into strict c from patient_substance_candidates;
  perform t.is('candidate name', c.raw_name, 'Pure Magnesium Bisglycinate');
  perform t.is('candidate dose', c.dose, '2 capsules');
  perform t.is('candidate frequency', c.frequency, 'morning, evening');
  perform t.is('candidate source', c.source_type, 'app_onboarding');
  perform t.is('candidate ref', c.source_ref ->> 'via' || ' ' || (c.source_ref ->> 'item_id'), 'supplement_scan ' || t.own('mag'));
  perform t.is('candidate pending', c.review_status || c.kind_guess || c.status_guess, 'pendingsupplementcurrent');
  perform t.is('candidate excerpt', left(c.source_excerpt, 60), 'Magnesium (bisglycinate) 100 mg; Vitamin D3 1000 IU; Vitamin');
  perform t.is('hash', length(c.dedupe_hash), 32);
end $$;
-- Still pending: the row follows the item.
set role authenticated;
select member_own_supplement_put(t.own('mag'), t.mag('1'));
reset role;
select t.is('pending row follows', (select string_agg(dose, '|') from patient_substance_candidates), '1 capsule');
-- Reviewed: never touched again; another amount makes a new row.
update patient_substance_candidates set review_status = 'accepted';
set role authenticated;
select member_own_supplement_put(t.own('mag'), t.mag('1', '["morning","evening"]', '{"remind":false}'));
reset role;
select t.is('nothing new to review', (select count(*)::int from patient_substance_candidates), 1);
set role authenticated;
select member_own_supplement_put(t.own('mag'), t.mag('2'));
reset role;
select t.is('new amount, new row', (select string_agg(dose || ' ' || review_status, '|' order by dose) from patient_substance_candidates), '1 capsule accepted|2 capsules pending');
-- The list being broken never costs the member their save.
alter table patient_substance_candidates rename column raw_name to raw_name_gone;
set role authenticated;
set client_min_messages = error;
select t.keep('off', member_own_supplement_put(null, t.mag('1','["day"]','{"product":{"ref":"off:7610000000017","name":"Omega 3","unit":"capsule","per":"serving","units_per_serving":2,"source":"open_food_facts","facts":[{"name":"EPA","amount":330,"unit":"mg","nutrient_key":"epa_g"},{"name":"DHA","amount":220,"unit":"mg","nutrient_key":"dha_g"}]}}')) ->> 'id');
set client_min_messages = warning;
reset role;
alter table patient_substance_candidates rename column raw_name_gone to raw_name;
select t.is('saved without a review row', (select barcode || coalesce(candidate_id::text, ' none') from member_supplement_items where id = t.own('off')), '7610000000017 none');

-- ── Ticks ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
set role authenticated;
select t.is('tick', member_own_supplement_log(t.own('mag'), 'morning', true), jsonb_build_object('id', t.got('mag'), 'day', patient_local_today(null), 'moment', 'morning', 'taken', true));
select member_own_supplement_log(t.own('mag'), 'morning', true);
select member_own_supplement_log(t.own('mag'), 'evening', true, patient_local_today(null) - 1);
select t.refuses('two days ago', '22023', $$select member_own_supplement_log(t.own('mag'), 'morning', true, patient_local_today(null) - 2)$$);
select t.refuses('tomorrow', '22023', $$select member_own_supplement_log(t.own('mag'), 'morning', true, patient_local_today(null) + 1)$$);
select t.refuses('a moment it does not have', '22023', $$select member_own_supplement_log(t.own('mag'), 'noon', true)$$);
select t.refuses('unknown item', 'P0002', $$select member_own_supplement_log(gen_random_uuid(), 'morning', true)$$);
select t.is('two ticks', (select count(*)::int from member_supplement_ticks), 2);
do $$ declare r jsonb; begin
  select x into r from jsonb_array_elements(member_own_supplements()) x where x ->> 'id' = t.got('mag');
  perform t.is('taken today', r #>> '{today,0,taken}', 'true');
  perform t.is('taken at', r #>> '{today,0,taken_at}' is not null, true);
  perform t.is('today counts once taken', (r -> 'observance') - 'strip', '{"days":14,"due":1,"taken":1,"pct":1.0000,"band":"green"}'::jsonb);
end $$;
select member_own_supplement_log(t.own('mag'), 'morning', false);
select t.is('unticked', (select count(*)::int from member_supplement_ticks), 1);
select member_own_supplement_log(t.own('mag'), 'morning', true);

-- Ten days old, alternate or not: missed days count from the first one.
reset role;
update member_supplement_items set counted_from = patient_local_today(null) - 3 where id = t.own('mag');
set role authenticated;
do $$ declare r jsonb; begin
  select x into r from jsonb_array_elements(member_own_supplements()) x where x ->> 'id' = t.got('mag');
  -- 3 full days × 2 moments + this morning = 7 due, yesterday evening and this morning taken.
  perform t.is('observance', (r -> 'observance') - 'strip', '{"days":14,"due":7,"taken":2,"pct":0.2857,"band":"red"}'::jsonb);
end $$;

-- ── What it brought ───────────────────────────────────────────────────────────────────────────────────────────────────
select t.is('own nutrients', member_supplement_nutrients(patient_local_today(null) - 1, patient_local_today(null)), jsonb_build_array(
  jsonb_build_object('day', patient_local_today(null) - 1, 'nutrients', '[{"key":"vitamin_d_mcg","amount":50,"unit":"mcg","from":["Magnesium Bisglycinate"]},{"key":"magnesium_mg","amount":200,"unit":"mg","from":["Magnesium Bisglycinate"]}]'::jsonb),
  jsonb_build_object('day', patient_local_today(null), 'nutrients', '[{"key":"vitamin_d_mcg","amount":50,"unit":"mcg","from":["Magnesium Bisglycinate"]},{"key":"magnesium_mg","amount":200,"unit":"mg","from":["Magnesium Bisglycinate"]}]'::jsonb)));
-- Per serving of 2 capsules, 1 capsule taken: half. Omega-3 in total is the sum of its parts.
select member_own_supplement_log(t.own('off'), 'day', true);
select t.is('per serving', (select jsonb_agg(n) from jsonb_array_elements(member_supplement_nutrients(patient_local_today(null), patient_local_today(null)) #> '{0,nutrients}') n where n ->> 'key' ~ '_g$'),
  '[{"key":"epa_g","amount":0.165,"unit":"g","from":["Omega 3"]},{"key":"dha_g","amount":0.11,"unit":"g","from":["Omega 3"]},{"key":"omega3_total_g","amount":0.275,"unit":"g","from":["Omega 3"]}]'::jsonb);
-- No units said: ticked, but nothing is guessed.
select t.keep('none', member_own_supplement_put(null, t.mag('null','["day"]')) ->> 'id');
select member_own_supplement_log(t.own('none'), 'day', true);
select t.is('no units, no amount', (select n -> 'amount' from jsonb_array_elements(member_supplement_nutrients(patient_local_today(null), patient_local_today(null)) #> '{0,nutrients}') n where n ->> 'key' = 'magnesium_mg'), '200'::jsonb);
select member_own_supplement_status(t.own('none'), 'stopped');
-- A serving nobody described cannot be counted in capsules.
select t.keep('vague', member_own_supplement_put(null, t.mag('1','["day"]','{"product":{"name":"Vague","unit":"capsule","per":"serving","source":"web","facts":[{"name":"Vitamin C","amount":80,"unit":"mg","nutrient_key":"vitamin_c_mg"}]}}')) ->> 'id');
select member_own_supplement_log(t.own('vague'), 'day', true);
select t.is('unknown serving', member_supplement_nutrients(patient_local_today(null), patient_local_today(null))::text like '%vitamin_c_mg%', false);
select member_own_supplement_put(t.own('vague'), t.mag('2','["day"]','{"product":{"name":"Vague","unit":"serving","per":"serving","source":"web","facts":[{"name":"Vitamin C","amount":80,"unit":"mg","nutrient_key":"vitamin_c_mg"}]}}'));
select t.is('counted in servings, and today follows the new number', (select n -> 'amount' from jsonb_array_elements(member_supplement_nutrients(patient_local_today(null), patient_local_today(null)) #> '{0,nutrients}') n where n ->> 'key' = 'vitamin_c_mg'), '160'::jsonb);
-- Another moment today: the tick on the old one goes, so that it is not counted twice.
select member_own_supplement_put(t.own('vague'), t.mag('2','["noon"]','{"product":{"name":"Vague","unit":"serving","per":"serving","source":"web","facts":[{"name":"Vitamin C","amount":80,"unit":"mg","nutrient_key":"vitamin_c_mg"}]}}'));
select t.is('moment changed', member_supplement_nutrients(patient_local_today(null), patient_local_today(null))::text like '%vitamin_c_mg%', false);
select member_own_supplement_status(t.own('vague'), 'stopped');
select t.refuses('32 days', '22023', 'select member_supplement_nutrients(current_date - 31, current_date)');
select t.is('31 days', jsonb_array_length(member_supplement_nutrients(patient_local_today(null) - 30, patient_local_today(null))), 2);
select t.refuses('backwards', '22023', 'select member_supplement_nutrients(current_date, current_date - 1)');

-- Units of measure
reset role;
select t.is('g to mg', supplement_in_nutrient_unit('magnesium_mg', 0.1, 'g', ''), 100::numeric);
select t.is('µg (both signs)', supplement_in_nutrient_unit('vitamin_d_mcg', 25, 'µg', '') + supplement_in_nutrient_unit('vitamin_d_mcg', 25, 'μg', ''), 50::numeric);
select t.is('A in IU', supplement_in_nutrient_unit('vitamin_a_mcg', 1000, 'I.E.', 'retinyl palmitate'), 300::numeric);
select t.is('E natural', supplement_in_nutrient_unit('vitamin_e_mg', 100, 'IU', 'Vitamin E d-alpha tocopherol'), 67::numeric);
select t.is('E synthetic', supplement_in_nutrient_unit('vitamin_e_mg', 100, 'IU', 'Vitamin E dl-alpha tocopheryl acetate'), 45::numeric);
select t.is('E unknown', supplement_in_nutrient_unit('vitamin_e_mg', 100, 'IU', 'Vitamin E'), null::numeric);
select t.is('folic acid in DFE', round(supplement_in_nutrient_unit('folate_mcg', 680, 'mcg DFE', 'Folate folic acid')), 400::numeric);
select t.is('DFE of an unknown form', supplement_in_nutrient_unit('folate_mcg', 680, 'mcg DFE', 'Folate'), null::numeric);
select t.is('IU of magnesium', supplement_in_nutrient_unit('magnesium_mg', 100, 'IU', ''), null::numeric);
select t.is('no such key', supplement_in_nutrient_unit('nope', 100, 'mg', ''), null::numeric);

-- ── Linked to a prescription ──────────────────────────────────────────────────────────────────────────────────────────
insert into care_plan_items values ('ca000000-0000-4000-8000-000000000001', 'patient_visible', 'approved'), ('ca000000-0000-4000-8000-000000000002', 'practitioner_only', 'approved');
insert into supplement_plans (id, patient_id, care_plan_item_id, moments, units_per_moment, unit) values
  ('d1000000-0000-4000-8000-000000000001', 'aa000000-0000-4000-8000-000000000001', 'ca000000-0000-4000-8000-000000000001', '{morning,evening}', 3, 'capsules'),
  ('d1000000-0000-4000-8000-000000000002', 'aa000000-0000-4000-8000-000000000001', 'ca000000-0000-4000-8000-000000000002', '{morning}', 1, 'capsule'),
  ('d1000000-0000-4000-8000-000000000003', 'bb000000-0000-4000-8000-000000000002', 'ca000000-0000-4000-8000-000000000001', '{morning}', 1, 'capsule');
create temp table before_link as select count(*)::int as n from patient_substance_candidates;
set role authenticated;
select t.refuses('a prescription that is not shared', 'P0002', $$select member_own_supplement_put(null, t.mag('1','["day"]','{"plan_id":"d1000000-0000-4000-8000-000000000002"}'))$$);
select t.refuses('someone else''s prescription', 'P0002', $$select member_own_supplement_put(null, t.mag('1','["day"]','{"plan_id":"d1000000-0000-4000-8000-000000000003"}'))$$);
select t.keep('linked1', member_own_supplement_put(null, t.mag('1','["day"]','{"plan_id":"d1000000-0000-4000-8000-000000000001","product":{"ref":"label","name":"Zinc C","unit":"capsule","per":"unit","source":"label","facts":[{"name":"Vitamin C","amount":10,"unit":"mg","nutrient_key":"vitamin_c_mg"}]}}')) ->> 'id');
select t.keep('linked', member_own_supplement_put(null, t.mag('1','["day"]','{"plan_id":"d1000000-0000-4000-8000-000000000001","product":{"ref":"label","name":"Zinc C","unit":"capsule","per":"unit","source":"label","facts":[{"name":"Vitamin C","amount":20,"unit":"mg","nutrient_key":"vitamin_c_mg"}]}}')) ->> 'id');
select t.is('left out of the list', member_own_supplements()::text like '%Zinc C%', false);
select t.refuses('a linked item has no ticks of its own', 'P0002', $$select member_own_supplement_log(t.own('linked'), 'day', true)$$);
reset role;
select t.is('no reminder of its own, the earlier scan replaced', (select string_agg(status || remind, ' ' order by created_at) from member_supplement_items where linked_plan_id is not null), 'stoppedfalse activefalse');
select t.is('no review row for a prescription', (select count(*)::int from patient_substance_candidates), (select n from before_link));
insert into supplement_logs (patient_id, supplement_plan_id, taken_date, moment, taken_status) values
  ('aa000000-0000-4000-8000-000000000001', 'd1000000-0000-4000-8000-000000000001', patient_local_today(null), 'morning', 'taken'),
  ('aa000000-0000-4000-8000-000000000001', 'd1000000-0000-4000-8000-000000000001', patient_local_today(null), 'evening', 'skipped'),
  ('aa000000-0000-4000-8000-000000000001', 'd1000000-0000-4000-8000-000000000001', patient_local_today(null) - 1, 'morning', 'taken');
set role authenticated;
create function pg_temp.vitc(p_day date) returns jsonb language sql as $$ select n -> 'amount' from jsonb_array_elements(member_supplement_nutrients(p_day, p_day) #> '{0,nutrients}') n where n ->> 'key' = 'vitamin_c_mg' $$;
select t.is('prescription ticks × its own units, latest product once', pg_temp.vitc(patient_local_today(null)), '60'::jsonb);
select t.is('not before the member added the product', pg_temp.vitc(patient_local_today(null) - 1), null::jsonb);
reset role;
update supplement_logs set moment = 'day' where taken_date = patient_local_today(null) and moment = 'morning';
set role authenticated;
select t.is('a whole-day log is every moment', pg_temp.vitc(patient_local_today(null)), '120'::jsonb);
reset role;
update supplement_plans set unit = 'drops' where id = 'd1000000-0000-4000-8000-000000000001';
set role authenticated;
select t.is('drops against capsules', pg_temp.vitc(patient_local_today(null)), null::jsonb);
reset role;
update supplement_plans set unit = null where id = 'd1000000-0000-4000-8000-000000000001';
set role authenticated;
select t.is('prescription without a unit', pg_temp.vitc(patient_local_today(null)), null::jsonb);

-- ── Pause, stop, limits ───────────────────────────────────────────────────────────────────────────────────────────────
select t.is('pause', member_own_supplement_status(t.own('mag'), 'paused'), jsonb_build_object('id', t.got('mag'), 'status', 'paused'));
select t.is('paused is listed, not due', (select (x ->> 'status') || (x ->> 'due_today') from jsonb_array_elements(member_own_supplements()) x where x ->> 'id' = t.got('mag')), 'pausedfalse');
select t.refuses('paused cannot be ticked', 'P0002', $$select member_own_supplement_log(t.own('mag'), 'morning', true)$$);
reset role;
update member_supplement_items set stopped_at = now() - interval '2 days' where id = t.own('mag');
set role authenticated;
select t.is('a pause is not missed days', (select x #>> '{observance,due}' from jsonb_array_elements(member_own_supplements()) x where x ->> 'id' = t.got('mag')), '2');
select member_own_supplement_status(t.own('mag'), 'active');
select t.is('resumed: counts from today', (select x #>> '{observance,strip,12,due}' from jsonb_array_elements(member_own_supplements()) x where x ->> 'id' = t.got('mag')), 'false');
select member_own_supplement_status(t.own('mag'), 'stopped');
select t.is('stopped is gone', member_own_supplements()::text like '%Magnesium Bisglycinate%', false);
select t.is('what was taken stays taken', member_supplement_nutrients(patient_local_today(null) - 1, patient_local_today(null) - 1)::text like '%magnesium_mg%', true);
select t.refuses('a stopped one cannot be changed', 'P0002', $$select member_own_supplement_put(t.own('mag'), t.mag())$$);
select t.refuses('unknown status', '22023', $$select member_own_supplement_status(t.own('mag'), 'gone')$$);
reset role;
select t.is('stopped before anyone looked: past', (select status_guess || review_status from patient_substance_candidates where id = (select candidate_id from member_supplement_items where id = t.own('mag'))), 'pastpending');
set role authenticated;
do $$ begin for n in 1..38 loop perform member_own_supplement_put(null, t.mag(n::text, '["day"]')); end loop; end $$;
select t.refuses('the 41st', '22023', $$select member_own_supplement_put(null, t.mag('99', '["day"]'))$$);
select t.refuses('the 41st by resuming', '22023', $$select member_own_supplement_status(t.own('mag'), 'active')$$);

-- ── Someone else ──────────────────────────────────────────────────────────────────────────────────────────────────────
select set_config('test.uid', 'b0000000-0000-4000-8000-000000000002', false);
select t.is('another member: list', member_own_supplements(), '[]'::jsonb);
select t.is('another member: items', (select count(*)::int from member_supplement_items), 0);
select t.is('another member: ticks', (select count(*)::int from member_supplement_ticks), 0);
select t.is('another member: nutrients', member_supplement_nutrients(current_date - 5, current_date), '[]'::jsonb);
select t.refuses('another member: change', 'P0002', $$select member_own_supplement_put(t.own('off'), t.mag())$$);
select t.refuses('another member: status', 'P0002', $$select member_own_supplement_status(t.own('off'), 'stopped')$$);
select t.refuses('another member: tick', 'P0002', $$select member_own_supplement_log(t.own('off'), 'day', true)$$);
select set_config('test.uid', '5a000000-0000-4000-8000-000000000001', false);
select t.is('the clinic''s staff read', (select count(*) > 0 from member_supplement_items) and (select count(*) > 0 from member_supplement_ticks), true);
select t.refuses('staff do not write', '42501', $$update member_supplement_items set name = 'x'$$);
select set_config('test.uid', '5a000000-0000-4000-8000-000000000002', false);
select t.is('another clinic reads nothing', (select count(*)::int from member_supplement_items) + (select count(*)::int from member_supplement_ticks), 0);

-- ── Our catalogue ─────────────────────────────────────────────────────────────────────────────────────────────────────
reset role;
insert into manufacturers values ('fa000000-0000-4000-8000-000000000001', 'Burgerstein');
insert into substance_entities (id, kind, canonical_name, status, manufacturer_id, description, client_what_it_does, client_text_status) values
  ('e1000000-0000-4000-8000-000000000001', 'supplement_product', 'Magnesiumvital', 'verified', 'fa000000-0000-4000-8000-000000000001', 'internal', 'Approved words.', 'approved'),
  ('e1000000-0000-4000-8000-000000000002', 'supplement_product', 'Magnesium Draft', 'draft', null, null, null, 'none'),
  ('e1000000-0000-4000-8000-000000000003', 'supplement_compound', 'Magnesium', 'verified', null, null, null, 'none'),
  ('e1000000-0000-4000-8000-000000000004', 'supplement_product', 'Vitamin C 500', 'verified', null, null, null, 'none');
insert into substance_aliases (entity_id, alias) values ('e1000000-0000-4000-8000-000000000001', 'Magnésium vital');
insert into product_ingredients (product_entity_id, label_text, amount_value, amount_unit, per_serving, sort, amount_basis, is_proprietary_blend) values
  ('e1000000-0000-4000-8000-000000000001', 'Magnesium (as citrate)', 300, 'mg', '2 Tabletten', 0, 'elemental', false),
  ('e1000000-0000-4000-8000-000000000001', 'Herbal blend', 50, 'mg', '2 Tabletten', 1, 'unknown', true),
  ('e1000000-0000-4000-8000-000000000004', 'Vitamin C', 500, 'mg', 'one a day', 0, 'unknown', false);
set role authenticated;
select set_config('test.uid', 'b0000000-0000-4000-8000-000000000002', false);
select t.is('catalogue', member_supplement_catalogue('Burgerstein Magnesiumvital'), '[{"ref":"catalogue:e1000000-0000-4000-8000-000000000001","name":"Magnesiumvital","brand":"Burgerstein","unit":"tablet","per":"unit","units_per_serving":2,"source":"catalogue","sure":"likely",
  "facts":[{"name":"Magnesium (as citrate)","amount":150,"unit":"mg","amount_basis":"elemental"},{"name":"Herbal blend","amount":25,"unit":"mg","amount_basis":"compound"}]}]'::jsonb);
select t.is('while typing, and by alias', member_supplement_catalogue('magnés') -> 0 ->> 'name', 'Magnesiumvital');
select t.is('drafts stay inside', member_supplement_catalogue('Magnesium Draft')::text like '%Draft%', false);
select t.is('a serving in words stays a serving', (member_supplement_catalogue('vitamin c 500') -> 0) - 'facts', '{"ref":"catalogue:e1000000-0000-4000-8000-000000000004","name":"Vitamin C 500","per":"serving","source":"catalogue","sure":"likely"}'::jsonb);
select t.is('nothing asked', member_supplement_catalogue('  ''%_  '), '[]'::jsonb);
select t.keep('cat', member_own_supplement_put(null, jsonb_build_object('product', member_supplement_catalogue('Magnesiumvital') -> 0)) ->> 'id');
select t.is('approved words only for our own product', member_own_supplements() #>> '{0,what_it_does}', 'Approved words.');
select t.is('defaults', (member_own_supplements() -> 0 -> 'moments') || (member_own_supplements() -> 0 -> 'remind') || (member_own_supplements() -> 0 -> 'units_per_moment'), '["day", false, null]'::jsonb);
reset role;
update substance_entities set client_text_status = 'ai_draft';
set role authenticated;
select t.is('a draft text is never shown', member_own_supplements() #> '{0,what_it_does}', 'null'::jsonb);

-- ── Production habits ─────────────────────────────────────────────────────────────────────────────────────────────────
reset role;
select t.is('classified for erasure', (select string_agg(table_name || ' ' || data_class, ', ' order by table_name) from member_data_classification), 'member_supplement_items operational, member_supplement_ticks operational');
select t.is('fenced from the demo', (select count(*)::int from pg_policies where policyname = 'demo_fence' and tablename like 'member_supplement%'), 2);
create temp table seen as select (select count(*) from member_supplement_items) as items, (select count(*) from member_supplement_ticks) as ticks, (select count(*) from pg_policies) as policies,
  (select count(*) from pg_constraint) as constraints, (select count(*) from pg_class where relnamespace = 'public'::regnamespace) as classes, (select md5(string_agg(proacl::text, ',' order by oid)) from pg_proc where proname like '%supplement%') as grants;
begin;
\ir ../migrations/20261222120000_supplement_scan.sql
commit;
select t.is('second run changes nothing', (select row(count(*), (select count(*) from member_supplement_ticks), (select count(*) from pg_policies), (select count(*) from pg_constraint), (select count(*) from pg_class where relnamespace = 'public'::regnamespace),
  (select md5(string_agg(proacl::text, ',' order by oid)) from pg_proc where proname like '%supplement%'))::text from member_supplement_items), (select row(items, ticks, policies, constraints, classes, grants)::text from seen));
-- Erasure: the member's rows go, the review row stays in the clinical file.
delete from member_supplement_items where patient_id = 'aa000000-0000-4000-8000-000000000001';
select t.is('ticks go with their item', (select count(*)::int from member_supplement_ticks where patient_id = 'aa000000-0000-4000-8000-000000000001'), 0);
select t.is('review rows stay', (select count(*) > 0 from patient_substance_candidates), true);
\echo supplement_scan_local: all passed
