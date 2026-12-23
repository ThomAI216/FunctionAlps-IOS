-- Local proof of migrations/20261223121000_recipes_no_doubles.sql. NEVER run it on a real database: run it right after
-- food_life_local.sql, in the same throwaway database (that one brings the schema, the people and the helpers used here).
--   psql -X -q -d food_life -v ON_ERROR_STOP=1 -f supabase/tests/recipes_no_doubles_local.sql
\set ON_ERROR_STOP on
\set QUIET on
\pset pager off
set client_min_messages = warning;
do $$ begin
  if to_regclass('public._kv') is null then raise exception 'run food_life_local.sql first: refusing to run'; end if;
  if inet_server_addr() is not null then raise exception 'not a local socket: refusing to run'; end if;
end $$;
select _as(null);
delete from public._ev;
delete from public.recipe_favourites;
create table public._acl as select p.oid::regprocedure::text as f, p.proacl::text as acl from pg_proc p where p.proname in ('_food_recipes','_food_cards','member_recipe_favourite');

-- What a consultation leaves behind: an exact copy of the stew with its lines in another order, a copy with another amount,
-- a copy of the salmon that names it as its parent, one that nobody approved, and one of another member.
insert into public._ids (k) values ('O_stew'), ('O_box'), ('O_salmon'), ('O_small'), ('O_other');
insert into public.recipes (id, book_id, patient_id, title, slug, servings, source_kind, tags, member_visible, approval_status, parent_recipe_id, variant_kind)
select _id(k), '00000000-0000-4000-a000-00000000fa01', _id(p), t, k, 2, 'consult', '{dinner}', v, 'pending', _id(parent), case when parent is not null then 'dairy_free' end from (values
  ('O_stew', 'A', 'Lentil  Stew', true, null), ('O_box', 'A', 'Lunch_box 100%', true, null), ('O_salmon', 'A', 'Salmon with spinach', true, 'R_salmon'),
  ('O_small', 'A', 'Plain spinach', false, null), ('O_other', 'B', 'Lentil stew', true, null)) x(k, p, t, v, parent);
create function public._copy(p_to text, p_from text, p_factor numeric default 1) returns void language sql as $$
  insert into public.recipe_ingredients (recipe_id, sort_order, raw_text, food_item_id, qty, unit_code, is_to_taste)
  select _id(p_to), 100 - i.sort_order, i.raw_text || ' (copy)', i.food_item_id, i.qty * p_factor, i.unit_code, i.is_to_taste from public.recipe_ingredients i where i.recipe_id = _id(p_from) $$;
select _copy('O_stew', 'R_stew'), _copy('O_box', 'R_box', 1.5), _copy('O_salmon', 'R_salmon'), _copy('O_small', 'R_small'), _copy('O_other', 'R_stew');
select recipe_compute_nutrition(_id(k)) is not null as ok from unnest(array['O_stew','O_box','O_salmon','O_small','O_other']) k;
update public.recipes set approval_status = 'approved' where source_kind = 'consult' and id <> _id('O_small');

create function public._list() returns text[] language sql volatile as $$
  select array_agg(i.k order by i.k) from jsonb_array_elements(member_recipes(p_limit => 60)) c join public._ids i on i.id::text = c ->> 'id' $$;
select _as('uA');
select _t('before: the stew shows twice', $q$ select _list() @> '{R_stew,O_stew}' $q$);
select _keep('before', to_jsonb(_list()));
select member_recipe_favourite(_id('R_stew'), true);
select _as(null);
create table public._rows_before as select (select md5(string_agg(r::text, '' order by id)) from recipes r) as r, (select md5(string_agg(i::text, '' order by id)) from recipe_ingredients i) as i;

begin;
\ir ../migrations/20261223121000_recipes_no_doubles.sql
commit;
begin;
\ir ../migrations/20261223121000_recipes_no_doubles.sql
commit;

select _t('no recipe was changed', $q$ select r = (select md5(string_agg(x::text, '' order by id)) from recipes x) and i = (select md5(string_agg(x::text, '' order by id)) from recipe_ingredients x) from _rows_before $q$);
select _t('rights as they were', $q$ select bool_and(p.proacl::text = a.acl) and count(*) = 3 from _acl a join pg_proc p on p.oid = a.f::regprocedure $q$);
select _t('the helper is ours only', $q$ select not has_function_privilege('authenticated', '_food_twins(uuid)', 'execute') and not has_function_privilege('anon', '_food_twins(uuid)', 'execute') $q$);
select _t('the pairs of A: same lines in any order; another amount is no pair', $q$ select array_agg(i.k order by i.k) = '{O_salmon,O_small,O_stew}' from _food_twins(_id('A')) t join _ids i on i.id = t.own_id $q$);

select _as('uA');
select _t('each once: the own copy, not the library one', $q$ select _list() @> '{O_stew,O_salmon}' and not _list() && '{R_stew,R_salmon}' $q$);
select _t('another amount is a genuine variant: both stay', $q$ select _list() @> '{O_box,R_box}' $q$);
select _t('a copy the member cannot see hides nothing', $q$ select 'R_small' = any (_list()) and not 'O_small' = any (_list()) $q$);
select _t('nothing else went away', $q$ select (select array_agg(x) from (select jsonb_array_elements_text(_v('before')) except select unnest(_list())) z(x)) <@ '{R_stew,R_salmon}' $q$);
select _t('the heart on the library recipe shows on the own copy', $q$ select (_card(member_recipes(p_limit => 60), 'O_stew') ->> 'favourite')::boolean $q$);
select _t('… and is taken off there', $q$ select (member_recipe_favourite(_id('O_stew'), false) ->> 'ok')::boolean and not (_card(member_recipes(p_limit => 60), 'O_stew') ->> 'favourite')::boolean $q$);
select _t('the hidden id still takes a heart', $q$ select (member_recipe_favourite(_id('R_stew'), true) ->> 'ok')::boolean and (_card(member_recipes(p_limit => 60), 'O_stew') ->> 'favourite')::boolean $q$);
select _t('the hidden recipe still opens', $q$ select recipe_swappable_for(_id('R_stew'), _id('A')) $q$);
select member_pantry_put('[{"name":"Lentils","grams":900,"source":"hand"},{"name":"Carrots","grams":900,"source":"hand"}]') is not null as ok;
select _t('what can be cooked now names the stew once', $q$ select count(*) = 1 and bool_and(c ->> 'id' = _id('O_stew')::text) from jsonb_array_elements(member_pantry() -> 'cook_now') c where c ->> 'title' ~* '^lentil +stew$' $q$);
select _as('uB');
select _t('the copy of B hides the library stew for B only', $q$ select 'O_other' = any (_list()) and not _list() && '{R_stew,O_stew}' $q$);
select _as(null);
select _t('the slots of the plans still name what they named', $q$ select count(*) > 0 from meal_plan_slots where recipe_id = _id('R_stew') $q$);
delete from public.recipes where id = _id('O_stew');
select _as('uA');
select _t('without the own copy the library one is back, heart and all', $q$ select 'R_stew' = any (_list()) and (_card(member_recipes(p_limit => 60), 'R_stew') ->> 'favourite')::boolean $q$);

select _as(null);
\t on
\pset format unaligned
select 'FAILED ' || n || ' ' || test || ' → ' || coalesce(detail, 'false') from public._ev where not ok order by n;
select 'recipes_no_doubles_local: ' || count(*) filter (where ok) || ' of ' || count(*) || ' checks passed' from public._ev;
do $$ begin if exists (select 1 from public._ev where not ok) then raise exception 'some checks failed'; end if; end $$;
