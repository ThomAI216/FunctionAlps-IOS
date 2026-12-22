-- "Food that fits your life" (owner, 2026-12-22). Contract: docs/FOOD_LIFE.md (tables, RPCs, rules) and the Swift types in
-- FunctionAlps/Sources/Models/{FoodLife,Pantry}.swift: their non-optional keys are always present here, with the right type.
--
-- ADDITIVE and IDEMPOTENT: seven new tables and new functions; no existing object is changed. APPLIED to CM OS on 2026-12-22
-- (dry run first, advisors after). Run it in ONE transaction (`set local`), after a dry run that ends in ROLLBACK, on the owner's go; then
-- get_advisors(security) and the types. Local test: supabase/tests/food_life_local.sql.
--
--  1 tables, rights          4 the ordinary week        7 recipes, prices, budget
--  2 who, which plan         5 the kitchen (pantry)     8 cooking ahead, what they avoid, AI allowance
--  3 checks on what comes in 6 the shopping list        9 price estimates, 10 rights on functions, 11 assertions
--
-- Members never write a table: they call the RPCs, which take the member from the session and check every field.
-- Functions whose name starts with `_` are ours only: nobody signed in may call them (section 10).
set local lock_timeout = '5s';

-- ══ 1. Tables ═══════════════════════════════════════════════════════════════════════════════════
create table if not exists public.member_food_life (
  patient_id  uuid primary key references public.patients(id) on delete cascade,
  data        jsonb not null check (jsonb_typeof(data) = 'object' and octet_length(data::text) <= 20000),
  updated_via text not null default 'app' check (char_length(updated_via) <= 40),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
comment on table public.member_food_life is
  'The member''s ordinary week for their food: sleep, work, training, meals, household, kitchen, cooking time, budget (`FoodLife`, docs/FOOD_LIFE.md). Written by member_food_life_save() only, which stores known keys only. `safety` = practitioner says the amounts must not move; why is never asked nor stored.';

create table if not exists public.member_day_changes (
  patient_id uuid not null references public.patients(id) on delete cascade,
  day        date not null,
  change     jsonb not null check (jsonb_typeof(change) = 'object' and octet_length(change::text) <= 6000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (patient_id, day)
);
comment on table public.member_day_changes is
  'One day that differs from the ordinary week (`DayChange`: slept badly, late meeting, guests …). Written by member_day_change() only.';

create table if not exists public.member_pantry_items (
  id           uuid primary key default gen_random_uuid(),
  patient_id   uuid not null references public.patients(id) on delete cascade,
  food_item_id uuid references public.nb_food_items(id) on delete set null,  -- as it is bought (food_item_meta.shopping_food_id)
  recipe_id    uuid references public.recipes(id) on delete set null,        -- a cooked dish only
  name         text not null check (char_length(btrim(name)) between 1 and 200),
  place        text not null check (place in ('fridge','freezer','cupboard')),
  grams        numeric check (grams >= 0),        -- left; null = an amount nobody measured (qty_text)
  grams_start  numeric check (grams_start >= 0),  -- what was there when it came in
  qty_text     text check (char_length(qty_text) <= 60),
  portions     numeric check (portions >= 0),     -- not null = a cooked dish kept for later
  use_by       date,
  source       text not null check (source in ('groceries','hand','voice','cooked')),
  added_at     timestamptz not null default now(),
  finished_at  timestamptz,                       -- null = still there
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  constraint member_pantry_items_dish_or_food check (portions is null or grams is null)
);
comment on table public.member_pantry_items is
  'What a member has at home: foods, and cooked dishes kept for later (portions). `use_by` is a cautious "use first" date by kind of food, not a safety statement.';
create unique index if not exists member_pantry_items_one_food_one_place
  on public.member_pantry_items (patient_id, food_item_id, place) where finished_at is null and portions is null;
create index if not exists member_pantry_items_patient on public.member_pantry_items (patient_id, added_at);
create index if not exists member_pantry_items_food on public.member_pantry_items (food_item_id) where food_item_id is not null;
create index if not exists member_pantry_items_recipe on public.member_pantry_items (recipe_id) where recipe_id is not null;

-- Meal logs, plans, foods and recipes are plain ids here: a deleted meal must leave its rows, they say what to give back.
create table if not exists public.member_pantry_events (
  id              bigint generated always as identity primary key,
  patient_id      uuid not null references public.patients(id) on delete cascade,
  item_id         uuid references public.member_pantry_items(id) on delete cascade,
  kind            text not null check (kind in ('grocery','hand','count','cooked','meal')),
  grams_delta     numeric,
  portions_delta  numeric,
  plan_id         uuid,
  period_start    date,
  food_item_id    uuid,
  meal_log_id     uuid,
  log_key         text,
  recipe_id       uuid,
  raw_portions    numeric,
  fresh_portions  numeric,
  cooked_event_id bigint,
  created_at      timestamptz not null default now(),
  constraint member_pantry_events_grocery_shape check (kind <> 'grocery' or (plan_id is not null and period_start is not null and food_item_id is not null)),
  constraint member_pantry_events_meal_shape check (kind <> 'meal' or meal_log_id is not null)
);
comment on table public.member_pantry_events is
  'Why an amount at home moved. grocery: a ticked line, once per plan week. hand: added. count: the member said how much is left. cooked: ingredients used, a dish added. meal: a meal log; the row without item_id says "this log was counted" (log_key = its state then), the others what it took, so it can be given back.';
comment on column public.member_pantry_events.raw_portions is 'On a meal''s own row: the portions whose raw ingredients this log took.';
comment on column public.member_pantry_events.fresh_portions is
  'Portions eaten straight from the pan. On a cooked row: those no meal log has claimed yet. On a meal''s own row: those it claimed from cooked_event_id. Without it, "I cooked this" and "I ate this" would take the ingredients twice.';
create unique index if not exists member_pantry_events_grocery_once
  on public.member_pantry_events (patient_id, plan_id, period_start, food_item_id) where kind = 'grocery';
create unique index if not exists member_pantry_events_meal_once
  on public.member_pantry_events (meal_log_id) where kind = 'meal' and item_id is null;
create unique index if not exists member_pantry_events_meal_item_once
  on public.member_pantry_events (meal_log_id, item_id) where kind = 'meal' and item_id is not null;
create index if not exists member_pantry_events_patient on public.member_pantry_events (patient_id, kind);
create index if not exists member_pantry_events_item on public.member_pantry_events (item_id, id) where item_id is not null;

create table if not exists public.member_paid_prices (
  id           uuid primary key default gen_random_uuid(),
  patient_id   uuid not null references public.patients(id) on delete cascade,
  food_item_id uuid references public.nb_food_items(id) on delete set null,
  label        text check (char_length(label) <= 120),
  chf          numeric not null check (chf > 0 and chf <= 5000),
  grams        numeric check (grams > 0 and grams <= 50000),
  paid_on      date not null,
  created_at   timestamptz not null default now()
);
comment on table public.member_paid_prices is
  'What a member says they paid. With a food and grams it is a price per kilo, which wins over food_price_estimates for that member.';
create index if not exists member_paid_prices_patient on public.member_paid_prices (patient_id, paid_on);
create index if not exists member_paid_prices_food on public.member_paid_prices (food_item_id) where food_item_id is not null;

create table if not exists public.food_price_estimates (
  food_item_id uuid primary key references public.nb_food_items(id) on delete cascade,
  chf_per_kg   numeric not null check (chf_per_kg > 0),
  source       text not null,
  as_of        date not null,
  checked      boolean not null default false,
  updated_at   timestamptz not null default now()
);
comment on table public.food_price_estimates is
  'Reference, no patient: about what a food costs in a Swiss supermarket, CHF per kg of the edible part. The seeded rows are our own rough estimates and stay checked = false until a person checked them against a shop. The app says "about" on every price.';

create table if not exists public.member_ai_usage (
  patient_id uuid not null references public.patients(id) on delete cascade,
  day        date not null,
  feature    text not null check (feature in ('coach','talk','menu','supplement')),
  uses       integer not null default 0 check (uses >= 0),
  primary key (patient_id, day, feature)
);
comment on table public.member_ai_usage is
  'How often a member used an AI helper on a day (Europe/Zurich): a count only, never a question, a photo or an answer. Written by member_ai_take() only.';
create index if not exists member_ai_usage_day on public.member_ai_usage (day);

-- Rights, the same for every table: the member reads their own rows, clinic staff those of their clinic, nobody but the
-- functions below writes, nothing for anon. (The event trigger demo_fence_new_table adds the demo policy by itself.)
do $$
declare t text;
begin
  foreach t in array array['member_food_life','member_day_changes','member_pantry_items','member_pantry_events','member_paid_prices','member_ai_usage'] loop
    execute format('drop policy if exists %s_member_self_select on public.%I', t, t);
    execute format('create policy %s_member_self_select on public.%I for select to authenticated using (patient_id = (select public.current_member_patient_id()))', t, t);
    execute format('drop policy if exists clinic_staff_select_%s on public.%I', t, t);
    execute format('create policy clinic_staff_select_%s on public.%I for select to authenticated using (public.can_access_patient(patient_id))', t, t);
  end loop;
  drop policy if exists food_price_estimates_read on public.food_price_estimates;
  create policy food_price_estimates_read on public.food_price_estimates for select to authenticated using (true);

  foreach t in array array['member_food_life','member_day_changes','member_pantry_items','member_pantry_events','member_paid_prices','member_ai_usage','food_price_estimates'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on table public.%I from public, anon, authenticated', t);
    execute format('grant select on table public.%I to authenticated', t);
    execute format('grant all on table public.%I to service_role', t);
    execute format('drop policy if exists service_role_bypass_%s on public.%I', t, t);
    execute format('create policy service_role_bypass_%s on public.%I for all to service_role using (true) with check (true)', t, t);
    execute format('drop policy if exists experts_excluded on public.%I', t);
    execute format('create policy experts_excluded on public.%I as restrictive for all to authenticated using (not (select public.is_expert_session())) with check (not (select public.is_expert_session()))', t);
  end loop;
  foreach t in array array['member_food_life','member_day_changes','member_pantry_items','food_price_estimates'] loop
    execute format('drop trigger if exists trg_%s_updated_at on public.%I', t, t);
    execute format('create trigger trg_%s_updated_at before update on public.%I for each row execute function public.set_updated_at()', t, t);
  end loop;
end $$;
revoke all on sequence public.member_pantry_events_id_seq from public, anon, authenticated;

-- Without a class, member_self_erase stops for everyone.
insert into public.member_data_classification (table_name, patient_column, data_class, rationale, classified_by, classified_at)
select t, 'patient_id', 'operational',
       'Operational: produced by the member in the app. Deleted at member erasure (D3/E1). ' || note, 'migration 20261222_food_life', now()
from (values
  ('member_food_life', 'Their ordinary week for their food.'),
  ('member_day_changes', 'Days that differ from it.'),
  ('member_pantry_items', 'What they have at home.'),
  ('member_pantry_events', 'Why an amount at home moved.'),
  ('member_paid_prices', 'What they paid for food.'),
  ('member_ai_usage', 'How often they used an AI helper, a count per day.')) v(t, note)
on conflict (table_name) do nothing;

-- ══ 2. Who is asking, which plan, which food ════════════════════════════════════════════════════
create or replace function public._food_member()
returns uuid language plpgsql stable set search_path = public, pg_temp as $$
declare v uuid := public.current_member_patient_id();
begin
  if v is null then raise exception 'not a member session' using errcode = '42501'; end if;
  return v;
end $$;

-- The plan week in force, else the first of the next plan: the same choice as member_grocery_list().
create or replace function public._food_plan(p_patient uuid)
returns table (plan_id uuid, week_from date, week_to date, show_calories boolean, allow_swaps boolean)
language sql stable set search_path = public, pg_temp as $$
  select o.id, o.wk, o.wk + o.days - 1, coalesce(o.show_calories, false), coalesce(o.allow_swaps, false) from (
    select p.id, p.days, p.show_calories, p.allow_swaps, p.start_date + ((greatest(t.today, p.start_date) - p.start_date) / p.days) * p.days as wk
      from public.meal_plans p cross join (select public.patient_local_today(p_patient) as today) t
     where p.patient_id = p_patient and p.delivered_at is not null and p.approval_status = 'approved'
       and p.status = 'active' and not p.hidden_from_client and p.start_date + p.days * p.weeks - 1 >= t.today
     order by p.start_date <= t.today desc, case when p.start_date <= t.today then p.delivered_at end desc, p.start_date
     limit 1) o;
$$;

-- Portions cooked at home for a shared meal; null = the member never said, then the plan's own number counts.
create or replace function public._food_portions(p_patient uuid)
returns numeric language sql stable set search_path = public, pg_temp as $$
  select (l.data #>> '{household,portions}')::numeric from public.member_food_life l where l.patient_id = p_patient;
$$;

-- The plan's dated meals, own swaps applied, with the portions this home cooks.
create or replace function public._food_meals(p_patient uuid, p_plan uuid, p_from date, p_to date)
returns table (plan_date date, slot_id uuid, meal_type text, recipe_id uuid, portions numeric, logged boolean)
language sql stable set search_path = public, pg_temp as $$
  select e.plan_date, e.slot_id, e.meal_type, e.recipe_id,
         e.cook_servings * coalesce(public._food_portions(p_patient) / p.people, 1),
         exists (select 1 from public.nb_meal_logs l where l.meal_plan_slot_id = e.slot_id and l.plan_date = e.plan_date and l.patient_id = p_patient)
    from public.meal_plans p cross join lateral public.meal_plan_effective(p.id, p_from, p_to) e
   where p.id = p_plan and p.patient_id = p_patient;
$$;

-- The food as it is bought: "onion, cooked" and "onion, raw" are one thing in a kitchen.
create or replace function public._food_shop(p_food uuid)
returns uuid language sql stable set search_path = public, pg_temp as $$
  select coalesce((select m.shopping_food_id from public.food_item_meta m where m.food_item_id = p_food), p_food);
$$;

-- A recipe's foods, one row per food as bought, grams for ONE portion.
create or replace function public._food_recipe_lines(p_recipe uuid)
returns table (food_id uuid, grams numeric, to_taste boolean, staple boolean)
language sql stable set search_path = public, pg_temp as $$
  select x.food_id, sum(x.grams), bool_and(x.grams is null), coalesce(bool_or(m.is_staple), false)
    from (select public._food_shop(i.food_item_id) as food_id,
                 case when not i.is_to_taste then i.grams / greatest(coalesce(r.servings, 1), 1) end as grams
            from public.recipe_ingredients i join public.recipes r on r.id = i.recipe_id
           where i.recipe_id = p_recipe and i.food_item_id is not null) x
    left join public.food_item_meta m on m.food_item_id = x.food_id
   group by x.food_id;
$$;

-- "Spinach, raw" → "Spinach", "Seeds, chia seeds, dried" → "Chia seeds": the catalogue's name without the words a kitchen
-- does not use. Words that tell two foods apart (canned, smoked, brown) stay.
create or replace function public._food_short(p_name text)
returns text language sql immutable set search_path = public, pg_temp as $$
  with parts as (
    select btrim(x) as part, ord, ord = 1 and lower(btrim(x)) in ('seeds','nuts','spices','fish','beverages') as family
      from regexp_split_to_table(regexp_replace(regexp_replace(p_name, '\s*\([^)]*\)', '', 'g'), ', red, ripe', '', 'i'), ',') with ordinality as s(x, ord)),
  kept as (
    select string_agg(part, ', ' order by ord) as t from parts
     where part <> '' and not (family and (select count(*) from parts) > 1)
       and not (ord > 1 and lower(part) ~ '^(raw|fresh|whole|uncooked|unprepared|dry|plain|unsweetened|with skin|with peel|without salt added|year round average|all commercial varieties|mature seeds|shelf stable|salad or cooking|flesh and skin|cru|crue|crus|crues|frais|fraîche|fraîches)$')
       and not (lower(part) = 'dried' and (select bool_or(family) from parts)))
  select coalesce(upper(left(t, 1)) || substr(t, 2), p_name) from kept;
$$;

-- "Tomatoes" and "tomato" are one word.
create or replace function public._food_word(p_name text)
returns text language sql immutable set search_path = public, pg_temp as $$
  select regexp_replace(regexp_replace(lower(btrim(p_name)), 'oes$', 'o'), 's$', '');
$$;

-- A food for the member's own word, only when it is plainly that food: same name, and one single food of the recipes has it.
-- Anything less certain stays a word (the pantry shows it, the recipes do not count it).
create or replace function public._food_by_name(p_name text)
returns uuid language sql stable set search_path = public, pg_temp as $$
  select case when count(*) = 1 then min(f.id::text)::uuid end
    from (select distinct public._food_shop(i.food_item_id) as id from public.recipe_ingredients i where i.food_item_id is not null) x
    join public.nb_food_items f on f.id = x.id
   where public._food_word(p_name) in (public._food_word(public._food_short(f.name)), public._food_word(public._food_short(f.name_fr)));
$$;

-- ══ 3. Checks on what comes in ══════════════════════════════════════════════════════════════════
-- Each returns the clean value, null for "not given", or says what is wrong (22023). An unknown key is never looked at,
-- so it is never stored.
create or replace function public._food_given(p_value jsonb, p_what text, p_required boolean)
returns boolean language plpgsql immutable set search_path = public, pg_temp as $$
begin
  if p_value is not null and jsonb_typeof(p_value) <> 'null' then return true; end if;
  if p_required then raise exception '% is missing', p_what using errcode = '22023'; end if;
  return false;
end $$;

create or replace function public._food_time(p_value jsonb, p_what text, p_required boolean default true)
returns text language plpgsql immutable set search_path = public, pg_temp as $$
begin
  if not public._food_given(p_value, p_what, p_required) then return null; end if;
  if jsonb_typeof(p_value) <> 'string' or (p_value #>> '{}') !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$' then
    raise exception '% must be a time like 07:30', p_what using errcode = '22023';
  end if;
  return p_value #>> '{}';
end $$;

create or replace function public._food_pick(p_value jsonb, p_what text, p_allowed text[], p_required boolean default true)
returns text language plpgsql immutable set search_path = public, pg_temp as $$
begin
  if not public._food_given(p_value, p_what, p_required) then return null; end if;
  if jsonb_typeof(p_value) <> 'string' or (p_value #>> '{}') <> all (p_allowed) then
    raise exception '% must be one of: %', p_what, array_to_string(p_allowed, ', ') using errcode = '22023';
  end if;
  return p_value #>> '{}';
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

create or replace function public._food_bool(p_value jsonb, p_what text, p_required boolean default true)
returns boolean language plpgsql immutable set search_path = public, pg_temp as $$
begin
  if not public._food_given(p_value, p_what, p_required) then return null; end if;
  if jsonb_typeof(p_value) <> 'boolean' then raise exception '% must be true or false', p_what using errcode = '22023'; end if;
  return (p_value #>> '{}')::boolean;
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

-- A food of the catalogue, by id.
create or replace function public._food_ref(p_value jsonb)
returns uuid language plpgsql stable set search_path = public, pg_temp as $$
declare v uuid;
begin
  if not public._food_given(p_value, 'food_item_id', false) then return null; end if;
  if (p_value #>> '{}') ~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' then
    select f.id into v from public.nb_food_items f where f.id = (p_value #>> '{}')::uuid;
  end if;
  if v is null then raise exception 'this food is not in the catalogue' using errcode = '22023'; end if;
  return v;
end $$;

create or replace function public._food_object(p_value jsonb, p_what text, p_required boolean default true)
returns jsonb language plpgsql immutable set search_path = public, pg_temp as $$
begin
  if not public._food_given(p_value, p_what, p_required) then return null; end if;
  if jsonb_typeof(p_value) <> 'object' then raise exception '% is not an object', p_what using errcode = '22023'; end if;
  return p_value;
end $$;

create or replace function public._food_list(p_value jsonb, p_what text, p_max int)
returns jsonb language plpgsql immutable set search_path = public, pg_temp as $$
begin
  if not public._food_given(p_value, p_what, false) then return '[]'::jsonb; end if;
  if jsonb_typeof(p_value) <> 'array' then raise exception '% is not a list', p_what using errcode = '22023'; end if;
  if jsonb_array_length(p_value) > p_max then raise exception '%: at most %', p_what, p_max using errcode = '22023'; end if;
  return p_value;
end $$;

-- `LifeDay`
create or replace function public._food_day(p_day jsonb)
returns jsonb language plpgsql immutable set search_path = public, pg_temp as $$
declare
  d jsonb := public._food_object(p_day, 'day');
  w jsonb := public._food_object(d -> 'work', 'work', false);
  x jsonb; v_meals jsonb := '[]'; v_training jsonb := '[]'; v_work jsonb;
begin
  for x in select value from jsonb_array_elements(public._food_list(d -> 'meals', 'meals of a day', 8)) loop
    x := public._food_object(x, 'meal');
    v_meals := v_meals || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
      'slot', public._food_pick(x -> 'slot', 'meal', array['breakfast','lunch','snack','dinner']),
      'at', public._food_time(x -> 'at', 'meal time'),
      'place', public._food_pick(x -> 'place', 'meal place', array['home','lunchbox','canteen','restaurant'], false))));
  end loop;
  for x in select value from jsonb_array_elements(public._food_list(d -> 'training', 'trainings of a day', 4)) loop
    x := public._food_object(x, 'training');
    v_training := v_training || jsonb_build_array(jsonb_build_object(
      'kind', public._food_pick(x -> 'kind', 'training', array['strength','endurance','intervals','match','yoga','walk']),
      'at', public._food_time(x -> 'at', 'training time'),
      'minutes', public._food_number(x -> 'minutes', 'training minutes', 5, 600),
      'effort', public._food_pick(x -> 'effort', 'effort', array['easy','medium','hard'])));
  end loop;
  if w is not null then
    v_work := jsonb_strip_nulls(jsonb_build_object('kind', public._food_pick(w -> 'kind', 'work', array['office','home','off']),
      'start', public._food_time(w -> 'start', 'work start', false), 'end', public._food_time(w -> 'end', 'work end', false)));
  end if;
  return jsonb_strip_nulls(jsonb_build_object(
    'weekday', public._food_number(d -> 'weekday', 'weekday', 1, 7),
    'wake', public._food_time(d -> 'wake', 'wake'), 'sleep', public._food_time(d -> 'sleep', 'sleep'),
    'meals', v_meals, 'work', v_work, 'training', v_training));
end $$;

-- `FoodLife`
create or replace function public._food_life_clean(p_life jsonb)
returns jsonb language plpgsql immutable set search_path = public, pg_temp as $$
declare
  l jsonb := public._food_object(p_life, 'life');
  h jsonb := public._food_object(l -> 'household', 'household', false);
  k jsonb := public._food_object(l -> 'kitchen', 'kitchen', false);
  c jsonb := public._food_object(l -> 'cooking', 'cooking', false);
  b jsonb := public._food_object(l -> 'budget', 'budget', false);
  v_days jsonb;
begin
  if octet_length(l::text) > 20000 then raise exception 'life is too large' using errcode = '22023'; end if;
  select coalesce(jsonb_agg(x.d order by (x.d ->> 'weekday')::int), '[]') into v_days
    from (select public._food_day(value) as d from jsonb_array_elements(public._food_list(l -> 'days', 'days', 7))) x;
  if (select count(distinct value ->> 'weekday') from jsonb_array_elements(v_days)) <> 7 then
    raise exception 'days must be the seven weekdays, 1 to 7, each once' using errcode = '22023';
  end if;
  return jsonb_strip_nulls(jsonb_build_object(
    'household', case when h is not null then jsonb_build_object(
        'adults', public._food_number(h -> 'adults', 'adults', 1, 12), 'children', public._food_number(h -> 'children', 'children', 0, 12),
        'portions', public._food_number(h -> 'portions', 'portions', 0.5, 20, false)) end,
    'days', v_days,
    'kitchen', case when k is not null then jsonb_build_object(
        'fridge', public._food_bool(k -> 'fridge', 'fridge'), 'microwave', public._food_bool(k -> 'microwave', 'microwave'),
        'canteen', public._food_bool(k -> 'canteen', 'canteen'), 'restaurants', public._food_bool(k -> 'restaurants', 'restaurants')) end,
    'cooking', case when c is not null then jsonb_build_object(
        'weekday_minutes', public._food_number(c -> 'weekday_minutes', 'cooking minutes on weekdays', 0, 600),
        'weekend_minutes', public._food_number(c -> 'weekend_minutes', 'cooking minutes at the weekend', 0, 600),
        'prep_weekday', public._food_number(c -> 'prep_weekday', 'cooking day', 1, 7, true, false),
        'prep_minutes', public._food_number(c -> 'prep_minutes', 'cooking-ahead minutes', 0, 600, true, false)) end,
    'training_food', public._food_pick(l -> 'training_food', 'training food', array['before','after','both'], false),
    'budget', case when b is not null then jsonb_build_object('weekly_chf', public._food_number(b -> 'weekly_chf', 'weekly budget', 10, 5000)) end,
    'last_coffee', public._food_time(l -> 'last_coffee', 'last coffee', false),
    'follow_rhythm', coalesce(public._food_bool(l -> 'follow_rhythm', 'follow rhythm', false), false),
    'safety', public._food_pick(l -> 'safety', 'safety', array['ok','practitioner'], false)));
end $$;

-- ══ 4. The ordinary week ════════════════════════════════════════════════════════════════════════
create or replace function public._food_later(p_time text, p_minutes int)
returns text language sql immutable set search_path = public, pg_temp as $$
  select to_char(p_time::time + make_interval(mins => p_minutes), 'HH24:MI');
$$;

-- Nothing saved yet: a usual week, with what they already answered elsewhere (`from` names those parts). An answer that is
-- blank, or in a form we do not know, is not an answer. Nothing about safety, household or budget: they were not asked.
create or replace function public._food_life_defaults(p_patient uuid)
returns jsonb language plpgsql stable set search_path = public, pg_temp as $$
declare
  c_time constant text := '^([01][0-9]|2[0-3]):[0-5][0-9]$';
  v_today date := public.patient_local_today(p_patient);
  a jsonb; v_from text[] := '{}'; v_days jsonb := '[]'; v_meals jsonb; v_rise text;
  v_wake text; v_sleep text; v_shift int; v_lunch text; v_snack boolean; v_breakfast boolean; v_work jsonb; v_free jsonb; v_coffee text;
  v_training jsonb := '{}';
begin
  -- the same question may stand in two questionnaires: the later answer wins
  select coalesce(jsonb_object_agg(x.key, x.value order by x.updated_at), '{}') into a
    from (select e.key, e.value, q.updated_at from public.track_questionnaire_response q cross join lateral jsonb_each(q.answers) e
           where q.patient_id = p_patient and jsonb_typeof(q.answers) = 'object' and e.value not in ('null', '""', '[]')) x;

  v_wake := case when a ->> 'wake_time_workdays' ~ c_time then a ->> 'wake_time_workdays' end;
  v_sleep := case when a ->> 'bedtime_workdays' ~ c_time then a ->> 'bedtime_workdays' end;
  v_shift := case a ->> 'weekend_shift' when 'up_to_1h' then 45 when '1_2h' then 90 when 'gt_2h' then 150 else 0 end;
  if v_wake is not null or v_sleep is not null then v_from := v_from || 'sleep'::text; end if;

  v_lunch := case when a ->> 'lunch_time' ~ c_time then a ->> 'lunch_time' end;
  v_breakfast := a ->> 'breakfast_frequency' is distinct from 'rarely';
  v_snack := coalesce(a ->> 'meals_per_day' = '4_plus', false)
             or coalesce((select p.snacks_per_day >= 1 from public.nb_patient_app_profiles p where p.patient_id = p_patient limit 1), false);
  -- Not from member_meal_schedule: a reminder time does not say when anyone eats.
  if v_lunch is not null or v_snack or not v_breakfast then v_from := v_from || 'meals'::text; end if;

  -- They told us "regular hours", not which: the days, no times.
  if a ->> 'work_schedule_type' = 'regular' then v_work := '{"kind":"office"}'; v_free := '{"kind":"off"}';
  elsif a ->> 'work_schedule_type' = 'not_working' then v_work := '{"kind":"off"}'; v_free := v_work;
  end if;
  if v_work is not null then v_from := v_from || 'work'::text; end if;

  -- The coming week of the workouts their coach scheduled.
  begin
    select coalesce(jsonb_object_agg(x.d, x.list), '{}') into v_training from (
      select t.d, jsonb_agg(t.one order by t.one ->> 'at') as list from (
        select extract(isodow from (e ->> 'scheduled_on')::date)::int as d,
               row_number() over (partition by e ->> 'scheduled_on' order by e ->> 'start_time') as n,
               jsonb_build_object(
                 'kind', case when e ->> 'title' ~* '(interval|hiit|sprint)' then 'intervals' when e ->> 'title' ~* '(yoga|mobilit|stretch|pilates)' then 'yoga'
                              when e ->> 'title' ~* '(walk|marche|hike)' then 'walk' when e ->> 'title' ~* '(\yrun|bike|cycl|swim|endurance|cardio|zone 2|course|vélo)' then 'endurance'
                              else 'strength' end,
                 'at', coalesce(e ->> 'start_time', '18:00'),
                 'minutes', least(600, greatest(5, coalesce((e ->> 'est_minutes')::int, 45))), 'effort', 'medium') as one
          from jsonb_array_elements(public.member_scheduled_workouts(v_today, v_today + 6)) e) t
       where t.n <= 4 group by t.d) x;
  exception when others then v_training := '{}';
  end;
  if v_training <> '{}' then v_from := v_from || 'training'::text; end if;

  if a ->> 'caffeine_per_day' is distinct from '0' then
    v_coffee := case a ->> 'last_caffeine_time' when 'before_noon' then '11:00' when '12_14' then '13:00' when '14_17' then '15:30' when 'after_17' then '17:30' end;
  end if;
  if v_coffee is not null then v_from := v_from || 'coffee'::text; end if;

  for d in 1..7 loop
    v_rise := public._food_later(coalesce(v_wake, '07:00'), case when d > 5 then v_shift else 0 end);
    select jsonb_agg(jsonb_build_object('slot', x.slot, 'at', x.at) order by x.at) into v_meals
      from (values ('breakfast', greatest('08:00', public._food_later(v_rise, 45)), v_breakfast), ('lunch', coalesce(v_lunch, '12:30'), true),
                   ('snack', '16:00', v_snack), ('dinner', '19:30', true)) x(slot, at, eats)
     where x.eats;
    v_days := v_days || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('weekday', d, 'wake', v_rise, 'sleep', coalesce(v_sleep, '23:00'),
      'meals', v_meals, 'work', case when d > 5 then v_free else v_work end, 'training', coalesce(v_training -> d::text, '[]'))));
  end loop;
  return jsonb_build_object('from', to_jsonb(v_from),
    'life', jsonb_strip_nulls(jsonb_build_object('days', v_days, 'last_coffee', v_coffee, 'follow_rhythm', false)));
end $$;

create or replace function public.member_food_life()
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v_patient uuid := public._food_member(); v_life jsonb; v_usual jsonb;
begin
  select l.data into v_life from public.member_food_life l where l.patient_id = v_patient;
  if found then return jsonb_build_object('life', v_life, 'saved', true, 'from_answers', '[]'::jsonb); end if;
  v_usual := public._food_life_defaults(v_patient);
  return jsonb_build_object('life', v_usual -> 'life', 'saved', false, 'from_answers', v_usual -> 'from');
end $$;

create or replace function public.member_food_life_save(p_life jsonb)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_patient uuid := public._food_member();
begin
  insert into public.member_food_life (patient_id, data) values (v_patient, public._food_life_clean(p_life))
  on conflict (patient_id) do update set data = excluded.data, updated_via = excluded.updated_via;
  return public.member_food_life();
end $$;

create or replace function public.member_day_change(p_day date, p_change jsonb default null)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_patient uuid := public._food_member(); v_today date := public.patient_local_today(v_patient); c jsonb; d jsonb;
begin
  if p_day is null or p_day < v_today - 1 or p_day > v_today + 60 then
    raise exception 'the day must be from yesterday to 60 days ahead' using errcode = '22023';
  end if;
  c := public._food_object(p_change, 'change', false);
  if c is null then
    delete from public.member_day_changes where patient_id = v_patient and day = p_day;
    return jsonb_build_object('ok', true);
  end if;
  if octet_length(c::text) > 6000 then raise exception 'change is too large' using errcode = '22023'; end if;
  -- the day on the dial takes the weekday of its date, whatever it carried
  d := public._food_object(c -> 'day', 'day', c ->> 'kind' = 'custom');
  if d is not null then d := public._food_day(d || jsonb_build_object('weekday', extract(isodow from p_day)::int)); end if;
  c := jsonb_strip_nulls(jsonb_build_object(
    'kind', public._food_pick(c -> 'kind', 'change', array['slept_badly','late_meeting','eating_out','no_time','travelling','guests','custom']),
    'at', public._food_time(c -> 'at', 'time', false), 'people', public._food_number(c -> 'people', 'people', 1, 50, true, false), 'day', d));
  insert into public.member_day_changes (patient_id, day, change) values (v_patient, p_day, c)
  on conflict (patient_id, day) do update set change = excluded.change;
  return jsonb_build_object('ok', true);
end $$;

-- ══ 5. The kitchen ══════════════════════════════════════════════════════════════════════════════
-- Every function that changes amounts first takes this lock, until its transaction ends: two calls at once (two phones, a
-- double tap) run one after the other, so nothing is counted twice.
create or replace function public._pantry_lock(p_patient uuid)
returns void language sql volatile set search_path = public, pg_temp as $$
  select pg_advisory_xact_lock(hashtextextended('member_pantry:' || p_patient, 0));
$$;

-- "Use first", not a safety statement: short on purpose, and nothing where we have no cautious rule (cupboard, freezer).
create or replace function public._pantry_use_by(p_food uuid, p_dish boolean, p_place text, p_from date)
returns date language sql stable set search_path = public, pg_temp as $$
  select case when p_place <> 'fridge' then null
              when p_dish then p_from + 3
              when p_food is not null then p_from + case public.food_aisle_code(p_food) when 'meat_fish' then 2 when 'bakery' then 3 when 'produce' then 5 when 'dairy_eggs' then 7 end end;
$$;

-- One row's amount moves and the reason is written down. Never below zero; at zero the row is finished.
create or replace function public._pantry_move(p_item uuid, p_grams numeric, p_portions numeric, p_event jsonb)
returns void language plpgsql set search_path = public, pg_temp as $$
begin
  update public.member_pantry_items i
     set grams = case when p_grams is null then i.grams else greatest(0, i.grams + p_grams) end,
         portions = case when p_portions is null then i.portions else greatest(0, i.portions + p_portions) end, qty_text = null,
         finished_at = case when coalesce(i.grams + p_grams, i.portions + p_portions) < 0.01 then now() end
   where i.id = p_item;
  insert into public.member_pantry_events (patient_id, item_id, kind, grams_delta, portions_delta, meal_log_id, recipe_id)
  select i.patient_id, i.id, p_event ->> 'kind', p_grams, p_portions, (p_event ->> 'meal_log_id')::uuid, (p_event ->> 'recipe_id')::uuid
    from public.member_pantry_items i where i.id = p_item;
end $$;

-- Takes grams of a food, what must be used first first. Rows nobody measured ("2 tins") stay as they are.
create or replace function public._pantry_take(p_patient uuid, p_food uuid, p_grams numeric, p_at timestamptz, p_event jsonb)
returns void language plpgsql set search_path = public, pg_temp as $$
declare i record; v_left numeric := p_grams; v_take numeric;
begin
  for i in select x.id, x.grams from public.member_pantry_items x
            where x.patient_id = p_patient and x.finished_at is null and x.portions is null and x.grams > 0
              and x.food_item_id is not null and public._food_shop(x.food_item_id) = p_food and x.added_at <= p_at
            order by x.use_by nulls last, x.added_at, x.id
  loop
    v_take := round(least(i.grams, v_left), 2);
    exit when v_take < 0.01;
    perform public._pantry_move(i.id, -v_take, null, p_event);
    v_left := v_left - v_take;
  end loop;
end $$;

create or replace function public._pantry_take_recipe(p_patient uuid, p_recipe uuid, p_portions numeric, p_at timestamptz, p_event jsonb)
returns void language plpgsql set search_path = public, pg_temp as $$
begin
  perform public._pantry_take(p_patient, l.food_id, l.grams * p_portions, p_at, p_event) from public._food_recipe_lines(p_recipe) l where l.grams > 0;
end $$;

-- What a meal log says, in short: when this changes, the meal is counted again.
create or replace function public._pantry_log_key(l public.nb_meal_logs)
returns text language sql stable set search_path = public, pg_temp as $$
  select md5(concat_ws('|', extract(epoch from l.logged_at), l.meal_plan_slot_id, l.recipe_id, l.resolution_meta ->> 'portions', l.resolved_foods::text));
$$;

-- Puts back what a meal log took. An amount the member counted themselves afterwards is right as it is: left alone.
create or replace function public._pantry_give_back(p_patient uuid, p_log uuid)
returns void language plpgsql set search_path = public, pg_temp as $$
declare e record; v_to uuid;
begin
  for e in select v.grams_delta, v.portions_delta, i.id as item_id, i.finished_at, i.food_item_id, i.place
             from public.member_pantry_events v join public.member_pantry_items i on i.id = v.item_id
            where v.patient_id = p_patient and v.kind = 'meal' and v.meal_log_id = p_log
              and not exists (select 1 from public.member_pantry_events c where c.item_id = v.item_id and c.kind = 'count' and c.id > v.id)
  loop
    v_to := null;
    if e.finished_at is not null and e.portions_delta is null then  -- a newer row of the same food may stand in its place
      select n.id into v_to from public.member_pantry_items n
       where n.patient_id = p_patient and n.finished_at is null and n.portions is null and n.food_item_id = e.food_item_id and n.place = e.place;
    end if;
    update public.member_pantry_items i set grams = i.grams - e.grams_delta, portions = i.portions - e.portions_delta, finished_at = null
     where i.id = coalesce(v_to, e.item_id);
  end loop;
  update public.member_pantry_events c set fresh_portions = c.fresh_portions + v.fresh_portions
    from public.member_pantry_events v
   where v.patient_id = p_patient and v.kind = 'meal' and v.meal_log_id = p_log and v.item_id is null and c.id = v.cooked_event_id;
  delete from public.member_pantry_events v where v.patient_id = p_patient and v.kind = 'meal' and v.meal_log_id = p_log;
end $$;

-- Meals eaten since the kitchen was filled in, at most 14 days back, each counted once. A read does this, not a trigger:
-- nb_meal_logs is written by several apps and must stay as fast and as safe as it is.
create or replace function public._pantry_sync(p_patient uuid)
returns void language plpgsql set search_path = public, pg_temp as $$
declare
  c_since constant timestamptz := now() - interval '14 days';
  v_first timestamptz; v_home numeric; v_event jsonb; v_planned boolean; v_all numeric; v_left numeric; v_take numeric; v_cooked bigint; v_fresh numeric; l record; i record;
begin
  perform public._pantry_lock(p_patient);
  -- deleted, or no longer the meal that was counted
  perform public._pantry_give_back(p_patient, e.meal_log_id)
     from public.member_pantry_events e left join public.nb_meal_logs m on m.id = e.meal_log_id and m.patient_id = p_patient
    where e.patient_id = p_patient and e.kind = 'meal' and e.item_id is null
      and (m.id is null or (m.logged_at >= c_since and public._pantry_log_key(m) is distinct from e.log_key));

  select min(x.added_at) into v_first from public.member_pantry_items x where x.patient_id = p_patient;
  if v_first is null then return; end if;
  v_home := public._food_portions(p_patient);

  for l in
    select m.id, m.logged_at, m.recipe_id, m.resolved_foods, public._pantry_log_key(m) as log_key,
           m.recipe_id is not null and (s.id is not null or m.source = 'plan') as planned,
           coalesce(s.servings, p.people * s.portions) * coalesce(v_home / p.people, 1) as cooked,
           case when m.resolution_meta ->> 'portions' ~ '^[0-9]{1,3}(\.[0-9]+)?$' then nullif((m.resolution_meta ->> 'portions')::numeric, 0) end as eaten
      from public.nb_meal_logs m
      left join public.meal_plan_slots s on s.id = m.meal_plan_slot_id
      left join public.meal_plans p on p.id = s.plan_id
     where m.patient_id = p_patient and m.logged_at >= greatest(c_since, v_first) and m.logged_at <= now() + interval '5 minutes'
       and (m.recipe_id is not null or jsonb_typeof(m.resolved_foods) = 'array')   -- a photo still being read: next time
       and not exists (select 1 from public.member_pantry_events e where e.meal_log_id = m.id and e.kind = 'meal' and e.item_id is null)
     order by m.logged_at, m.id
  loop
    v_event := jsonb_build_object('kind', 'meal', 'meal_log_id', l.id, 'recipe_id', l.recipe_id);
    v_planned := coalesce(l.planned, false);
    -- a planned meal is cooked for the home, any other is what the member ate
    v_all := case when v_planned then coalesce(l.cooked, v_home, l.eaten, 1) else coalesce(l.eaten, 1) end;
    v_left := v_all; v_cooked := null; v_fresh := null;
    if l.recipe_id is not null then
      -- eaten straight after "I cooked this": those ingredients are gone already
      select e.id, least(e.fresh_portions, v_left) into v_cooked, v_fresh from public.member_pantry_events e
       where e.patient_id = p_patient and e.kind = 'cooked' and e.recipe_id = l.recipe_id and e.fresh_portions > 0
         and e.created_at between l.logged_at - interval '18 hours' and l.logged_at + interval '18 hours'
       order by e.id desc limit 1;
      if v_cooked is not null then
        update public.member_pantry_events e set fresh_portions = e.fresh_portions - v_fresh where e.id = v_cooked;
        v_left := v_left - v_fresh;
      end if;
      -- then the portions kept from an earlier day
      for i in select x.id, x.portions from public.member_pantry_items x
                where x.patient_id = p_patient and x.finished_at is null and x.recipe_id = l.recipe_id and x.portions > 0 and x.added_at <= l.logged_at
                order by x.use_by nulls last, x.added_at, x.id
      loop
        v_take := least(i.portions, v_left);
        exit when v_take < 0.01;
        perform public._pantry_move(i.id, null, -v_take, v_event);
        v_left := v_left - v_take;
      end loop;
    end if;
    insert into public.member_pantry_events (patient_id, kind, meal_log_id, log_key, recipe_id, raw_portions, fresh_portions, cooked_event_id)
    values (p_patient, 'meal', l.id, l.log_key, l.recipe_id, case when l.recipe_id is not null then v_left end, v_fresh, v_cooked);
    continue when v_left < 0.01;
    if v_planned then
      perform public._pantry_take_recipe(p_patient, l.recipe_id, v_left, l.logged_at, v_event);
    elsif jsonb_typeof(l.resolved_foods) = 'array' then
      perform public._pantry_take(p_patient, f.food_id, f.grams * v_left / v_all, l.logged_at, v_event)
         from (select public._food_shop((x ->> 'food_item_id')::uuid) as food_id, sum((x ->> 'estimated_grams')::numeric) as grams
                 from jsonb_array_elements(l.resolved_foods) x
                where x ->> 'food_item_id' ~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' and x ->> 'estimated_grams' ~ '^[0-9]{1,5}(\.[0-9]+)?$'
                group by 1) f where f.grams > 0;
    end if;
  end loop;
end $$;

-- Adds a food: the same food in the same place is one row. Returns the row.
create or replace function public._pantry_add(p_patient uuid, p_food uuid, p_name text, p_grams numeric, p_qty_text text, p_place text, p_source text)
returns uuid language plpgsql set search_path = public, pg_temp as $$
declare
  v_food uuid := public._food_shop(p_food);
  v_place text := coalesce(p_place, case when p_food is null then 'cupboard' else
                    case public.food_aisle_code(p_food) when 'produce' then 'fridge' when 'meat_fish' then 'fridge' when 'dairy_eggs' then 'fridge' when 'frozen' then 'freezer' else 'cupboard' end end);
  v_use_by date := public._pantry_use_by(v_food, false, v_place, public.patient_local_today(p_patient));
  v_id uuid;
begin
  update public.member_pantry_items i
     set grams = coalesce(i.grams + p_grams, i.grams, p_grams), grams_start = coalesce(i.grams + p_grams, i.grams_start, p_grams),
         qty_text = nullif(left(concat_ws(' + ', i.qty_text, p_qty_text), 60), ''), use_by = least(i.use_by, v_use_by)
   where i.patient_id = p_patient and i.finished_at is null and i.portions is null and i.place = v_place
     and (i.food_item_id = v_food or (v_food is null and i.food_item_id is null and lower(i.name) = lower(p_name)))
  returning i.id into v_id;
  if v_id is not null then return v_id; end if;
  if (select count(*) from public.member_pantry_items i where i.patient_id = p_patient and i.finished_at is null) >= 400 then
    raise exception 'the kitchen holds at most 400 things' using errcode = '22023';
  end if;
  insert into public.member_pantry_items (patient_id, food_item_id, name, place, grams, grams_start, qty_text, use_by, source)
  values (p_patient, v_food, p_name, v_place, p_grams, p_grams, p_qty_text, v_use_by, p_source) returning id into v_id;
  return v_id;
end $$;

-- `_pantry_json`, the answer of all of these, stands in section 7: it shows recipe cards.
create or replace function public.member_pantry()
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_patient uuid := public._food_member();
begin
  perform public._pantry_sync(v_patient);
  return public._pantry_json(v_patient);
end $$;

create or replace function public.member_pantry_put(p_items jsonb)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_patient uuid := public._food_member(); x jsonb; v_name text; v_grams numeric; v_id uuid;
begin
  perform public._pantry_sync(v_patient);
  for x in select value from jsonb_array_elements(public._food_list(p_items, 'items', 60)) loop
    x := public._food_object(x, 'item');
    v_name := public._food_text(x -> 'name', 'name', 120);
    v_grams := public._food_number(x -> 'grams', 'grams', 0.1, 50000, false, false);
    v_id := public._pantry_add(v_patient, coalesce(public._food_ref(x -> 'food_item_id'), public._food_by_name(v_name)), v_name, v_grams,
              public._food_text(x -> 'qty_text', 'amount', 60, false), public._food_pick(x -> 'place', 'place', array['fridge','freezer','cupboard'], false),
              public._food_pick(x -> 'source', 'source', array['groceries','hand','voice']));
    insert into public.member_pantry_events (patient_id, item_id, kind, grams_delta) values (v_patient, v_id, 'hand', v_grams);
  end loop;
  return public._pantry_json(v_patient);
end $$;

create or replace function public.member_pantry_update(p_id uuid, p_grams numeric default null, p_portions numeric default null, p_place text default null, p_finished boolean default false)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_patient uuid := public._food_member(); i public.member_pantry_items%rowtype; v_gone boolean; v_other uuid;
begin
  perform public._pantry_sync(v_patient);
  select * into i from public.member_pantry_items x where x.id = p_id and x.patient_id = v_patient and x.finished_at is null;
  if not found then raise exception 'this is not in your kitchen any more' using errcode = 'P0002'; end if;
  -- 'NaN' sorts above every number, so the upper bound stops it too
  if p_grams < 0 or p_grams > 50000 or p_portions < 0 or p_portions > 60
     or (p_grams is not null and i.portions is not null) or (p_portions is not null and i.portions is null) then
    raise exception 'this amount does not fit' using errcode = '22023';
  end if;
  if p_place not in ('fridge','freezer','cupboard') then raise exception 'place must be one of: fridge, freezer, cupboard' using errcode = '22023'; end if;
  if p_place = 'cupboard' and i.portions is not null then raise exception 'a cooked dish goes in the fridge or the freezer' using errcode = '22023'; end if;

  v_gone := coalesce(p_finished, false) or coalesce(p_grams, p_portions, 1) = 0;
  if v_gone or p_grams is not null or p_portions is not null then
    insert into public.member_pantry_events (patient_id, item_id, kind, grams_delta, portions_delta)
    values (v_patient, i.id, 'count', case when v_gone then 0 else p_grams end - i.grams, case when v_gone then 0 else p_portions end - i.portions);
    update public.member_pantry_items x
       set grams = coalesce(p_grams, x.grams), grams_start = greatest(x.grams_start, p_grams), portions = coalesce(p_portions, x.portions),
           qty_text = case when p_grams is null then x.qty_text end, finished_at = case when v_gone then now() end
     where x.id = i.id returning * into i;
  end if;
  if not v_gone and p_place <> i.place then
    select x.id into v_other from public.member_pantry_items x
     where x.patient_id = v_patient and x.finished_at is null and x.portions is null and i.portions is null and x.place = p_place and x.food_item_id = i.food_item_id;
    if v_other is not null then   -- the same food is there already: one row
      insert into public.member_pantry_events (patient_id, item_id, kind, grams_delta) values (v_patient, i.id, 'count', -i.grams), (v_patient, v_other, 'hand', i.grams);
      update public.member_pantry_items x set finished_at = now() where x.id = i.id;
      perform public._pantry_add(v_patient, i.food_item_id, i.name, i.grams, i.qty_text, p_place, i.source);
    else
      update public.member_pantry_items x
         set place = p_place, use_by = public._pantry_use_by(x.food_item_id, x.portions is not null, p_place, public.patient_local_today(v_patient))
       where x.id = i.id;
    end if;
  end if;
  return public._pantry_json(v_patient);
end $$;

-- "I cooked this": the ingredients of all portions go, the kept ones come in as a dish.
create or replace function public.member_pantry_cooked(p_recipe uuid, p_portions numeric, p_kept numeric default 0, p_place text default 'fridge')
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_patient uuid := public._food_member(); v_title text; v_kept numeric := coalesce(p_kept, 0); v_fresh numeric; v_done numeric := 0; v_log uuid; v_id uuid;
begin
  if p_portions is null or p_portions not between 0.25 and 60 or v_kept not between 0 and p_portions then
    raise exception 'portions must be from 0.25 to 60, and no more kept than cooked' using errcode = '22023';
  end if;
  if p_place is null or p_place not in ('fridge','freezer') then raise exception 'a cooked dish goes in the fridge or the freezer' using errcode = '22023'; end if;
  select r.title into v_title from public.recipes r
   where r.id = p_recipe and (public.recipe_swappable_for(r.id, v_patient)
         or exists (select 1 from public.meal_plans p join public.meal_plan_slots s on s.plan_id = p.id
                     where p.patient_id = v_patient and p.delivered_at is not null and not p.hidden_from_client and s.recipe_id = r.id));
  if v_title is null then raise exception 'recipe not found' using errcode = 'P0002'; end if;
  perform public._pantry_sync(v_patient);

  -- They logged the meal before they said they cooked it: its ingredients are gone already, and now belong to the cooking.
  v_fresh := p_portions - v_kept;
  select e.meal_log_id, least(e.raw_portions, v_fresh) into v_log, v_done
    from public.member_pantry_events e join public.nb_meal_logs l on l.id = e.meal_log_id
   where e.patient_id = v_patient and e.kind = 'meal' and e.item_id is null and e.recipe_id = p_recipe and e.raw_portions > 0
     and l.logged_at >= now() - interval '18 hours' and v_fresh > 0
   order by l.logged_at desc limit 1;
  if v_log is not null then
    update public.member_pantry_events e set raw_portions = 0 where e.meal_log_id = v_log and e.kind = 'meal' and e.item_id is null;
    update public.member_pantry_events e set kind = 'cooked', meal_log_id = null where e.meal_log_id = v_log and e.kind = 'meal' and e.grams_delta is not null;
  end if;
  v_done := coalesce(v_done, 0);
  perform public._pantry_take_recipe(v_patient, p_recipe, p_portions - v_done, now(), jsonb_build_object('kind', 'cooked', 'recipe_id', p_recipe));
  if v_kept > 0 then
    insert into public.member_pantry_items (patient_id, recipe_id, name, place, portions, use_by, source)
    values (v_patient, p_recipe, left(v_title, 200), p_place, v_kept, public._pantry_use_by(null, true, p_place, public.patient_local_today(v_patient)), 'cooked') returning id into v_id;
  end if;
  insert into public.member_pantry_events (patient_id, item_id, kind, portions_delta, recipe_id, fresh_portions)
  values (v_patient, v_id, 'cooked', nullif(v_kept, 0), p_recipe, v_fresh - v_done);
  return public._pantry_json(v_patient);
end $$;

-- ══ 6. The shopping list for this home ══════════════════════════════════════════════════════════
-- Grams for a plan week. `full`: every meal. `todo`: the meals still to come and not logged, less the dishes already cooked.
create or replace function public._home_needs(p_patient uuid, p_plan uuid, p_from date, p_to date)
returns table (food_id uuid, full_grams numeric, todo_grams numeric)
language sql stable set search_path = public, pg_temp as $$
  with m as (
    select x.recipe_id, sum(x.portions) as every,
           coalesce(sum(x.portions) filter (where not x.logged and x.plan_date >= public.patient_local_today(p_patient)), 0) as todo
      from public._food_meals(p_patient, p_plan, p_from, p_to) x group by x.recipe_id),
  dish as (select i.recipe_id, sum(i.portions) as portions from public.member_pantry_items i
            where i.patient_id = p_patient and i.finished_at is null and i.portions > 0 group by i.recipe_id)
  select l.food_id, sum(l.grams * m.every), sum(l.grams * greatest(0, m.todo - coalesce(dish.portions, 0)))
    from m left join dish on dish.recipe_id = m.recipe_id cross join lateral public._food_recipe_lines(m.recipe_id) l
   group by l.food_id;
$$;

create or replace function public._home_grams(p_patient uuid)
returns table (food_id uuid, grams numeric, unmeasured boolean, use_by date)
language sql stable set search_path = public, pg_temp as $$
  select public._food_shop(i.food_item_id), coalesce(sum(i.grams), 0), bool_or(i.grams is null), min(i.use_by)
    from public.member_pantry_items i
   where i.patient_id = p_patient and i.finished_at is null and i.portions is null and i.food_item_id is not null group by 1;
$$;

-- What one buys for these grams, as the list shows it, and its weight: the rules of meal_plan_grocery_lines(), steps 5 and 6.
create or replace function public._food_buy(p_food uuid, p_grams numeric)
returns table (line jsonb, grams numeric)
language sql stable set search_path = public, pg_temp as $$
  with u as (
    select (select c.grams from public.food_unit_conversions c where c.food_item_id = p_food and c.unit_code = 'piece') as piece,
           coalesce((select c.grams from public.food_unit_conversions c join public.food_item_meta m on m.food_item_id = c.food_item_id and m.sold_by_volume
                      where c.food_item_id = p_food and c.unit_code = 'ml'), 1) as g_per_ml,
           exists (select 1 from public.food_unit_conversions c join public.food_item_meta m on m.food_item_id = c.food_item_id and m.sold_by_volume
                      where c.food_item_id = p_food and c.unit_code = 'ml') as by_volume,
           b.unit_code, b.buy_label_en, b.grams as pack, greatest(1, ceil(p_grams / b.grams - 0.02))::int as packs
      from (select 1) one left join lateral (select c.* from public.food_unit_conversions c where c.food_item_id = p_food and c.is_buy_unit limit 1) b on true),
  a as (select u.*, case when u.pack is not null then u.packs * u.pack / u.g_per_ml else public.grocery_round_up(p_grams / u.g_per_ml) end as qty from u)
  select jsonb_strip_nulls(jsonb_build_object('qty', trim_scale(round(a.qty, 2)), 'unit', case when a.by_volume then 'ml' else 'g' end,
           'buy', case when a.pack is not null then jsonb_build_object('count', a.packs, 'unit', a.unit_code, 'label', a.buy_label_en) end,
           'approx_pieces', case when a.piece is not null then greatest(1, ceil(p_grams / a.piece - 0.02))::int end)),
         a.qty * a.g_per_ml
    from a where p_grams > 0;
$$;

-- member_grocery_list() for this home: the same JSON, ids and ticks; the amounts are for the household and less what is at
-- home. `have` = what is there covers the meals still to come. A line already put away keeps the week's amount: what is at
-- home came from it.
create or replace function public.member_home_groceries()
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_patient uuid := public._food_member(); v_list jsonb; v_plan uuid; v_from date; v_aisles jsonb;
begin
  perform public._pantry_sync(v_patient);
  v_list := public.member_grocery_list();
  v_plan := (v_list ->> 'plan_id')::uuid; v_from := (v_list ->> 'period_start')::date;
  if v_plan is null then return v_list; end if;
  with item as (
    select a.ord as aisle_ord, a.aisle, i.ord, i.item, (i.item ->> 'food_item_id')::uuid as food_id
      from jsonb_array_elements(v_list -> 'aisles') with ordinality a(aisle, ord)
      cross join lateral jsonb_array_elements(a.aisle -> 'items') with ordinality i(item, ord)),
  state as (
    select item.*, n.full_grams, greatest(0, n.todo_grams - coalesce(h.grams, 0)) as to_buy, h.food_id is not null as there,
           exists (select 1 from public.member_pantry_events e where e.kind = 'grocery' and e.patient_id = v_patient and e.plan_id = v_plan
                      and e.period_start = v_from and e.food_item_id = item.food_id) as put_away
      from item
      left join public._home_needs(v_patient, v_plan, v_from, (v_list ->> 'period_end')::date) n on n.food_id = item.food_id
      left join public._home_grams(v_patient) h on h.food_id = item.food_id),
  line as (
    select s.aisle_ord, s.aisle, s.ord,
           case when s.full_grams is null then s.item else (s.item - array['qty','unit','buy','approx_pieces']) || b.line end
             || jsonb_build_object('have', coalesce((s.item ->> 'have')::boolean, false) or c.covered) as item
      from state s
      cross join lateral (select not s.put_away and case when s.full_grams is null then s.there else s.to_buy < 1 end as covered) c
      left join lateral public._food_buy(s.food_id, case when c.covered or s.put_away then s.full_grams else s.to_buy end) b on true)
  select coalesce(jsonb_agg(x.aisle order by x.aisle_ord), '[]') into v_aisles
    from (select l.aisle_ord, l.aisle || jsonb_build_object('items', jsonb_agg(l.item order by l.ord)) as aisle from line l group by l.aisle_ord, l.aisle) x;
  return v_list || jsonb_build_object('aisles', v_aisles);
end $$;

-- "Put it away": each ticked line of the plan week comes in once, with the amount the list asked for.
create or replace function public.member_pantry_stock(p_plan uuid, p_period_start date)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_patient uuid := public._food_member(); v_days int; v_id uuid; l record;
begin
  select p.days into v_days from public.meal_plans p where p.id = p_plan and p.patient_id = v_patient and p.delivered_at is not null and not p.hidden_from_client;
  if not found then raise exception 'plan not found' using errcode = 'P0002'; end if;
  if p_period_start is null then raise exception 'the week is missing' using errcode = '22023'; end if;
  perform public._pantry_sync(v_patient);
  for l in
    select s.food_item_id, public._food_short(f.name) as name, round(b.grams, 1) as grams, n.full_grams is null and h.food_id is null as unmeasured
      from public.member_grocery_state s
      join public.nb_food_items f on f.id = s.food_item_id
      left join public._home_needs(v_patient, p_plan, p_period_start, p_period_start + v_days - 1) n on n.food_id = s.food_item_id
      left join public._home_grams(v_patient) h on h.food_id = s.food_item_id
      left join lateral public._food_buy(s.food_item_id, n.todo_grams - coalesce(h.grams, 0)) b on true
     where s.patient_id = v_patient and s.plan_id = p_plan and s.period_start = p_period_start and s.food_item_id is not null and s.checked_at is not null
       and not exists (select 1 from public.member_pantry_events e where e.kind = 'grocery' and e.patient_id = v_patient and e.plan_id = p_plan
                          and e.period_start = p_period_start and e.food_item_id = s.food_item_id)
     order by f.name
  loop
    -- Nothing more was needed: the tick is noted, no amount is made up. Salt and the like come in without one.
    v_id := null;
    if l.grams > 0 or l.unmeasured then
      v_id := public._pantry_add(v_patient, l.food_item_id, left(l.name, 200), l.grams, null, null, 'groceries');
    end if;
    insert into public.member_pantry_events (patient_id, item_id, kind, grams_delta, plan_id, period_start, food_item_id)
    values (v_patient, v_id, 'grocery', l.grams, p_plan, p_period_start, l.food_item_id);
  end loop;
  return public._pantry_json(v_patient);
end $$;

-- ══ 7. Recipes, prices, budget ══════════════════════════════════════════════════════════════════
-- What the member may cook: visible to them, active, nothing they must avoid. A version of a recipe (dairy-free …) only
-- when the recipe itself is not for them, or the list would show one dish three times.
create or replace function public._food_recipes(p_patient uuid)
returns setof uuid language sql stable set search_path = public, pg_temp as $$
  with ok as materialized (
    select r.id, r.parent_recipe_id from public.recipes r
     where r.is_active and r.source_kind not in ('book','auto') and (r.patient_id is null or r.patient_id = p_patient)
       and public.recipe_swappable_for(r.id, p_patient) and public.recipe_fits_patient(r.id, p_patient))
  select ok.id from ok where ok.parent_recipe_id is null or not exists (select 1 from ok p where p.id = ok.parent_recipe_id);
$$;

-- CHF per kg: what the member last paid for it, else the estimate.
create or replace function public._food_prices(p_patient uuid)
returns table (food_id uuid, chf_per_kg numeric)
language sql stable set search_path = public, pg_temp as $$
  with paid as (
    select distinct on (1) public._food_shop(m.food_item_id) as food_id, m.chf / m.grams * 1000 as chf
      from public.member_paid_prices m where m.patient_id = p_patient and m.food_item_id is not null and m.grams is not null
     order by 1, m.paid_on desc, m.created_at desc),
  est as (select public._food_shop(e.food_item_id) as food_id, avg(e.chf_per_kg) as chf from public.food_price_estimates e group by 1)
  select coalesce(paid.food_id, est.food_id), coalesce(paid.chf, est.chf) from paid full join est on est.food_id = paid.food_id;
$$;

-- About what one portion costs. Known only when at least 60 % of its weight has a price; the rest is then taken at the same
-- average, or a dish would look cheaper the less we know about it.
create or replace function public._food_costs(p_patient uuid, p_recipes uuid[])
returns table (recipe_id uuid, chf numeric, grams numeric, priced_grams numeric)
language sql stable set search_path = public, pg_temp as $$
  with price as materialized (select * from public._food_prices(p_patient)),
  s as (
    select r.id, sum(l.grams) as grams, coalesce(sum(l.grams) filter (where p.food_id is not null), 0) as priced, sum(l.grams * p.chf_per_kg / 1000) as chf
      from (select distinct unnest(p_recipes) as id) r cross join lateral public._food_recipe_lines(r.id) l left join price p on p.food_id = l.food_id
     where l.grams > 0 group by r.id)
  select s.id, case when s.priced >= 0.6 * s.grams then s.chf * s.grams / s.priced end, s.grams, s.priced from s;
$$;

-- `RecipeSuggestion`, with what a list sorts by. A food is at home when there is about enough of it for the household (or an
-- amount nobody measured). Calories stay hidden where the member's plan hides them, as in member_meal_plan().
create or replace function public._food_cards(p_patient uuid, p_recipes uuid[], p_nutrient text default null)
returns table (recipe_id uuid, card jsonb, at_home int, needed int, soon int, amount numeric)
language sql stable set search_path = public, pg_temp as $$
  with r as materialized (
    select x.*, public.recipe_nutrition_current(x.id) as n from public.recipes x where x.id = any (p_recipes)),
  me as (select coalesce(public._food_portions(p_patient), 1) as portions, public.patient_local_today(p_patient) as today,
                coalesce((select p.show_calories from public._food_plan(p_patient) p), true) as show_kcal),
  home as materialized (select * from public._home_grams(p_patient)),
  l as (
    select r.id, f.name, x.grams, h.use_by, h.food_id is not null and (h.unmeasured or x.grams is null or h.grams >= 0.75 * x.grams * me.portions) as there
      from r cross join me cross join lateral public._food_recipe_lines(r.id) x
      join public.nb_food_items f on f.id = x.food_id left join home h on h.food_id = x.food_id
     where not x.staple and not x.to_taste),
  c as (
    select l.id, count(*)::int as needed, count(*) filter (where l.there)::int as at_home, count(*) filter (where l.there and l.use_by <= me.today + 2)::int as soon,
           jsonb_agg(public._food_short(l.name) order by l.grams desc nulls last, l.name) filter (where not l.there) as missing
      from l cross join me group by l.id),
  v as (
    select r.id, case when p_nutrient in ('protein_g','fiber_g') then (r.n ->> p_nutrient)::numeric else (r.n #>> array['micros', p_nutrient])::numeric end as amount from r)
  select r.id,
         jsonb_strip_nulls(jsonb_build_object(
           'id', r.id, 'title', r.title, 'image_path', coalesce(r.generated_image_path, r.image_paths[1]),
           'prep_minutes', r.prep_minutes, 'cook_minutes', r.cook_minutes, 'servings', r.servings, 'tags', to_jsonb(coalesce(r.tags, '{}')),
           'kcal', case when me.show_kcal then round((r.n ->> 'kcal')::numeric) end,
           'protein_g', round((r.n ->> 'protein_g')::numeric, 1), 'carbs_g', round((r.n ->> 'carbs_g')::numeric, 1),
           'fat_g', round((r.n ->> 'fat_g')::numeric, 1), 'fiber_g', round((r.n ->> 'fiber_g')::numeric, 1),
           'nutrient_amount', round(v.amount, 2), 'at_home', coalesce(c.at_home, 0), 'needed', coalesce(c.needed, 0), 'missing', coalesce(c.missing, '[]'),
           'chf_per_portion', round(k.chf, 2),
           'favourite', exists (select 1 from public.recipe_favourites f where f.patient_id = p_patient and f.recipe_id = r.id))),
         coalesce(c.at_home, 0), coalesce(c.needed, 0), coalesce(c.soon, 0), v.amount
    from r cross join me join v on v.id = r.id left join c on c.id = r.id left join public._food_costs(p_patient, p_recipes) k on k.recipe_id = r.id;
$$;

-- `Pantry`. A food typed by the member keeps their word; one from the list has the catalogue's names.
create or replace function public._pantry_json(p_patient uuid)
returns jsonb language sql stable set search_path = public, pg_temp as $$
  select jsonb_build_object(
    'items', coalesce((
      select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
               'id', i.id, 'food_item_id', i.food_item_id, 'name', i.name,
               'name_fr', case when i.source = 'groceries' then public._food_short(nullif(btrim(f.name_fr), '')) end,
               'aisle_code', case when i.food_item_id is not null then public.food_aisle_code(i.food_item_id) end,
               'place', i.place, 'grams', round(i.grams, 1), 'grams_start', round(i.grams_start, 1), 'qty_text', i.qty_text,
               'portions', round(i.portions, 2), 'recipe_id', i.recipe_id, 'image_path', coalesce(r.generated_image_path, r.image_paths[1]),
               'use_by', i.use_by, 'days_left', i.use_by - public.patient_local_today(p_patient), 'source', i.source)) order by i.use_by nulls last, i.name, i.id)
        from public.member_pantry_items i
        left join public.nb_food_items f on f.id = i.food_item_id
        left join public.recipes r on r.id = i.recipe_id
       where i.patient_id = p_patient and i.finished_at is null), '[]'::jsonb),
    -- at least half of what counts is there; the fewest things missing first, then what uses up the oldest
    'cook_now', coalesce((
      select jsonb_agg(c.card order by c.needed - c.at_home, c.soon desc, c.card ->> 'title') from (
        select x.* from public._food_cards(p_patient, array(select public._food_recipes(p_patient))) x
         where x.at_home > 0 and x.at_home * 2 >= x.needed
         order by x.needed - x.at_home, x.soon desc, x.card ->> 'title' limit 6) c), '[]'::jsonb));
$$;

create or replace function public.member_recipes(p_query text default null, p_meal text default null, p_tags text[] default null, p_max_minutes int default null,
                                                 p_nutrient text default null, p_pantry_first boolean default false, p_limit int default 30)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_patient uuid := public._food_member(); v_words text[]; v_out jsonb; v_home boolean := coalesce(p_pantry_first, false);
begin
  if p_meal not in ('breakfast','lunch','dinner','snack') then raise exception 'meal must be one of: breakfast, lunch, dinner, snack' using errcode = '22023'; end if;
  if p_nutrient !~ '^[a-z0-9_]{1,40}$' then raise exception 'nutrient is not a key we know' using errcode = '22023'; end if;
  if char_length(p_query) > 120 or cardinality(p_tags) > 12 then raise exception 'the search is too long' using errcode = '22023'; end if;
  perform public._pantry_sync(v_patient);
  -- every word, in the title or a tag, as written: % and _ are plain characters here
  v_words := array(select '%' || replace(replace(replace(w, '\', '\\'), '%', '\%'), '_', '\_') || '%'
                     from regexp_split_to_table(btrim(coalesce(p_query, '')), '\s+') w where w <> '');
  select coalesce(jsonb_agg(x.card order by x.ord), '[]') into v_out from (
    select c.card, row_number() over (order by
             case when v_home then c.at_home::numeric / greatest(c.needed, 1) end desc nulls last, case when v_home then c.soon end desc nulls last,
             case when p_nutrient is not null then c.amount end desc nulls last, (c.card ->> 'favourite')::boolean desc, c.card ->> 'title', c.recipe_id) as ord
      from public._food_cards(v_patient, array(
             select r.id from public.recipes r join public._food_recipes(v_patient) ok(id) on ok.id = r.id
              where (p_meal is null or r.tags @> array[p_meal]) and r.tags @> coalesce(p_tags, '{}')
                and (p_max_minutes is null or (coalesce(r.prep_minutes, r.cook_minutes) is not null and coalesce(r.prep_minutes, 0) + coalesce(r.cook_minutes, 0) <= p_max_minutes))
                and not exists (select 1 from unnest(v_words) w where not (r.title ilike w or array_to_string(r.tags, ' ') ilike w))), p_nutrient) c
     where p_nutrient is null or c.amount is not null) x
   where x.ord <= least(60, greatest(1, coalesce(p_limit, 30)));
  return v_out;
end $$;

create or replace function public.member_recipe_favourite(p_recipe uuid, p_on boolean)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_patient uuid := public._food_member();
begin
  if not coalesce(p_on, false) then
    delete from public.recipe_favourites f where f.patient_id = v_patient and f.recipe_id = p_recipe;
    return jsonb_build_object('ok', true);
  end if;
  if not exists (select 1 from public.recipes r where r.id = p_recipe and public.recipe_swappable_for(r.id, v_patient)) then
    raise exception 'recipe not found' using errcode = 'P0002';
  end if;
  perform public._pantry_lock(v_patient);   -- a double tap keeps one heart, whether or not the table has a unique key
  insert into public.recipe_favourites (patient_id, recipe_id)
  select v_patient, p_recipe where not exists (select 1 from public.recipe_favourites f where f.patient_id = v_patient and f.recipe_id = p_recipe)
  on conflict do nothing;
  return jsonb_build_object('ok', true);
end $$;

-- `FoodBudgetWeek`. Swaps are offers: this reads the plan, never changes it. Only dinners still to come, only recipes the plan's
-- own swap list allows (member_swap_candidates), and none that is a smaller meal (about the same energy and protein).
create or replace function public.member_food_budget()
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  v_patient uuid := public._food_member(); v_today date := public.patient_local_today(v_patient);
  v_plan uuid; v_from date; v_to date; v_allow boolean; v_goal int; v_estimate numeric; v_share numeric; v_spent numeric;
  v_meals jsonb := '[]'; v_swaps jsonb := '[]'; v_used uuid[]; v_changed text[] := '{}'; s record;
begin
  select p.plan_id, p.week_from, p.week_to, p.allow_swaps into v_plan, v_from, v_to, v_allow from public._food_plan(v_patient) p;
  v_from := coalesce(v_from, date_trunc('week', v_today)::date); v_to := coalesce(v_to, v_from + 6);
  select (l.data #>> '{budget,weekly_chf}')::int into v_goal from public.member_food_life l where l.patient_id = v_patient;
  select coalesce(sum(m.chf), 0) into v_spent from public.member_paid_prices m where m.patient_id = v_patient and m.paid_on between v_from and v_to;

  if v_plan is not null then
    with m as materialized (select * from public._food_meals(v_patient, v_plan, v_from, v_to)),
    k as materialized (select * from public._food_costs(v_patient, array(select m.recipe_id from m)))
    select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('date', m.plan_date, 'slot_id', m.slot_id, 'meal_type', m.meal_type, 'title', r.title,
                                 'chf', round(k.chf * m.portions, 2))) order by m.plan_date, array_position(array['breakfast','lunch','snack','dinner'], m.meal_type), r.title), '[]'),
           sum(k.chf * m.portions), sum(k.priced_grams * m.portions) / nullif(sum(k.grams * m.portions), 0), array_agg(distinct m.recipe_id)
      into v_meals, v_estimate, v_share, v_used
      from m join public.recipes r on r.id = m.recipe_id left join k on k.recipe_id = m.recipe_id;
  end if;
  if v_allow then
    for s in
      with d as materialized (select m.* from public._food_meals(v_patient, v_plan, greatest(v_today, v_from), v_to) m where m.meal_type = 'dinner' and not m.logged),
      o as materialized (
        select d.*, c.recipe_id as to_id, c.title, c.image_path from d cross join lateral public.member_swap_candidates(d.slot_id, d.plan_date, false, 200) c where not c.is_current),
      k as materialized (select x.*, public.recipe_nutrition_current(x.recipe_id) as n
                           from public._food_costs(v_patient, array(select d.recipe_id from d union select o.to_id from o)) x where x.chf is not null)
      select o.plan_date, o.slot_id, r.title as from_title, o.to_id, o.title, o.image_path, round((a.chf - b.chf) * o.portions, 2) as saves
        from o join k a on a.recipe_id = o.recipe_id join k b on b.recipe_id = o.to_id join public.recipes r on r.id = o.recipe_id
       where (a.chf - b.chf) * o.portions >= 2
         and (b.n ->> 'kcal')::numeric >= 0.85 * (a.n ->> 'kcal')::numeric and (b.n ->> 'protein_g')::numeric >= 0.85 * (a.n ->> 'protein_g')::numeric
       order by saves desc, o.plan_date, o.title
    loop
      continue when s.to_id = any (v_used) or concat(s.plan_date, s.slot_id) = any (v_changed);   -- one offer a dinner, no dish twice a week
      v_used := v_used || s.to_id; v_changed := v_changed || concat(s.plan_date, s.slot_id);
      v_swaps := v_swaps || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('date', s.plan_date, 'slot_id', s.slot_id, 'from_title', s.from_title,
                   'recipe_id', s.to_id, 'title', s.title, 'image_path', s.image_path, 'saves_chf', s.saves)));
      exit when jsonb_array_length(v_swaps) >= 5;
    end loop;
  end if;
  return jsonb_strip_nulls(jsonb_build_object('from', v_from, 'to', v_to, 'weekly_chf', v_goal, 'estimate_chf', round(v_estimate, 2), 'spent_chf', round(v_spent, 2),
    'priced_share', round(coalesce(v_share, 0), 2), 'meals', v_meals, 'swaps', v_swaps,
    'at_floor', coalesce(v_estimate > v_goal, false) and jsonb_array_length(v_swaps) = 0));
end $$;

create or replace function public.member_paid_add(p_paid jsonb)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_patient uuid := public._food_member(); v_today date := public.patient_local_today(v_patient); p jsonb := public._food_object(p_paid, 'paid');
  v_label text := public._food_text(p -> 'label', 'label', 120, false); v_day text := public._food_text(p -> 'paid_on', 'day', 10, false); v_on date := v_today;
begin
  if v_day is not null then
    begin v_on := case when v_day ~ '^\d{4}-\d\d-\d\d$' then v_day::date end; exception when others then v_on := null; end;
    if v_on is null or v_on not between v_today - 366 and v_today + 1 then
      raise exception 'the day must be a date like 2026-12-22, in the last year' using errcode = '22023';
    end if;
  end if;
  insert into public.member_paid_prices (patient_id, food_item_id, label, chf, grams, paid_on)
  values (v_patient, coalesce(public._food_ref(p -> 'food_item_id'), public._food_by_name(v_label)), v_label, public._food_number(p -> 'chf', 'price', 0.05, 5000, false),
          public._food_number(p -> 'grams', 'grams', 1, 50000, false, false), v_on);
  return public.member_food_budget();
end $$;

-- ══ 8. Cooking ahead, what they avoid, the AI allowance ═════════════════════════════════════════
-- `PrepPlan`: the plan's dishes of the seven days from the next cooking day that keep, as many as fit the time they have
-- (hands-on minutes one after the other, the longest pot on its own time). A dish that does not freeze feeds three days.
create or replace function public.member_prep_plan()
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  v_patient uuid := public._food_member(); v_today date := public.patient_local_today(v_patient); v_wanted int; v_minutes int; v_day date; v_plan uuid;
  v_dishes jsonb := '[]'; v_hands int := 0; v_pot int := 0; v_from date; d record;
begin
  select (l.data #>> '{cooking,prep_weekday}')::int, (l.data #>> '{cooking,prep_minutes}')::int into v_wanted, v_minutes from public.member_food_life l where l.patient_id = v_patient;
  v_day := v_today + coalesce((v_wanted - extract(isodow from v_today)::int + 7) % 7, 0);
  select p.plan_id into v_plan from public._food_plan(v_patient) p;
  -- a plan that ends before the cooking day still has days to cook for: then from today
  foreach v_from in array array[v_day, v_today] loop
    for d in
      with m as (
        select x.recipe_id, x.plan_date, x.portions, r.tags @> '{freezes-well}' as freezes
          from public._food_meals(v_patient, v_plan, v_from, v_from + 6) x join public.recipes r on r.id = x.recipe_id
         where not x.logged and r.tags && array['batch-friendly','freezes-well','lunchbox'] and (r.tags @> '{freezes-well}' or x.plan_date <= v_from + 3)
           and public.recipe_fits_patient(r.id, v_patient)),
      g as (select m.recipe_id, m.freezes, sum(m.portions) as portions, jsonb_agg(distinct m.plan_date) as dates, min(m.plan_date) as first_day from m group by 1, 2)
      select g.*, r.title, coalesce(r.generated_image_path, r.image_paths[1]) as image_path, r.prep_minutes, r.cook_minutes, r.steps,
             g.portions - coalesce((select sum(i.portions) from public.member_pantry_items i where i.patient_id = v_patient and i.finished_at is null and i.recipe_id = g.recipe_id), 0) as to_cook
        from g join public.recipes r on r.id = g.recipe_id order by jsonb_array_length(g.dates) desc, g.first_day, r.title
    loop
      continue when d.to_cook < 0.25;   -- cooked already
      continue when v_hands + coalesce(d.prep_minutes, 0) + greatest(v_pot, coalesce(d.cook_minutes, 0)) > coalesce(v_minutes, 120);
      v_hands := v_hands + coalesce(d.prep_minutes, 0); v_pot := greatest(v_pot, coalesce(d.cook_minutes, 0));
      v_dishes := v_dishes || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('recipe_id', d.recipe_id, 'title', d.title, 'image_path', d.image_path, 'portions', round(d.to_cook, 2),
        'prep_minutes', d.prep_minutes, 'cook_minutes', d.cook_minutes, 'freezes', d.freezes, 'dates', d.dates,
        -- a step is a text, or {phase, text}
        'steps', coalesce((select jsonb_agg(t.step order by t.ord) from (
                    select btrim(case jsonb_typeof(s.x) when 'string' then s.x #>> '{}' when 'object' then s.x ->> 'text' end) as step, s.ord
                      from jsonb_array_elements(case when jsonb_typeof(d.steps) = 'array' then d.steps else '[]' end) with ordinality s(x, ord)) t where t.step <> ''), '[]'))));
    end loop;
    if jsonb_array_length(v_dishes) > 0 then v_day := v_from; exit; end if;
  end loop;
  return jsonb_strip_nulls(jsonb_build_object('day', v_day, 'minutes', v_minutes, 'dishes', v_dishes));
end $$;

-- What the member must not eat, for the menu reader: codes and food names only. Members have no read policy on
-- patient_food_exclusions on purpose; this never says why (reason, note), who wrote it or when.
create or replace function public.member_menu_avoid()
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v_patient uuid := public._food_member();
begin
  return (
    with own as (select e.kind, e.attribute_code, e.food_item_id, e.diet_code from public.patient_food_exclusions e where e.patient_id = v_patient and e.active),
    line as (
      select o.kind, null::text as rule, o.attribute_code, o.food_item_id, o.diet_code from own o
      union all
      select 'diet_rule', d.rule, d.attribute_code, d.food_item_id, d.diet_code from own o join public.diet_rules d on d.diet_code = o.diet_code where o.kind = 'diet')
    select coalesce(jsonb_agg(
             jsonb_build_object('kind', l.kind, 'attribute_code', l.attribute_code, 'food_item_id', l.food_item_id, 'diet_code', l.diet_code, 'food_names', n.names)
             || case when l.kind = 'diet_rule' then jsonb_build_object('rule', l.rule) else '{}' end
             order by l.diet_code nulls first, l.kind, l.rule, l.attribute_code, l.food_item_id), '[]')
      from line l cross join lateral (
        select coalesce(jsonb_agg(distinct x.name) filter (where btrim(x.name) <> ''), '[]') as names
          from public.nb_food_items f cross join lateral (values (f.name), (f.name_fr)) x(name) where f.id = l.food_item_id) n);
end $$;

-- One use of an AI helper, taken before the model is asked. The limits stand here and nowhere else: a member can call this
-- themselves and only ever spends their own. The day's total over everyone keeps new accounts from running up the bill.
-- Replaces the proposed member_coach_take() / nb_coach_usage, which were never applied.
create or replace function public.member_ai_take(p_feature text)
returns boolean language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_patient uuid; v_day date := (now() at time zone 'Europe/Zurich')::date;
  v_limit int := case p_feature when 'coach' then 30 when 'talk' then 20 when 'menu' then 10 when 'supplement' then 15 end;
begin
  if v_limit is null then raise exception 'feature must be one of: coach, talk, menu, supplement' using errcode = '22023'; end if;
  if public.is_demo_user() then return false; end if;
  v_patient := public._food_member();
  -- both counts are read and raised under one lock, or many calls at once would all see 999
  perform pg_advisory_xact_lock(hashtextextended('member_ai_usage', 0));
  if (select coalesce(sum(u.uses), 0) from public.member_ai_usage u where u.day = v_day) >= 1000 then return false; end if;
  insert into public.member_ai_usage as u (patient_id, day, feature, uses) values (v_patient, v_day, p_feature, 1)
  on conflict (patient_id, day, feature) do update set uses = u.uses + 1 where u.uses < v_limit;
  return found;
end $$;

-- ══ 9. Price estimates ══════════════════════════════════════════════════════════════════════════
-- OUR OWN ROUGH ESTIMATES of Swiss supermarket prices, CHF per kg of what is eaten. Nobody checked them against a shop:
-- checked = false, and the app says "about". Matched by name against the catalogue; a name that is not there is skipped, and
-- a row a person corrected is never overwritten.
insert into public.food_price_estimates (food_item_id, chf_per_kg, source, as_of, checked)
select distinct on (x.food_id) x.food_id, x.chf, 'rough estimate, not checked', date '2026-12-22', false
  from (select public._food_shop(f.id) as food_id, v.chf, f.id = public._food_shop(f.id) as itself
          from (values
    ('broccoli, raw%', 7), ('cauliflower, raw%', 6), ('spinach, raw%', 12), ('kale, raw%', 8), ('arugula, raw%', 18), ('cabbage, red, raw%', 3.5),
    ('lettuce, cos or romaine, raw%', 6), ('cucumber, with peel, raw%', 4), ('tomatoes, red, ripe, raw%', 5), ('peppers, sweet, red, raw%', 8),
    ('squash, summer, zucchini%raw%', 5), ('squash, winter, butternut, raw%', 4.5), ('carrots, raw%', 2.8), ('beets, raw%', 4), ('celery, raw%', 5),
    ('fennel, bulb, raw%', 6), ('leeks%raw%', 5), ('onions, raw%', 2.5), ('onions, spring or scallions%raw%', 10), ('garlic, raw%', 16),
    ('ginger root, raw%', 12), ('mushrooms, white, raw%', 11), ('beans, snap, green, raw%', 9), ('peas, green, frozen, unprepared%', 6),
    ('potatoes, flesh and skin, raw%', 2.5), ('sweet potato, raw%', 5), ('sauerkraut, canned%', 5),
    ('apples, raw, with skin%', 4.5), ('pears, raw%', 5), ('bananas, raw%', 4), ('oranges, raw, all commercial varieties%', 4), ('kiwifruit, green, raw%', 8),
    ('blueberries, raw%', 22), ('raspberries, raw%', 28), ('strawberries, raw%', 13), ('avocados, raw, all commercial varieties%', 13), ('lemon juice, raw%', 8),
    ('dates, medjool%', 14), ('parsley, fresh%', 30), ('basil, fresh%', 35), ('dill weed, fresh%', 35), ('spearmint, fresh%', 35), ('thyme, fresh%', 40),
    ('coriander (cilantro) leaves, raw%', 35),
    ('chicken, broiler or fryers, breast, skinless, boneless, meat only, raw%', 32), ('chicken, broilers or fryers, dark meat, thigh, meat only, raw%', 20),
    ('turkey, ground, raw%', 24), ('beef, top sirloin, steak%raw%', 60), ('fish, salmon, atlantic, farmed, raw%', 38), ('fish, salmon, chinook, smoked%', 60),
    ('fish, cod, atlantic, raw%', 38), ('fish, trout, rainbow, farmed, raw%', 32), ('fish, mackerel, atlantic, raw%', 25),
    ('fish, sardine, atlantic, canned in oil%', 18), ('fish, tuna, light, canned in water%', 18),
    ('egg, whole, raw, fresh%', 11), ('yogurt, plain, whole milk%', 3), ('milk, whole, 3.25\% milkfat%', 1.7), ('butter, without salt%', 16),
    ('cheese, feta%', 18), ('cheese, cottage, creamed%', 9), ('tofu, raw, firm%', 12),
    ('quinoa, uncooked%', 11), ('buckwheat groats, roasted, dry%', 8), ('rice, brown, long-grain, raw%', 5), ('rice, white, long-grain, regular, raw%', 3.5),
    ('pasta, dry, unenriched%', 3), ('pasta, gluten-free, corn, dry%', 8), ('bread, whole-wheat, commercially prepared%', 7), ('chickpea flour (besan)%', 8),
    ('lentils, raw%', 6), ('lentils, pink or red, raw%', 6), ('chickpeas (garbanzo beans%canned, drained solids%', 6), ('beans, white, mature seeds, canned%', 6),
    ('beans, black, mature seeds, canned%', 6), ('edamame, frozen, prepared%', 12), ('hummus, commercial%', 14), ('tomatoes, red, ripe, canned%', 3),
    ('tomato products, canned, paste%', 8),
    ('nuts, almonds', 17), ('nuts, walnuts, english%', 22), ('nuts, hazelnuts or filberts', 20), ('nuts, almond butter, plain%', 28), ('nuts, coconut milk, canned%', 6),
    ('nuts, coconut meat, dried (desiccated), not sweetened%', 10), ('seeds, chia seeds, dried%', 14), ('seeds, flaxseed%', 8),
    ('seeds, pumpkin and squash seed kernels, dried%', 18), ('seeds, sunflower seed kernels, dried%', 8), ('seeds, sesame seeds, whole, dried%', 12),
    ('seeds, sesame butter, tahini%', 18), ('oil, olive, salad or cooking%', 14), ('olives, ripe, canned%', 16), ('capers, canned%', 28),
    ('soy sauce made from soy (tamari)%', 18), ('beverages, almond milk, unsweetened%', 2.8), ('honey', 16), ('cocoa, dry powder, unsweetened%', 20),
    ('salt, table%', 1), ('spices, pepper, black%', 50), ('spices, cinnamon, ground%', 45), ('spices, paprika%', 40), ('spices, cumin seed%', 45), ('spices, turmeric, ground%', 45)
               ) v(name_like, chf)
          join public.nb_food_items f on lower(f.name) like v.name_like) x
 order by x.food_id, x.itself desc, x.chf
on conflict (food_item_id) do nothing;

-- ══ 10. Who may call what ═══════════════════════════════════════════════════════════════════════
-- A new function is open to everyone by default here, so each is closed first; then the RPCs are opened to signed-in members.
do $$
declare
  c_rpcs constant text[] := array['member_food_life','member_food_life_save','member_day_change','member_pantry','member_pantry_put','member_pantry_update','member_pantry_stock',
    'member_pantry_cooked','member_home_groceries','member_recipes','member_recipe_favourite','member_food_budget','member_paid_add','member_prep_plan','member_menu_avoid','member_ai_take'];
  c_own constant text[] := array[
    '_food_member','_food_plan','_food_portions','_food_meals','_food_shop','_food_recipe_lines','_food_short','_food_word','_food_by_name',
    '_food_given','_food_time','_food_pick','_food_number','_food_bool','_food_text','_food_ref','_food_object','_food_list','_food_day',
    '_food_life_clean','_food_later','_food_life_defaults','_pantry_lock','_pantry_use_by','_pantry_move','_pantry_take','_pantry_take_recipe',
    '_pantry_log_key','_pantry_give_back','_pantry_sync','_pantry_add','_home_needs','_home_grams','_food_buy','_food_recipes','_food_prices',
    '_food_costs','_food_cards','_pantry_json'];
  f record;
begin
  for f in select p.oid::regprocedure as sig, p.proname, p.prosecdef, p.proconfig from pg_proc p
            where p.pronamespace = 'public'::regnamespace and p.proname = any (c_rpcs || c_own) loop
    execute format('revoke all on function %s from public, anon, authenticated', f.sig);
    if f.proname = any (c_rpcs) then
      assert f.prosecdef and f.proconfig is not null, f.proname || ': not a definer function with its own search_path';
      execute format('grant execute on function %s to authenticated', f.sig);
    end if;
  end loop;

  -- ══ 11. Assertions: the whole transaction fails if one does not hold ═══════════════════════════
  assert (select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (c_rpcs)
           and has_function_privilege('authenticated', p.oid, 'execute') and not has_function_privilege('anon', p.oid, 'execute')) = cardinality(c_rpcs), 'an RPC is missing, doubled, or has the wrong rights';
  assert (select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (c_own)
           and not has_function_privilege('authenticated', p.oid, 'execute') and not has_function_privilege('anon', p.oid, 'execute')) = cardinality(c_own), 'an internal function is missing, doubled, or callable';
end $$;
do $$
declare
  c_tables constant text[] := array['member_food_life','member_day_changes','member_pantry_items','member_pantry_events','member_paid_prices','member_ai_usage'];
  t text;
begin
  foreach t in array c_tables || 'food_price_estimates'::text loop
    assert (select c.relrowsecurity from pg_class c where c.oid = ('public.' || t)::regclass), t || ': row level security is off';
    assert not has_table_privilege('anon', 'public.' || t, 'select, insert, update, delete'), t || ': anon has rights';
    assert not has_table_privilege('authenticated', 'public.' || t, 'insert, update, delete, truncate'), t || ': a member can write';
    assert not exists (select 1 from pg_policy p where p.polrelid = ('public.' || t)::regclass and (0 = any (p.polroles) or 'anon'::regrole::oid = any (p.polroles))), t || ': a policy for anon or public';
  end loop;
  assert (select count(*) from public.member_data_classification m where m.table_name = any (c_tables) and m.data_class = 'operational') = 6, 'a table has no data class: account erasure would stop';
end $$;
