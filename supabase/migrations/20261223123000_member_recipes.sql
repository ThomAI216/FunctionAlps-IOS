-- A member's own recipe, and a recipe's ingredients on this week's groceries. Contract: docs/FOOD_LIFE.md.
-- Additive: two tables, four RPCs. Four functions of 20261222_food_life.sql and 5_groceries.sql are replaced from their
-- live text (2026-12-23): without an added recipe each of them answers exactly what it answered before.
-- Safe to run twice. Dry run (begin … rollback) before it is applied.
set local lock_timeout = '5s';

-- ══ 1. Tables ═══════════════════════════════════════════════════════════════════════════════════
create table if not exists public.member_grocery_extras (
  patient_id uuid not null references public.patients(id) on delete cascade,
  recipe_id  uuid not null references public.recipes(id) on delete cascade,
  portions   numeric not null check (portions between 0.25 and 60),
  added_on   date not null,
  week_end   date not null,
  added_at   timestamptz not null default now(),
  primary key (patient_id, recipe_id),
  check (week_end >= added_on)
);
comment on table public.member_grocery_extras is
  'Recipes a member added to this week''s groceries, beside their plan or without one. The list includes one until week_end, or until they cook it. added_at also reopens the lines it needs: a tick from before does not count for it.';
create index if not exists member_grocery_extras_recipe on public.member_grocery_extras (recipe_id);

-- member_grocery_state belongs to a plan. This holds the ticks of a list without one, and of an added recipe's lines
-- that no food of the catalogue stands for (ref_id: the food, or the ingredient line).
create table if not exists public.member_grocery_ticks (
  patient_id uuid not null references public.patients(id) on delete cascade,
  ref_id     uuid not null,
  checked_at timestamptz not null default now(),
  primary key (patient_id, ref_id)
);
comment on table public.member_grocery_ticks is
  'Ticked grocery lines that belong to no meal plan: a food, or an ingredient line of a recipe the member added. Older than the recipe it is for = it no longer counts.';

