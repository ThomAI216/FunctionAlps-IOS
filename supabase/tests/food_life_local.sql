-- Local test of migrations/20261222_food_life.sql and 20261222190000_food_life_calendar.sql. NEVER run it on a real database:
-- it creates roles, a stub schema and invented people, and commits them. It refuses to start in a database that already has a public.patients table.
--
-- Needs: PostgreSQL 16 on a unix socket, an empty database, the `functionalps-clinical` repository beside this one. The plan,
-- recipe, grocery and exclusion schema is not copied here: it is the applied SQL itself (p2-sql/apply 1 to 8) on top of
-- that programme's own stub. What production has and that stub lacks stands in part 1.
--
--   createdb food_life
--   psql -X -q -d food_life -v ON_ERROR_STOP=1 \
--     -v p2=/path/to/functionalps-clinical/.claude/programmes/menus-meal-plan/p2-sql \
--     -v migration=/path/to/FunctionAlps-IOS/supabase/migrations/20261222_food_life.sql \
--     -v calendar=/path/to/FunctionAlps-IOS/supabase/migrations/20261222190000_food_life_calendar.sql \
--     -f supabase/tests/food_life_local.sql
--
-- Prints the failed checks, then the count; ends with an error when one failed. Roles stay in the cluster: use a throwaway one.
\set ON_ERROR_STOP on
\set QUIET on
\pset pager off
set client_min_messages = warning;
do $$ begin
  if to_regclass('public.patients') is not null then raise exception 'this database is not empty: refusing to run'; end if;
  if inet_server_addr() is not null then raise exception 'not a local socket: refusing to run'; end if;
end $$;

-- ══ 1. The schema around it ═════════════════════════════════════════════════════════════════════
\i :p2/dry-run/local_stub.sql
begin;
\i :p2/apply/1_food_catalogue.sql
\i :p2/apply/2_recipes.sql
\i :p2/apply/3_exclusions_diets.sql
\i :p2/apply/4_meal_plans.sql
\i :p2/apply/5_groceries.sql
\i :p2/apply/6_plan_maths.sql
\i :p2/apply/7_followup.sql
\i :p2/apply/8_followup.sql
commit;

-- 015_rls_policies.sql
create function public.can_access_patient(p_patient_id uuid) returns boolean as $$
  select exists (select 1 from public.patients p where p.id = p_patient_id and p.clinic_id = public.get_current_user_clinic_id())
$$ language sql security definer stable;
-- 365_demo_fence_tasks_override.sql
create function public.is_demo_user() returns boolean language sql stable security definer set search_path = public, pg_catalog as $$
  select coalesce((auth.jwt() -> 'app_metadata' ->> 'demo') = 'true', false)
      or exists (select 1 from public.users u where u.auth_user_id = auth.uid() and u.clinic_id = 'dec0dec1-0000-4000-a000-000000000001'::uuid) $$;
create function public.demo_fence_on_create_table() returns event_trigger language plpgsql set search_path = public, pg_catalog as $$
declare obj record;
begin
  for obj in select * from pg_event_trigger_ddl_commands() where object_type = 'table' and schema_name = 'public' loop
    if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = split_part(obj.object_identity, '.', 2) and policyname like 'demo_fence%') then
      execute format('create policy demo_fence on %s as restrictive for all to authenticated using (%s) with check (%s)',
                     obj.object_identity, '(select not public.is_demo_user())', '(select not public.is_demo_user())');
    end if;
  end loop;
end $$;
-- 20261113_member_self_erase*.sql (columns from the generated types)
create table public.member_data_classification (table_name text primary key, patient_column text not null, rationale text, classified_by text, classified_at timestamptz,
  data_class text not null constraint member_data_classification_class_chk check (data_class = any (array['clinical_file','operational','consent_evidence','accounting_record','review_required'])));
alter table public.nb_patient_app_profiles add column snacks_per_day int;
-- 20261006_foundation_track.sql, without the questionnaire's own table
create table public.track_questionnaire_response (id uuid primary key default gen_random_uuid(), patient_id uuid not null references public.patients(id) on delete cascade, questionnaire_id text not null,
  answers jsonb not null default '{}', updated_at timestamptz not null default now(), unique (patient_id, questionnaire_id));
-- 385_training_calendar.sql: the RPC's answer, from a table of its own
create table public._workouts (patient_id uuid, day date, start_time time, title text, minutes int);
create function public.member_scheduled_workouts(p_from date, p_to date) returns jsonb language sql stable security definer set search_path = public, pg_catalog as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', gen_random_uuid(), 'scheduled_on', w.day, 'start_time', to_char(w.start_time, 'HH24:MI'), 'status', 'sent', 'title', w.title, 'est_minutes', w.minutes)), '[]')
    from public._workouts w where w.patient_id = public.current_member_patient_id() and w.day between p_from and p_to $$;
create event trigger demo_fence_new_table on ddl_command_end when tag in ('CREATE TABLE', 'CREATE TABLE AS', 'SELECT INTO') execute function public.demo_fence_on_create_table();

-- Foods under their catalogue names, before the migration, so the price seed finds them.
create table public._ids (k text primary key, id uuid not null default gen_random_uuid());
create function public._id(p text) returns uuid language sql stable as $$ select id from public._ids where k = p $$;
insert into public._ids (k) values ('salmon'),('spinach'),('onion'),('onion_cooked'),('oil'),('salt'),('lentils'),('carrots'),('yogurt'),('mystery'),('beef'),('milk'),
  ('uA'),('uB'),('uC'),('uD'),('uS'),('uX'),('A'),('B'),('C'),('D'),('S'),('X'),('clinic2'),
  ('R_salmon'),('R_stew'),('R_yogurt'),('R_small'),('R_mystery'),('R_box'),('R_yogurt_free'),('R_hidden'),('R_mine'),('R_theirs'),('PA'),('PB'),('PD'),
  ('SA0'),('SA1'),('SA2'),('SA3'),('SA4'),('SA5'),('SB0'),('SB1'),('SD0');
insert into public.nb_food_items (id, name, name_fr, category, source, energy_kcal, protein_g, carbs_g, fat_g, fiber_g, magnesium_mg)
select _id(k), n, fr, 'x', 'test', kcal, p, 10, 5, f, mg from (values
  ('salmon', 'Fish, salmon, Atlantic, farmed, raw', 'Saumon, cru', 200, 20, 0, 27), ('spinach', 'Spinach, raw', 'Épinard, cru', 23, 3, 2, 79), ('onion', 'Onions, raw', 'Oignon, cru', 40, 1, 2, 10),
  ('onion_cooked', 'Onions, cooked, boiled, drained', 'Oignon, cuit', 44, 1, 2, 11), ('oil', 'Oil, olive, salad or cooking', 'Huile d''olive', 884, 0, 0, 0), ('salt', 'Salt, table', 'Sel', 0, 0, 0, 1),
  ('lentils', 'Lentils, raw', 'Lentilles, crues', 352, 25, 11, 47), ('carrots', 'Carrots, raw', 'Carotte, crue', 41, 1, 3, 12), ('yogurt', 'Yogurt, plain, whole milk', 'Yaourt nature', 61, 4, 0, 12),
  ('mystery', 'Mystery root', null, 80, 5, 3, 5), ('beef', 'Beef, top sirloin, steak, separable lean only, trimmed to 1/8" fat, choice, raw', null, 200, 22, 0, 23), ('milk', 'Milk, whole, 3.25% milkfat', null, 61, 3, 0, 10)
) v(k, n, fr, kcal, p, f, mg);

-- ══ 2. The migrations, twice, each in one transaction as it will be applied ═════════════════════
create table public._before as select oid, proacl::text as acl, prosrc from pg_proc where pronamespace = 'public'::regnamespace;
begin;
\i :migration
commit;
create table public._prices_once as select count(*) as n from public.food_price_estimates;
update public.food_price_estimates set chf_per_kg = 39, checked = true, source = 'checked by hand' where food_item_id = _id('salmon');
begin;
\i :migration
commit;
begin;
\i :calendar
commit;
begin;
\i :calendar
commit;

-- ══ 3. Harness and people ═══════════════════════════════════════════════════════════════════════
create table public._ev (n int generated always as identity, test text, ok boolean, detail text);
create table public._kv (k text primary key, v jsonb);
-- a check: SQL returning one boolean
create function public._t(p_test text, p_sql text) returns void language plpgsql as $$
declare v boolean; d text;
begin
  begin execute p_sql into v; exception when others then v := false; d := sqlstate || ' ' || sqlerrm; end;
  insert into public._ev (test, ok, detail) values (p_test, coalesce(v, false), d);
end $$;
-- expects an error: its code, and a part of its message
create function public._x(p_test text, p_sql text, p_code text, p_like text default '%') returns void language plpgsql as $$
begin
  begin execute p_sql; insert into public._ev (test, ok, detail) values (p_test, false, 'no error');
  exception when others then insert into public._ev (test, ok, detail) values (p_test, sqlstate = p_code and sqlerrm like p_like, sqlstate || ' ' || sqlerrm); end;
end $$;
create function public._keep(p_k text, p_v jsonb) returns void language sql as $$ insert into public._kv values (p_k, p_v) on conflict (k) do update set v = excluded.v $$;
create function public._v(p_k text) returns jsonb language sql stable as $$ select v from public._kv where k = p_k $$;
-- the rest of the session is this person; null = the migration's own role
create function public._as(p_user text, p_role text default 'authenticated') returns void language plpgsql as $$
begin
  perform set_config('role', 'none', false);
  perform set_config('request.jwt.claims', case when p_user is null then '' else json_build_object('sub', _id(p_user), 'role', p_role)::text end, false);
  if p_user is not null or p_role = 'anon' then perform set_config('role', p_role, false); end if;
end $$;
-- a row of the pantry, by food or recipe, from the answer of an RPC
create function public._row(p_pantry jsonb, p_k text) returns jsonb language sql stable as $$
  select i from jsonb_array_elements(p_pantry -> 'items') i where i ->> 'food_item_id' = _id(p_k)::text or (i ->> 'recipe_id' = _id(p_k)::text) limit 1 $$;
