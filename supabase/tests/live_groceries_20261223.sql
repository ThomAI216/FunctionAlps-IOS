-- Four functions as they stand in production on 2026-12-23 (pg_get_functiondef). No file of our repositories holds
-- this version; member_recipes_local.sql compares the migration against them.
CREATE OR REPLACE FUNCTION public._is_staff_or_system()
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_catalog'
AS $function$
  select current_user not in ('authenticated', 'anon')
      or (public.get_current_user_id() is not null and not public.is_expert_session());
$function$;
CREATE OR REPLACE FUNCTION public.grocery_lines_from_meals(p_meals jsonb, p_patient uuid)
 RETURNS TABLE(food_item_id uuid, food_name text, aisle_code text, aisle_label text, store_order integer, total_grams numeric, qty numeric, unit text, buy_count integer, buy_unit text, buy_label text, approx_pieces integer, is_staple boolean, to_taste boolean, approx boolean, excluded boolean, used_for jsonb, instead_of jsonb)
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_catalog'
AS $function$
  with occ as (
    select e.* from jsonb_to_recordset(coalesce(p_meals, '[]'::jsonb))
      as e(plan_date date, meal_type text, moment_type text, prescribed_recipe_id uuid, recipe_id uuid,
           cook_servings numeric, swapped boolean)
     where (select public._is_staff_or_system())
  ),
  lines as (
    select
      coalesce(m.shopping_food_id, i.food_item_id) as food_id,
      case when i.is_to_taste or i.grams is null then null
           else i.grams * o.cook_servings / greatest(coalesce(r.servings, 1), 1) end as grams,
      i.is_to_taste or i.grams is null as no_amount,
      i.grams_basis = 'approx' as approx,
      o.plan_date, o.meal_type, o.moment_type, r.title as recipe_title,
      case when o.swapped then pr.title end as instead_of_title
    from occ o
    join public.recipes r on r.id = o.recipe_id
    join public.recipes pr on pr.id = o.prescribed_recipe_id
    join public.recipe_ingredients i on i.recipe_id = r.id and i.food_item_id is not null
    left join public.food_item_meta m on m.food_item_id = i.food_item_id
  ),
  merged as (
    select
      l.food_id,
      sum(l.grams) as total_grams,
      bool_and(l.no_amount) as to_taste,
      bool_or(coalesce(l.approx, false)) as approx,
      jsonb_agg(distinct jsonb_build_object('date', l.plan_date, 'meal', l.meal_type, 'moment', l.moment_type, 'recipe', l.recipe_title)) as used_for,
      coalesce(jsonb_agg(distinct l.instead_of_title) filter (where l.instead_of_title is not null), '[]'::jsonb) as instead_of
    from lines l group by l.food_id
  )
  select
    g.food_id,
    f.name,
    a.code,
    a.label_en,
    a.store_order,
    round(g.total_grams, 1),
    case
      when g.total_grams is null then null
      when bu.grams is not null then greatest(1, ceil(g.total_grams / bu.grams - 0.02)) * (case when vol.g_per_ml is not null then bu.grams / vol.g_per_ml else bu.grams end)
      else public.grocery_round_up(case when vol.g_per_ml is not null then g.total_grams / vol.g_per_ml else g.total_grams end)
    end,
    case when g.total_grams is null then null when vol.g_per_ml is not null then 'ml' else 'g' end,
    case when g.total_grams is not null and bu.grams is not null then greatest(1, ceil(g.total_grams / bu.grams - 0.02))::int end,
    bu.unit_code,
    bu.buy_label_en,
    case when g.total_grams is not null and pc.grams is not null then greatest(1, ceil(g.total_grams / pc.grams - 0.02))::int end,
    coalesce(fm.is_staple, false),
    g.to_taste,
    g.approx,
    p_patient is not null and exists (select 1 from public.food_exclusion_hits(g.food_id, p_patient) h
                                       where h.hit_kind <> 'unreviewed'),
    g.used_for,
    g.instead_of
  from merged g
  join public.nb_food_items f on f.id = g.food_id
  left join public.food_item_meta fm on fm.food_item_id = g.food_id
  join public.food_aisles a on a.code = public.food_aisle_code(g.food_id)
  left join lateral (select c.grams, c.unit_code, c.buy_label_en from public.food_unit_conversions c
                      where c.food_item_id = g.food_id and c.is_buy_unit limit 1) bu on true
  left join lateral (select c.grams from public.food_unit_conversions c
                      where c.food_item_id = g.food_id and c.unit_code = 'piece') pc on true
  left join lateral (select c.grams as g_per_ml from public.food_unit_conversions c
                      where c.food_item_id = g.food_id and c.unit_code = 'ml' and coalesce(fm.sold_by_volume, false)) vol on true
  order by a.store_order, f.name;
$function$;
CREATE OR REPLACE FUNCTION public.meal_plan_grocery_lines(p_plan uuid, p_from date, p_to date)
 RETURNS TABLE(food_item_id uuid, food_name text, aisle_code text, aisle_label text, store_order integer, total_grams numeric, qty numeric, unit text, buy_count integer, buy_unit text, buy_label text, approx_pieces integer, is_staple boolean, to_taste boolean, approx boolean, excluded boolean, used_for jsonb, instead_of jsonb)
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_catalog'
AS $function$
  select g.*
    from public.meal_plans p
   cross join lateral (
      select coalesce(jsonb_agg(to_jsonb(e)), '[]'::jsonb) as meals
        from public.meal_plan_effective(p.id, p_from, p_to) e) m
   cross join lateral public.grocery_lines_from_meals(m.meals, p.patient_id) g
   where p.id = p_plan
   order by g.store_order, g.food_name;
$function$;
CREATE OR REPLACE FUNCTION public.member_grocery_list(p_ref_date date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_catalog'
AS $function$
declare
  v_patient uuid := public.current_member_patient_id();
  v_ref date;
  v_plan public.meal_plans%rowtype;
  v_start date;
  v_end date;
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
    if not found then
      return jsonb_build_object('plan_id', null, 'aisles', '[]'::jsonb, 'custom', '[]'::jsonb);
    end if;
    v_ref := v_plan.start_date;
  end if;
  -- the plan week that holds the day: ticks belong to that week
  v_start := v_plan.start_date + ((v_ref - v_plan.start_date) / v_plan.days) * v_plan.days;
  v_end   := v_start + v_plan.days - 1;

  with l as (
    select g.*, st.checked_at, st.have_at
      from public.meal_plan_grocery_lines(v_plan.id, v_start, v_end) g
      left join public.member_grocery_state st
        on st.patient_id = v_patient and st.plan_id = v_plan.id and st.period_start = v_start
       and st.food_item_id = g.food_item_id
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
                       'checked', l.checked_at is not null,
                       'have', l.have_at is not null)) order by l.food_name)) as aisle
            from l group by l.store_order, l.aisle_code, l.aisle_label) x), '[]'::jsonb),
    'custom', coalesce((
        select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
                 'id', st.id, 'label', st.custom_label, 'qty_text', st.custom_qty_text,
                 'aisle_code', st.custom_aisle_code, 'checked', st.checked_at is not null)) order by st.created_at)
          from public.member_grocery_state st
         where st.patient_id = v_patient and st.plan_id = v_plan.id and st.period_start = v_start
           and st.custom_label is not null), '[]'::jsonb))
  into v_out;
  return v_out;
end;
$function$;
