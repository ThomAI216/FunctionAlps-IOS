-- The small moments of an ordinary day: movement breaks, breathing, a quiet moment, writing (owner, 2026-12-22).
-- WHAT. One function replaced, _food_day(jsonb): it now keeps a day's `moments` ({kind, at, minutes}, at most 12). Every other
-- line is the one of 20261222_food_life.sql. No table and no row changes; a day without the key is stored as before.
-- The moments never change an amount of food.

create or replace function public._food_day(p_day jsonb)
returns jsonb language plpgsql immutable set search_path = public, pg_temp as $$
declare
  d jsonb := public._food_object(p_day, 'day');
  w jsonb := public._food_object(d -> 'work', 'work', false);
  x jsonb; v_meals jsonb := '[]'; v_training jsonb := '[]'; v_work jsonb; v_moments jsonb;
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
  if jsonb_typeof(d -> 'moments') = 'array' then
    v_moments := '[]';
    for x in select value from jsonb_array_elements(public._food_list(d -> 'moments', 'moments of a day', 12)) loop
      x := public._food_object(x, 'moment');
      v_moments := v_moments || jsonb_build_array(jsonb_build_object(
        'kind', public._food_pick(x -> 'kind', 'moment', array['move','breath','mindful','journal']),
        'at', public._food_time(x -> 'at', 'moment time'),
        'minutes', public._food_number(x -> 'minutes', 'moment minutes', 1, 120)));
    end loop;
  end if;
  if w is not null then
    v_work := jsonb_strip_nulls(jsonb_build_object('kind', public._food_pick(w -> 'kind', 'work', array['office','home','off']),
      'start', public._food_time(w -> 'start', 'work start', false), 'end', public._food_time(w -> 'end', 'work end', false)));
  end if;
  return jsonb_strip_nulls(jsonb_build_object(
    'weekday', public._food_number(d -> 'weekday', 'weekday', 1, 7),
    'wake', public._food_time(d -> 'wake', 'wake'), 'sleep', public._food_time(d -> 'sleep', 'sleep'),
    'meals', v_meals, 'work', v_work, 'training', v_training, 'moments', v_moments));
end $$;

revoke all on function public._food_day(jsonb) from public, anon, authenticated;

do $$
declare v jsonb;
begin
  v := public._food_day('{"weekday":1,"wake":"07:00","sleep":"23:00","meals":[],"training":[],"moments":[{"kind":"breath","at":"07:15","minutes":5,"x":1}]}');
  assert v -> 'moments' = '[{"kind":"breath","at":"07:15","minutes":5}]'::jsonb, 'moments are not kept';
  v := public._food_day('{"weekday":1,"wake":"07:00","sleep":"23:00","meals":[],"training":[]}');
  assert not v ? 'moments', 'a day without moments gained some';
  assert not has_function_privilege('authenticated', 'public._food_day(jsonb)', 'execute'), '_food_day is callable';
end $$;