do $$
declare t text;
begin
  foreach t in array array['member_grocery_extras','member_grocery_ticks'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on table public.%I from public, anon, authenticated', t);
    execute format('grant select on table public.%I to authenticated', t);
    execute format('grant all on table public.%I to service_role', t);
    execute format('drop policy if exists %s_member_self_select on public.%I', t, t);
    execute format('create policy %s_member_self_select on public.%I for select to authenticated using (patient_id = (select public.current_member_patient_id()))', t, t);
    execute format('drop policy if exists clinic_staff_select_%s on public.%I', t, t);
    execute format('create policy clinic_staff_select_%s on public.%I for select to authenticated using (public.can_access_patient(patient_id))', t, t);
    execute format('drop policy if exists service_role_bypass_%s on public.%I', t, t);
    execute format('create policy service_role_bypass_%s on public.%I for all to service_role using (true) with check (true)', t, t);
    execute format('drop policy if exists experts_excluded on public.%I', t);
    execute format('create policy experts_excluded on public.%I as restrictive for all to authenticated using (not (select public.is_expert_session())) with check (not (select public.is_expert_session()))', t);
  end loop;
end $$;

-- Without a class, member_self_erase stops for everyone.
insert into public.member_data_classification (table_name, patient_column, data_class, rationale, classified_by, classified_at)
select t, 'patient_id', 'operational',
       'Operational: produced by the member in the app. Deleted at member erasure (D3/E1). ' || note, 'migration 20261223123000_member_recipes', now()
from (values
  ('member_grocery_extras', 'Recipes they added to their groceries.'),
  ('member_grocery_ticks', 'What they ticked on a list without a plan.')) v(t, note)
on conflict (table_name) do nothing;

-- ══ 2. The foods we know by name ════════════════════════════════════════════════════════════════
-- {"Butter, without salt": "<food id>", …}: what kitchen-photo lets the model choose from. The foods of the recipes and those
-- we have a price or an aisle for, not the 11,000 of the catalogue. Two with the same short name keep their long one.
create or replace function public.member_food_names()
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  perform public._food_member();
  return (
    with known as (
      select distinct public._food_shop(k.id) as id
        from (select e.food_item_id as id from public.food_price_estimates e union select m.food_item_id from public.food_item_meta m
              union select i.food_item_id from public.recipe_ingredients i join public.recipes r on r.id = i.recipe_id
                     where i.food_item_id is not null and r.source_kind in ('library','ai')) k),
    named as (select f.id, f.name, public._food_short(f.name) as short from known join public.nb_food_items f on f.id = known.id),
    one as (select n.id, case when count(*) over (partition by n.short) = 1 then n.short else n.name end as label from named n)
    select coalesce(jsonb_object_agg(one.label, one.id), '{}') from one);
end $$;

-- ══ 3. A member's own recipe ════════════════════════════════════════════════════════════════════
-- Written with its lines in one step, as source_kind 'member': private to them, never approved, never shown to another
-- client (recipes_member_private and the policies of 2_recipes.sql). An ingredient without an amount is "to taste".
create or replace function public.member_recipe_put(p_recipe jsonb)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_patient uuid := public._food_member(); v_id uuid; x jsonb; v_name text; v_grams numeric; v_food uuid; v_order int := 0;
  v_title text; v_portions numeric; v_minutes int; v_steps jsonb; v_lines jsonb;
begin
  p_recipe := public._food_object(p_recipe, 'recipe');
  v_title := public._food_text(p_recipe -> 'title', 'title', 120);
  v_portions := public._food_number(p_recipe -> 'portions', 'portions', 1, 24);
  v_minutes := public._food_number(p_recipe -> 'minutes', 'minutes', 1, 1440, true, false);
  v_lines := public._food_list(p_recipe -> 'ingredients', 'ingredients', 60);
  if jsonb_array_length(v_lines) = 0 then raise exception 'a recipe needs an ingredient' using errcode = '22023'; end if;
  select coalesce(jsonb_agg(public._food_text(s.v, 'step', 1000) order by s.n), '[]') into v_steps
    from jsonb_array_elements(public._food_list(p_recipe -> 'steps', 'steps', 40)) with ordinality s(v, n);
  perform public._pantry_lock(v_patient);
  if (select count(*) from public.recipes r where r.source_kind = 'member' and r.patient_id = v_patient) >= 200 then
    raise exception 'at most 200 recipes of your own' using errcode = '22023';
  end if;
  insert into public.recipes (book_id, title, slug, source_kind, patient_id, servings, cook_minutes, steps, member_visible)
  values ('00000000-0000-4000-a000-00000000fa03', v_title, '', 'member', v_patient, v_portions, v_minutes, v_steps, false) returning id into v_id;
  for x in select value from jsonb_array_elements(v_lines) loop
    x := public._food_object(x, 'ingredient'); v_order := v_order + 1;
    v_name := public._food_text(x -> 'name', 'name', 120);
    v_grams := public._food_number(x -> 'grams', 'grams', 0.1, 20000, false, false);
    v_food := coalesce(public._food_ref(x -> 'food_item_id'), public._food_by_name(v_name));
    insert into public.recipe_ingredients (recipe_id, sort_order, raw_text, food_item_id, qty, unit_code, grams, grams_basis, is_to_taste)
    values (v_id, v_order, v_name, v_food, v_grams, case when v_grams is not null then 'g' end, v_grams, case when v_grams is not null then 'manual' end, v_grams is null);
  end loop;
  -- Figures only when every line has its food: half a recipe counted would read as a light one.
  if public.recipe_lines_complete(v_id) then perform public.recipe_compute_nutrition(v_id); end if;
  return jsonb_build_object('id', v_id);
end $$;

-- ══ 4. Added recipes on the list ════════════════════════════════════════════════════════════════
-- What a member may add: a recipe of their book, of a plan they received, or their own.
create or replace function public._food_may_cook(p_patient uuid, p_recipe uuid)
returns boolean language sql stable set search_path = public, pg_temp as $$
  select public.recipe_swappable_for(p_recipe, p_patient)
      or exists (select 1 from public.recipes r where r.id = p_recipe and r.source_kind = 'member' and r.patient_id = p_patient)
      or exists (select 1 from public.meal_plans p join public.meal_plan_slots s on s.plan_id = p.id
                  where p.patient_id = p_patient and p.delivered_at is not null and not p.hidden_from_client and s.recipe_id = p_recipe);
$$;

-- The added recipes a list from…to still needs to shop for: not past their week, and not cooked or eaten since.
create or replace function public._grocery_extras(p_patient uuid, p_from date, p_to date)
returns table (recipe_id uuid, portions numeric, added_on date, week_end date, added_at timestamptz)
language sql stable set search_path = public, pg_temp as $$
  select x.recipe_id, x.portions, x.added_on, x.week_end, x.added_at from public.member_grocery_extras x
   where x.patient_id = p_patient and x.added_on <= p_to and x.week_end >= greatest(p_from, public.patient_local_today(p_patient))
     and not exists (select 1 from public.member_pantry_events e
                      where e.patient_id = p_patient and e.recipe_id = x.recipe_id and e.created_at > x.added_at
                        and (e.kind = 'cooked' or (e.kind = 'meal' and e.raw_portions > 0)));
$$;

-- The same as foods: how much, and since when. A tick or a put away from before that time does not count.
create or replace function public._grocery_extra_foods(p_patient uuid, p_from date, p_to date)
returns table (food_id uuid, grams numeric, since timestamptz)
language sql stable set search_path = public, pg_temp as $$
  select l.food_id, sum(l.grams * x.portions), max(x.added_at)
    from public._grocery_extras(p_patient, p_from, p_to) x cross join lateral public._food_recipe_lines(x.recipe_id) l group by l.food_id;
$$;

-- What the list needs, food by food. From the live text; the added recipes are counted beside the plan: they are cooked
-- fresh, so a dish of theirs in the freezer does not make them smaller.
create or replace function public._home_needs(p_patient uuid, p_plan uuid, p_from date, p_to date)
returns table (food_id uuid, full_grams numeric, todo_grams numeric)
language sql stable set search_path = public, pg_temp as $$
  with m as (
    select x.recipe_id, sum(x.portions) as every,
           coalesce(sum(x.portions) filter (where not x.logged and x.plan_date >= public.patient_local_today(p_patient)), 0) as todo
      from public._food_meals(p_patient, p_plan, p_from, p_to) x group by x.recipe_id),
  dish as (select i.recipe_id, sum(i.portions) as portions from public.member_pantry_items i
            where i.patient_id = p_patient and i.finished_at is null and i.portions > 0 group by i.recipe_id),
  need as (
    select l.food_id, l.grams * m.every as every, l.grams * greatest(0, m.todo - coalesce(dish.portions, 0)) as todo
      from m left join dish on dish.recipe_id = m.recipe_id cross join lateral public._food_recipe_lines(m.recipe_id) l
    union all
    select x.food_id, x.grams, x.grams from public._grocery_extra_foods(p_patient, p_from, p_to) x)
  select need.food_id, sum(need.every), sum(need.todo) from need group by need.food_id;
$$;

-- What one added recipe costs beyond the rest of the list: only what has to be bought because of it. No price when less
-- than 60 % of that weight has one, the same rule as _food_costs.
create or replace function public._grocery_extra_cost(p_patient uuid, p_recipe uuid, p_portions numeric, p_plan uuid, p_from date, p_to date)
returns jsonb language sql stable set search_path = public, pg_temp as $$
  with line as (
    select l.food_id, l.grams * p_portions as grams, coalesce(n.todo_grams, l.grams * p_portions) - coalesce(h.grams, 0) as short, h.food_id is not null as there
      from public._food_recipe_lines(p_recipe) l
      left join public._home_needs(p_patient, p_plan, p_from, p_to) n on n.food_id = l.food_id
      left join public._home_grams(p_patient) h on h.food_id = l.food_id),
  buy as (
    select line.food_id, case when line.grams is not null then greatest(0, line.short) - greatest(0, line.short - line.grams) end as grams, line.there from line
    union all
    select null, i.grams / greatest(coalesce(r.servings, 1), 1) * p_portions, false
      from public.recipe_ingredients i join public.recipes r on r.id = i.recipe_id where i.recipe_id = p_recipe and i.food_item_id is null),
  s as (
    select count(*) filter (where case when buy.grams is null then buy.there else buy.grams < 1 end) as at_home,
           count(*) filter (where case when buy.grams is null then not buy.there else buy.grams >= 1 end) as to_buy,
           coalesce(sum(buy.grams), 0) as grams, coalesce(sum(buy.grams) filter (where p.food_id is not null), 0) as priced, coalesce(sum(buy.grams * p.chf_per_kg / 1000), 0) as chf
      from buy left join public._food_prices(p_patient) p on p.food_id = buy.food_id)
  select jsonb_strip_nulls(jsonb_build_object('at_home', s.at_home, 'to_buy', s.to_buy,
           'chf', case when s.grams < 1 then 0 when s.priced >= 0.6 * s.grams then round(s.chf * s.grams / s.priced, 2) end)) from s;
$$;

-- The cart on a recipe. No portions: only look. 0: take it out. Else: in the list, for that many portions.
create or replace function public.member_grocery_recipe(p_recipe uuid, p_portions numeric default null)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_patient uuid := public._food_member(); v_today date := public.patient_local_today(v_patient); v_plan uuid; v_from date; v_to date; v_portions numeric;
begin
  if p_portions <> 0 and p_portions not between 0.25 and 60 then raise exception 'portions must be from 0.25 to 60' using errcode = '22023'; end if;
  perform public._pantry_sync(v_patient);
  select p.plan_id, p.week_from, p.week_to into v_plan, v_from, v_to from public._food_plan(v_patient) p;
  v_from := coalesce(v_from, v_today); v_to := coalesce(v_to, v_today + 6);
  if p_portions = 0 then
    delete from public.member_grocery_extras x where x.patient_id = v_patient and x.recipe_id = p_recipe;
  elsif p_portions is not null then
    if not public._food_may_cook(v_patient, p_recipe) then raise exception 'recipe not found' using errcode = 'P0002'; end if;
    if not exists (select 1 from public.recipe_ingredients i where i.recipe_id = p_recipe) then raise exception 'this recipe has no ingredients' using errcode = '22023'; end if;
    if (select count(*) from public.member_grocery_extras x where x.patient_id = v_patient and x.recipe_id <> p_recipe and x.week_end >= v_today) >= 30 then
      raise exception 'at most 30 added recipes' using errcode = '22023';
    end if;
    -- Added again after it was cooked or its week passed, or for more people: new shopping. Otherwise its ticks stay.
    -- On the last days of a plan week it stays for two more days, so it is not gone before the shop opens.
    insert into public.member_grocery_extras as x (patient_id, recipe_id, portions, added_on, week_end, added_at)
    values (v_patient, p_recipe, p_portions, v_today, greatest(v_to, v_today + 2), clock_timestamp())
    on conflict (patient_id, recipe_id) do update set portions = excluded.portions, week_end = excluded.week_end,
      added_on = case when exists (select 1 from public._grocery_extras(v_patient, v_from, v_to) o where o.recipe_id = x.recipe_id) then x.added_on else excluded.added_on end,
      added_at = case when excluded.portions <= x.portions and exists (select 1 from public._grocery_extras(v_patient, v_from, v_to) o where o.recipe_id = x.recipe_id) then x.added_at else excluded.added_at end;
  end if;
  select x.portions into v_portions from public._grocery_extras(v_patient, v_from, v_to) x where x.recipe_id = p_recipe;
  if v_portions is null then return jsonb_build_object('in_list', false); end if;
  return jsonb_build_object('in_list', true, 'portions', trim_scale(v_portions)) || public._grocery_extra_cost(v_patient, p_recipe, v_portions, v_plan, v_from, v_to);
end $$;

-- A tick on a list without a plan, or on an added recipe's line that has no food. Every other tick stays in member_grocery_state.
create or replace function public.member_grocery_tick(p_ref uuid, p_on boolean)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_patient uuid := public._food_member();
begin
  if not coalesce(p_on, false) then
    delete from public.member_grocery_ticks t where t.patient_id = v_patient and t.ref_id = p_ref;
    return jsonb_build_object('ok', true);
  end if;
  if not exists (select 1 from public.member_grocery_extras x join public.recipe_ingredients i on i.recipe_id = x.recipe_id
                  where x.patient_id = v_patient and (i.id = p_ref or public._food_shop(i.food_item_id) = p_ref)) then
    raise exception 'this line is not on the list' using errcode = 'P0002';
  end if;
  insert into public.member_grocery_ticks as t (patient_id, ref_id, checked_at) values (v_patient, p_ref, clock_timestamp())
  on conflict (patient_id, ref_id) do update set checked_at = excluded.checked_at;
  return jsonb_build_object('ok', true);
end $$;

-- From the live text. New: the added recipes are among the meals, `extras` names them, `loose` holds their lines without
-- a food, and without a plan the added recipes alone make a list. The two new keys are only there when there is something in them.
create or replace function public.member_grocery_list(p_ref_date date default null)
returns jsonb language plpgsql stable security definer set search_path = public, pg_catalog as $$
declare
  v_patient uuid := public.current_member_patient_id();
  v_ref date;
  v_plan public.meal_plans%rowtype;
  v_start date;
  v_end date;
  v_meals jsonb;
  v_extras jsonb;
  v_loose jsonb;
  v_out jsonb;
begin
  if v_patient is null then
    raise exception 'not a member session' using errcode = '42501';
  end if;
  v_ref := coalesce(p_ref_date, public.patient_local_today(v_patient));

  -- the plan in force on that day; failing that, the next one to start
  select p.* into v_plan from public.meal_plans p
   where p.patient_id = v_patient and p.delivered_at is not null
     and p.approval_status = 'approved' and p.status = 'active' and not p.hidden_from_client
     and v_ref between p.start_date and p.start_date + (p.days * p.weeks) - 1
   order by p.delivered_at desc limit 1;
  if not found then
    select p.* into v_plan from public.meal_plans p
     where p.patient_id = v_patient and p.delivered_at is not null
       and p.approval_status = 'approved' and p.status = 'active' and not p.hidden_from_client and p.start_date > v_ref
     order by p.start_date limit 1;
    if found then v_ref := v_plan.start_date; end if;
  end if;
  if v_plan.id is not null then
    -- the plan week that holds the day: ticks belong to that week
    v_start := v_plan.start_date + ((v_ref - v_plan.start_date) / v_plan.days) * v_plan.days;
    v_end   := v_start + v_plan.days - 1;
  else
    select min(x.added_on), max(x.week_end) into v_start, v_end from public._grocery_extras(v_patient, v_ref, v_ref + 6) x;
    if v_start is null then
      return jsonb_build_object('plan_id', null, 'aisles', '[]'::jsonb, 'custom', '[]'::jsonb);
    end if;
  end if;

  select coalesce(jsonb_agg(m.meal), '[]') into v_meals from (
    select to_jsonb(e) as meal from public.meal_plan_effective(v_plan.id, v_start, v_end) e where v_plan.id is not null
    union all
    select jsonb_build_object('recipe_id', x.recipe_id, 'prescribed_recipe_id', x.recipe_id, 'cook_servings', x.portions, 'swapped', false)
      from public._grocery_extras(v_patient, v_start, v_end) x) m;
  select jsonb_agg(jsonb_build_object('recipe_id', x.recipe_id, 'title', r.title, 'portions', trim_scale(x.portions))
                   || public._grocery_extra_cost(v_patient, x.recipe_id, x.portions, v_plan.id, v_start, v_end) order by x.added_at) into v_extras
    from public._grocery_extras(v_patient, v_start, v_end) x join public.recipes r on r.id = x.recipe_id;
  select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id', i.id, 'label', i.raw_text, 'recipe', r.title,
                     'qty_text', case when i.grams > 0 then trim_scale(round(i.grams / greatest(coalesce(r.servings, 1), 1) * x.portions)) || ' g' end,
                     'checked', coalesce(t.checked_at >= x.added_at, false))) order by x.added_at, i.sort_order) into v_loose
    from public._grocery_extras(v_patient, v_start, v_end) x join public.recipes r on r.id = x.recipe_id
    join public.recipe_ingredients i on i.recipe_id = r.id and i.food_item_id is null
    left join public.member_grocery_ticks t on t.patient_id = v_patient and t.ref_id = i.id;

  with l as (
    select g.*, st.have_at,
           case when v_plan.id is null then t.checked_at >= x.since
                else st.checked_at is not null and (x.since is null or st.updated_at >= x.since) end as ticked
      from public.grocery_lines_from_meals(v_meals, v_patient) g
      left join public.member_grocery_state st
        on st.patient_id = v_patient and st.plan_id = v_plan.id and st.period_start = v_start
       and st.food_item_id = g.food_item_id
      left join public._grocery_extra_foods(v_patient, v_start, v_end) x on x.food_id = g.food_item_id
      left join public.member_grocery_ticks t on t.patient_id = v_patient and t.ref_id = g.food_item_id
  )
  select jsonb_build_object(
    'plan_id', v_plan.id, 'period_start', v_start, 'period_end', v_end, 'people', v_plan.people,
    'aisles', coalesce((
        select jsonb_agg(x.aisle order by x.store_order) from (
          select l.store_order,
                 jsonb_build_object('code', l.aisle_code, 'label', l.aisle_label,
                   'items', jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
                       'food_item_id', l.food_item_id, 'name', l.food_name,
                       'qty', l.qty, 'unit', l.unit,
                       'buy', case when l.buy_count is not null then
                                jsonb_build_object('count', l.buy_count, 'unit', l.buy_unit, 'label', l.buy_label) end,
                       'approx_pieces', l.approx_pieces,
                       'staple', l.is_staple, 'to_taste', l.to_taste, 'approx', l.approx,
                       'excluded', l.excluded,
                       'for', l.used_for,
                       'instead_of', case when jsonb_array_length(l.instead_of) > 0 then l.instead_of end,
                       'checked', coalesce(l.ticked, false),
                       'have', l.have_at is not null)) order by l.food_name)) as aisle
            from l group by l.store_order, l.aisle_code, l.aisle_label) x), '[]'::jsonb),
    'custom', coalesce((
        select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
                 'id', st.id, 'label', st.custom_label, 'qty_text', st.custom_qty_text,
                 'aisle_code', st.custom_aisle_code, 'checked', st.checked_at is not null)) order by st.created_at)
          from public.member_grocery_state st
         where st.patient_id = v_patient and st.plan_id = v_plan.id and st.period_start = v_start
           and st.custom_label is not null), '[]'::jsonb))
    || jsonb_strip_nulls(jsonb_build_object('extras', v_extras, 'loose', v_loose))
  into v_out;
  return v_out;
