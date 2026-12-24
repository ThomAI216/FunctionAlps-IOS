-- Local test of migrations/20261223123000_member_recipes.sql. Runs in the database food_life_local.sql has just made, with
-- its people and helpers (A has a plan, C has none); never on a real one:
--   psql -X -q -d food_life -v ON_ERROR_STOP=1 -v recipes=/path/to/supabase/migrations/20261223123000_member_recipes.sql \
--     -f supabase/tests/member_recipes_local.sql
\set ON_ERROR_STOP on
\set QUIET on
\pset pager off
set client_min_messages = warning;
do $$ begin
  if to_regclass('public._ev') is null or inet_server_addr() is not null then raise exception 'not the test database: refusing to run'; end if;
end $$;
select _as(null);
\ir live_groceries_20261223.sql
truncate public._ev;
-- food_life_local.sql ends by deleting C, and its kitchens are not empty.
insert into public.patients (id, clinic_id, auth_user_id) values (_id('C'), '11111111-1111-4111-8111-111111111111', _id('uC')) on conflict (id) do nothing;
delete from public.member_pantry_items; delete from public.member_pantry_events; delete from public.member_grocery_state; delete from public.nb_meal_logs;
\o /dev/null

-- ══ 1. Nothing changes for a list without an added recipe ═══════════════════════════════════════
select _as('uA'); select _keep('A_list', member_grocery_list()); select _keep('A_home', member_home_groceries());
select _as('uB'); select _keep('B_list', member_grocery_list()); select _keep('B_home', member_home_groceries());
select _as('uC'); select _keep('C_list', member_grocery_list()); select _keep('C_home', member_home_groceries());
select _as(null);
begin;
\i :recipes
commit;
begin;
\i :recipes
commit;
select _as('uA'); select _t('A: the same list, line for line', $q$ select member_grocery_list() = _v('A_list') and member_home_groceries() = _v('A_home') $q$);
select _as('uB'); select _t('B: the same list, line for line', $q$ select member_grocery_list() = _v('B_list') and member_home_groceries() = _v('B_home') $q$);
select _as('uC'); select _t('C: still no list', $q$ select member_grocery_list() = _v('C_list') and member_home_groceries() = _v('C_home') and jsonb_array_length(_v('C_list') -> 'aisles') = 0 $q$);
select _as(null);
select _t('every foreign key of the new tables has an index', $q$
  select not exists (select 1 from pg_constraint c where c.contype = 'f' and c.conrelid::regclass::text in ('member_grocery_extras','member_grocery_ticks')
    and not exists (select 1 from pg_index i where i.indrelid = c.conrelid and i.indkey[0] = c.conkey[1])) $q$);
select _t('the demo fence stands on both tables', $q$ select count(*) = 2 from pg_policies where policyname = 'demo_fence' and tablename in ('member_grocery_extras','member_grocery_ticks') $q$);

-- ══ 2. Names ════════════════════════════════════════════════════════════════════════════════════
select _as('uC');
select _t('names: short ones, each with its food; what is bought as another food is that food', $q$ select n ->> 'Spinach' = _id('spinach')::text and n ->> 'Salt, table' = _id('salt')::text and n ->> 'Onions' = _id('onion')::text
  and not exists (select 1 from jsonb_each_text(n) e where e.value = _id('onion_cooked')::text) from (select member_food_names() n) x $q$);
select _t('names: nobody''s own words are in it', $q$ select not member_food_names()::text ilike '%grandma%' $q$);

-- ══ 3. A recipe of their own ════════════════════════════════════════════════════════════════════
select _keep('own', member_recipe_put(jsonb_build_object('title', '  Grandma''s   soup ', 'portions', 4, 'minutes', 35, 'steps', '["Chop."," Simmer. "]'::jsonb, 'ingredients', jsonb_build_array(
  '{"name":"Carrots","grams":400}'::jsonb, jsonb_build_object('name', 'Red lentils from the shop', 'grams', 200, 'food_item_id', _id('lentils')), jsonb_build_object('name', 'Salt', 'food_item_id', _id('salt')), '{"name":"Magic cube","grams":20}'::jsonb))));
