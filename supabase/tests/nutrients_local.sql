-- Local proof of migrations/20261223140000_nutrients.sql and 20261223140100_nutrient_names.sql on a throwaway
-- PostgreSQL 16. Never run it on CM OS: it creates stubs.
--   createdb nutr && psql -v ON_ERROR_STOP=1 -d nutr -f supabase/tests/nutrients_local.sql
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

-- The columns of production the functions read, same types.
create table patients (id uuid primary key, auth_user_id uuid, date_of_birth date);
create function current_member_patient_id() returns uuid language sql stable set search_path = public, pg_catalog as $$
  select id from public.patients where auth_user_id = auth.uid() limit 1 $$;
create table nb_patient_app_profiles (patient_id uuid primary key references patients(id), app_sex text, app_age int, locale text, updated_at timestamptz);
create table nb_meal_logs (id uuid primary key default gen_random_uuid(), patient_id uuid not null references patients(id),
  logged_at timestamptz not null default now(), micronutrient_totals jsonb, resolution_meta jsonb, analysis_status text);
create table nb_nutrients (id smallserial primary key, key text unique not null, name text not null, group_code text not null,
  unit text, kind text, usda_nutrient_id int, sort_order int, formula jsonb);
create table nb_micronutrient_library (id uuid primary key default gen_random_uuid(), name text, usda_nutrient_id int,
  client_summary text, why_it_matters text, top_food_sources jsonb, client_tips text[], absorption_tips text,
  sources text[], visibility_class text);
create table nutrient_reference_intakes (id bigint generated always as identity primary key, nutrient_id smallint not null references nb_nutrients(id),
  set_code text not null, sex text not null, life_stage text not null default 'adult', kind text not null, basis text not null default 'per_day',
  amount numeric, amount_max numeric, unit text, citation text, note text,
  patient_display boolean generated always as (basis = 'per_day' and kind = any (array['PRI','AI','RI','AR']) and amount is not null) stored,
  constraint nutrient_reference_intakes_kind_check check (kind = any (array['PRI','AI','RI','AR','none_set','todo'])),
  unique (nutrient_id, set_code, sex, life_stage, kind, basis));
create view nutrient_reference_intakes_daily with (security_invoker = true) as select r.id, n.key as nutrient_key, r.set_code, r.sex, r.life_stage, r.kind, r.amount,
  r.amount_max, r.unit, r.citation, r.note from nutrient_reference_intakes r join nb_nutrients n on n.id = r.nutrient_id where r.patient_display;
alter table nb_meal_logs enable row level security;
alter table nb_micronutrient_library enable row level security;

\ir nutrients_reference_rows.sql
\ir ../migrations/20261223140000_nutrients.sql
\ir ../migrations/20261223140100_nutrient_names.sql