end;
$$;

-- Was this food put away for this list, since the last recipe that needs it was added? A list without a plan is kept under
-- the member's own id: member_pantry_events has no key to a plan.
create or replace function public._grocery_put_away(p_patient uuid, p_plan uuid, p_from date, p_food uuid, p_since timestamptz)
returns boolean language sql stable set search_path = public, pg_temp as $$
  select exists (select 1 from public.member_pantry_events e
                  where e.kind = 'grocery' and e.patient_id = p_patient and e.plan_id = coalesce(p_plan, p_patient) and e.food_item_id = p_food
                    and (p_plan is null or e.period_start = p_from) and (p_since is null or e.created_at >= p_since));
$$;

-- From the live text; new: a list without a plan, and what was put away before a recipe was added is asked again.
create or replace function public.member_home_groceries()
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_patient uuid := public._food_member(); v_list jsonb; v_plan uuid; v_from date; v_to date; v_aisles jsonb;
begin
  perform public._pantry_sync(v_patient);
  v_list := public.member_grocery_list();
  v_plan := (v_list ->> 'plan_id')::uuid; v_from := (v_list ->> 'period_start')::date; v_to := (v_list ->> 'period_end')::date;
  if v_from is null then return v_list; end if;
  with item as (
    select a.ord as aisle_ord, a.aisle, i.ord, i.item, (i.item ->> 'food_item_id')::uuid as food_id
      from jsonb_array_elements(v_list -> 'aisles') with ordinality a(aisle, ord)
      cross join lateral jsonb_array_elements(a.aisle -> 'items') with ordinality i(item, ord)),
  state as (
    select item.*, n.full_grams, greatest(0, n.todo_grams - coalesce(h.grams, 0)) as to_buy, h.food_id is not null as there,
           public._grocery_put_away(v_patient, v_plan, v_from, item.food_id, x.since) as put_away
      from item
      left join public._home_needs(v_patient, v_plan, v_from, v_to) n on n.food_id = item.food_id
      left join public._home_grams(v_patient) h on h.food_id = item.food_id
      left join public._grocery_extra_foods(v_patient, v_from, v_to) x on x.food_id = item.food_id),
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