select _t('own recipe: private, named, its lines matched by id and by name; no amount = to taste', $q$ select r.title = 'Grandma''s soup' and r.source_kind = 'member' and r.patient_id = _id('C') and r.servings = 4 and r.cook_minutes = 35 and r.steps = '["Chop.","Simmer."]'
    and not r.member_visible and r.computed_nutrition is null and (select jsonb_agg(jsonb_build_array(i.food_item_id, i.grams, i.is_to_taste) order by i.sort_order) =
      jsonb_build_array(jsonb_build_array(_id('carrots'), 400, false), jsonb_build_array(_id('lentils'), 200, false), jsonb_build_array(_id('salt'), null, true), jsonb_build_array(null, 20, false)) from recipe_ingredients i where i.recipe_id = r.id)
  from recipes r where r.id = (_v('own') ->> 'id')::uuid $q$);
select _keep('full', member_recipe_put('{"title":"Carrot plate","portions":2,"ingredients":[{"name":"Carrots","grams":300}]}'));
select _t('own recipe with every food known: its figures are computed, and it is in the book', $q$ select r.computed_nutrition is not null from recipes r where r.id = (_v('full') ->> 'id')::uuid $q$);
select _x('own recipe: no ingredient', $q$ select member_recipe_put('{"title":"Air","portions":2,"ingredients":[]}') $q$, '22023');
select _x('own recipe: no title', $q$ select member_recipe_put('{"title":" ","portions":2,"ingredients":[{"name":"Salt"}]}') $q$, '22023');
select _x('own recipe: a food that does not exist', $q$ select member_recipe_put('{"title":"A","portions":2,"ingredients":[{"name":"Salt","food_item_id":"00000000-0000-4000-a000-00000000dead"}]}') $q$, '22023');
select _x('own recipe: portions', $q$ select member_recipe_put('{"title":"A","portions":0,"ingredients":[{"name":"Salt"}]}') $q$, '22023');
select _as(null);
select _t('a recipe that failed left nothing behind', $q$ select count(*) = 2 from recipes where source_kind = 'member' and patient_id = _id('C') $q$);
select _as('uB');
select _t('B cannot see it', $q$ select not exists (select 1 from recipes r where r.id = (_v('own') ->> 'id')::uuid) and not exists (select 1 from recipe_ingredients i where i.recipe_id = (_v('own') ->> 'id')::uuid) $q$);
select _x('B cannot shop for it', $q$ select member_grocery_recipe((_v('own') ->> 'id')::uuid, 2) $q$, 'P0002');

-- ══ 4. The cart without a plan ══════════════════════════════════════════════════════════════════
select _as('uC');
select _t('C: not in the list yet', $q$ select member_grocery_recipe(_id('R_stew')) = '{"in_list":false}' $q$);
select _x('C: portions out of range', $q$ select member_grocery_recipe(_id('R_stew'), 61) $q$, '22023');
select _x('C: a hidden recipe', $q$ select member_grocery_recipe(_id('R_hidden'), 2) $q$, 'P0002');
select _t('C has 200 g of carrots at home', $q$ select member_pantry_put('[{"name":"Carrots","grams":200,"source":"hand"}]') is not null $q$);
-- 2 portions of the stew: 240 lentils, 300 carrots, 100 onion, salt. At home 200 carrots.
select _keep('C_cart', member_grocery_recipe(_id('R_stew'), 2));
select _t('C: price of what is bought only', $q$ select (v ->> 'in_list')::boolean and (v ->> 'portions')::numeric = 2 and (v ->> 'to_buy')::int = 4 and (v ->> 'at_home')::int = 0
  and (v ->> 'chf')::numeric = round(0.240 * 6 + 0.100 * 2.8 + 0.100 * 2.5, 2) from (select _v('C_cart') v) x $q$);
