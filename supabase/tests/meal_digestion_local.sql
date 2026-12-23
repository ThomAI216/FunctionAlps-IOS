-- Local proof of migrations/20261223130000_meal_digestion.sql on a throwaway PostgreSQL 16. Never run it on CM OS: it creates stubs.
--   createdb digest && psql -v ON_ERROR_STOP=1 -d digest -f supabase/tests/meal_digestion_local.sql
-- Every check raises when it fails; the last line says "all passed".
\set QUIET on
\pset tuples_only on
set client_min_messages = warning;
do $$ declare r text; begin
  foreach r in array array['anon','authenticated','service_role'] loop
    if not exists (select 1 from pg_roles where rolname = r) then execute format('create role %I nologin', r); end if;
  end loop;
end $$;
grant usage on schema public to anon, authenticated, service_role;
alter default privileges in schema public grant all on tables to anon, authenticated, service_role;
alter default privileges in schema public grant all on functions to anon, authenticated, service_role;
create schema auth;
grant usage on schema auth to anon, authenticated, service_role;
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('test.uid', true), '')::uuid $$;
create table patients (id uuid primary key, auth_user_id uuid);
create function current_member_patient_id() returns uuid language sql stable set search_path = public, pg_catalog as $$ select id from public.patients where auth_user_id = auth.uid() limit 1 $$;
-- The columns of production the function reads, same types.
create table nb_meal_logs (id uuid primary key default gen_random_uuid(), patient_id uuid not null references patients(id), logged_at timestamptz not null default now(),
  ai_identified_foods jsonb, confirmed_foods jsonb, resolved_foods jsonb, total_calories numeric, total_protein_g numeric, total_carbs_g numeric, total_fat_g numeric,
  total_fiber_g numeric, total_sugar_g numeric, analysis_coverage text, coverage_resolved_at timestamptz);
create table nb_meal_reactions (id uuid primary key default gen_random_uuid(), meal_log_id uuid not null references nb_meal_logs(id), patient_id uuid not null,
  bloating int, burning int, fatigue int, digestion int, energy int, fullness int, gas_burden int, overall int, responses jsonb, reaction_flags text[],
  reaction_time timestamptz not null default now(), created_at timestamptz not null default now());
alter table nb_meal_logs enable row level security;
alter table nb_meal_reactions enable row level security;

\ir ../migrations/20261223130000_meal_digestion.sql