-- From the live text; new: without a plan the ticks come from member_grocery_ticks, and a food can be put away again
-- when a recipe added since needs more of it.
create or replace function public.member_pantry_stock(p_plan uuid default null, p_period_start date default null)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_patient uuid := public._food_member(); v_today date := public.patient_local_today(v_patient); v_from date := p_period_start; v_to date; v_id uuid; l record;
begin
  if p_plan is not null then
    select p_period_start + p.days - 1 into v_to from public.meal_plans p where p.id = p_plan and p.patient_id = v_patient and p.delivered_at is not null and not p.hidden_from_client;
    if not found then raise exception 'plan not found' using errcode = 'P0002'; end if;
    if p_period_start is null then raise exception 'the week is missing' using errcode = '22023'; end if;
  else
    v_from := v_today; v_to := v_today + 6;
  end if;
  perform public._pantry_sync(v_patient);
  for l in
    select s.food_item_id, public._food_short(f.name) as name, round(b.grams, 1) as grams, n.full_grams is null and h.food_id is null as unmeasured
      from (select g.food_item_id, g.updated_at as at from public.member_grocery_state g
             where g.patient_id = v_patient and g.plan_id = p_plan and g.period_start = p_period_start and g.food_item_id is not null and g.checked_at is not null
            union all
            select t.ref_id, t.checked_at from public.member_grocery_ticks t where p_plan is null and t.patient_id = v_patient) s
      join public.nb_food_items f on f.id = s.food_item_id
      left join public._grocery_extra_foods(v_patient, v_from, v_to) x on x.food_id = s.food_item_id
      left join public._home_needs(v_patient, p_plan, v_from, v_to) n on n.food_id = s.food_item_id
      left join public._home_grams(v_patient) h on h.food_id = s.food_item_id
      left join lateral public._food_buy(s.food_item_id, n.todo_grams - coalesce(h.grams, 0)) b on true
     where case when x.since is null then p_plan is not null else s.at >= x.since end
       and not public._grocery_put_away(v_patient, p_plan, p_period_start, s.food_item_id, x.since)
     order by f.name
  loop
    -- Nothing more was needed: the tick is noted, no amount is made up. Salt and the like come in without one.
    v_id := null;
    if l.grams > 0 or l.unmeasured then
      v_id := public._pantry_add(v_patient, l.food_item_id, left(l.name, 200), l.grams, null, null, 'groceries');
    end if;
    insert into public.member_pantry_events as e (patient_id, item_id, kind, grams_delta, plan_id, period_start, food_item_id)
    values (v_patient, v_id, 'grocery', l.grams, coalesce(p_plan, v_patient), coalesce(p_period_start, v_today), l.food_item_id)
    on conflict (patient_id, plan_id, period_start, food_item_id) where kind = 'grocery'
    do update set item_id = coalesce(excluded.item_id, e.item_id), grams_delta = coalesce(e.grams_delta + excluded.grams_delta, e.grams_delta, excluded.grams_delta), created_at = clock_timestamp();
  end loop;
  return public._pantry_json(v_patient);