select _keep('C1', member_home_groceries());
select _t('C: a list of its own, no plan, from today, with the recipe''s name', $q$ select v -> 'plan_id' = 'null' and (v ->> 'period_start')::date = patient_local_today(_id('C')) and (v ->> 'period_end')::date = patient_local_today(_id('C')) + 6
  and (_line(v, 'carrots') ->> 'qty')::numeric = 100 and (_line(v, 'lentils') ->> 'qty')::numeric = 250 and _line(v, 'lentils') #>> '{for,0,recipe}' = 'Lentil stew' and not (_line(v, 'lentils') #> '{for,0}') ? 'date'
  and v #>> '{extras,0,title}' = 'Lentil stew' and (v #>> '{extras,0,chf}')::numeric = (_v('C_cart') ->> 'chf')::numeric and not v ? 'loose' from (select _v('C1') v) x $q$);
select _t('C ticks lentils', $q$ select member_grocery_tick(_id('lentils'), true) is not null and (_line(member_home_groceries(), 'lentils') ->> 'checked')::boolean $q$);
select _x('C cannot tick what is not on the list', $q$ select member_grocery_tick(_id('beef'), true) $q$, 'P0002');
select _t('the same portions again: the tick stays', $q$ select member_grocery_recipe(_id('R_stew'), 2) is not null and (_line(member_home_groceries(), 'lentils') ->> 'checked')::boolean $q$);
select _t('put away: 250 g of lentils in the kitchen, once', $q$ select _g(member_pantry_stock(), 'lentils') = 250 and _g(member_pantry_stock(), 'lentils') = 250 and (_line(member_home_groceries(), 'lentils') ->> 'checked')::boolean $q$);
select _keep('C_four', member_grocery_recipe(_id('R_stew'), 4));
select _t('four portions: the line opens again, for what is missing', $q$ select (_v('C_four') ->> 'portions')::numeric = 4 and not (_line(v, 'lentils') ->> 'checked')::boolean and (_line(v, 'lentils') ->> 'qty')::numeric = 250 from (select member_home_groceries() v) x $q$);
select _t('and is put away a second time', $q$ select member_grocery_tick(_id('lentils'), true) is not null and _g(member_pantry_stock(), 'lentils') = 500 $q$);
select _t('an own recipe: the line without a food stands apart, for the portions', $q$ select member_grocery_recipe((_v('own') ->> 'id')::uuid, 2) is not null and member_home_groceries() -> 'loose' @> '[{"label":"Magic cube","qty_text":"10 g","recipe":"Grandma''s soup","checked":false}]' $q$);
select _t('and can be ticked and unticked', $q$ select (member_grocery_tick(i, true) ->> 'ok')::boolean and (member_home_groceries() #>> '{loose,0,checked}')::boolean and member_grocery_tick(i, false) is not null and not (member_home_groceries() #>> '{loose,0,checked}')::boolean
  from (select (member_home_groceries() #>> '{loose,0,id}')::uuid as i) x $q$);
select _t('taken out: gone, and nothing else', $q$ select member_grocery_recipe((_v('own') ->> 'id')::uuid, 0) = '{"in_list":false}' and jsonb_array_length(member_home_groceries() -> 'extras') = 1 $q$);
select _t('cooked: no longer on the list, and can be added again', $q$ select member_pantry_cooked(_id('R_stew'), 4) is not null and member_grocery_recipe(_id('R_stew')) = '{"in_list":false}' and member_home_groceries() -> 'aisles' = '[]' $q$);
select _t('again', $q$ select (member_grocery_recipe(_id('R_stew'), 2) ->> 'in_list')::boolean and not (_line(member_home_groceries(), 'lentils') ->> 'checked')::boolean $q$);
select _as(null);
update public.member_grocery_extras set added_on = added_on - 9, week_end = week_end - 9, added_at = added_at - interval '9 days';
select _as('uC');
select _t('nine days later: the week is over', $q$ select member_grocery_recipe(_id('R_stew')) = '{"in_list":false}' and member_home_groceries() -> 'plan_id' = 'null' and not member_home_groceries() ? 'extras' $q$);
select _t('R_small at home: free, and says so', $q$ select member_pantry_put('[{"name":"Spinach","grams":500,"source":"hand"}]') is not null and member_grocery_recipe(_id('R_small'), 2) = '{"in_list":true,"portions":2,"at_home":1,"to_buy":0,"chf":0}' $q$);
select _t('a dish without a price says none', $q$ select not member_grocery_recipe(_id('R_mystery'), 2) ? 'chf' $q$);

-- ══ 5. The cart beside a plan ═══════════════════════════════════════════════════════════════════
select _as('uA');
select _keep('A0', member_home_groceries());
select _keep('A_cart', member_grocery_recipe(_id('R_small'), 2));
select _keep('A1', member_home_groceries());
select _t('A: the same plan and week, 200 g more spinach, both recipes named', $q$ select a.v ->> 'plan_id' = b.v ->> 'plan_id' and a.v ->> 'period_start' = b.v ->> 'period_start' and b.v -> 'custom' = a.v -> 'custom'
  and _line(b.v, 'spinach') -> 'for' @> '[{"recipe":"Plain spinach"}]' and jsonb_array_length(_line(b.v, 'spinach') -> 'for') = jsonb_array_length(_line(a.v, 'spinach') -> 'for') + 1
  and b.v #>> '{extras,0,title}' = 'Plain spinach' from (select _v('A0') v) a, (select _v('A1') v) b $q$);
select _t('A: every line that has nothing to do with it is untouched', $q$ select not exists (select 1 from unnest(array['salmon','lentils','carrots','onion','oil','salt','mystery']) k where _line(_v('A0'), k) is distinct from _line(_v('A1'), k)) $q$);
-- the phone's own write: a tick straight into member_grocery_state
select _as(null);
insert into public.member_grocery_state (patient_id, plan_id, period_start, food_item_id, checked_at) values (_id('A'), _id('PA'), (_v('A1') ->> 'period_start')::date, _id('spinach'), now())
on conflict (patient_id, plan_id, period_start, food_item_id, custom_label) do update set checked_at = now(), updated_at = now();
select _as('uA');
select _t('A: ticked', $q$ select (_line(member_home_groceries(), 'spinach') ->> 'checked')::boolean $q$);
select _t('A: more portions open the line, taking it out closes it', $q$ select member_grocery_recipe(_id('R_small'), 4) is not null and not (_line(member_home_groceries(), 'spinach') ->> 'checked')::boolean
  and member_grocery_recipe(_id('R_small'), 0) is not null and (_line(member_home_groceries(), 'spinach') ->> 'checked')::boolean and not member_home_groceries() ? 'extras' $q$);
select _x('A: a plan of somebody else', $q$ select member_pantry_stock(_id('PB'), current_date) $q$, 'P0002');

-- ══ 6. Who sees what ════════════════════════════════════════════════════════════════════════════
select _as('uB');
select _t('B sees nobody''s extras or ticks', $q$ select (select count(*) from member_grocery_extras) = 0 and (select count(*) from member_grocery_ticks) = 0 $q$);
select _x('B cannot write them', $q$ insert into member_grocery_extras values (_id('B'), _id('R_stew'), 2, current_date, current_date) $q$, '42501');
select _x('B cannot call the inside', $q$ select * from _grocery_extras(_id('C'), current_date, current_date) $q$, '42501');
select _as('uS');
select _t('the clinic sees its client''s', $q$ select count(*) > 0 from member_grocery_extras $q$);
select _x('staff is not a member', $q$ select member_grocery_recipe(_id('R_stew'), 2) $q$, '42501');
select _as('uX');
select _t('another clinic does not', $q$ select count(*) = 0 from member_grocery_extras $q$);
select _as(null, 'anon');
select _x('anon: nothing', $q$ select member_recipe_put('{}') $q$, '42501');
select _as(null);
select _t('the plans were never written', $q$ select md5(string_agg(to_jsonb(s)::text, '' order by s.id)) = (select h from _plan_before) from meal_plan_slots s $q$);

\o
\pset tuples_only on
select '✗ ' || test || coalesce('  →  ' || detail, '') from public._ev where not ok order by n;
select count(*) filter (where ok) || ' of ' || count(*) || ' checks passed' from public._ev;
do $$ begin if exists (select 1 from public._ev where not ok) then raise exception 'a check failed'; end if; end $$;