insert into patients values ('00000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-0000000000a1'), ('00000000-0000-0000-0000-00000000000b', '00000000-0000-0000-0000-0000000000b1');
create schema t;
create function t.meal(n int, foods jsonb, k numeric, p numeric, c numeric, f numeric, b numeric, who text default 'a') returns uuid language sql as $$
  insert into nb_meal_logs (id, patient_id, confirmed_foods, total_calories, total_protein_g, total_carbs_g, total_fat_g, total_fiber_g)
  values (('10000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, ('00000000-0000-0000-0000-00000000000' || who)::uuid, foods, k, p, c, f, b) returning id $$;
\o /dev/null
select t.meal(1, '["Apple"]', 90, 0.5, 22, 0.3, 4);
select t.meal(2, '["Burger","French fries","Cola"]', 1250, 45, 115, 68, 7);
select t.meal(3, '["Chickpea salad","Quinoa"]', 550, 21, 78, 15, 18);
select t.meal(4, '["Orange juice"]', 110, 1.5, 25, 0.4, 0.5);
select t.meal(5, '["Unknown"]', 0, 0, 0, 0, 0);
select t.meal(6, '["Unknown"]', 480, null, null, null, null);
select t.meal(7, '["Rice","Chicken"]', 550, 35, 65, 16, 4, 'b');
select t.meal(8, '["Rice","Chicken"]', 550, 35, 65, 16, 4);
select t.meal(9, '["Rice"]', 550, 12, 105, 8, 2);

\o
create function t.d(n int) returns jsonb language sql as $$ select public.member_meal_digestion(('10000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid) $$;
create function t.keys(d jsonb) returns text language sql as $$ select coalesce(string_agg(r ->> 'key', ',' order by o), '') from jsonb_array_elements(d -> 'reasons') with ordinality x(r, o) $$;
create function t.area(d jsonb, n text) returns float8 language sql as $$ select sum(v::text::float8) from jsonb_array_elements(d -> 'curves' -> n) v $$;
grant usage on schema t to authenticated;
set test.uid = '00000000-0000-0000-0000-0000000000a1';
set role authenticated;

do $$
declare snack jsonb := t.d(1); burger jsonb := t.d(2); bowl jsonb := t.d(3); juice jsonb := t.d(4); plate jsonb := t.d(8); rice jsonb := t.d(9); d jsonb; n int;
begin
  -- Shape, the same for every meal.
  foreach d in array array[snack, burger, bowl, juice, plate, rice] loop
    n := jsonb_array_length(d -> 'digestion');
    assert d -> 'estimated' = 'true' and d ->> 'basis' = 'meal_totals' and (d ->> 'step_minutes')::int = 15, 'marks';
    assert jsonb_array_length(d #> '{curves,protein}') = n and jsonb_array_length(d #> '{curves,carbs}') = n and jsonb_array_length(d #> '{curves,fat}') = n and n between 5 and 41, 'lengths ' || n;
    assert (select max(v::text::numeric) = 1 and min(v::text::numeric) >= 0 from jsonb_each(d -> 'curves') e, jsonb_array_elements(e.value) v), 'heights are 0 to 1';
    assert (d #>> '{digestion,0}')::numeric = 1 and (d #>> '{curves,carbs,0}')::numeric = 0, 'start';
    assert (select bool_and(a >= b) from (select v::text::numeric as a, lead(v::text::numeric) over (order by o) as b from jsonb_array_elements(d -> 'digestion') with ordinality x(v, o)) s where b is not null), 'the stomach only empties';
    assert (d #>> '{hours,from}')::numeric < (d #>> '{hours,to}')::numeric, 'a range';
    assert (d ->> 'drawn_minutes')::numeric between 60 * (d #>> '{hours,from}')::numeric - 15 and 60 * (d #>> '{hours,to}')::numeric + 15, 'drawn length is inside the range';
    assert jsonb_array_length(d -> 'reasons') <= 3 and d -> 'own' = 'null', 'reasons and own';
    assert d::text !~* 'glucose|insulin', 'no blood values';
  end loop;
  -- Small snack, large fatty meal, high fibre bowl, a drink, an ordinary plate, mostly rice.
  assert t.keys(snack) = 'small_meal', 'snack ' || t.keys(snack);
  assert t.keys(burger) = 'large_meal,fat_slows', 'burger ' || t.keys(burger);
  assert t.keys(bowl) = 'fibre_high', 'bowl ' || t.keys(bowl);
  assert t.keys(juice) = 'liquid_light', 'juice ' || t.keys(juice);
  assert t.keys(plate) = 'protein_rich', 'plate ' || t.keys(plate);
  assert t.keys(rice) = 'carbs_early', 'rice ' || t.keys(rice);
  assert (juice ->> 'drawn_minutes')::int < (snack ->> 'drawn_minutes')::int and (snack ->> 'drawn_minutes')::int < (rice ->> 'drawn_minutes')::int
     and (rice ->> 'drawn_minutes')::int < (bowl ->> 'drawn_minutes')::int and (bowl ->> 'drawn_minutes')::int < (burger ->> 'drawn_minutes')::int, 'order of lengths';
  assert burger -> 'possible_dip' = '{"from_minutes": 30, "to_minutes": 180}' and plate -> 'possible_dip' = 'null' and juice -> 'possible_dip' = 'null', 'dip only after a large meal';
  -- Area in proportion to grams (the drawing is cut when little is left, so within a few percent).
  assert abs(t.area(plate, 'protein') / t.area(plate, 'carbs') - 35.0 / 65) < 0.03 and abs(t.area(plate, 'fat') / t.area(plate, 'carbs') - 16.0 / 65) < 0.03, 'areas';
  -- No usable totals: null. Unknown, somebody else's: refused with the same words.
  assert t.d(5) is null and t.d(6) is null, 'zero or missing totals';
  foreach n in array array[7, 99] loop
    begin
      perform t.d(n);
      raise exception 'meal % was answered', n;
    exception when no_data_found then assert sqlerrm = 'meal not found', sqlerrm;
    end;
  end loop;
end $$;

-- The member's own answers. Similar to plate 8: medium, mixed, food.
reset role;
insert into nb_meal_logs (id, patient_id, confirmed_foods, total_calories, total_protein_g, total_carbs_g, total_fat_g, total_fiber_g, logged_at)
select ('20000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, '00000000-0000-0000-0000-00000000000a', '["Pasta","Salmon"]', 500 + n * 10, 30, 60, 15, 5, now() - n * interval '1 day' from generate_series(1, 8) n;
insert into nb_meal_reactions (meal_log_id, patient_id, digestion, overall, energy, fullness, fatigue, reaction_flags)
select ('20000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, '00000000-0000-0000-0000-00000000000a', 7, 7, 5, 0, 0, '{}' from generate_series(1, 3) n;
-- The other member's answers after the same kind of meal, and this meal's own answer, must never count.
insert into nb_meal_reactions (meal_log_id, patient_id, digestion, overall, energy) select '10000000-0000-0000-0000-000000000007', '00000000-0000-0000-0000-00000000000b', 1, 1, 1 from generate_series(1, 9);
insert into nb_meal_reactions (meal_log_id, patient_id, digestion, overall, energy) values ('10000000-0000-0000-0000-000000000008', '00000000-0000-0000-0000-00000000000a', 1, 1, 1);
set role authenticated;
do $$ begin assert t.d(8) -> 'own' = 'null', 'three answers are not enough'; end $$;
reset role;
insert into nb_meal_reactions (meal_log_id, patient_id, digestion, overall, energy, fullness, fatigue, reaction_flags, reaction_time) values
  ('20000000-0000-0000-0000-000000000004', '00000000-0000-0000-0000-00000000000a', 9, 9, 9, 0, 0, '{}', now() - interval '1 hour'),
  ('20000000-0000-0000-0000-000000000004', '00000000-0000-0000-0000-00000000000a', 3, 3, 3, 6, 6, '{overall_rough,heavy,sleepy}', now()),
  ('20000000-0000-0000-0000-000000000005', '00000000-0000-0000-0000-00000000000a', null, null, 7, 0, 0, '{}', now());
set role authenticated;
do $$ declare o jsonb := t.d(8) -> 'own'; begin
  -- The last answer of a meal counts once; an energy answer alone is not a digestion answer.
  assert o = '{"meals": 5, "size": "medium", "make_up": "mixed", "drink": false, "energy": {"answered": 5, "steady": 4, "low": 1, "sleepy": 1},
              "digestion": {"answered": 4, "well": 3, "rough": 1, "heavy": 1}}', 'own answers ' || o::text;
  assert t.d(2) -> 'own' = 'null' and t.d(4) -> 'own' = 'null', 'another kind of meal has no answers yet';
end $$;

-- Who may call it.
set test.uid = '';
do $$ begin
  perform t.d(8);
  raise exception 'answered without a member';
exception when insufficient_privilege then assert sqlerrm = 'not a member session', sqlerrm;
end $$;
reset role;
do $$ begin
  assert has_function_privilege('authenticated', 'member_meal_digestion(uuid)', 'execute') and not has_function_privilege('anon', 'member_meal_digestion(uuid)', 'execute'), 'grants';
  assert not has_function_privilege('authenticated', '_meal_digestion_constants()', 'execute') and not has_function_privilege('authenticated', '_meal_is_drink(jsonb)', 'execute')
     and not has_function_privilege('authenticated', '_meal_digestion_facts(nb_meal_logs)', 'execute'), 'helpers are closed';
  assert (select provolatile = 's' and prosecdef from pg_proc where proname = 'member_meal_digestion'), 'read only, definer';
  assert not exists (select 1 from _meal_digestion_constants() where source is null or kind not in ('measured','fitted','assumption')), 'every constant has a source or a mark';
  assert (select count(*) = count(distinct key) from _meal_digestion_constants()), 'constants once';
end $$;
-- What is a drink.
do $$ declare w text; begin
  foreach w in array array['Orange juice','Coffee with milk','Milk, whole, 3.25% milkfat','Café au lait','Jus de pomme (200 ml)','Thé vert','Oat milk','Smoothie','Protein shake','Eau gazeuse','Red wine','Café avec lait'] loop
    assert _meal_is_drink(jsonb_build_array(w)), w || ' is a drink';
  end loop;
  foreach w in array array['Coffee and croissant','Croissant and coffee','Smoothie bowl','Milk chocolate','Watermelon','Coffee cake','Café avec croissant','Lait en poudre','Jus de viande','Yaourt à boire','Vinaigrette','Coffee with a croissant','Theatre popcorn',''] loop
    assert not _meal_is_drink(jsonb_build_array(w)), w || ' is not a drink';
  end loop;
  assert _meal_is_drink('[{"name":"Rivella","category":"beverages"}]') and not _meal_is_drink('[{"name":"Apple"},{"name":"Apple juice"}]') and not _meal_is_drink('[]') and not _meal_is_drink(null) and not _meal_is_drink('[1, null, {}]'), 'lists';
end $$;
\echo meal_digestion: all passed
