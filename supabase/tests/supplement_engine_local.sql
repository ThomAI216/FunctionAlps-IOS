-- Local proof of migrations/20261223120000_supplement_engine.sql on a throwaway PostgreSQL 16. Never run it on CM OS: it creates stubs.
--   createdb supp && psql -X -v ON_ERROR_STOP=1 -d supp -f supabase/tests/supplement_engine_local.sql
-- Starts with supplement_scan_local.sql (its stubs, its people, its checks), adds what production has and that one lacks, then
-- runs the engine twice. Every check raises when it fails; the last line says "all passed".
\ir supplement_scan_local.sql

-- ── More of production ───────────────────────────────────────────────────────────────────────────
create table member_food_life (patient_id uuid primary key, data jsonb);
create function _food_later(p_time text, p_minutes integer) returns text language sql immutable set search_path = public, pg_temp as $$ select to_char(p_time::time + make_interval(mins => p_minutes), 'HH24:MI'); $$;
create function _food_life_defaults(p_patient uuid) returns jsonb language sql stable as $$
  select jsonb_build_object('life', jsonb_build_object('days', (select jsonb_agg(jsonb_build_object('weekday', d, 'wake', '07:00', 'sleep', '23:00', 'training', '[]'::jsonb,
    'meals', '[{"slot":"breakfast","at":"08:00"},{"slot":"lunch","at":"12:30"},{"slot":"dinner","at":"19:30"}]'::jsonb)) from generate_series(1, 7) d))) $$;
create function _food_member() returns uuid language plpgsql stable as $$ declare v uuid := current_member_patient_id(); begin if v is null then raise exception 'not a member' using errcode = '42501'; end if; return v; end $$;
create table member_ai_usage (patient_id uuid, day date, feature text, uses int not null, primary key (patient_id, day, feature));
create table nb_patient_app_profiles (patient_id uuid, locale text, timezone text);
alter table patients add column preferred_language text not null default 'en', add column archived_at timestamptz;
alter table users add column role text not null default 'nutritionist', add column status text not null default 'active';
create or replace function is_demo_user() returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from users u where u.auth_user_id = auth.uid() and u.clinic_id = 'dec0dec1-0000-4000-a000-000000000001') $$;
create function get_current_user_role() returns text language sql stable security definer set search_path = public as $$ select role from users where auth_user_id = auth.uid() $$;
create function is_lead_or_above() returns boolean language sql stable security definer set search_path = public as $$ select get_current_user_role() in ('lead_nutritionist','super_admin') $$;

alter table substance_entities add column created_at timestamptz not null default now(), add column updated_at timestamptz not null default now(), add column verified_by uuid references users(id), add column verified_at timestamptz,
  add check (kind in ('drug','supplement_compound','supplement_product')), add check (status in ('draft','verified','deprecated')), alter column status set not null, alter column canonical_name set not null;
create unique index on substance_entities (kind, lower(canonical_name));
alter table substance_aliases add column lang text not null default 'en' check (lang in ('en','fr','de','it')), add column source text not null default 'manual' check (source in ('manual','extraction','import'));
create unique index on substance_aliases (entity_id, lower(alias));
alter table product_ingredients add unique (product_entity_id, sort), add check (amount_basis in ('elemental','compound','unknown'));
alter table manufacturers add column created_at timestamptz not null default now();
create table product_images (id uuid primary key default gen_random_uuid(), entity_id uuid not null references substance_entities(id) on delete cascade, kind text not null check (kind in ('front','label','promo','molecule')),
  storage_path text, source_url text not null default '', chosen boolean not null default false, fetched_at timestamptz not null default now(), unique (entity_id, kind, source_url));
create table supplement_catalog (id uuid primary key default gen_random_uuid(), name text not null, substance_entity_id uuid);
alter table care_plan_items add column title text;
alter table supplement_plans add column supplement_catalog_id uuid, add column client_share jsonb;
alter table supplement_logs add column if not exists taken_at timestamptz;
create table patient_substances (id uuid primary key default gen_random_uuid(), patient_id uuid, care_plan_item_id uuid, status text default 'active');
create table patient_substance_brands (id uuid primary key default gen_random_uuid(), patient_substance_id uuid, product_entity_id uuid, rank int, created_at timestamptz default now());
create schema storage;
grant usage on schema storage to anon, authenticated, service_role;
create table storage.objects (id uuid primary key default gen_random_uuid(), bucket_id text, name text);
alter table storage.objects enable row level security;
grant select on storage.objects to anon, authenticated;

-- ── The migration and the seed, twice ────────────────────────────────────────────────────────────
begin;
\ir ../migrations/20261223120000_supplement_engine.sql
commit;
\ir ../seed/supplement_timings.sql
create temp table seen2 as select (select count(*) from pg_policies) as policies, (select count(*) from pg_constraint) as constraints, (select count(*) from pg_class where relnamespace = 'public'::regnamespace) as classes,
  (select md5(string_agg(proacl::text, ',' order by oid)) from pg_proc where pronamespace = 'public'::regnamespace) as grants, (select md5(string_agg(t::text, '' order by key)) from supplement_timings t) as seeded;