create function public._g(p_pantry jsonb, p_k text) returns numeric language sql stable as $$ select (_row(p_pantry, p_k) ->> 'grams')::numeric $$;
create function public._line(p_list jsonb, p_k text) returns jsonb language sql stable as $$
  select i from jsonb_array_elements(p_list -> 'aisles') a cross join lateral jsonb_array_elements(a -> 'items') i where i ->> 'food_item_id' = _id(p_k)::text $$;
create function public._card(p_list jsonb, p_k text) returns jsonb language sql stable as $$ select c from jsonb_array_elements(p_list) c where c ->> 'id' = _id(p_k)::text $$;

-- The app's decoder: "key:type", a `?` after the key = may be missing. No key outside the list, no null where a value must be.
create function public._shape(p jsonb, p_spec text) returns boolean language plpgsql immutable as $$
declare s text; k text; t text; opt boolean; v jsonb; keys text[] := '{}';
begin
  if p is null or jsonb_typeof(p) <> 'object' then raise exception 'not an object: %', p; end if;
  foreach s in array regexp_split_to_array(btrim(p_spec), '\s+') loop
    k := rtrim(split_part(s, ':', 1), '?'); opt := split_part(s, ':', 1) like '%?'; t := split_part(s, ':', 2); keys := keys || k; v := p -> k;
    if v is null or jsonb_typeof(v) = 'null' then
      if not opt then raise exception 'key % is missing in %', k, left(p::text, 200); end if;
      continue;
    end if;
    if not (case t when 'str' then jsonb_typeof(v) = 'string' when 'num' then jsonb_typeof(v) = 'number' when 'bool' then jsonb_typeof(v) = 'boolean'
                  when 'int' then jsonb_typeof(v) = 'number' and (v #>> '{}') ~ '^-?[0-9]+$' when 'obj' then jsonb_typeof(v) = 'object' when 'arr' then jsonb_typeof(v) = 'array'
                  when 'strs' then jsonb_typeof(v) = 'array' and not exists (select 1 from jsonb_array_elements(v) e where jsonb_typeof(e) <> 'string')
                  when 'time' then (v #>> '{}') ~ '^\d\d:\d\d$' when 'day' then (v #>> '{}') ~ '^\d{4}-\d\d-\d\d$' else false end) then
      raise exception 'key % is not %: %', k, t, v;
    end if;
  end loop;
  select string_agg(x, ', ') into s from jsonb_object_keys(p) x where x <> all (keys);
  if s is not null then raise exception 'keys the app does not know: %', s; end if;
  return true;
end $$;
create function public._all(p jsonb, p_spec text) returns boolean language sql immutable as $$ select coalesce(bool_and(_shape(e, p_spec)), true) from jsonb_array_elements(p) e $$;
create function public._is_card(p jsonb) returns boolean language sql immutable as $$
  select _all(p, 'id:str title:str image_path?:str prep_minutes?:int cook_minutes?:int servings?:num tags:strs kcal?:num protein_g?:num carbs_g?:num fat_g?:num fiber_g?:num nutrient_amount?:num at_home?:int needed?:int missing?:strs chf_per_portion?:num favourite:bool') $$;
create function public._is_pantry(p jsonb) returns boolean language sql immutable as $$
  select _shape(p, 'items:arr cook_now:arr') and _is_card(p -> 'cook_now')
     and _all(p -> 'items', 'id:str food_item_id?:str name:str name_fr?:str aisle_code?:str place:str grams?:num grams_start?:num qty_text?:str portions?:num recipe_id?:str image_path?:str use_by?:day days_left?:int source:str') $$;
create function public._is_day(p jsonb) returns boolean language sql immutable as $$
  select _shape(p, 'weekday:int wake:time sleep:time meals:arr work?:obj training:arr') and _all(p -> 'meals', 'slot:str at:time place?:str') and _all(p -> 'training', 'kind:str at:time minutes:int effort:str')
     and (p -> 'work' is null or _shape(p -> 'work', 'kind:str start?:time end?:time')) $$;
create function public._is_life(p jsonb) returns boolean language sql immutable as $$
  select _shape(p, 'life:obj saved:bool from_answers:strs') and _shape(p -> 'life', 'household?:obj days:arr kitchen?:obj cooking?:obj training_food?:str budget?:obj last_coffee?:time follow_rhythm:bool safety?:str')
     and (select count(*) = 7 and bool_and(_is_day(d) and (d ->> 'weekday')::int = o) from jsonb_array_elements(p #> '{life,days}') with ordinality x(d, o))
     and (p #> '{life,household}' is null or _shape(p #> '{life,household}', 'adults:int children:int portions:num')) $$;
create function public._is_budget(p jsonb) returns boolean language sql immutable as $$
  select _shape(p, 'from:day to:day weekly_chf?:int estimate_chf?:num spent_chf:num priced_share:num meals:arr swaps:arr at_floor:bool') and (p ->> 'priced_share')::numeric between 0 and 1
     and _all(p -> 'meals', 'date:day slot_id:str meal_type:str title:str chf?:num') and _all(p -> 'swaps', 'date:day slot_id:str from_title:str recipe_id:str title:str image_path?:str saves_chf:num') $$;
create function public._is_prep(p jsonb) returns boolean language sql immutable as $$
  select _shape(p, 'day?:day minutes?:int dishes:arr') and _all(p -> 'dishes', 'recipe_id:str title:str image_path?:str portions:num prep_minutes?:int cook_minutes?:int freezes:bool dates:strs steps:strs') $$;
create function public._is_groceries(p jsonb) returns boolean language sql immutable as $$
  select _shape(p, 'plan_id?:str period_start?:day period_end?:day people?:int aisles?:arr custom?:arr')
     and coalesce((select bool_and(_shape(a, 'code:str label?:str items?:arr') and _all(a -> 'items', 'food_item_id:str name?:str qty?:num unit?:str buy?:obj approx_pieces?:int staple?:bool to_taste?:bool approx?:bool excluded?:bool for?:arr instead_of?:strs checked?:bool have?:bool')) from jsonb_array_elements(p -> 'aisles') a), true)
     and _all(p -> 'custom', 'id:str label?:str qty_text?:str aisle_code?:str checked?:bool') $$;
grant select, insert, update on public._ev, public._kv, public._ids to authenticated, anon;

\o /dev/null
select _t('migration: a second run adds no price and keeps a price a person corrected', $q$ select count(*) = (select n from _prices_once) and count(*) = 10 and bool_or(chf_per_kg = 39 and checked) from food_price_estimates $q$);
select _t('migration: seeded prices say they are unchecked estimates of 2026-12-22', $q$ select bool_and(source = 'rough estimate, not checked' and not checked and as_of = '2026-12-22') from food_price_estimates where food_item_id <> _id('salmon') $q$);
select _t('migration: no existing function changed, in body or rights', $q$ select not exists (select 1 from _before b left join pg_proc p on p.oid = b.oid where p.oid is null or p.prosrc <> b.prosrc or p.proacl::text is distinct from b.acl) and (select count(*) > 50 from _before) $q$);
select _t('migration: no trigger of ours on nb_meal_logs', $q$ select not exists (select 1 from pg_trigger t join pg_proc p on p.oid = t.tgfoid where t.tgrelid = 'nb_meal_logs'::regclass and (p.proname like '\_food%' or p.proname like '\_pantry%' or p.proname like 'member\_%')) $q$);
select _t('migration: the event trigger fenced every new table', $q$ select count(*) = 7 from pg_policies where policyname = 'demo_fence' and tablename in ('member_food_life','member_day_changes','member_pantry_items','member_pantry_events','member_paid_prices','member_ai_usage','food_price_estimates') $q$);
select _t('migration: every foreign key of ours has an index', $q$
  select not exists (select 1 from pg_constraint c where c.contype = 'f' and c.conrelid::regclass::text in ('member_food_life','member_day_changes','member_pantry_items','member_pantry_events','member_paid_prices','member_ai_usage','food_price_estimates')
    and not exists (select 1 from pg_index i where i.indrelid = c.conrelid and i.indkey[0] = c.conkey[1])) $q$);
-- member_self_erase stops on a patient column without a class: its own rule, for the tables of this migration
select _t('erasure: every new table with a patient has a class', $q$
  select count(*) = 6 from pg_attribute a join pg_class c on c.oid = a.attrelid join member_data_classification m on m.table_name = c.relname and m.data_class = 'operational' and m.patient_column = 'patient_id'
   where a.attname = 'patient_id' and c.relname in ('member_food_life','member_day_changes','member_pantry_items','member_pantry_events','member_paid_prices','member_ai_usage') $q$);

-- People: A has a plan and avoids milk; B another plan (calories shown); C has no plan; D is a demo login; S works in the clinic, X in another.
insert into public.clinics values (_id('clinic2'), 'Other clinic');
insert into auth.users (id, email) select id, k || '@test.invalid' from public._ids where k in ('uA','uB','uC','uD','uS','uX');
insert into public.patients (id, clinic_id, auth_user_id) select _id(k), '11111111-1111-4111-8111-111111111111', _id('u' || k) from unnest(array['A','B','C','D']) k;
insert into public.users (id, auth_user_id, clinic_id, first_name, last_name, email, role) values
  (_id('S'), _id('uS'), '11111111-1111-4111-8111-111111111111', 'S', 'S', 's@test.invalid', 'nutritionist'), (_id('X'), _id('uX'), _id('clinic2'), 'X', 'X', 'x@test.invalid', 'nutritionist');

insert into public.food_item_meta (food_item_id, attributes_reviewed_at, aisle_code, shopping_food_id, is_staple)
select _id(k), now(), a, _id(s), coalesce(st, false) from (values ('salmon','meat_fish',null,false), ('spinach','produce',null,false), ('onion','produce',null,false), ('onion_cooked',null,'onion',false), ('oil',null,null,true),
  ('salt',null,null,true), ('lentils','grains_pasta',null,false), ('carrots','produce',null,false), ('yogurt','dairy_eggs',null,false), ('mystery',null,null,false), ('beef','meat_fish',null,false), ('milk','dairy_eggs',null,false)) v(k, a, s, st)
on conflict (food_item_id) do update set attributes_reviewed_at = now(), aisle_code = excluded.aisle_code, shopping_food_id = excluded.shopping_food_id, is_staple = excluded.is_staple;
insert into public.food_item_attributes (food_item_id, attribute_code) values (_id('yogurt'), 'milk'), (_id('milk'), 'milk'), (_id('salmon'), 'fish');

insert into public.recipes (id, book_id, title, slug, servings, prep_minutes, cook_minutes, source_kind, tags, member_visible, steps)
select _id(k), '00000000-0000-4000-a000-00000000fa01', t, k, 2, p, c, 'library', tags::text[], k <> 'R_hidden', st::jsonb from (values
  ('R_salmon', 'Salmon with spinach', 10, 20, '{dinner,oily-fish,gluten-free}', '["Cook."]'),
  ('R_stew', 'Lentil stew', 20, 40, '{dinner,batch-friendly,freezes-well,vegan}', '[{"phase":"prep","text":"Chop."},{"phase":"cook","text":" Simmer. "},{"phase":"x"}]'),
  ('R_yogurt', 'Yogurt bowl', 5, null, '{breakfast,quick}', '[]'), ('R_small', 'Plain spinach', 5, 5, '{dinner}', '[]'), ('R_mystery', 'Mystery bake', 10, 10, '{dinner}', '[]'),
  ('R_box', 'Lunch_box 100%', 15, 10, '{lunch,lunchbox}', '["Mix."," Pack. "]'), ('R_hidden', 'Hidden dish', 5, 5, '{dinner}', '[]')) v(k, t, p, c, tags, st);
insert into public.recipe_ingredients (recipe_id, sort_order, raw_text, food_item_id, qty, unit_code, is_to_taste)
select _id(r), 1, f, _id(f), g, 'g', false from (values ('R_salmon','salmon',300), ('R_salmon','spinach',200), ('R_salmon','oil',20), ('R_stew','lentils',240), ('R_stew','carrots',300), ('R_stew','onion_cooked',100),
  ('R_yogurt','yogurt',400), ('R_small','spinach',200), ('R_mystery','mystery',500), ('R_mystery','onion',50), ('R_box','spinach',100), ('R_box','lentils',100), ('R_hidden','spinach',100)) v(r, f, g);
insert into public.recipe_ingredients (recipe_id, sort_order, raw_text, food_item_id, is_to_taste) values (_id('R_stew'), 9, 'salt to taste', _id('salt'), true);
select recipe_compute_nutrition(_id(k)) is not null as ok from unnest(array['R_salmon','R_stew','R_yogurt','R_small','R_mystery','R_box','R_hidden']) k;
update public.recipes set approval_status = 'approved' where source_kind = 'library' and approval_status = 'pending';
insert into public.recipes (id, book_id, title, slug, servings, source_kind, tags, member_visible, parent_recipe_id, variant_kind)
values (_id('R_yogurt_free'), '00000000-0000-4000-a000-00000000fa01', 'Yogurt bowl, dairy-free', 'yf', 2, 'library', '{breakfast,dairy-free}', true, _id('R_yogurt'), 'dairy_free');
insert into public.recipe_ingredients (recipe_id, sort_order, raw_text, food_item_id, qty, unit_code) values (_id('R_yogurt_free'), 1, 'carrots', _id('carrots'), 200, 'g');
select recipe_compute_nutrition(_id('R_yogurt_free')) is not null as ok;
update public.recipes set approval_status = 'approved' where id = _id('R_yogurt_free');

insert into public.patient_food_exclusions (patient_id, kind, attribute_code, reason, note, created_by) values (_id('A'), 'attribute', 'milk', 'allergy', 'secret note', _id('S'));
insert into public.meal_plans (id, patient_id, title, start_date, days, weeks, people, moments, created_by, show_calories) values
  (_id('PA'), _id('A'), 'Plan A', patient_local_today(_id('A')) - 1, 7, 1, 2, '[{"uid":"l","type":"Lunch"},{"uid":"d","type":"Dinner"}]', _id('S'), false),
  (_id('PB'), _id('B'), 'Plan B', patient_local_today(_id('B')), 7, 1, 1, '[{"uid":"b","type":"Breakfast"},{"uid":"d","type":"Dinner"}]', _id('S'), true),
  (_id('PD'), _id('A'), 'Draft', patient_local_today(_id('A')) + 30, 7, 1, 1, '[{"uid":"d","type":"Dinner"}]', _id('S'), false);
insert into public.meal_plan_slots (id, plan_id, moment_uid, day_index, recipe_id) values
  (_id('SA0'), _id('PA'), 'd', 0, _id('R_stew')), (_id('SA1'), _id('PA'), 'd', 1, _id('R_salmon')), (_id('SA2'), _id('PA'), 'd', 2, _id('R_salmon')), (_id('SA3'), _id('PA'), 'd', 3, _id('R_stew')),
  (_id('SA4'), _id('PA'), 'l', 3, _id('R_box')), (_id('SA5'), _id('PA'), 'd', 5, _id('R_mystery')), (_id('SB0'), _id('PB'), 'b', 0, _id('R_yogurt')), (_id('SB1'), _id('PB'), 'd', 1, _id('R_salmon')), (_id('SD0'), _id('PD'), 'd', 0, _id('R_salmon'));
update public.meal_plans set approval_status = 'approved', delivered_at = now() - interval '2 days' where id in (_id('PA'), _id('PB'));
create table public._plan_before as select md5(string_agg(to_jsonb(s)::text, '' order by s.id)) as h from public.meal_plan_slots s;
grant select on public._plan_before to authenticated;

-- ══ 4. Who may do what ══════════════════════════════════════════════════════════════════════════
select _as('uA');
select _t('member A: food life with nothing saved', $q$ select _is_life(p) and not (p ->> 'saved')::boolean and p -> 'from_answers' = '[]' and not (p #>> '{life,follow_rhythm}')::boolean and not (p -> 'life') ? 'safety' and not (p -> 'life') ? 'household' from member_food_life() p $q$);
select _t('A puts food away by hand', $q$ select _is_pantry(p) and jsonb_array_length(p -> 'items') = 1 from member_pantry_put('[{"name":"Tea","source":"hand"}]') p $q$);
select _t('A saves a paid price and one AI use, and a day', $q$ select member_paid_add('{"chf":10,"label":"market"}') is not null and member_ai_take('coach') and (member_day_change(patient_local_today(_id('A')), '{"kind":"no_time"}') ->> 'ok')::boolean $q$);
select _t('A saves a week', $q$ select (member_food_life_save(member_food_life() -> 'life') ->> 'saved')::boolean $q$);
select _t('A reads own rows in all six tables', $q$ select (select count(*) from member_food_life) = 1 and (select count(*) from member_day_changes) = 1 and (select count(*) from member_pantry_items) = 1
  and (select count(*) from member_pantry_events) = 1 and (select count(*) from member_paid_prices) = 1 and (select count(*) from member_ai_usage) = 1 $q$);
do $$ declare t text; begin
  foreach t in array array['member_food_life','member_day_changes','member_pantry_items','member_pantry_events','member_paid_prices','member_ai_usage','food_price_estimates'] loop
    perform _x('A cannot insert into ' || t, format('insert into %I default values', t), '42501');
    perform _x('A cannot update ' || t, format('update %I set %I = %I', t, case when t = 'food_price_estimates' then 'food_item_id' else 'patient_id' end, case when t = 'food_price_estimates' then 'food_item_id' else 'patient_id' end), '42501');
    perform _x('A cannot delete from ' || t, format('delete from %I', t), '42501');
  end loop;
end $$;
select _x('A cannot call an internal helper (_pantry_sync)', $q$ select _pantry_sync(_id('B')) $q$, '42501');
select _x('A cannot call an internal helper (_food_cards)', $q$ select * from _food_cards(_id('B'), '{}') $q$, '42501');
select _t('no internal helper is executable by a member or anon', $q$ select not bool_or(has_function_privilege('authenticated', oid, 'execute') or has_function_privilege('anon', oid, 'execute'))
  from pg_proc where pronamespace = 'public'::regnamespace and (proname ~ '^_(food|pantry|home)_') $q$);
select _keep('A_item', to_jsonb(id)) from public.member_pantry_items;

select _as('uB');
do $$ declare t text; begin
  foreach t in array array['member_food_life','member_day_changes','member_pantry_items','member_pantry_events','member_paid_prices','member_ai_usage'] loop
    perform _t('B sees nothing of A in ' || t, format('select count(*) = 0 from %I', t));
  end loop;
end $$;
select _x('B cannot change A''s pantry item', $q$ select member_pantry_update((_v('A_item') #>> '{}')::uuid, null, null, null, true) $q$, 'P0002');
select _x('B cannot stock from A''s plan', $q$ select member_pantry_stock(_id('PA'), patient_local_today(_id('B')) - 1) $q$, 'P0002');
select _t('B''s pantry is empty', $q$ select p -> 'items' = '[]' and _is_pantry(p) from member_pantry() p $q$);

select _as('uS');
select _t('staff of the clinic read A''s rows', $q$ select (select count(*) from member_pantry_items) = 1 and (select count(*) from member_food_life) = 1 $q$);
select _x('staff are not members: 42501', $q$ select member_pantry() $q$, '42501');
select _as('uX');
select _t('staff of another clinic read nothing', $q$ select (select count(*) from member_pantry_items) + (select count(*) from member_food_life) + (select count(*) from member_paid_prices) = 0 $q$);
select _as(null, 'anon');
do $$ declare f text; t text; begin
  foreach f in array array['member_food_life()','member_food_life_save(''{}'')','member_day_change(current_date)','member_pantry()','member_pantry_put(''[]'')','member_pantry_update(null)','member_pantry_stock(null,null)','member_pantry_cooked(null,1)',
    'member_home_groceries()','member_recipes()','member_recipe_favourite(null,true)','member_food_budget()','member_paid_add(''{}'')','member_prep_plan()','member_menu_avoid()','member_ai_take(''coach'')'] loop
    perform _x('anon cannot call ' || f, 'select ' || f, '42501', 'permission denied%');
  end loop;
  foreach t in array array['member_food_life','member_day_changes','member_pantry_items','member_pantry_events','member_paid_prices','member_ai_usage','food_price_estimates'] loop
    perform _x('anon cannot read ' || t, format('select * from %I', t), '42501', 'permission denied%');
  end loop;
end $$;

-- ══ 5. The ordinary week ════════════════════════════════════════════════════════════════════════
select _as(null);
create function public._week(p_day jsonb default '{}', p_more jsonb default '{}') returns jsonb language sql immutable as $$
  select jsonb_build_object('days', (select jsonb_agg(jsonb_build_object('weekday', d, 'wake', '06:30', 'sleep', '22:30', 'meals', '[{"slot":"lunch","at":"12:00"}]'::jsonb, 'training', '[]'::jsonb) || case when d = 1 then p_day else '{}' end)
           from generate_series(1, 7) d), 'follow_rhythm', true) || p_more $$;
delete from public.member_food_life;
select _as('uA');
select _t('save: a full life comes back as sent; unknown keys are gone at every level', $q$
  select _is_life(p) and (p ->> 'saved')::boolean and p::text not like '%evil%' and p #> '{life,days,0,training,0}' = '{"kind":"match","at":"18:30","minutes":90,"effort":"hard"}'
     and p #>> '{life,days,0,meals,0,place}' = 'lunchbox' and p #> '{life,household}' = '{"adults":2,"children":1,"portions":2.5}' and p #>> '{life,budget,weekly_chf}' = '150' and p #>> '{life,safety}' = 'practitioner'
     and p #> '{life,cooking}' = '{"weekday_minutes":20,"weekend_minutes":60,"prep_weekday":7,"prep_minutes":90}'
    from member_food_life_save(_week('{"evil":1,"meals":[{"slot":"lunch","at":"12:00","place":"lunchbox","evil":2}],"training":[{"kind":"match","at":"18:30","minutes":90,"effort":"hard","evil":1}],"work":{"kind":"office","start":"08:00","end":null,"evil":3}}',
      '{"evil":"x","household":{"adults":2,"children":1,"portions":2.5,"evil":1},"kitchen":{"fridge":true,"microwave":true,"canteen":false,"restaurants":false,"evil":1},"cooking":{"weekday_minutes":20,"weekend_minutes":60,"prep_weekday":7,"prep_minutes":90,"evil":1},"training_food":"after","budget":{"weekly_chf":150,"evil":1},"last_coffee":"13:00","safety":"practitioner"}')) p $q$);
select _t('save: nothing unknown is in the table', $q$ select data::text not like '%evil%' from member_food_life $q$);
do $$ declare r record; begin
  for r in select * from (values
    ('no object', '[]'), ('null', null), ('six days', (_week() #- '{days,6}')::text), ('a weekday twice', jsonb_set(_week(), '{days,1,weekday}', '1')::text), ('weekday 8', jsonb_set(_week(), '{days,1,weekday}', '8')::text),
    ('time 24:00', _week('{"wake":"24:00"}')::text), ('time 7:00', _week('{"wake":"7:00"}')::text), ('time missing', _week('{"wake":null}')::text), ('work start as number', _week('{"work":{"kind":"office","start":8}}')::text),
    ('nine meals', _week(jsonb_build_object('meals', (select jsonb_agg('{"slot":"snack","at":"10:00"}'::jsonb) from generate_series(1, 9))))::text),
    ('five trainings', _week(jsonb_build_object('training', (select jsonb_agg('{"kind":"walk","at":"10:00","minutes":20,"effort":"easy"}'::jsonb) from generate_series(1, 5))))::text),
    ('4 minutes', _week('{"training":[{"kind":"walk","at":"10:00","minutes":4,"effort":"easy"}]}')::text), ('601 minutes', _week('{"training":[{"kind":"walk","at":"10:00","minutes":601,"effort":"easy"}]}')::text),
    ('unknown training', _week('{"training":[{"kind":"golf","at":"10:00","minutes":40,"effort":"easy"}]}')::text), ('unknown meal', _week('{"meals":[{"slot":"brunch","at":"10:00"}]}')::text),
    ('no adult', _week('{}', '{"household":{"adults":0,"children":0,"portions":1}}')::text), ('13 children', _week('{}', '{"household":{"adults":1,"children":13,"portions":1}}')::text),
    ('0.4 portions', _week('{}', '{"household":{"adults":1,"children":0,"portions":0.4}}')::text), ('20.5 portions', _week('{}', '{"household":{"adults":1,"children":0,"portions":20.5}}')::text),
    ('half an adult', _week('{}', '{"household":{"adults":1.5,"children":0,"portions":1}}')::text), ('budget 9', _week('{}', '{"budget":{"weekly_chf":9}}')::text), ('budget 5001', _week('{}', '{"budget":{"weekly_chf":5001}}')::text),
    ('kitchen as text', _week('{}', '{"kitchen":{"fridge":"yes","microwave":true,"canteen":true,"restaurants":true}}')::text), ('unknown safety', _week('{}', '{"safety":"pregnant"}')::text),
    ('too large', _week('{}', jsonb_build_object('pad', repeat('x', 20001)))::text)) v(what, body) loop
    perform _x('save refuses: ' || r.what, format('select member_food_life_save(%L)', r.body), '22023');
  end loop;
end $$;
select _t('save: a refused week changed nothing', $q$ select data #>> '{budget,weekly_chf}' = '150' from member_food_life $q$);

select _t('day change: a custom day takes the weekday of its date, unknown keys dropped', $q$ select (member_day_change(patient_local_today(_id('A')) + 1, '{"kind":"custom","evil":1,"day":{"weekday":9,"wake":"08:00","sleep":"23:00","meals":[],"training":[],"evil":2}}') ->> 'ok')::boolean $q$);
select _t('day change: stored clean', $q$ select change - 'day' = '{"kind":"custom"}' and _is_day(change -> 'day') and (change #>> '{day,weekday}')::int = extract(isodow from day) from member_day_changes where day = patient_local_today(_id('A')) + 1 $q$);
select _t('day change: null (or no) change removes it', $q$ select member_day_change(patient_local_today(_id('A')) + 1) = '{"ok":true}' $q$);
select _t('day change: gone', $q$ select count(*) = 1 from member_day_changes $q$);
select _x('day change: custom needs a day', $q$ select member_day_change(patient_local_today(_id('A')), '{"kind":"custom"}') $q$, '22023');
select _x('day change: unknown kind', $q$ select member_day_change(patient_local_today(_id('A')), '{"kind":"ill"}') $q$, '22023');
select _x('day change: a year ahead', $q$ select member_day_change(patient_local_today(_id('A')) + 365, '{"kind":"guests","people":4}') $q$, '22023');

-- what they answered elsewhere
select _as(null);
insert into public.track_questionnaire_response (patient_id, questionnaire_id, answers) values (_id('C'), 'q1', '{"wake_time_workdays":"06:15","bedtime_workdays":"22:45","weekend_shift":"1_2h","lunch_time":"12:15","meals_per_day":"4_plus","work_schedule_type":"regular","last_caffeine_time":"12_14","caffeine_per_day":"2"}');
insert into public._workouts values (_id('C'), patient_local_today(_id('C')) + 1, '07:00', 'Easy run', 40), (_id('C'), patient_local_today(_id('C')) + 1, null, 'Upper body', null);
insert into public.track_questionnaire_response (patient_id, questionnaire_id, answers) values (_id('B'), 'q1', '{"wake_time_workdays":"","bedtime_workdays":null,"work_schedule_type":"shifts"}'), (_id('D'), 'q1', '[1,2]');
select _as('uC');
select _t('defaults: filled from answers, and says which', $q$ select _is_life(p) and not (p ->> 'saved')::boolean and p -> 'from_answers' = '["sleep","meals","work","coffee"]'
    and p #>> '{life,days,0,wake}' = '06:15' and p #>> '{life,days,6,wake}' = '07:45' and p #>> '{life,days,0,sleep}' = '22:45' and p #>> '{life,last_coffee}' = '13:00' and p #>> '{life,days,0,work,kind}' = 'office' and p #>> '{life,days,5,work,kind}' = 'off'
    and (select e ->> 'at' = '19:30' from jsonb_array_elements(p #> '{life,days,0,meals}') e where e ->> 'slot' = 'dinner')
    and (select e ->> 'at' = '12:15' from jsonb_array_elements(p #> '{life,days,0,meals}') e where e ->> 'slot' = 'lunch') from member_food_life() p $q$);
select _t('the practice''s calendar answers this member', $q$ select jsonb_array_length(member_scheduled_workouts(patient_local_today(_id('C')), patient_local_today(_id('C')) + 6)) = 2 $q$);
select _t('defaults: its workouts are not part of the usual week', $q$ select jsonb_array_length(p #> '{life,days}') = 7 and not exists (select 1 from jsonb_array_elements(p #> '{life,days}') d where d -> 'training' <> '[]') from member_food_life() p $q$);
select _t('defaults are themselves a valid week to save', $q$ select _is_life(p) and not exists (select 1 from jsonb_array_elements(p #> '{life,days}') d where d -> 'training' <> '[]') from member_food_life_save(member_food_life() -> 'life') p $q$);
select _as('uB');
select _t('defaults: blank answers are not answers', $q$ select _is_life(p) and p -> 'from_answers' = '[]' from member_food_life() p $q$);
select _as('uD');
select _t('defaults: an answer sheet in an unknown form does not break the page', $q$ select _is_life(member_food_life()) $q$);
select _x('defaults: not for a member to call', $q$ select _food_life_defaults(_id('D')) $q$, '42501');
select _as(null);
delete from public.member_food_life;

-- ══ 6. The kitchen ══════════════════════════════════════════════════════════════════════════════
delete from public.member_pantry_events; delete from public.member_pantry_items;
select _as('uA');
select _t('put: by id, by plain name (English, French), by word only', $q$
  select _is_pantry(p) and jsonb_array_length(p -> 'items') = 5 and _g(p, 'salmon') = 1000 and _row(p, 'salmon') ->> 'place' = 'freezer' and not _row(p, 'salmon') ? 'use_by' and _g(p, 'spinach') = 500 and _row(p, 'spinach') ->> 'place' = 'fridge'
     and _row(p, 'spinach') ->> 'name' = 'Épinards' and (_row(p, 'spinach') ->> 'days_left')::int = 5 and _row(p, 'carrots') ->> 'aisle_code' = 'produce' and _row(p, 'lentils') ->> 'qty_text' = '2 tins' and not _row(p, 'lentils') ? 'grams'
     and exists (select 1 from jsonb_array_elements(p -> 'items') i where i ->> 'name' = 'Grandma''s jam' and not i ? 'food_item_id' and i ->> 'place' = 'cupboard')
    from member_pantry_put(jsonb_build_array(jsonb_build_object('name', 'Salmon fillets', 'food_item_id', _id('salmon'), 'grams', 1000, 'place', 'freezer', 'source', 'hand'), '{"name":"Épinards","grams":500,"source":"voice"}'::jsonb,
      '{"name":"carrot","grams":1000,"source":"hand"}'::jsonb, '{"name":"Lentils","qty_text":"2 tins","source":"hand"}'::jsonb, '{"name":"Grandma''s jam","source":"hand"}'::jsonb)) p $q$);
select _t('put: the same food in the same place is one row', $q$ select count(*) = 1 and max(_g(p, 'carrots')) = 1200 from member_pantry_put('[{"name":"Carrots","grams":200,"source":"hand"}]') p cross join lateral jsonb_array_elements(p -> 'items') i where i ->> 'food_item_id' = _id('carrots')::text $q$);
select _x('put: an unknown food id', $q$ select member_pantry_put('[{"name":"x","source":"hand","food_item_id":"00000000-0000-4000-8000-000000000000"}]') $q$, '22023');
select _x('put: a blank name', $q$ select member_pantry_put('[{"name":"  ","source":"hand"}]') $q$, '22023');
select _x('put: a negative amount', $q$ select member_pantry_put('[{"name":"x","grams":-5,"source":"hand"}]') $q$, '22023');
select _x('put: 61 things at once', $q$ select member_pantry_put((select jsonb_agg('{"name":"x","source":"hand"}'::jsonb) from generate_series(1, 61))) $q$, '22023');
select _x('put: a source we do not know', $q$ select member_pantry_put('[{"name":"x","source":"cooked"}]') $q$, '22023');

-- household 2.5 portions from the saved week would scale the plan; here: nothing saved, the plan's two people
select _t('a meal log is a planned meal', $q$ select (member_log_planned_meal(_id('SA1')) ->> 'created')::boolean $q$);
select _t('planned meal: the home''s portions leave the kitchen (2 × 150 g salmon, 2 × 100 g spinach)', $q$ select _g(p, 'salmon') = 700 and _g(p, 'spinach') = 300 and _is_pantry(p) from member_pantry() p $q$);
select _t('planned meal: a second look counts nothing twice', $q$ select _g(p, 'salmon') = 700 and _g(p, 'spinach') = 300 from member_pantry() p $q$);
select _as(null);
delete from public.nb_meal_logs where patient_id = _id('A');
select _as('uA');
select _t('planned meal deleted: everything is back', $q$ select _g(p, 'salmon') = 1000 and _g(p, 'spinach') = 500 from member_pantry() p $q$);
select _t('… and only once', $q$ select _g(p, 'salmon') = 1000 and _g(p, 'spinach') = 500 from member_pantry() p $q$);

select _as(null);
create table public._log (k text primary key, id uuid default gen_random_uuid()); grant select on public._log to authenticated;
insert into public._log values ('off'), ('big'), ('old'), ('early'), ('pending'), ('b'), ('c1'), ('c2'), ('c3');
create function public._ate(p_k text, p_who text, p_foods jsonb, p_at timestamptz default now(), p_recipe text default null, p_portions text default null) returns void language sql as $$
  insert into public.nb_meal_logs (id, patient_id, logged_at, source, resolved_foods, recipe_id, resolution_meta) values ((select id from public._log where k = p_k), _id(p_who), p_at, 'photo', p_foods, _id(p_recipe), jsonb_build_object('portions', p_portions))
  on conflict (id) do update set resolved_foods = excluded.resolved_foods $$;
create function public._food(p_k text, p_g text) returns jsonb language sql stable as $$ select jsonb_build_object('name', p_k, 'local_name', p_k, 'food_item_id', _id(p_k), 'estimated_grams', p_g) $$;
select _ate('off', 'A', jsonb_build_array(_food('spinach', '80'), '{"name":"?","food_item_id":null,"estimated_grams":50}'::jsonb, _food('lentils', '60'), '{"name":"odd","food_item_id":"not-a-uuid","estimated_grams":"many"}'::jsonb));
select _as('uA');
select _t('off-plan meal: what the member ate; foods nobody measured and odd entries stay untouched', $q$ select _g(p, 'spinach') = 420 and _row(p, 'lentils') ->> 'qty_text' = '2 tins' from member_pantry() p $q$);
select _as(null);
select _ate('off', 'A', jsonb_build_array(_food('spinach', '100')));
select _ate('pending', 'A', null);
select _as('uA');
select _t('its foods were corrected: counted again, not added', $q$ select _g(p, 'spinach') = 400 from member_pantry() p $q$);
select _as(null);
select _ate('pending', 'A', jsonb_build_array(_food('spinach', '10')));
select _ate('early', 'A', jsonb_build_array(_food('spinach', '30')), now() - interval '3 days');
select _as('uA');
select _t('a photo read later counts then; a meal from before the food came in does not', $q$ select _g(p, 'spinach') = 390 from member_pantry() p $q$);
select _as(null);
select _ate('big', 'A', jsonb_build_array(_food('spinach', '900')));
select _as('uA');
select _t('never below zero: the row is finished', $q$ select _row(p, 'spinach') is null from member_pantry() p $q$);
select _t('no amount in the table is negative', $q$ select bool_and(coalesce(grams, 0) >= 0 and coalesce(portions, 0) >= 0) from member_pantry_items $q$);
select _as(null);
delete from public.nb_meal_logs where id = (select id from public._log where k = 'big');
select _as('uA');
select _t('… and deleting that meal gives back what it took, not more', $q$ select _g(p, 'spinach') = 390 from member_pantry() p $q$);
select _t('the member counts for themselves', $q$ select _g(p, 'spinach') = 50 from member_pantry_update((_row(member_pantry(), 'spinach') ->> 'id')::uuid, 50) p $q$);
select _as(null);
delete from public.nb_meal_logs where id = (select id from public._log where k = 'off');
select _as('uA');
select _t('a meal deleted after they counted does not change their count', $q$ select _g(p, 'spinach') = 50 from member_pantry() p $q$);
select _as(null);
update public.member_pantry_items set added_at = now() - interval '30 days' where patient_id = _id('A');
select _ate('old', 'A', jsonb_build_array(_food('carrots', '100')), now() - interval '15 days');
select _as('uA');
select _t('a meal of 15 days ago is not counted', $q$ select _g(p, 'carrots') = 1200 from member_pantry() p $q$);

select _t('update: to the fridge gives a use-first date', $q$ select _row(p, 'salmon') ->> 'place' = 'fridge' and (_row(p, 'salmon') ->> 'days_left')::int = 2 from member_pantry_update((_row(member_pantry(), 'salmon') ->> 'id')::uuid, null, null, 'fridge') p $q$);
select _t('update: a food moved onto its own kind becomes one row', $q$ select count(*) = 1 and sum((i ->> 'grams')::numeric) = 1300 from member_pantry_put(jsonb_build_array(jsonb_build_object('name', 'Salmon', 'food_item_id', _id('salmon'), 'grams', 300, 'place', 'freezer', 'source', 'hand'))) p
  cross join lateral member_pantry_update((select (x ->> 'id')::uuid from jsonb_array_elements(p -> 'items') x where x ->> 'food_item_id' = _id('salmon')::text and x ->> 'place' = 'freezer'), null, null, 'fridge') q cross join lateral jsonb_array_elements(q -> 'items') i where i ->> 'food_item_id' = _id('salmon')::text $q$);
select _x('update: a place we do not know', $q$ select member_pantry_update((_row(member_pantry(), 'salmon') ->> 'id')::uuid, null, null, 'cellar') $q$, '22023');
select _x('update: NaN grams', $q$ select member_pantry_update((_row(member_pantry(), 'salmon') ->> 'id')::uuid, 'NaN') $q$, '22023');
select _x('update: portions of a raw food', $q$ select member_pantry_update((_row(member_pantry(), 'salmon') ->> 'id')::uuid, null, 2) $q$, '22023');
select _t('update: finished', $q$ select _row(p, 'salmon') is null from member_pantry_update((_row(member_pantry(), 'salmon') ->> 'id')::uuid, null, null, null, true) p $q$);

-- cooking and leftovers (C, no plan)
select _as('uC');
select _t('C has carrots and lentils', $q$ select _g(p, 'carrots') = 2000 from member_pantry_put('[{"name":"Carrots","grams":2000,"source":"hand"},{"name":"Lentils","grams":2000,"source":"hand"}]') p $q$);
select _t('cooked 4, kept 3: ingredients of 4 go, a dish of 3 comes in for 3 days', $q$ select _is_pantry(p) and _g(p, 'carrots') = 1400 and _g(p, 'lentils') = 1520 and (_row(p, 'R_stew') ->> 'portions')::numeric = 3 and (_row(p, 'R_stew') ->> 'days_left')::int = 3 and _row(p, 'R_stew') ->> 'source' = 'cooked'
  and not _row(p, 'R_stew') ? 'grams' from member_pantry_cooked(_id('R_stew'), 4, 3, 'fridge') p $q$);
select _as(null);
select _ate('c1', 'C', '[]', now(), 'R_stew', '1');
select _as('uC');
select _t('the portion eaten from the pan is not counted a second time', $q$ select _g(p, 'carrots') = 1400 and (_row(p, 'R_stew') ->> 'portions')::numeric = 3 from member_pantry() p $q$);
select _as(null);
select _ate('c2', 'C', jsonb_build_array(_food('carrots', '150')), now(), 'R_stew', '1');
select _as('uC');
select _t('the next one is a leftover: the dish goes down, the carrots do not', $q$ select _g(p, 'carrots') = 1400 and (_row(p, 'R_stew') ->> 'portions')::numeric = 2 from member_pantry() p $q$);
select _as(null);
select _ate('c3', 'C', jsonb_build_array(_food('carrots', '600')), now(), 'R_stew', '4');
select _as('uC');
select _t('four portions: two leftovers, the rest raw (half of what was eaten)', $q$ select _g(p, 'carrots') = 1100 and _row(p, 'R_stew') is null from member_pantry() p $q$);
select _as(null);
delete from public.nb_meal_logs where patient_id = _id('C') and id in (select id from public._log where k in ('c1', 'c2', 'c3'));
select _as('uC');
select _t('all three deleted: three portions and the carrots are back', $q$ select _g(p, 'carrots') = 1400 and (_row(p, 'R_stew') ->> 'portions')::numeric = 3 from member_pantry() p $q$);
select _t('freezer: no date', $q$ select not _row(p, 'R_stew') ? 'use_by' from member_pantry_update((_row(member_pantry(), 'R_stew') ->> 'id')::uuid, null, null, 'freezer') p $q$);
select _x('a dish has portions, not grams', $q$ select member_pantry_update((_row(member_pantry(), 'R_stew') ->> 'id')::uuid, 100) $q$, '22023');
select _x('a dish is not kept in a cupboard', $q$ select member_pantry_cooked(_id('R_stew'), 2, 1, 'cupboard') $q$, '22023');
select _x('no more kept than cooked', $q$ select member_pantry_cooked(_id('R_stew'), 2, 3) $q$, '22023');
select _x('a recipe they may not see cannot be cooked', $q$ select member_pantry_cooked(_id('R_hidden'), 2) $q$, 'P0002');
select _t('cooked with the default arguments', $q$ select _is_pantry(member_pantry_cooked(p_recipe => _id('R_box'), p_portions => 1)) $q$);

-- logged first, then "I cooked this"
select _as(null);
delete from public.member_pantry_events; delete from public.member_pantry_items; delete from public.nb_meal_logs;
select _as('uA');
select _t('A has salmon and spinach', $q$ select _g(p, 'salmon') = 1000 from member_pantry_put(jsonb_build_array(jsonb_build_object('name', 'Salmon', 'food_item_id', _id('salmon'), 'grams', 1000, 'place', 'freezer', 'source', 'hand'), '{"name":"Spinach","grams":1000,"source":"hand"}'::jsonb)) p $q$);
select _t('A logs the planned salmon', $q$ select (member_log_planned_meal(_id('SA1')) ->> 'created')::boolean and _g(member_pantry(), 'salmon') = 700 $q$);
select _t('… then says they cooked 2, kept 0: nothing more goes', $q$ select _g(p, 'salmon') = 700 and _g(p, 'spinach') = 800 from member_pantry_cooked(_id('R_salmon'), 2, 0) p $q$);
select _t('… a second cooking the same day is a new one', $q$ select _g(p, 'salmon') = 400 from member_pantry_cooked(_id('R_salmon'), 2, 0) p $q$);

-- ══ 7. Shopping ═════════════════════════════════════════════════════════════════════════════════
select _as(null);
delete from public.member_pantry_events; delete from public.member_pantry_items; delete from public.nb_meal_logs;
select _as('uA');
select _keep('list', member_grocery_list());
select _keep('home', member_home_groceries());
select _t('home list: the shape, plan, week and foods of the plan''s own list', $q$ select _is_groceries(_v('home')) and _v('home') ->> 'plan_id' = _id('PA')::text and _v('home') ->> 'period_start' = _v('list') ->> 'period_start'
  and (select array_agg(i ->> 'food_item_id' order by i ->> 'food_item_id') from jsonb_array_elements(_v('home') -> 'aisles') a cross join lateral jsonb_array_elements(a -> 'items') i)
    = (select array_agg(i ->> 'food_item_id' order by i ->> 'food_item_id') from jsonb_array_elements(_v('list') -> 'aisles') a cross join lateral jsonb_array_elements(a -> 'items') i) $q$);
select _t('home list: salmon for two dinners of two = 600 g, as the plan''s list says', $q$ select (_line(_v('home'), 'salmon') ->> 'qty')::numeric = 600 and (_line(_v('list'), 'salmon') ->> 'qty')::numeric = 600 and not (_line(_v('home'), 'salmon') ->> 'have')::boolean $q$);
select _t('A lives with one more person now', $q$ select member_food_life_save(_week('{}', '{"household":{"adults":3,"children":0,"portions":3},"budget":{"weekly_chf":10}}')) is not null $q$);
select _t('home list: three portions = 900 g; the plan''s own list is unchanged', $q$ select (_line(member_home_groceries(), 'salmon') ->> 'qty')::numeric = 900 and _line(member_grocery_list(), 'salmon') = _line(_v('list'), 'salmon') $q$);
select _t('at home: 400 g salmon and plenty of spinach', $q$ select _g(p, 'salmon') = 400 from member_pantry_put(jsonb_build_array(jsonb_build_object('name', 'Salmon', 'food_item_id', _id('salmon'), 'grams', 400, 'place', 'freezer', 'source', 'hand'), '{"name":"Spinach","grams":3000,"source":"hand"}'::jsonb)) p $q$);
select _t('home list: less what is at home (500 g), and `have` when it covers the meals to come', $q$ select _is_groceries(l) and (_line(l, 'salmon') ->> 'qty')::numeric = 500 and not (_line(l, 'salmon') ->> 'have')::boolean and (_line(l, 'spinach') ->> 'have')::boolean from member_home_groceries() l $q$);
-- the app's tick: an upsert of member_grocery_state with the ids of the list
insert into public.member_grocery_state (patient_id, plan_id, period_start, food_item_id, checked_at)
select _id('A'), (_v('home') ->> 'plan_id')::uuid, (_v('home') ->> 'period_start')::date, _id(k), now() from unnest(array['salmon','spinach','oil']) k;
insert into public.member_grocery_state (patient_id, plan_id, period_start, custom_label, checked_at) values (_id('A'), _id('PA'), (_v('home') ->> 'period_start')::date, 'Candles', now());
select _t('ticks show on the home list, own lines too', $q$ select (_line(l, 'salmon') ->> 'checked')::boolean and l #>> '{custom,0,label}' = 'Candles' from member_home_groceries() l $q$);
select _t('put away: the 500 g of the list come in', $q$ select _is_pantry(p) and (select sum((i ->> 'grams')::numeric) = 900 from jsonb_array_elements(p -> 'items') i where i ->> 'food_item_id' = _id('salmon')::text) and _g(p, 'spinach') = 3000 from member_pantry_stock(_id('PA'), (_v('home') ->> 'period_start')::date) p $q$);
select _t('put away again: once is once', $q$ select (select sum((i ->> 'grams')::numeric) = 900 from jsonb_array_elements(p -> 'items') i where i ->> 'food_item_id' = _id('salmon')::text) from member_pantry_stock(_id('PA'), (_v('home') ->> 'period_start')::date) p $q$);
select _t('put away: bought salmon is in the fridge under the catalogue''s name, both languages', $q$ select i ->> 'name' like '%almon%' and i ->> 'source' = 'groceries' and i ->> 'name_fr' = 'Saumon' from jsonb_array_elements(member_pantry() -> 'items') i where i ->> 'food_item_id' = _id('salmon')::text and i ->> 'place' = 'fridge' $q$);
select _t('put away: the line keeps the week''s amount', $q$ select (_line(member_home_groceries(), 'salmon') ->> 'qty')::numeric = 900 $q$);
select _t('a planned meal for a home of three takes three portions', $q$ select member_log_planned_meal(_id('SA1')) is not null and (select sum((i ->> 'grams')::numeric) = 450 from jsonb_array_elements(member_pantry() -> 'items') i where i ->> 'food_item_id' = _id('salmon')::text) $q$);
select _x('put away: without a week', $q$ select member_pantry_stock(_id('PA'), null) $q$, '22023');
select _x('put away: a draft plan is not theirs yet', $q$ select member_pantry_stock(_id('PD'), current_date) $q$, 'P0002');
select _as('uC');
select _t('home list without a plan: what the plan''s list answers', $q$ select _is_groceries(member_home_groceries()) and member_home_groceries() = member_grocery_list() $q$);

-- ══ 8. Recipes ══════════════════════════════════════════════════════════════════════════════════
select _as('uA');
select _t('recipes: cards in shape; nothing hidden; nothing with milk; the dairy-free version instead', $q$ select _is_card(r) and _card(r, 'R_yogurt') is null and _card(r, 'R_yogurt_free') is not null and _card(r, 'R_hidden') is null and _card(r, 'R_salmon') is not null and jsonb_array_length(r) = 6 from member_recipes() r $q$);
select _t('recipes: A''s plan hides calories, so no kcal anywhere', $q$ select not exists (select 1 from jsonb_array_elements(member_recipes()) c where c ? 'kcal') $q$);
select _as('uB');
select _t('recipes: B sees the yogurt bowl, not its version beside it, with calories', $q$ select _card(r, 'R_yogurt') is not null and _card(r, 'R_yogurt_free') is null and (_card(r, 'R_salmon') ->> 'kcal')::numeric > 300 from member_recipes() r $q$);
select _t('recipes: % and _ are plain characters', $q$ select jsonb_array_length(member_recipes('%')) = 1 and jsonb_array_length(member_recipes('_')) = 1 and jsonb_array_length(member_recipes('zz')) = 0 and jsonb_array_length(member_recipes('\')) = 0 $q$);
select _t('recipes: words in title or tag', $q$ select _card(r, 'R_salmon') is not null and jsonb_array_length(r) = 1 from member_recipes('SALMON fish') r $q$);
select _t('recipes: meal, tags, minutes', $q$ select jsonb_array_length(member_recipes(p_meal => 'breakfast')) = 1 and jsonb_array_length(member_recipes(p_tags => '{vegan,freezes-well}')) = 1 and jsonb_array_length(member_recipes(p_max_minutes => 10)) = 2 $q$);
select _t('recipes: by a nutrient, most first, with the amount', $q$ select r #>> '{0,id}' = _id('R_salmon')::text and (r #>> '{0,nutrient_amount}')::numeric > (r #>> '{1,nutrient_amount}')::numeric and _is_card(r) from member_recipes(p_nutrient => 'magnesium_mg', p_meal => 'dinner', p_limit => 2) r $q$);
select _t('recipes: by protein and by fibre', $q$ select r #>> '{0,id}' = _id('R_salmon')::text from member_recipes(p_nutrient => 'protein_g') r $q$);
select _t('recipes: a nutrient nobody has is an empty list', $q$ select member_recipes(p_nutrient => 'unobtainium_mg') = '[]' $q$);
select _x('recipes: a nutrient that is no key', $q$ select member_recipes(p_nutrient => 'x; drop') $q$, '22023');
select _x('recipes: a meal we do not know', $q$ select member_recipes(p_meal => 'brunch') $q$, '22023');
select _t('recipes: the limit holds, and 0 or 9999 do no harm', $q$ select jsonb_array_length(member_recipes(p_limit => 2)) = 2 and jsonb_array_length(member_recipes(p_limit => 0)) = 1 and jsonb_array_length(member_recipes(p_limit => 9999)) = 6 $q$);
select _t('recipes: what is at home first', $q$ select r #>> '{0,id}' = _id('R_yogurt')::text and r #>> '{0,at_home}' = '1' and r #>> '{0,needed}' = '1' and r #> '{0,missing}' = '[]' and _card(r, 'R_salmon') -> 'missing' @> '["Spinach"]'
  from (select member_pantry_put('[{"name":"Yogurt, whole milk","grams":500,"source":"hand"}]')) p, lateral member_recipes(p_pantry_first => true) r $q$);
select _t('pantry: cook now lists it', $q$ select p #>> '{cook_now,0,id}' = _id('R_yogurt')::text and _is_pantry(p) from member_pantry() p $q$);
select _t('favourite: on, on again, seen, off', $q$ select member_recipe_favourite(_id('R_stew'), true) = '{"ok":true}' and member_recipe_favourite(_id('R_stew'), true) = '{"ok":true}' $q$);
select _t('favourite: one row, on the card, first in the list', $q$ select (select count(*) from recipe_favourites) = 1 and (r #>> '{0,favourite}')::boolean and r #>> '{0,id}' = _id('R_stew')::text from member_recipes() r $q$);
select _t('favourite: off', $q$ select member_recipe_favourite(_id('R_stew'), false) = '{"ok":true}' and not (member_recipes() #>> '{0,favourite}')::boolean $q$);
select _x('favourite: a recipe they may not see', $q$ select member_recipe_favourite(_id('R_hidden'), true) $q$, 'P0002');

-- ══ 9. Budget ═══════════════════════════════════════════════════════════════════════════════════
select _as(null);
delete from public.member_pantry_events; delete from public.member_pantry_items; delete from public.member_paid_prices; delete from public.nb_meal_logs;
delete from public.member_food_life;
select _as('uA');
select _keep('budget', member_food_budget());
select _t('budget: shape, the plan''s week, six meals', $q$ select _is_budget(b) and b ->> 'from' = _v('list') ->> 'period_start' and jsonb_array_length(b -> 'meals') = 6 and not b ? 'weekly_chf' and not (b ->> 'at_floor')::boolean from (select _v('budget') b) x $q$);
select _t('budget: a salmon dinner for two = 2 × (150 g at 39 + 100 g at 12 + 10 g at 14)', $q$ select abs((m ->> 'chf')::numeric - 14.38) < 0.02 from jsonb_array_elements(_v('budget') -> 'meals') m where m ->> 'slot_id' = _id('SA1')::text $q$);
select _t('budget: a dish whose weight has no price has none, and lowers the priced share', $q$ select not m ? 'chf' and (_v('budget') ->> 'priced_share')::numeric between 0.6 and 0.99 from jsonb_array_elements(_v('budget') -> 'meals') m where m ->> 'slot_id' = _id('SA5')::text $q$);
select _t('budget: no swap to offer: the stew is in the week already, plain spinach is a smaller meal, hidden and milk never', $q$ select b -> 'swaps' = '[]' from (select _v('budget') b) x $q$);
select _as(null);
-- a dish as filling as the salmon and cheaper, not in the plan
insert into public._ids (k) values ('R_cheap'), ('R_cheap2');
insert into public.recipes (id, book_id, title, slug, servings, source_kind, tags, member_visible) select _id(k), '00000000-0000-4000-a000-00000000fa01', k, k, 2, 'library', '{dinner}', true from unnest(array['R_cheap','R_cheap2']) k;
insert into public.recipe_ingredients (recipe_id, sort_order, raw_text, food_item_id, qty, unit_code) values (_id('R_cheap'), 1, 'lentils', _id('lentils'), 260, 'g'), (_id('R_cheap2'), 1, 'lentils', _id('lentils'), 280, 'g'), (_id('R_cheap2'), 2, 'spinach', _id('spinach'), 100, 'g');
select recipe_compute_nutrition(_id(k)) is not null as ok from unnest(array['R_cheap','R_cheap2']) k;
update public.recipes set approval_status = 'approved' where id in (_id('R_cheap'), _id('R_cheap2'));
select _as('uA');
select _t('budget: a swap for each salmon dinner, best first, no dish twice, 2 CHF or more', $q$ select _is_budget(b) and jsonb_array_length(b -> 'swaps') = 2 and b #>> '{swaps,0,recipe_id}' = _id('R_cheap')::text and b #>> '{swaps,1,recipe_id}' = _id('R_cheap2')::text and (b #>> '{swaps,0,saves_chf}')::numeric > (b #>> '{swaps,1,saves_chf}')::numeric
  and b #>> '{swaps,0,from_title}' = 'Salmon with spinach' and b #>> '{swaps,0,date}' <> b #>> '{swaps,1,date}' and (b #>> '{swaps,1,saves_chf}')::numeric >= 2 from member_food_budget() b $q$);
select _t('A sets a budget of 10 CHF', $q$ select member_food_life_save(_week('{}', '{"budget":{"weekly_chf":10}}')) is not null $q$);
select _t('budget: over it with swaps left is not the floor', $q$ select (b ->> 'estimate_chf')::numeric > 10 and b ->> 'weekly_chf' = '10' and not (b ->> 'at_floor')::boolean from member_food_budget() b $q$);
select _t('budget: the offer can be taken, and that is the member''s own act', $q$ select member_swap_meal(_id('SA1'), _id('R_cheap'), patient_local_today(_id('A'))) is not null and member_swap_meal(_id('SA2'), _id('R_cheap2'), patient_local_today(_id('A')) + 1) is not null $q$);
select _t('budget: over it with nothing left to swap: the floor', $q$ select b -> 'swaps' = '[]' and (b ->> 'at_floor')::boolean from member_food_budget() b $q$);
select _as(null);
select _t('budget: the plan itself never moved', $q$ select h = (select md5(string_agg(to_jsonb(s)::text, '' order by s.id)) from meal_plan_slots s) from _plan_before $q$);
select _as('uA');
select _t('paid: their own price of lentils (2 CHF for 500 g) wins over the estimate; spent counts', $q$ select _is_budget(b) and (b ->> 'spent_chf')::numeric = 2 and (select abs((m ->> 'chf')::numeric - 2 * 0.13 * 4) < 0.01 from jsonb_array_elements(b -> 'meals') m where m ->> 'slot_id' = _id('SA1')::text) from member_paid_add('{"chf":2,"label":"Lentils","grams":500}') b $q$);
select _t('paid: the latest price counts', $q$ select (select abs((m ->> 'chf')::numeric - 2 * 0.13 * 10) < 0.01 from jsonb_array_elements(b -> 'meals') m where m ->> 'slot_id' = _id('SA1')::text) from member_paid_add(jsonb_build_object('chf', 5, 'food_item_id', _id('lentils'), 'grams', 500, 'paid_on', patient_local_today(_id('A')))) b $q$);
select _t('paid: a price of last month does not', $q$ select (b ->> 'spent_chf')::numeric = 7 and (select abs((m ->> 'chf')::numeric - 2 * 0.13 * 10) < 0.01 from jsonb_array_elements(b -> 'meals') m where m ->> 'slot_id' = _id('SA1')::text) from member_paid_add(jsonb_build_object('chf', 50, 'food_item_id', _id('lentils'), 'grams', 500, 'paid_on', patient_local_today(_id('A')) - 30)) b $q$);
select _x('paid: nothing', $q$ select member_paid_add('{"chf":0}') $q$, '22023');
select _x('paid: a day that does not exist', $q$ select member_paid_add('{"chf":5,"paid_on":"2026-02-31"}') $q$, '22023');
select _x('paid: next year', $q$ select member_paid_add('{"chf":5,"paid_on":"2099-01-01"}') $q$, '22023');
select _as('uB');
select _t('A''s prices are A''s: B pays the estimate', $q$ select _is_budget(b) and (b ->> 'spent_chf')::numeric = 0 from member_food_budget() b $q$);
select _as('uC');
select _t('budget without a plan: this Monday to Sunday, no meals', $q$ select _is_budget(b) and extract(isodow from (b ->> 'from')::date) = 1 and (b ->> 'to')::date = (b ->> 'from')::date + 6 and b -> 'meals' = '[]' and not b ? 'estimate_chf' and not (b ->> 'at_floor')::boolean from member_food_budget() b $q$);

-- ══ 10. Cooking ahead, what they avoid, the AI allowance ════════════════════════════════════════
select _as('uC');
select _t('cooking ahead without a plan', $q$ select _is_prep(p) and p -> 'dishes' = '[]' from member_prep_plan() p $q$);
select _as('uA');
select _t('A cooks ahead today, 60 minutes, for two', $q$ select member_food_life_save(_week('{}', jsonb_build_object('cooking', jsonb_build_object('weekday_minutes', 20, 'weekend_minutes', 60, 'prep_weekday', extract(isodow from patient_local_today(_id('A')))::int, 'prep_minutes', 75)))) is not null $q$);
select _t('cooking ahead: the stew (freezes) and the lunch box, portions for the home, steps as texts', $q$ select _is_prep(p) and (p ->> 'day')::date = patient_local_today(_id('A')) and p ->> 'minutes' = '75' and jsonb_array_length(p -> 'dishes') = 2
  and (select (d ->> 'portions')::numeric = 2 and (d ->> 'freezes')::boolean and d -> 'steps' = '["Chop.","Simmer."]' and d -> 'dates' = jsonb_build_array(patient_local_today(_id('A')) + 2) from jsonb_array_elements(p -> 'dishes') d where d ->> 'recipe_id' = _id('R_stew')::text)
  and (select not (d ->> 'freezes')::boolean and d -> 'steps' = '["Mix.","Pack."]' from jsonb_array_elements(p -> 'dishes') d where d ->> 'recipe_id' = _id('R_box')::text) from member_prep_plan() p $q$);
select _t('A has 30 minutes', $q$ select member_food_life_save(jsonb_set(member_food_life() -> 'life', '{cooking,prep_minutes}', '30')) is not null $q$);
select _t('cooking ahead: with 30 minutes only what fits', $q$ select jsonb_array_length(p -> 'dishes') = 1 and p #>> '{dishes,0,recipe_id}' = _id('R_box')::text from member_prep_plan() p $q$);
select _t('A cooked the lunch box', $q$ select member_pantry_cooked(_id('R_box'), 2, 2, 'fridge') is not null $q$);
select _t('cooking ahead: a dish that is in the fridge is not cooked again', $q$ select (select count(*) = 0 from jsonb_array_elements(p -> 'dishes') d where d ->> 'recipe_id' = _id('R_box')::text) from member_prep_plan() p $q$);

select _t('avoid: A''s milk, exactly', $q$ select member_menu_avoid() = '[{"kind":"attribute","attribute_code":"milk","food_item_id":null,"diet_code":null,"food_names":[]}]' $q$);
select _t('avoid: the table itself stays closed to the member', $q$ select count(*) = 0 from patient_food_exclusions $q$);
select _as('uB');
select _t('avoid: nothing noted is an empty list', $q$ select member_menu_avoid() = '[]' $q$);
select _as(null);
update public.diets set is_active = true where code in ('dairy_free', 'vegetarian');
insert into public.diet_rules (diet_code, rule, food_item_id, note) values ('dairy_free', 'allow', _id('milk'), 'secret note');
insert into public.patient_food_exclusions (patient_id, kind, diet_code, reason, note) values (_id('B'), 'diet', 'dairy_free', 'preference', 'secret note');
insert into public.patient_food_exclusions (patient_id, kind, food_item_id, reason, note) values (_id('B'), 'food', _id('salmon'), 'preference', 'secret note');
insert into public.patient_food_exclusions (patient_id, kind, food_item_id, reason, note, active) values (_id('B'), 'food', _id('beef'), 'preference', 'secret note', false);
select _as('uB');
select _keep('avoid', member_menu_avoid());
select _t('avoid: a food with both names, a diet and its rules, nothing inactive', $q$ select jsonb_array_length(a) = 4
   and a @> jsonb_build_array(jsonb_build_object('kind', 'food', 'attribute_code', null, 'food_item_id', _id('salmon'), 'diet_code', null, 'food_names', '["Fish, salmon, Atlantic, farmed, raw","Saumon, cru"]'::jsonb))
   and a @> '[{"kind":"diet","attribute_code":null,"food_item_id":null,"diet_code":"dairy_free","food_names":[]}]' and a @> '[{"kind":"diet_rule","rule":"exclude","attribute_code":"milk","food_item_id":null,"diet_code":"dairy_free","food_names":[]}]'
   and a @> jsonb_build_array(jsonb_build_object('kind', 'diet_rule', 'rule', 'allow', 'food_item_id', _id('milk'), 'diet_code', 'dairy_free', 'food_names', '["Milk, whole, 3.25% milkfat"]'::jsonb)) from (select _v('avoid') a) x $q$);
select _t('avoid: never why, by whom or when', $q$ select bool_and(k in ('kind','rule','attribute_code','food_item_id','diet_code','food_names')) and _v('avoid')::text not like '%secret%' and _v('avoid')::text not like '%preference%' from jsonb_array_elements(_v('avoid')) r cross join lateral jsonb_object_keys(r) k $q$);
select _t('and B''s recipes now follow it: no salmon, no yogurt, the version instead', $q$ select _card(r, 'R_salmon') is null and _card(r, 'R_yogurt') is null and _card(r, 'R_yogurt_free') is not null from member_recipes() r $q$);
select _as('uS');
select _x('avoid: staff are not members', $q$ select member_menu_avoid() $q$, '42501');

select _as(null);
delete from public.member_ai_usage;
select _as('uB');
do $$ declare f text; n int; v boolean; k int; begin
  for f, n in values ('coach', 30), ('talk', 20), ('menu', 10), ('supplement', 15) loop
    k := 0;
    loop v := member_ai_take(f); exit when not v or k > 40; k := k + 1; end loop;
    insert into _ev (test, ok, detail) values ('AI allowance: ' || f || ' ' || n || ' a day, then false', k = n, k::text);
  end loop;
end $$;
select _x('AI allowance: a feature we do not know', $q$ select member_ai_take('photo') $q$, '22023');
select _x('AI allowance: no feature', $q$ select member_ai_take(null) $q$, '22023');
select _as(null);
select _t('AI allowance: a refused use is not counted', $q$ select sum(uses) = 75 from member_ai_usage $q$);
insert into public.member_ai_usage values (_id('C'), (now() at time zone 'Europe/Zurich')::date, 'coach', 924);
select _as('uA');
select _t('AI allowance: use 1000 of the day over everyone passes', $q$ select member_ai_take('menu') $q$);
select _t('AI allowance: 1001 does not', $q$ select not member_ai_take('menu') and not member_ai_take('supplement') $q$);
select _as(null);
update public.member_ai_usage set day = day - 1;
select _as('uA');
select _t('AI allowance: a new day', $q$ select member_ai_take('menu') $q$);
select set_config('request.jwt.claims', jsonb_build_object('sub', _id('uA'), 'role', 'authenticated', 'app_metadata', jsonb_build_object('demo', 'true'))::text, false);
select _t('AI allowance: a demo login has none, and reads nothing directly', $q$ select not member_ai_take('coach') and (select count(*) from member_ai_usage) = 0 $q$);

select set_config('request.jwt.claims', jsonb_build_object('sub', _id('uS'), 'role', 'authenticated', 'app_metadata', jsonb_build_object('demo', 'true'))::text, false);
select _t('AI allowance: a demo login that is no member gets false too, not an error', $q$ select not member_ai_take('coach') $q$);

-- ══ 11. Two at once ═════════════════════════════════════════════════════════════════════════════
select _as(null);
delete from public.member_pantry_events; delete from public.member_pantry_items; delete from public.nb_meal_logs; delete from public.member_ai_usage; delete from public.member_grocery_state; delete from public.member_food_life;
create extension if not exists dblink;
-- eight sessions, one statement each, all sent before the first answer is read
create function public._at_once(p_user text, p_sql text) returns setof text language plpgsql as $$
declare i int; v text;
begin
  for i in 1..8 loop
    perform dblink_connect('s' || i, format('host=%s dbname=%s user=%s', split_part(current_setting('unix_socket_directories'), ',', 1), current_database(), current_user));
    perform dblink_exec('s' || i, format('set request.jwt.claims = %L; set role authenticated', json_build_object('sub', _id(p_user), 'role', 'authenticated')));
  end loop;
  for i in 1..8 loop perform dblink_send_query('s' || i, p_sql); end loop;
  for i in 1..8 loop
    begin select r into v from dblink_get_result('s' || i) as t(r text); exception when others then v := 'error ' || sqlerrm; end;
    perform dblink_disconnect('s' || i);
    return next v;
  end loop;
end $$;
select _as('uC');
select _t('eight at once: a kitchen to start with', $q$ select _g(member_pantry_put('[{"name":"Carrots","grams":1000,"source":"hand"}]'), 'carrots') = 1000 $q$);
select _as(null);
select _ate('b', 'C', jsonb_build_array(_food('carrots', '100')));
select _t('eight looks at once: the meal counts once, everyone sees the same', $q$ select count(*) = 8 and bool_and(r = '900.0') from _at_once('uC', 'select _g(member_pantry(), ''carrots'')::text') r $q$);
insert into public.member_grocery_state (patient_id, plan_id, period_start, food_item_id, checked_at) values (_id('A'), _id('PA'), (_v('home') ->> 'period_start')::date, _id('lentils'), now());
select _t('eight times put away at once: one line', $q$ select count(*) = 8 and count(distinct r) = 1 and bool_and(r not like 'error%') from _at_once('uA', format('select _g(member_pantry_stock(%L, %L), ''lentils'')::text', _id('PA'), _v('home') ->> 'period_start')) r $q$);
select _t('… one event', $q$ select count(*) = 1 from member_pantry_events where kind = 'grocery' $q$);
insert into public.member_ai_usage values (_id('A'), (now() at time zone 'Europe/Zurich')::date, 'menu', 7);
select _t('eight AI uses at once with three left: three', $q$ select count(*) filter (where r = 'true') = 3 and count(*) filter (where r = 'false') = 5 from _at_once('uA', 'select member_ai_take(''menu'')::text') r $q$);
select _t('eight hearts at once: one row', $q$ select count(*) = 8 and bool_and(r not like 'error%') from _at_once('uA', format('select member_recipe_favourite(%L, true)::text', _id('R_stew'))) r $q$);
select _t('… one row', $q$ select count(*) = 1 from recipe_favourites where patient_id = _id('A') $q$);

-- ══ 12. Result ══════════════════════════════════════════════════════════════════════════════════
select _t('a deleted patient leaves nothing', $q$ with d as (delete from patients where id = _id('C') returning id) select count(*) = 1 from d $q$);
select _t('… in no table', $q$ select not exists (select 1 from member_pantry_items where patient_id = _id('C')) and not exists (select 1 from member_pantry_events where patient_id = _id('C')) $q$);
\o
\t on
\pset format unaligned
select 'FAILED ' || n || ' ' || test || ' → ' || coalesce(detail, 'false') from public._ev where not ok order by n;
select count(*) filter (where ok) || ' of ' || count(*) || ' checks passed' from public._ev;
do $$ begin if exists (select 1 from public._ev where not ok) then raise exception 'some checks failed'; end if; end $$;
