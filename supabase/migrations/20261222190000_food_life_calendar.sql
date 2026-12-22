-- The default week no longer holds the practice's calendar (docs/FOOD_LIFE.md; follows 20261222_food_life.sql, which is applied).
--
-- WHY. Until a member saves their week, member_food_life() answered a usual week with the coming seven days of scheduled
-- workouts written into its weekdays. The first save then froze them there: a workout of one date became "every Tuesday",
-- with an hour and a length that were guesses. food-day, menu-scan and the coach now lay the calendar over the week by date
-- (functions/food-day/calendar.ts), so here it goes: no training is a default, and `from_answers` no longer says "training".
--
-- WHAT. One function replaced, _food_life_defaults(uuid): the calendar block and its two variables are gone, every other line
-- is the applied one. Same signature, stable, invoker, same search_path; it stays ours only. member_food_life(), the definer
-- function that calls it, is not touched: its rights are only said again and checked. No table, no row is changed: a week that
-- was saved keeps what is in it.
--
-- NOT APPLIED until a rolled-back dry run, on the owner's go; in ONE transaction (`set local`). Deploy food-day and menu-scan
-- first: before that, a member who saved nothing would see no scheduled workout. Local test: supabase/tests/food_life_local.sql.
set local lock_timeout = '5s';

-- Nothing saved yet: a usual week, with what they already answered elsewhere (`from` names those parts). An answer that is
-- blank, or in a form we do not know, is not an answer. Nothing about safety, household or budget: they were not asked.
create or replace function public._food_life_defaults(p_patient uuid)
returns jsonb language plpgsql stable set search_path = public, pg_temp as $$
declare
  c_time constant text := '^([01][0-9]|2[0-3]):[0-5][0-9]$';
  a jsonb; v_from text[] := '{}'; v_days jsonb := '[]'; v_meals jsonb; v_rise text;
  v_wake text; v_sleep text; v_shift int; v_lunch text; v_snack boolean; v_breakfast boolean; v_work jsonb; v_free jsonb; v_coffee text;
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
      'meals', v_meals, 'work', case when d > 5 then v_free else v_work end, 'training', '[]'::jsonb)));
  end loop;
  return jsonb_build_object('from', to_jsonb(v_from),
    'life', jsonb_strip_nulls(jsonb_build_object('days', v_days, 'last_coffee', v_coffee, 'follow_rhythm', false)));
end $$;

-- Rights, as they were: the defaults for nobody signed in, the RPC for signed-in members.
revoke all on function public._food_life_defaults(uuid) from public, anon, authenticated;
revoke all on function public.member_food_life() from public, anon, authenticated;
grant execute on function public.member_food_life() to authenticated;

do $$
declare v_defaults regprocedure := 'public._food_life_defaults(uuid)'; v_read regprocedure := 'public.member_food_life()';
begin
  assert (select p.prosrc !~ 'member_scheduled_workouts' and not p.prosecdef and p.provolatile = 's' and p.proconfig = array['search_path=public, pg_temp'] from pg_proc p where p.oid = v_defaults), 'the defaults are not as meant';
  assert (select p.prosecdef and p.proconfig = array['search_path=public, pg_temp'] from pg_proc p where p.oid = v_read), 'member_food_life changed';
  assert not has_function_privilege('authenticated', v_defaults, 'execute') and not has_function_privilege('anon', v_defaults, 'execute'), 'the defaults can be called';
  assert has_function_privilege('authenticated', v_read, 'execute') and not has_function_privilege('anon', v_read, 'execute'), 'member_food_life has the wrong rights';
end $$;