begin;
\ir ../migrations/20261223120000_supplement_engine.sql
commit;
\ir ../seed/supplement_timings.sql
select t.is('second run changes nothing', (select row((select count(*) from pg_policies), (select count(*) from pg_constraint), (select count(*) from pg_class where relnamespace = 'public'::regnamespace),
  (select md5(string_agg(proacl::text, ',' order by oid)) from pg_proc where pronamespace = 'public'::regnamespace), (select md5(string_agg(t::text, '' order by key)) from supplement_timings t))::text),
  (select row(policies, constraints, classes, grants, seeded)::text from seen2));
select t.is('the seed: all drafts, two for an empty stomach, 13 cautions in both languages', (select concat_ws(' ', count(*), count(*) filter (where status = 'ai_draft'), string_agg(key, ',' order by key) filter (where empty_stomach),
  count(caution_en), count(caution_fr)) from supplement_timings), '50 50 alpha_lipoic_acid,iron 13 13');
select t.is('the seed holds no caution its row has no source for', (select string_agg(key, ',') from supplement_timings where caution_en is not null and key in ('ginseng','iodine','zinc','magnesium','melatonin')), null);
delete from supplement_timings;

-- ── Who may do what ──────────────────────────────────────────────────────────────────────────────
delete from member_supplement_items; delete from substance_aliases; delete from product_ingredients; delete from substance_entities; delete from manufacturers;
create function t.as(p_uid text, p_role text default 'authenticated') returns void language plpgsql as $$
begin perform set_config('role', 'none', false); perform set_config('test.uid', coalesce(p_uid, ''), false); if p_role is not null then perform set_config('role', p_role, false); end if; end $$;
create function t.a() returns void language sql as $$ select t.as('a0000000-0000-4000-8000-000000000001') $$;
create function t.b() returns void language sql as $$ select t.as('b0000000-0000-4000-8000-000000000002') $$;
create function t.lead() returns void language sql as $$ select t.as('5a000000-0000-4000-8000-000000000003') $$;
create function t.server() returns void language sql as $$ select t.as(null, 'service_role') $$;
create function t.me() returns void language sql as $$ select t.as(null, null) $$;
insert into clinics values ('dec0dec1-0000-4000-a000-000000000001');
insert into users (id, auth_user_id, clinic_id, role) values ('1ead0000-0000-4000-8000-000000000001', '5a000000-0000-4000-8000-000000000003', 'c0000000-0000-4000-8000-000000000001', 'lead_nutritionist'),
  ('1ead0000-0000-4000-8000-000000000002', '5a000000-0000-4000-8000-000000000004', 'dec0dec1-0000-4000-a000-000000000001', 'super_admin');
do $$ declare f record; x text; begin
  for f in select p.oid, p.proname, p.oid::regprocedure::text as sig from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname like '%supplement%' or p.proname = 'member_ai_take')
            and p.proname not in ('supplement_plan_is_due','supplement_plan_is_shared') loop
    if has_function_privilege('anon', f.oid, 'execute') then raise exception 'FAILED % is open to anon', f.sig; end if;
    if has_function_privilege('authenticated', f.oid, 'execute') <> (f.proname like 'member\_%' or f.proname like 'staff\_%' or f.proname = 'supplement_image_member_can_read') then raise exception 'FAILED rights of %', f.sig; end if;
  end loop;
  foreach x in array array['supplement_lookups','supplement_use_profiles','supplement_timings','supplement_learned','supplement_insights','supplement_decisions'] loop
    perform t.is('anon: ' || x, has_table_privilege('anon', x, 'select,insert,update,delete'), false);
    perform t.is('signed in, writing: ' || x, has_table_privilege('authenticated', x, 'insert,update,delete'), false);
    perform t.is('fenced from the demo: ' || x, (select count(*)::int from pg_policies where tablename = x and policyname = 'demo_fence'), 1);
  end loop;
  perform t.is('no person in a lookup', (select count(*)::int from information_schema.columns where table_name = 'supplement_lookups' and column_name ~ '(patient|user|member|person|owner|created_by)'), 0);
end $$;
select t.as('5a000000-0000-4000-8000-000000000001');
select t.refuses('staff is no member: lookup', '42501', 'select member_supplement_lookup(gen_random_uuid())');
select t.refuses('staff is no member: day', '42501', 'select member_supplement_day()');
select t.refuses('staff is no member: tips', '42501', $$select member_supplement_tips('own:x')$$);
select t.refuses('a nutritionist is no lead: reviews', '42501', 'select staff_supplement_reviews()');
select t.refuses('a nutritionist is no lead: decide', '42501', $$select staff_supplement_decide('timing', 'caffeine', true)$$);
select t.as('5a000000-0000-4000-8000-000000000004');
select t.refuses('a demo lead decides nothing', '42501', $$select staff_supplement_decide('timing', 'caffeine', true)$$);
select t.a();
select t.refuses('a member is no lead', '42501', 'select staff_supplement_reviews()');
select t.refuses('a member starts no search in the database', '42501', $$select supplement_lookup_start('x', 'x', null, null, 'en')$$);
select t.refuses('a member reads no lookup', '42501', 'select * from supplement_lookups');
select t.refuses('unknown lookup', 'P0002', 'select member_supplement_lookup(gen_random_uuid())');