end $$;

-- ══ 5. Who may call what ════════════════════════════════════════════════════════════════════════
do $$
declare
  c_rpcs constant text[] := array['member_food_names()','member_recipe_put(jsonb)','member_grocery_recipe(uuid,numeric)','member_grocery_tick(uuid,boolean)',
    'member_grocery_list(date)','member_home_groceries()','member_pantry_stock(uuid,date)'];
  c_own constant text[] := array['_food_may_cook(uuid,uuid)','_grocery_extras(uuid,date,date)','_grocery_extra_foods(uuid,date,date)',
    '_grocery_extra_cost(uuid,uuid,numeric,uuid,date,date)','_grocery_put_away(uuid,uuid,date,uuid,timestamptz)','_home_needs(uuid,uuid,date,date)'];
  f text; t text;
begin
  foreach f in array c_rpcs || c_own loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
    if f = any (c_rpcs) then execute format('grant execute on function public.%s to authenticated', f); end if;
    assert has_function_privilege('authenticated', 'public.' || f, 'execute') = (f = any (c_rpcs)), f || ': wrong rights for a member';
    assert not has_function_privilege('anon', 'public.' || f, 'execute'), f || ': open to anon';
  end loop;
  foreach t in array array['member_grocery_extras','member_grocery_ticks'] loop
    assert (select c.relrowsecurity from pg_class c where c.oid = ('public.' || t)::regclass), t || ': row level security is off';
    assert not has_table_privilege('anon', 'public.' || t, 'select, insert, update, delete'), t || ': anon has rights';
    assert not has_table_privilege('authenticated', 'public.' || t, 'insert, update, delete, truncate'), t || ': a member can write';
    assert exists (select 1 from public.member_data_classification m where m.table_name = t and m.data_class = 'operational'), t || ': no data class, account erasure would stop';
  end loop;
end $$;