-- A woman with no age on file (the app's default), and a second member.
insert into patients values ('00000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-0000000000a1', null),
                            ('00000000-0000-0000-0000-00000000000b', '00000000-0000-0000-0000-0000000000b1', null);
insert into nb_patient_app_profiles (patient_id, locale) values ('00000000-0000-0000-0000-00000000000a', 'en');

create schema t;
create function t.meal(n int, totals jsonb, meta jsonb default null, who text default 'a', st text default 'complete', day date default '2026-12-20')
returns uuid language sql as $$
  insert into nb_meal_logs (id, patient_id, logged_at, micronutrient_totals, resolution_meta, analysis_status)
  values (('10000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, ('00000000-0000-0000-0000-00000000000' || who)::uuid,
          (day + time '12:00') at time zone 'Europe/Zurich', totals, meta, st)
  returning id $$;
create function t.id(n int) returns uuid language sql immutable as $$ select ('10000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
-- One line of the payload, by key.
create function t.line(d jsonb, k text) returns jsonb language sql immutable as $$
  select e.value from jsonb_array_elements(d -> 'groups') g, jsonb_array_elements(g.value -> 'nutrients') e
   where e.value ->> 'key' = k limit 1 $$;
create function t.grp(d jsonb, c text) returns jsonb language sql immutable as $$
  select g.value from jsonb_array_elements(d -> 'groups') g where g.value ->> 'code' = c limit 1 $$;

\o /dev/null
-- 1. A meal with everything: every stored key of the catalogue, each at 1 in its own unit.
select t.meal(1, (select jsonb_object_agg(public._nutrient_field(n.key), 1) from nb_nutrients n where n.kind = 'stored'),
                 '{"micro_coverage": {"tracked": 34, "measured": 30, "partial": ["iron_mg"]}}'::jsonb);
-- 2. A meal with almost nothing.
select t.meal(2, '{"magnesium_mg": 150, "vitamin_c_mg": 60}'::jsonb);
-- 3. The hand-checked meal.
select t.meal(3, '{"vitamin_c_mg": 60, "magnesium_mg": 150, "calcium_mg": 400, "iron_mg": 8, "zinc_mg": 4.65,
                   "thiamin_mg": 0.55, "sodium_mg": 1000, "epa_mg": 150, "dha_mg": 100,
                   "leucine_g": 2.1, "lycopene_mcg": 4000, "caffeine_mg": 95}'::jsonb, null, 'a', 'complete', '2026-12-21');
-- 4. The other member's meal.
select t.meal(4, '{"magnesium_mg": 999}'::jsonb, null, 'b');
-- 5. A second meal on the day of meal 3, carrying one key meal 3 has not.
select t.meal(5, '{"magnesium_mg": 50, "folate_mcg": 120}'::jsonb, null, 'a', 'complete', '2026-12-21');
\o

grant usage on schema t to authenticated;
set test.uid = '00000000-0000-0000-0000-0000000000a1';
set role authenticated;

-- ── The shape ─────────────────────────────────────────────────────────────────────────────────
do $$
declare full_meal jsonb := public.member_nutrients(t.id(1));
        thin      jsonb := public.member_nutrients(t.id(2));
        d jsonb; g jsonb; n jsonb;
begin
  foreach d in array array[full_meal, thin] loop
    assert d ->> 'scope' = 'meal' and d ->> 'day' = '2026-12-20' and d ->> 'locale' = 'en', 'scope and day';
    assert (d ->> 'meals')::int = 1 and (d ->> 'analysed_meals')::int = 1, 'one meal';
    assert jsonb_array_length(d -> 'groups') = 11, 'eleven groups';
    -- Every group in rank order, every nutrient of the catalogue, exactly once.
    assert (select bool_and(a < b) from (select (g.value ->> 'rank')::int a, lead((g.value ->> 'rank')::int) over (order by g.ordinality) b
                                           from jsonb_array_elements(d -> 'groups') with ordinality g(value, ordinality)) s where b is not null), 'ranks ascend';
    assert (select count(*) from jsonb_array_elements(d -> 'groups') g, jsonb_array_elements(g.value -> 'nutrients') e)
         = (select count(*) from public.nb_nutrients), 'all 141 nutrients, once each';
    assert (select count(distinct e.value ->> 'key') from jsonb_array_elements(d -> 'groups') g, jsonb_array_elements(g.value -> 'nutrients') e)
         = (select count(*) from public.nb_nutrients), 'no key twice';
    -- A percentage only where a reference exists; an amount or a clear "no data", never a silent zero.
    assert (select bool_and((e.value -> 'reference' <> 'null') or e.value -> 'percent' = 'null')
              from jsonb_array_elements(d -> 'groups') g, jsonb_array_elements(g.value -> 'nutrients') e), 'no percentage without a reference';
    assert (select bool_and((e.value -> 'amount' = 'null') = (e.value -> 'no_data' = 'true'))
              from jsonb_array_elements(d -> 'groups') g, jsonb_array_elements(g.value -> 'nutrients') e), 'no_data says what amount says';
    assert d::text !~* '(deficien|you are low|should take|recommended dose)', 'nothing diagnostic in the payload';
    assert d -> 'omega' ? 'omega3_g' and d -> 'omega' ? 'omega6_g' and d -> 'omega' ? 'ratio' and d -> 'omega' ? 'epa_dha_mg', 'the four omega numbers';
  end loop;

  -- The meal with everything: nothing says "no data" among the stored nutrients, and every group is full.
  assert (select count(*) from jsonb_array_elements(full_meal -> 'groups') g, jsonb_array_elements(g.value -> 'nutrients') e
           where e.value -> 'no_data' = 'true') = 0, 'everything measured';
  assert (select bool_and((g.value #>> '{coverage,percent}')::int = 100) from jsonb_array_elements(full_meal -> 'groups') g), 'every group covered';
  assert (full_meal ->> 'keys_with_data')::int = (select count(*) from public.nb_nutrients where kind = 'stored'), 'as many keys as were written';

  -- The thin meal: two numbers, the rest "no data", and the three sparse columns say why.
  assert (select count(*) from jsonb_array_elements(thin -> 'groups') g, jsonb_array_elements(g.value -> 'nutrients') e
           where e.value -> 'no_data' = 'false') = 2, 'two numbers only';
  assert t.line(thin, 'biotin_mcg') ->> 'presence' = 'not_in_food_data', 'biotin is not in the food data';
  assert t.line(thin, 'potassium_mg') ->> 'presence' = 'no_data', 'potassium simply has no value here';
  assert t.grp(thin, 'amino_acid') #>> '{coverage,with_data}' = '0'
     and t.grp(thin, 'amino_acid') #>> '{coverage,scored}' = '0'
     and t.grp(thin, 'amino_acid') #> '{coverage,reference_percent}' = 'null', 'amino acids: no data and no reference';
end $$;

-- ── Units and percentages, computed by hand ───────────────────────────────────────────────────
-- A woman with no age on file. EFSA 2017 unless said otherwise.
do $$
declare d jsonb := public.member_nutrients(t.id(3));
begin
  -- 1. Vitamin C: 60 mg of the female PRI 95 mg = 63 %.
  assert t.line(d, 'vitamin_c_mg') ->> 'amount' = '60' and t.line(d, 'vitamin_c_mg') ->> 'unit' = 'mg'
     and t.line(d, 'vitamin_c_mg') ->> 'percent' = '63' and t.line(d, 'vitamin_c_mg') #>> '{reference,kind}' = 'PRI', 'vitamin C';
  -- 2. Magnesium: 150 mg of the female AI 300 mg = 50 %, and it is an adequate intake, not a reference intake.
  assert t.line(d, 'magnesium_mg') ->> 'percent' = '50' and t.line(d, 'magnesium_mg') #>> '{reference,basis}' = 'adequate_intake', 'magnesium';
  -- 3. Calcium: no age on file reads as 25 and over, so 950 mg; 400 / 950 = 42 %.
  assert t.line(d, 'calcium_mg') ->> 'percent' = '42' and t.line(d, 'calcium_mg') #>> '{reference,life_stage}' = 'adult_25_plus', 'calcium';
  -- 4. Zinc: the middle phytate level, 9.3 mg; 4.65 / 9.3 = 50 %.
  assert t.line(d, 'zinc_mg') ->> 'percent' = '50' and t.line(d, 'zinc_mg') #>> '{reference,life_stage}' = 'adult_phytate_600', 'zinc';
  -- 5. EPA + DHA: 150 mg + 100 mg read from epa_mg/dha_mg, computed back to 250 mg, the EFSA AI = 100 %.
  assert t.line(d, 'epa_dha_mg') ->> 'amount' = '250' and t.line(d, 'epa_dha_mg') ->> 'percent' = '100'
     and t.line(d, 'epa_dha_mg') ->> 'from' = 'computed', 'EPA + DHA';
  -- The single acids keep the catalogue's gram unit: 150 mg is 0.15 g.
  assert t.line(d, 'epa_g') ->> 'amount' = '0.15' and t.line(d, 'epa_g') ->> 'unit' = 'g', 'EPA in grams';
  -- Added here: thiamin and sodium had no per-day reference in the EFSA tables.
  assert t.line(d, 'thiamin_mg') ->> 'percent' = '50' and t.line(d, 'thiamin_mg') #>> '{reference,set}' = 'us_dri', 'thiamin';
  assert t.line(d, 'sodium_mg') ->> 'percent' = '50' and t.line(d, 'sodium_mg') #>> '{reference,kind}' = 'SAI', 'sodium';
  -- No reference, so no percentage: an amino acid, a carotenoid, a stimulant.
  assert t.line(d, 'leucine_g') ->> 'amount' = '2.1' and t.line(d, 'leucine_g') -> 'percent' = 'null' and t.line(d, 'leucine_g') -> 'reference' = 'null', 'leucine';
  assert t.line(d, 'lycopene_mcg') ->> 'amount' = '4000' and t.line(d, 'lycopene_mcg') -> 'percent' = 'null', 'lycopene';
  assert t.line(d, 'caffeine_mg') ->> 'amount' = '95' and t.line(d, 'caffeine_mg') -> 'reference' = 'null', 'caffeine';

  -- The score: the app's own targets (female), over the nutrients that have a value.
  -- vitamin C 60/75 = 0.8 | magnesium 150/320 = 0.46875 | calcium 400/1000 = 0.4 | iron 8/18 = 0.4444
  -- | zinc 4.65/8 = 0.58125 | epa 150/500 = 0.3 | dha 100/500 = 0.2  → sum 3.194444, mean of 7 = 0.456349 → 46 %
  assert d #>> '{score,included}' = '7' and d #>> '{score,total}' = '21' and d #>> '{score,percent}' = '46'
     and d #>> '{score,sex}' = 'female', 'the score is the one the app computes: ' || coalesce(d #>> '{score,percent}', 'null');
end $$;

-- ── A day, another member's meal, a day with nothing ──────────────────────────────────────────
do $$
declare day jsonb := public.member_nutrients(null, '2026-12-21');
        empty jsonb := public.member_nutrients(null, '2026-12-01');
begin
  assert day ->> 'scope' = 'day' and day -> 'meal_id' = 'null' and (day ->> 'meals')::int = 2, 'two meals that day';
  -- Magnesium is in both: 150 + 50.
  assert t.line(day, 'magnesium_mg') ->> 'amount' = '200' and t.line(day, 'magnesium_mg') ->> 'presence' = 'measured'
     and t.line(day, 'magnesium_mg') ->> 'meals_with_value' = '2', 'magnesium over the day';
  -- Folate is in one of the two: a partial sum, and the app is told so.
  assert t.line(day, 'folate_mcg') ->> 'presence' = 'partial' and t.line(day, 'folate_mcg') ->> 'meals_with_value' = '1', 'folate on one meal';

  -- A day with no meal is a full shape with nothing in it, never an error and never zeros.
  assert (empty ->> 'meals')::int = 0 and empty -> 'score' = 'null' and empty -> 'measured' = 'null', 'a day with no meals';
  assert jsonb_array_length(empty -> 'groups') = 11, 'the groups are still there';
  assert (select bool_and(e.value -> 'no_data' = 'true' and e.value -> 'amount' = 'null')
            from jsonb_array_elements(empty -> 'groups') g, jsonb_array_elements(g.value -> 'nutrients') e), 'everything says no data';
  assert (select bool_and((g.value #>> '{coverage,percent}')::int = 0) from jsonb_array_elements(empty -> 'groups') g), 'nothing covered';

  -- Another member's meal: null, and nothing about it.
  assert public.member_nutrients(t.id(4)) is null, 'another member''s meal is refused';
  assert public.member_nutrients('99999999-9999-9999-9999-999999999999') is null, 'a meal that does not exist is the same answer';
end $$;

-- ── Arguments, names, the catalogue ───────────────────────────────────────────────────────────
do $$
declare got text;
begin
  begin perform public.member_nutrients(); raise exception 'no guard'; exception when sqlstate '22023' then null; end;
  begin perform public.member_nutrients(t.id(1), '2026-12-20'); raise exception 'no guard'; exception when sqlstate '22023' then null; end;

  -- The member's own language, and the argument wins over it.
  assert public.member_nutrients(t.id(2)) ->> 'locale' = 'en', 'the profile locale';
  assert t.line(public.member_nutrients(t.id(2), null, 'fr'), 'magnesium_mg') ->> 'name' = 'Magnésium', 'French name';
  assert t.line(public.member_nutrients(t.id(2), null, 'fr'), 'glutamic_acid_g') ->> 'name' = 'Acide glutamique', 'French amino acid';
  assert t.line(public.member_nutrients(t.id(2)), 'glutamic_acid_g') ->> 'name' = 'Glutamic acid', 'English amino acid';

  -- Everything a member may open has words behind it.
  assert (select bool_and((e.value -> 'has_text') = 'true')
            from jsonb_array_elements(public.member_nutrients(t.id(1)) -> 'groups') g,
                 jsonb_array_elements(g.value -> 'nutrients') e), 'every nutrient has a sentence or the clinician text';

  -- The catalogue: one row per nutrient, the clinician text only where it is marked patient_visible.
  assert jsonb_array_length(public.member_nutrient_catalogue() -> 'nutrients') = (select count(*) from public.nb_nutrients), 'the catalogue holds them all';
  assert jsonb_array_length(public.member_nutrient_catalogue() -> 'groups') = 11, 'the catalogue holds the groups';
  select n.value ->> 'about' into got from jsonb_array_elements(public.member_nutrient_catalogue('fr') -> 'nutrients') n
   where n.value ->> 'key' = 'theobromine_mg';
  assert got like 'Le principal stimulant du cacao%', 'the French sentence is served';
  assert (select n.value -> 'library' <> 'null' from jsonb_array_elements(public.member_nutrient_catalogue() -> 'nutrients') n
           where n.value ->> 'key' = 'vitamin_c_mg'), 'the clinician text comes with vitamin C';
  assert (select n.value -> 'library' = 'null' from jsonb_array_elements(public.member_nutrient_catalogue() -> 'nutrients') n
           where n.value ->> 'key' = 'betaine_mg'), 'betaine has no library row, only our sentence';
  -- Nothing clinician-only is ever served.
  assert public.member_nutrient_catalogue()::text !~* '(deficiency|excess_risk|clinic_detail|coaching)', 'no clinician-only field';
end $$;

-- ── The other member sees their own, and anon sees nothing ────────────────────────────────────
reset role;
set test.uid = '00000000-0000-0000-0000-0000000000b1';
set role authenticated;
do $$ begin
  assert public.member_nutrients(t.id(4)) is not null and t.line(public.member_nutrients(t.id(4)), 'magnesium_mg') ->> 'amount' = '999', 'their own meal';
  assert public.member_nutrients(t.id(1)) is null, 'not the first member''s meal';
end $$;

reset role;
set test.uid = '';
set role authenticated;
do $$ begin
  begin perform public.member_nutrients(null, '2026-12-21'); raise exception 'no guard'; exception when sqlstate '42501' then null; end;
  begin perform public.member_nutrient_catalogue(); raise exception 'no guard'; exception when sqlstate '42501' then null; end;
end $$;

reset role;
\pset tuples_only off
select 'all passed' as result;