-- ── A search: one for everyone, completed for who waits ──────────────────────────────────────────
select t.me();
create function t.found(p_more jsonb default '{}') returns jsonb language sql as $$ select '{"ref":"web:maker.ch","name":"Night Calm","brand":"Alpen Labs","maker":"Alpen Labs AG","form":"capsule","unit":"capsule","per":"unit",
  "units_per_serving":2,"source":"web","source_name":"maker.ch","source_url":"https://maker.ch/night","sure":"check",
  "facts":[{"name":"Magnesium","form":"bisglycinate","amount":100,"unit":"mg","nutrient_key":"magnesium_mg"},{"name":"Caffeine","amount":40,"unit":"mg"},{"name":"Creatine","amount":1.5,"unit":"g"}],
  "other_ingredients":"Cellulose","use":{"form":"capsule","taken_as":"swallow","temperature":"any","rhythm":"around_training","hack":"x"},"best_moments":["evening","nonsense"],"with_food":true,
  "moments_why":[{"moment":"evening","reason":"The maker says so.","source_url":"https://maker.ch/night"}],
  "images":[{"kind":"front","storage_path":"supplements/1/front-1.jpg","source_url":"https://maker.ch/f.jpg"},{"kind":"label","storage_path":"supplements/1/label-1.jpg","source_url":"https://maker.ch/l.jpg"},
            {"kind":"label","storage_path":"../secret.jpg","source_url":"https://maker.ch/x.jpg"}]}'::jsonb || p_more $$;
create function t.sources() returns jsonb language sql as $$ select '[{"title":"Maker","url":"https://maker.ch/night","about":"product"},{"title":"Study","url":"https://doi.org/10.1/x","about":"moment"}]'::jsonb $$;
create function t.typed(p_name text, p_more jsonb default '{}') returns jsonb language sql as $$
  select jsonb_build_object('product', jsonb_build_object('name', p_name, 'source', 'typed', 'facts', '[]'::jsonb), 'moments', '["evening"]'::jsonb, 'units', 1) || p_more $$;
create function t.row(p_k text) returns jsonb language sql stable as $$ select x from jsonb_array_elements(member_own_supplements()) x where x ->> 'id' = t.got(p_k) $$;
create table t.one (k text primary key, id uuid);
grant all on t.one to public;
create function t.id(p_k text) returns uuid language sql stable as $$ select id from t.one where k = p_k $$;
grant execute on all functions in schema t to public;

select t.server();
do $$ declare r jsonb := supplement_lookup_start('Alpen Labs · Night-Calm', 'night calm', 'Alpen Labs', null, 'en'); begin
  perform t.is('started', r - 'id', '{"status":"queued","created":true}'::jsonb);
  insert into t.one values ('l1', (r ->> 'id')::uuid);
  perform t.is('the same product again: no second search', supplement_lookup_start('alpen labs night calm', 'night calm', null, null, 'fr'), jsonb_build_object('id', t.id('l1'), 'status', 'queued', 'created', false));
  perform t.is('step', supplement_lookup_step(t.id('l1'), 'searching'), jsonb_build_object('id', t.id('l1'), 'status', 'searching'));
  perform t.is('asked twice', (select asked from supplement_lookups where id = t.id('l1')), 2);
  perform t.is('above the day''s limit', supplement_lookup_start('something else', 'x', null, null, 'en', 1), '{"status":"daily_limit","created":false}'::jsonb);
  perform t.is('above the limit an open one is still given', supplement_lookup_start('alpen labs night calm', 'x', null, null, 'en', 1) ->> 'created', 'false');
end $$;
select t.refuses('no key', '22023', $$select supplement_lookup_start(' - ', 'x', null, null, 'en')$$);
select t.refuses('unknown step', '22023', $$select supplement_lookup_step(t.id('l1'), 'done')$$);

