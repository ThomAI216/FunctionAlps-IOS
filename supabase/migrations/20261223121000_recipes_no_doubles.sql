-- Every recipe once. A plan made in a consultation keeps its own copy of a library recipe (source_kind 'consult'), and the member saw
-- both: same title, same ingredients. Their own copy stays, the library one is left out of their list while they have it.
--
-- ADDITIVE and IDEMPOTENT: no recipe is changed or removed, every id keeps opening, a plan keeps its recipe. One new helper; three
-- functions replaced from their live text, signatures and rights unchanged: _food_recipes (read by member_recipes and by the pantry's
-- cook_now), _food_cards and member_recipe_favourite (one heart for both copies). Proof: supabase/tests/recipes_no_doubles_local.sql.
set local lock_timeout = '5s';

-- The pairs. Same title, same servings, and line by line the same food and grams: anything else is a genuine variant and stays.
create or replace function public._food_twins(p_patient uuid)
returns table (library_id uuid, own_id uuid) language sql stable set search_path = public, pg_temp as $$
  with r as materialized (
    select x.id, x.patient_id, x.servings, btrim(regexp_replace(lower(x.title), '[^[:alnum:]]+', ' ', 'g')) as title from public.recipes x
     where x.is_active and ((x.patient_id is null and x.source_kind = 'library') or (x.patient_id = p_patient and x.source_kind = 'consult'))),
  pair as materialized (
    select a.id as library_id, b.id as own_id from r a join r b on b.title = a.title and b.servings is not distinct from a.servings
     where a.patient_id is null and b.patient_id is not null),
  line as (
    select i.recipe_id, concat_ws('|', coalesce(i.food_item_id::text, btrim(regexp_replace(lower(i.raw_text), '[^[:alnum:]]+', ' ', 'g'))), i.is_to_taste,
             case when i.grams is not null then round(i.grams, 1)::text else concat_ws(' ', trim_scale(i.qty), i.unit_code) end) as words
      from public.recipe_ingredients i where i.recipe_id in (select pair.library_id from pair union select pair.own_id from pair)),
  made as materialized (select l.recipe_id, array_agg(l.words order by l.words) as lines from line l group by l.recipe_id)
  select p.library_id, p.own_id from pair p join made a on a.recipe_id = p.library_id join made b on b.recipe_id = p.own_id and b.lines = a.lines;
$$;

create or replace function public._food_recipes(p_patient uuid)
returns setof uuid language sql stable set search_path to 'public', 'pg_temp' as $$
  with ok as materialized (
    select r.id, r.parent_recipe_id from public.recipes r
     where r.is_active and r.source_kind not in ('book','auto') and (r.patient_id is null or r.patient_id = p_patient)
       and public.recipe_swappable_for(r.id, p_patient) and public.recipe_fits_patient(r.id, p_patient)),
  -- only a copy that is itself in the list takes the library recipe's place
  twin as materialized (
    select t.library_id, t.own_id from public._food_twins(p_patient) t join ok a on a.id = t.library_id join ok b on b.id = t.own_id
     where b.parent_recipe_id is null or b.parent_recipe_id = a.id or not exists (select 1 from ok p where p.id = b.parent_recipe_id))
  select ok.id from ok
   where not exists (select 1 from twin where twin.library_id = ok.id)
     and (ok.parent_recipe_id is null or not exists (select 1 from ok p where p.id = ok.parent_recipe_id)
          or exists (select 1 from twin where twin.own_id = ok.id and twin.library_id = ok.parent_recipe_id));
$$;

create or replace function public._food_cards(p_patient uuid, p_recipes uuid[], p_nutrient text default null::text)
returns table(recipe_id uuid, card jsonb, at_home integer, needed integer, soon integer, amount numeric) language sql stable set search_path to 'public', 'pg_temp' as $$
  with r as materialized (
    select x.*, public.recipe_nutrition_current(x.id) as n from public.recipes x where x.id = any (p_recipes)),
  me as (select coalesce(public._food_portions(p_patient), 1) as portions, public.patient_local_today(p_patient) as today,
                coalesce((select p.show_calories from public._food_plan(p_patient) p), true) as show_kcal),
  home as materialized (select * from public._home_grams(p_patient)),
  -- the member's own copy and the library recipe it was made from share one heart
  twin as materialized (select * from public._food_twins(p_patient)),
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
           'favourite', exists (select 1 from public.recipe_favourites f where f.patient_id = p_patient
                                  and (f.recipe_id = r.id or exists (select 1 from twin t where (t.library_id, t.own_id) in ((f.recipe_id, r.id), (r.id, f.recipe_id))))))),
         coalesce(c.at_home, 0), coalesce(c.needed, 0), coalesce(c.soon, 0), v.amount
    from r cross join me join v on v.id = r.id left join c on c.id = r.id left join public._food_costs(p_patient, p_recipes) k on k.recipe_id = r.id;
$$;

create or replace function public.member_recipe_favourite(p_recipe uuid, p_on boolean)
returns jsonb language plpgsql security definer set search_path to 'public', 'pg_temp' as $$
declare v_patient uuid := public._food_member();
begin
  if not coalesce(p_on, false) then
    delete from public.recipe_favourites f where f.patient_id = v_patient
       and (f.recipe_id = p_recipe or exists (select 1 from public._food_twins(v_patient) t where (t.library_id, t.own_id) in ((f.recipe_id, p_recipe), (p_recipe, f.recipe_id))));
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

-- Supabase grants every new function to everyone: taken away by name. The three replaced ones keep their rights.
revoke all on function public._food_twins(uuid) from public, anon, authenticated;
grant execute on function public._food_twins(uuid) to service_role;