select t.a();
select t.is('the member sees it searching', member_supplement_lookup(t.id('l1')), jsonb_build_object('id', t.id('l1'), 'status', 'searching'));
select t.keep('wait', member_own_supplement_put(null, t.typed('night calm', jsonb_build_object('lookup_id', t.id('l1'), 'purpose', 'sleep'))) ->> 'id');
select t.keep('five', member_own_supplement_put(null, t.typed('x', jsonb_build_object('lookup_id', t.id('l1'), 'units', 5, 'moments', '["noon"]'::jsonb, 'product', '{"name":"night calm drops","unit":"drop","source":"typed"}'::jsonb))) ->> 'id');
select t.keep('hand', member_own_supplement_put(null, t.typed('mine', jsonb_build_object('lookup_id', t.id('l1'), 'moments', '["morning"]'::jsonb))) ->> 'id');
select t.is('three rows', (select count(distinct v)::int from t.kept where k in ('wait','five','hand')), 3);
select member_own_supplement_put(t.own('hand'), t.typed('My own words', jsonb_build_object('lookup_id', t.id('l1'), 'moments', '["morning"]'::jsonb)));
select t.is('waiting', t.row('wait') #>> '{product,status}' || ' ' || (t.row('wait') ->> 'purpose') || ' ' || (t.row('wait') ->> 'lookup_id'), 'searching sleep ' || t.id('l1'));
select t.is('corrected by hand: waits no more', t.row('hand') #>> '{product,status}', null);
select t.refuses('unknown purpose', '22023', $$select member_own_supplement_put(null, t.typed('x', '{"purpose":"weight"}'))$$);
select t.is('odd ids never stop a save', member_own_supplement_put(null, t.typed('odd ids', '{"entity_id":"abc","lookup_id":"aaaaaaaa-0000-4000-8000-000000000000"}')) ? 'id', true);

select t.server();
do $$ declare r jsonb := supplement_lookup_finish(p_id => t.id('l1'), p_status => 'done', p_product => t.found(), p_sources => t.sources(), p_spent => '{"searches":3}', p_error => null); begin
  insert into t.one values ('e1', (r ->> 'entity_id')::uuid);
  perform t.is('finished', r - 'entity_id', '{"is_new":true,"waiting":2}'::jsonb);
  perform t.is('finished twice changes nothing', supplement_lookup_finish(t.id('l1'), 'done', t.found('{"name":"Other"}'), null, null, null), jsonb_build_object('entity_id', t.id('e1'), 'is_new', false, 'waiting', 0));
  perform t.is('the bank as the dashboard writes it', (select row(e.kind, e.canonical_name, e.status, m.name, e.client_text_status)::text from substance_entities e join manufacturers m on m.id = e.manufacturer_id where e.id = t.id('e1')),
    '(supplement_product,"Alpen Labs Night Calm",draft,"Alpen Labs",none)');
  perform t.is('lines per serving', (select string_agg(concat_ws(' ', sort, label_text, amount_value, amount_unit, per_serving, amount_basis), ' | ' order by sort) from product_ingredients where product_entity_id = t.id('e1')),
    '0 Magnesium (bisglycinate) 200 mg 2 capsules elemental | 1 Caffeine 80 mg 2 capsules unknown | 2 Creatine 3000 mg 2 capsules unknown');
  perform t.is('pictures, the odd path left out', (select string_agg(concat_ws(' ', kind, storage_path, bucket, chosen), ' | ' order by kind) from product_images),
    'front supplements/1/front-1.jpg product-images t | label supplements/1/label-1.jpg product-images f');
  perform t.is('use profile', (select row(form, taken_as, temperature, rhythm, best_moments, with_food, status)::text from supplement_use_profiles), '(capsule,swallow,any,around_training,{evening},t,ai_draft)');
end $$;

select t.a();
do $$ declare r jsonb := t.row('wait'); l jsonb := member_supplement_lookup(t.id('l1')); begin
  perform t.is('completed', concat_ws(' · ', r ->> 'name', r #>> '{product,brand}', r #>> '{product,status}', r #>> '{product,reviewed}', r #>> '{product,entity_id}', r #>> '{product,image}'),
    'Alpen Labs Night Calm · Alpen Labs · found · false · ' || t.id('e1') || ' · supplements/1/front-1.jpg');
  perform t.is('what they said stays', concat_ws(' ', r ->> 'purpose', r ->> 'moments', r ->> 'units_per_moment', r ->> 'unit'), 'sleep ["evening"] 1 capsule');
  perform t.is('composition per unit', r #> '{product,facts,0,amount}', '100'::jsonb);
  perform t.is('pack facts only', r #> '{product,use}', '{"form":"capsule","taken_as":"swallow","temperature":"any"}'::jsonb);
  perform t.is('another unit: their words stay', t.row('five') ->> 'name' || ' ' || (t.row('five') #>> '{product,entity_id}'), 'night calm drops ' || t.id('e1'));
  perform t.is('their own words are never replaced', t.row('hand') ->> 'name', 'My own words');
  perform t.is('lookup done', concat_ws(' ', l ->> 'status', l #>> '{product,reviewed}', l #>> '{product,status}', l #>> '{product,source}'), 'done false found web');
  perform t.is('nothing internal leaves', (l || r)::text ~ '(best_moments|with_food|moments_why|maker says|spent|asked|around_training)', false);
  perform t.is('a draft is found in the bank', member_supplement_catalogue('night calm') -> 0 ->> 'entity_id' || (member_supplement_catalogue('night calm') -> 0 ->> 'reviewed'), t.id('e1') || 'false');
  perform t.is('nothing on moment or effect', member_supplement_tips(t.got('wait')), '[]'::jsonb);
end $$;
-- Opened before the search ended, saved after: what was found stays.
select member_own_supplement_put(t.own('wait'), t.typed('night calm', jsonb_build_object('lookup_id', t.id('l1'), 'purpose', 'sleep', 'moments', '["evening","morning"]'::jsonb)));
select t.is('an old page does not undo it', jsonb_array_length(t.row('wait') #> '{product,facts}') || (t.row('wait') ->> 'moments'), '3["morning", "evening"]');
-- Added after the search has ended.
select t.keep('late', member_own_supplement_put(null, t.typed('nc', jsonb_build_object('lookup_id', t.id('l1'), 'moments', '["bedtime"]'::jsonb))) ->> 'id');
select t.is('completed at once', t.row('late') ->> 'name', 'Alpen Labs Night Calm');

select t.server();
do $$ declare r jsonb; begin
  perform t.is('found less than 30 days ago', supplement_lookup_start('alpen labs night calm', 'x', null, null, 'en') - 'id', '{"status":"done","created":false}'::jsonb);
  r := supplement_lookup_start('7610000000017', null, null, '7610000000017', 'en');
  r := supplement_lookup_finish((r ->> 'id')::uuid, 'done', t.found('{"name":"Night calm!","facts":[{"name":"Zinc","amount":5,"unit":"mg"}],"use":{"form":"powder"}}'), t.sources(), null, null);
  perform t.is('the same product, now with its barcode', r, jsonb_build_object('entity_id', t.id('e1'), 'is_new', false, 'waiting', 0));
  perform t.is('completed, not overwritten', (select count(*) from product_ingredients) || (select form || barcodes::text from supplement_use_profiles), '3capsule{7610000000017}');
  r := supplement_lookup_start('zen night calm', 'x', 'Zen', null, 'fr');
  insert into t.one values ('l2', (r ->> 'id')::uuid);
  r := supplement_lookup_finish(t.id('l2'), 'done', t.found('{"brand":"Zen","per":"serving","unit":"scoop","units_per_serving":1,"use":null,"images":null,"best_moments":null}'), null, null, null);
  perform t.is('another brand is another product', r ->> 'is_new', 'true');
  insert into t.one values ('e2', (r ->> 'entity_id')::uuid);
  r := supplement_lookup_start('lost', 'lost', null, null, 'en');
  insert into t.one values ('l3', (r ->> 'id')::uuid);
  r := supplement_lookup_start('gone', 'gone', null, null, 'en');
  perform t.is('not found', supplement_lookup_finish((r ->> 'id')::uuid, 'not_found', null, '[]', null, 'not_found'), '{"entity_id":null,"is_new":false,"waiting":0}'::jsonb);
  perform t.is('not found is searched again', supplement_lookup_start('gone', 'gone', null, null, 'en') ->> 'created', 'true');
end $$;
select t.me();
update supplement_lookups set created_at = now() - interval '11 minutes' where id = t.id('l3');
select t.a();
select t.is('open for over 10 minutes', member_supplement_lookup(t.id('l3')) ->> 'status', 'failed');
select t.server();
select t.is('… and searched again', supplement_lookup_start('lost', 'lost', null, null, 'en') ->> 'created', 'true');
select t.is('… while the late answer still counts', supplement_lookup_finish(t.id('l3'), 'done', t.found('{"name":"Lost","brand":null,"images":[]}'), '[]', null, null) ->> 'is_new', 'true');
select t.refuses('an odd product is refused', '22023', $$select supplement_lookup_finish((supplement_lookup_start('odd', 'x', null, null, 'en') ->> 'id')::uuid, 'done', '{"name":""}', null, null, null)$$);
select t.a();
select t.is('by barcode', member_supplement_catalogue('7610000000017') -> 0 ->> 'name', 'Alpen Labs Night Calm');

-- ── The day, the effect: nothing before a person approved it ─────────────────────────────────────
select t.me();
insert into supplement_timings (key, name_en, name_fr, aliases, kind, starts_min, peaks_min, ends_min, best_moments, with_food, empty_stomach, why_en, why_fr, caution_en, caution_fr, sources) values
  ('caffeine', 'Caffeine', 'Caféine', '{koffein,guarana}', 'felt', null, 60, 360, '{morning}', null, false, 'Why caffeine.', 'Pourquoi la caféine.', null, null, '[{"title":"Paper","doi":"10.1000/abc","url":null},{"title":"No address"}]'),
  ('magnesium', 'Magnesium', 'Magnésium', '{}', 'builds', null, null, null, '{evening}', true, false, 'Why magnesium.', 'Pourquoi le magnésium.', 'Care with magnesium.', 'Attention au magnésium.', '[]'),
  ('iron', 'Iron', 'Fer', '{}', 'builds', null, null, null, '{morning}', false, true, 'Why iron.', 'Pourquoi le fer.', null, null, '[]'),
  ('beta_alanine', 'Beta-alanine', 'Bêta-alanine', '{β-alanine}', 'builds', null, null, null, '{}', null, false, null, null, null, null, '[]'),
  ('valerian', 'Valerian', 'Valériane', '{}', 'felt', null, null, 300, '{bedtime}', null, false, null, null, null, null, '[]');
select t.refuses('with food and on an empty stomach', '23514', $$update supplement_timings set empty_stomach = true where key = 'magnesium'$$);
select t.is('compounds of a label', (select string_agg(key, ' ' order by line) from _supplement_compounds(array['Magnesium stearate','Extrait de guarana','Magnésium (citrate)','Caffeine-free tea','sans caféine','L-Alanine','β-Alanine'])), 'caffeine magnesium beta_alanine');
insert into member_food_life select 'aa000000-0000-4000-8000-000000000001', jsonb_build_object('days', jsonb_agg(jsonb_build_object('weekday', d, 'wake', '06:00', 'sleep', '22:15', 'meals', '[{"slot":"dinner","at":"18:45"}]'::jsonb, 'training', '[]'::jsonb)))
  from generate_series(1, 7) d;
insert into care_plan_items (id, title, visibility_class, status) values ('cc000000-0000-4000-8000-000000000001', 'Magnesium', 'patient_visible', 'approved'), ('cc000000-0000-4000-8000-000000000002', 'Secret', 'internal_clinical', 'approved'),
  ('cc000000-0000-4000-8000-000000000003', 'Iron', 'patient_visible', 'approved');
insert into supplement_catalog (id, name) values ('cb000000-0000-4000-8000-000000000001', 'Magnesium glycinate'), ('cb000000-0000-4000-8000-000000000003', 'Iron');
insert into supplement_plans (id, patient_id, care_plan_item_id, moments, supplement_catalog_id) values
  ('dd000000-0000-4000-8000-000000000001', 'aa000000-0000-4000-8000-000000000001', 'cc000000-0000-4000-8000-000000000001', '{bedtime}', 'cb000000-0000-4000-8000-000000000001'),
  ('dd000000-0000-4000-8000-000000000002', 'aa000000-0000-4000-8000-000000000001', 'cc000000-0000-4000-8000-000000000002', '{morning}', null),
  ('dd000000-0000-4000-8000-000000000003', 'aa000000-0000-4000-8000-000000000001', 'cc000000-0000-4000-8000-000000000003', '{evening}', 'cb000000-0000-4000-8000-000000000003');
create function t.taken(p_id text, p_moment text) returns jsonb language sql stable as $$ select x from jsonb_array_elements(member_supplement_day() -> 'taken') x where x ->> 'id' = p_id and x ->> 'moment' = p_moment $$;
select t.a();
select t.keep('iron', member_own_supplement_put(null, t.typed('Iron 14')) ->> 'id');
select t.is('no effect while it is a draft', member_supplement_day()::text ~ '(effect|caution|empty_stomach)', false);
select t.is('usual times of their week', concat_ws(' ', t.taken(t.got('wait'), 'morning') ->> 'at', t.taken(t.got('wait'), 'evening') ->> 'at', t.taken('dd000000-0000-4000-8000-000000000001', 'bedtime') ->> 'at', t.taken(t.got('five'), 'noon') ->> 'at'),
  '06:30 18:45 21:45 12:30');
select t.is('a hidden prescription stays hidden', member_supplement_day()::text like '%Secret%', false);
select t.refuses('a day too far', '22023', $$select member_supplement_day('2020-01-01')$$);
select member_own_supplement_log(t.own('wait'), 'evening', true);
select t.is('ticked: the time of the tick', t.taken(t.got('wait'), 'evening') ->> 'at' || (t.taken(t.got('wait'), 'evening') ->> 'ticked'), to_char((select taken_at from member_supplement_ticks where item_id = t.own('wait') and moment = 'evening') at time zone 'Europe/Zurich', 'HH24:MI') || 'true');
select member_own_supplement_log(t.own('wait'), 'morning', true, patient_local_today(null) - 1);
select t.is('ticked a day later: the usual time', (select x ->> 'at' from jsonb_array_elements(member_supplement_day(patient_local_today(null) - 1) -> 'taken') x where x ->> 'id' = t.got('wait') and x ->> 'moment' = 'morning'), '06:30');
select t.b();
select t.is('another member''s day holds nothing of theirs', member_supplement_day()::text ~ '(own:|dd000000|Night Calm)', false);
select t.refuses('another member''s item has no tips for them', 'P0002', $$select member_supplement_tips(t.got('wait'))$$);

-- ── The practice decides ─────────────────────────────────────────────────────────────────────────
select t.lead();
do $$ declare r jsonb := staff_supplement_reviews(); begin
  perform t.is('what waits', (select string_agg(k || ' ' || n, ', ' order by k) from (select x ->> 'kind' as k, count(*) as n from jsonb_array_elements(r) x group by 1) z), 'product 3, timing 5, use 3');
  perform t.is('the reason for a moment is for them', (select x #>> '{data,moments_why,0,reason}' from jsonb_array_elements(r) x where x ->> 'kind' = 'use' and x ->> 'id' = t.id('e1')::text), 'The maker says so.');
  perform t.is('no member in it', r::text like '%aa000000-%', false);
end $$;
select t.refuses('no answer is no decision', '22023', $$select staff_supplement_decide('timing', 'caffeine', null)$$);
select t.refuses('unknown kind', '22023', $$select staff_supplement_decide('member', 'x', true)$$);
select t.refuses('status is not an edit', '22023', $$select staff_supplement_decide('timing', 'caffeine', true, '{"status":"approved"}')$$);
select t.refuses('unknown row', 'P0002', $$select staff_supplement_decide('timing', 'gold', true)$$);
select t.refuses('felt with only its end is not approved', '22023', $$select staff_supplement_decide('timing', 'valerian', true)$$);
select t.refuses('a caution in one language only', '22023', $$select staff_supplement_decide('timing', 'caffeine', true, '{"caution_en":"Only here."}')$$);
select t.is('refused rows need nothing', staff_supplement_decide('timing', 'valerian', false) ->> 'status', 'rejected');
select t.is('felt with its start and end is', staff_supplement_decide('timing', 'valerian', true, '{"starts_min":30}') ->> 'status', 'approved');
select t.is('felt with its peak is', staff_supplement_decide('timing', 'caffeine', true, '{"ends_min":300,"ends_is_floor":true}'), '{"kind":"timing","id":"caffeine","status":"approved"}'::jsonb);
do $$ begin if (select ends_is_floor from supplement_timings where key = 'caffeine') is distinct from true then raise exception 'FAILED staff can mark an end as a floor'; end if; end $$;
select staff_supplement_decide('timing', 'magnesium', true);
select staff_supplement_decide('timing', 'iron', true);
select t.is('dated and signed', (select approved_by::text || (approved_at is not null) from supplement_timings where key = 'caffeine') || (select count(*) from supplement_decisions where decided_by = '1ead0000-0000-4000-8000-000000000001'), '1ead0000-0000-4000-8000-000000000001true5');
select t.a();
select t.is('the effect: the felt one before the first line, no invented start', t.taken(t.got('wait'), 'evening') -> 'effect', '{"key":"caffeine","kind":"felt","peaks":60,"ends":300,"ends_floor":true,"label":"Caffeine","words":"Why caffeine."}'::jsonb);
select t.is('a prescription by its name, with its caution', t.taken('dd000000-0000-4000-8000-000000000001', 'bedtime') -> 'effect', '{"key":"magnesium","kind":"builds","label":"Magnesium","words":"Why magnesium.","caution":"Care with magnesium."}'::jsonb);
select t.is('empty stomach', t.taken(t.got('iron'), 'evening') #> '{effect,empty_stomach}', 'true'::jsonb);
select t.is('… not over a prescription', t.taken('dd000000-0000-4000-8000-000000000003', 'evening') -> 'effect', '{"key":"iron","kind":"builds","label":"Iron","words":"Why iron."}'::jsonb);
select t.is('tips: every caution, also of a line that is not the main one', member_supplement_tips(t.got('wait')), '[{"kind":"moment","text":"Best moment: in the morning.","sources":[{"title":"Paper","url":"https://doi.org/10.1000/abc"}]},
  {"kind":"effect","text":"Why caffeine.","sources":[{"title":"Paper","url":"https://doi.org/10.1000/abc"}]},{"kind":"caution","text":"Care with magnesium.","sources":[]}]'::jsonb);
select t.is('tips: empty stomach', member_supplement_tips(t.got('iron')) -> 1, '{"kind":"food","text":"Best on an empty stomach.","empty_stomach":true,"sources":[]}'::jsonb);
select t.is('a prescription: nothing on moment or food', member_supplement_tips('dd000000-0000-4000-8000-000000000001'), '[{"kind":"effect","text":"Why magnesium.","sources":[]},{"kind":"caution","text":"Care with magnesium.","sources":[]}]'::jsonb);
select t.refuses('a hidden prescription', 'P0002', $$select member_supplement_tips('dd000000-0000-4000-8000-000000000002')$$);
select t.lead();
select staff_supplement_decide('use', t.id('e1')::text, true);
select staff_supplement_decide('product', t.id('e1')::text, true, '{"facts":[{"name":"Magnesium","amount":120,"unit":"mg"}]}');
select t.is('verified', (select status || verified_by from substance_entities where id = t.id('e1')), 'verified1ead0000-0000-4000-8000-000000000001');
select t.a();
select t.is('the product''s own moment first, with its page about the moment', member_supplement_tips(t.got('wait')) -> 0, '{"kind":"moment","text":"Best moment: in the evening.","sources":[{"title":"Study","url":"https://doi.org/10.1/x"}]}'::jsonb);
select t.is('with food', member_supplement_tips(t.got('wait')) -> 1 ->> 'text', 'Best taken with food.');
select t.is('corrected and checked for who holds it', t.row('wait') #>> '{product,reviewed}' || (t.row('wait') #>> '{product,facts}') || (t.row('wait') #>> '{product,use,rhythm}'), 'true[{"name": "Magnesium", "unit": "mg", "amount": 120}]around_training');
select t.is('own words untouched', t.row('hand') ->> 'name', 'My own words');
select t.me();
update patients set preferred_language = 'fr' where id = 'aa000000-0000-4000-8000-000000000001';
select t.server();
select supplement_lookup_finish((supplement_lookup_start('again', 'x', null, null, 'en') ->> 'id')::uuid, 'done', t.found('{"facts":[{"name":"Zinc"}],"best_moments":["morning"],"with_food":false}'), '[]', null, null);
select t.me();
select t.is('verified is never overwritten', (select string_agg(label_text, ',') from product_ingredients where product_entity_id = t.id('e1')) || (select best_moments::text || with_food from supplement_use_profiles where entity_id = t.id('e1')), 'Magnesium{evening}true');
select t.a();
select t.is('in French', member_supplement_tips(t.got('wait')) -> 0 ->> 'text', 'Le meilleur moment : le soir.');

-- ── Pictures ─────────────────────────────────────────────────────────────────────────────────────
select t.me();
insert into storage.objects (bucket_id, name) values ('product-images', 'supplements/1/front-1.jpg'), ('product-images', 'supplements/9/front-1.jpg'), ('substance-images', 'supplements/1/front-1.jpg');
select t.a();
select t.is('a picture of the bank, nothing else', (select string_agg(bucket_id || '/' || name, ',') from storage.objects), 'product-images/supplements/1/front-1.jpg');
select t.as(null, 'anon');
select t.is('nothing for anyone else', (select count(*)::int from storage.objects), 0);

-- Refused: gone for everyone, never searched again.
select t.lead();
select t.is('refused', staff_supplement_decide('product', t.id('e2')::text, false) ->> 'status', 'deprecated');
select t.a();
select t.is('taken out of the search', member_supplement_catalogue('zen night calm')::text like '%Zen%', false);
select t.is('taken out of the lookup', member_supplement_lookup(t.id('l2')), jsonb_build_object('id', t.id('l2'), 'status', 'not_found'));
select t.server();
select t.is('not searched again', supplement_lookup_start('zen night calm', 'x', null, null, 'en'), jsonb_build_object('id', t.id('l2'), 'status', 'not_found', 'created', false));
select t.is('not brought back by another key', supplement_lookup_finish((supplement_lookup_start('zen calm', 'x', null, null, 'en') ->> 'id')::uuid, 'done', t.found('{"brand":"Zen"}'), null, null, null), '{"entity_id":null,"is_new":false,"waiting":0}'::jsonb);

-- ── Learning: ten people, or nothing ─────────────────────────────────────────────────────────────
select t.me();
delete from member_supplement_items;
create function t.people(p_from int, p_to int, p_clinic uuid default 'c0000000-0000-4000-8000-000000000001') returns void language plpgsql as $$
declare v uuid; i uuid; begin for n in p_from..p_to loop
  v := ('ee000000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid;
  insert into patients (id, clinic_id) values (v, p_clinic);
  insert into member_supplement_items (patient_id, name, product, moments, purpose) values (v, 'Magnesium', '{"name":"Magnesium","facts":[{"name":"Magnesium"}]}', '{evening}', 'sleep') returning id into i;
  insert into member_supplement_ticks (item_id, patient_id, taken_date, moment) values (i, v, current_date - 1, 'evening');
end loop; end $$;
select t.people(1, 9);
select t.people(101, 120, 'dec0dec1-0000-4000-a000-000000000001');
insert into member_supplement_items (patient_id, name, product, moments, purpose) select id, 'Magnesium again', '{"name":"Magnesium","facts":[{"name":"Magnesium"}]}', '{evening}', 'sleep' from patients where id = 'ee000000-0000-4000-8000-000000000001';
insert into member_supplement_ticks (item_id, patient_id, taken_date, moment) select id, patient_id, current_date, 'evening' from member_supplement_items where name = 'Magnesium again';
select t.is('nine people (one twice, twenty of the demo): nothing', supplement_learned_refresh() || ' ' || (select count(*) from supplement_learned) || (select count(*) from supplement_insights), '0 00');
select t.refuses('nine cannot even be written', '23514', $$insert into supplement_learned values ('magnesium', 'any', 'evening', 'everyone', 9, 1)$$);
select t.people(10, 10);
select supplement_learned_refresh();
select t.is('ten people', (select string_agg(concat_ws(' ', purpose, moment, training_group, people, share), ' | ' order by purpose) from supplement_learned), 'any evening everyone 10 1.000 | sleep evening everyone 10 1.000');
select t.is('a drafted sentence', (select text_en || ' ' || text_fr || ' ' || status from supplement_insights where purpose = 'sleep'),
  'In our practice, most people who take Magnesium for sleep take it in the evening. Dans notre pratique, la plupart des personnes qui prennent ce complément (Magnésium) pour le sommeil le prennent le soir. ai_draft');
insert into member_food_life select id, '{"days":[{"weekday":1,"training":[{"kind":"strength","at":"07:00"},{"kind":"walk","at":"18:00"}]}]}' from patients where id::text like 'ee%' and clinic_id = 'c0000000-0000-4000-8000-000000000001';
select supplement_learned_refresh();
select t.is('by training', (select string_agg(distinct training_group, ' ' order by training_group) from supplement_learned), 'everyone trains_morning');
select t.keep('ins', (select id::text from supplement_insights where purpose = 'sleep'));
select t.a();
select t.keep('m', member_own_supplement_put(null, t.typed('Magnesium', '{"purpose":"sleep"}')) ->> 'id');
select t.is('not said before it is approved', member_supplement_tips(t.got('m'))::text like '%learned%', false);
select t.lead();
select staff_supplement_decide('insight', t.got('ins'), true, '{"text_fr":"Phrase relue."}');
select t.a();
select t.is('said once approved', (select x - 'sources' from jsonb_array_elements(member_supplement_tips(t.got('m'))) x where x ->> 'kind' = 'learned'), '{"kind":"learned","text":"Phrase relue."}'::jsonb);
select t.me();
update member_supplement_items set status = 'stopped' where patient_id = 'ee000000-0000-4000-8000-000000000010';
select supplement_learned_refresh();
select t.is('one leaves: the count is gone', (select count(*)::int from supplement_learned), 0);
select t.a();
select t.is('… and the sentence with it', member_supplement_tips(t.got('m'))::text like '%learned%', false);
select t.me();
update member_supplement_items set status = 'active', moments = '{morning}' where patient_id::text like 'ee%';
update member_supplement_ticks set moment = 'morning' where patient_id::text like 'ee%';
select supplement_learned_refresh();
select t.is('most changed their moment: a new sentence to look at', (select moment || ' ' || status || ' ' || coalesce(approved_by::text, 'nobody') from supplement_insights where id = t.got('ins')::uuid), 'morning ai_draft nobody');

-- ── The allowance, erasure ───────────────────────────────────────────────────────────────────────
select t.a();
do $$ declare x record; n int; begin
  for x in select * from (values ('coach', 30), ('talk', 20), ('menu', 10), ('supplement', 15), ('supplement_web', 5), ('kitchen', 6), ('recipe', 6)) v(f, most) loop
    n := 0; while member_ai_take(x.f) and n < 50 loop n := n + 1; end loop;
    perform t.is('a day of ' || x.f, n, x.most);
  end loop;
end $$;
select t.refuses('unknown feature', '22023', $$select member_ai_take('magic')$$);
select t.me();
select t.is('no new table holds a member', (select count(*)::int from information_schema.columns where table_schema = 'public' and column_name = 'patient_id' and table_name like 'supplement\_%' and table_name not in ('supplement_plans','supplement_logs')), 0);
\echo supplement_engine_local: all passed
