-- A workout the member did, with its exercises (owner, 2026-12-24: "if I explain what I did, he should set up a workout with all the exercises; I want to be able to track the exercises").
--
-- WHY TABLES OF THEIR OWN: training_sessions / blocks are the practice's (a member has no policy there, a block must name an exercise of the library, and has no weight), and training_session_runs
-- only says that a prescribed session was done. A member's own workout has exercises in their own words and weights, times or distances.
--
-- ADDITIVE and IDEMPOTENT: two tables, four functions; no existing object is changed. NOT APPLIED: in ONE transaction (`set local`), after a dry run that ends in ROLLBACK; then get_advisors(security)
-- and the types. Needs 20261222_food_life.sql (_food_member and the checks) and CLINICAL 377 (exercises). Local test: supabase/tests/member_workouts_local.sql.
--
-- RIGHTS follow training_session_runs (CLINICAL 377): the member reads their own, the practice reads those of the patients it can access, nobody writes the tables directly: the functions do, for the
-- member of the session.
set local lock_timeout = '5s';

create table if not exists public.member_workouts (
  id          uuid primary key default gen_random_uuid(),
  patient_id  uuid not null references public.patients(id) on delete cascade,
  day         date not null,
  start_time  time,
  title       text not null check (char_length(btrim(title)) between 1 and 160),
  kind        text not null check (kind in ('strength','endurance','intervals','match','yoga','mobility','walk','snack')),
  minutes     integer check (minutes between 1 and 600),
  effort      text check (effort in ('easy','medium','hard')),
  via         text not null default 'orbi' check (via in ('orbi','app')),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  constraint member_workouts_owner unique (id, patient_id)
);
create index if not exists member_workouts_patient_day on public.member_workouts (patient_id, day desc);
comment on table public.member_workouts is 'A workout the member told or entered themselves. What they did not say is null, never a guess. Written by member_workout_save / _delete only.';

create table if not exists public.member_workout_exercises (
  id           uuid primary key default gen_random_uuid(),
  workout_id   uuid not null,
  patient_id   uuid not null references public.patients(id) on delete cascade,
  position     integer not null check (position between 0 and 59),
  exercise_id  uuid references public.exercises(id) on delete set null,             -- only when it is surely the same
  variation_id uuid references public.exercise_variations(id) on delete set null,
  name         text not null check (char_length(btrim(name)) between 1 and 120),    -- in their words, or the library's
  name_key     text generated always as (lower(btrim(name))) stored,
  sets         integer check (sets between 1 and 50),
  reps         integer check (reps between 1 and 1000),
  weight_kg    numeric check (weight_kg between 0 and 1000),
  seconds      integer check (seconds between 1 and 86400),
  distance_m   numeric check (distance_m between 1 and 500000),
  side         text check (side in ('left','right','each')),
  detail       jsonb not null default '[]' check (jsonb_typeof(detail) = 'array' and jsonb_array_length(detail) <= 50 and octet_length(detail::text) <= 4000),  -- sets that differ: [{reps, weight_kg, seconds}]
  created_at   timestamptz not null default now(),
  constraint member_workout_exercises_workout foreign key (workout_id, patient_id) references public.member_workouts (id, patient_id) on delete cascade,
  constraint member_workout_exercises_place unique (workout_id, position)
);
create index if not exists member_workout_exercises_exercise on public.member_workout_exercises (patient_id, exercise_id) where exercise_id is not null;
create index if not exists member_workout_exercises_name on public.member_workout_exercises (patient_id, name_key);
create index if not exists member_workout_exercises_exercise_fk on public.member_workout_exercises (exercise_id) where exercise_id is not null;
create index if not exists member_workout_exercises_variation_fk on public.member_workout_exercises (variation_id) where variation_id is not null;
comment on table public.member_workout_exercises is 'The exercises of a member''s own workout: sets, reps, weight, or time, or distance. Null = not said.';

do $$
declare t text;
begin
  foreach t in array array['member_workouts','member_workout_exercises'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on table public.%I from public, anon, authenticated', t);
    execute format('grant select on table public.%I to authenticated', t);
    execute format('grant all on table public.%I to service_role', t);
    execute format('drop policy if exists %I on public.%I', t || '_member_self_select', t);
    execute format('create policy %I on public.%I for select to authenticated using (patient_id = (select public.current_member_patient_id()))', t || '_member_self_select', t);
    execute format('drop policy if exists %I on public.%I', 'clinic_staff_select_' || t, t);
    execute format('create policy %I on public.%I for select to authenticated using (public.can_access_patient(patient_id))', 'clinic_staff_select_' || t, t);
    execute format('drop policy if exists service_role_bypass_%s on public.%I', t, t);
    execute format('create policy service_role_bypass_%s on public.%I for all to service_role using (true) with check (true)', t, t);
    execute format('drop policy if exists experts_excluded on public.%I', t);
    execute format('create policy experts_excluded on public.%I as restrictive for all to authenticated using (not (select public.is_expert_session())) with check (not (select public.is_expert_session()))', t);
  end loop;
end $$;
drop trigger if exists trg_member_workouts_updated_at on public.member_workouts;
create trigger trg_member_workouts_updated_at before update on public.member_workouts for each row execute function public.set_updated_at();

insert into public.member_data_classification (table_name, patient_column, data_class, rationale, classified_by, classified_at)
select t, 'patient_id', 'operational', 'Operational: a workout the member did and told in the app. Deleted at member erasure (D3/E1).', 'migration 20261224140000_member_workouts', now()
  from unnest(array['member_workouts','member_workout_exercises']) t
on conflict (table_name) do nothing;

-- One workout as the app reads it. Ours only: the callers below say whose it is.
create or replace function public._member_workout(p_id uuid)
returns jsonb language sql stable set search_path = public, pg_temp as $$
  select jsonb_strip_nulls(jsonb_build_object('id', w.id, 'day', w.day, 'at', to_char(w.start_time, 'HH24:MI'), 'title', w.title, 'kind', w.kind, 'minutes', w.minutes, 'effort', w.effort))
         || jsonb_build_object('exercises', coalesce((
              select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('name', e.name, 'exercise_id', e.exercise_id, 'variation_id', e.variation_id, 'sets', e.sets, 'reps', e.reps, 'weight_kg', trim_scale(e.weight_kg),
                                                 'seconds', e.seconds, 'distance_m', trim_scale(e.distance_m), 'side', e.side, 'detail', nullif(e.detail, '[]'))) order by e.position)
                from public.member_workout_exercises e where e.workout_id = w.id), '[]'))
    from public.member_workouts w where w.id = p_id;
$$;

-- New (no id), or one of their own again as it is now. Every field is checked; an exercise that is not of their clinic's published library stays as its words.
create or replace function public.member_workout_save(p_workout jsonb)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_patient uuid := public._food_member(); v_clinic uuid; v_id uuid; w jsonb := public._food_object(p_workout, 'workout'); x jsonb; d jsonb; v_list jsonb; v_detail jsonb; v_place int := 0;
  v_exercise uuid; v_variation uuid; v_day date; v_today date := public.patient_local_today(v_patient);
begin
  select p.clinic_id into v_clinic from public.patients p where p.id = v_patient;
  if coalesce(w ->> 'day', to_char(v_today, 'YYYY-MM-DD')) !~ '^\d{4}-\d{2}-\d{2}$' or coalesce(w ->> 'at', '00:00') !~ '^([01]\d|2[0-3]):[0-5]\d$' then raise exception 'day or at is not one' using errcode = '22023'; end if;
  v_day := coalesce((w ->> 'day')::date, v_today);
  if v_day not between v_today - 366 and v_today + 1 then raise exception 'day is too far away' using errcode = '22023'; end if;
  v_list := public._food_list(w -> 'exercises', 'exercises', 60);
  v_id := nullif(w ->> 'id', '')::uuid;
  if v_id is not null then
    update public.member_workouts m set day = v_day, start_time = (w ->> 'at')::time, title = public._food_text(w -> 'title', 'title', 160), kind = w ->> 'kind',
           minutes = public._food_number(w -> 'minutes', 'minutes', 1, 600, true, false), effort = w ->> 'effort'
     where m.id = v_id and m.patient_id = v_patient;
    if not found then raise exception 'workout not found' using errcode = 'P0002'; end if;
    delete from public.member_workout_exercises e where e.workout_id = v_id and e.patient_id = v_patient;
  else
    if (select count(*) from public.member_workouts m where m.patient_id = v_patient and m.day = v_day) >= 12 then raise exception 'at most 12 workouts a day' using errcode = '22023'; end if;
    insert into public.member_workouts (patient_id, day, start_time, title, kind, minutes, effort, via)
    values (v_patient, v_day, (w ->> 'at')::time, public._food_text(w -> 'title', 'title', 160), w ->> 'kind', public._food_number(w -> 'minutes', 'minutes', 1, 600, true, false), w ->> 'effort', coalesce(w ->> 'via', 'orbi'))
    returning id into v_id;
  end if;
  for x in select value from jsonb_array_elements(v_list) loop
    x := public._food_object(x, 'exercise');
    select e.id into v_exercise from public.exercises e where e.id = nullif(x ->> 'exercise_id', '')::uuid and e.clinic_id = v_clinic and e.status = 'published';
    select v.id into v_variation from public.exercise_variations v where v.id = nullif(x ->> 'variation_id', '')::uuid and v.exercise_id = v_exercise;
    v_detail := '[]';
    for d in select value from jsonb_array_elements(public._food_list(x -> 'detail', 'detail', 50)) loop
      v_detail := v_detail || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('reps', public._food_number(d -> 'reps', 'reps', 1, 1000, true, false),
        'weight_kg', public._food_number(d -> 'weight_kg', 'weight', 0, 1000, false, false), 'seconds', public._food_number(d -> 'seconds', 'seconds', 1, 86400, true, false))));
    end loop;
    insert into public.member_workout_exercises (workout_id, patient_id, position, exercise_id, variation_id, name, sets, reps, weight_kg, seconds, distance_m, side, detail)
    values (v_id, v_patient, v_place, v_exercise, v_variation, public._food_text(x -> 'name', 'name', 120), public._food_number(x -> 'sets', 'sets', 1, 50, true, false),
            public._food_number(x -> 'reps', 'reps', 1, 1000, true, false), public._food_number(x -> 'weight_kg', 'weight', 0, 1000, false, false), public._food_number(x -> 'seconds', 'seconds', 1, 86400, true, false),
            public._food_number(x -> 'distance_m', 'distance', 1, 500000, false, false), x ->> 'side', v_detail);
    v_place := v_place + 1;
  end loop;
  return public._member_workout(v_id);
end $$;

create or replace function public.member_workout_delete(p_id uuid)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_patient uuid := public._food_member();
begin
  delete from public.member_workouts w where w.id = p_id and w.patient_id = v_patient;
  return jsonb_build_object('ok', found);
end $$;

-- Their workouts between two days, newest first. No days: the last three months.
create or replace function public.member_workouts(p_from date default null, p_to date default null)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v_patient uuid := public._food_member(); v_today date := public.patient_local_today(v_patient);
begin
  return (select coalesce(jsonb_agg(public._member_workout(w.id) order by w.day desc, w.start_time desc nulls last, w.created_at desc), '[]') from (
            select * from public.member_workouts m where m.patient_id = v_patient and m.day between coalesce(p_from, v_today - 92) and coalesce(p_to, v_today + 1)
             order by m.day desc, m.created_at desc limit 200) w);
end $$;

-- One exercise over time, by the library's exercise or by its words: how often, the last times, the best. Best = the heaviest, then the most repetitions; without weights the longest or the farthest.
create or replace function public.member_exercise_history(p_exercise uuid default null, p_name text default null, p_limit int default 12)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v_patient uuid := public._food_member(); v_out jsonb;
begin
  with mine as (
    select e.*, w.day, w.created_at as told_at,
           greatest(coalesce(e.weight_kg, 0), coalesce((select max((s ->> 'weight_kg')::numeric) from jsonb_array_elements(e.detail) s), 0)) as top_kg
      from public.member_workout_exercises e join public.member_workouts w on w.id = e.workout_id
     where e.patient_id = v_patient and ((p_exercise is not null and e.exercise_id = p_exercise) or (nullif(btrim(p_name), '') is not null and e.name_key = lower(btrim(p_name))))),
  line as (
    select m.*, jsonb_strip_nulls(jsonb_build_object('on', m.day, 'sets', m.sets, 'reps', m.reps, 'weight_kg', trim_scale(m.weight_kg), 'seconds', m.seconds, 'distance_m', trim_scale(m.distance_m),
                                                     'side', m.side, 'detail', nullif(m.detail, '[]'))) as j from mine m)
  select jsonb_build_object('count', (select count(*) from line), 'name', (select l.name from line l order by l.day desc, l.told_at desc, l.position limit 1),
    'times', coalesce((select jsonb_agg(l.j order by l.day desc, l.told_at desc, l.position) from (select * from line order by day desc, told_at desc, position limit least(60, greatest(1, coalesce(p_limit, 12)))) l), '[]'),
    'best', (select l.j from line l order by l.top_kg desc, coalesce(l.reps, 0) desc, coalesce(l.distance_m, 0) desc, coalesce(l.seconds, 0) desc, l.day desc limit 1)) into v_out;
  return jsonb_strip_nulls(v_out);
end $$;

do $$ declare f text; begin
  foreach f in array array['member_workout_save(jsonb)','member_workout_delete(uuid)','member_workouts(date,date)','member_exercise_history(uuid,text,int)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
  revoke all on function public._member_workout(uuid) from public, anon, authenticated;
end $$;

do $$ declare t text; begin
  foreach t in array array['member_workouts','member_workout_exercises'] loop
    assert (select relrowsecurity from pg_class where oid = ('public.' || t)::regclass), t || ': RLS off';
    assert not has_table_privilege('anon', 'public.' || t, 'select') and not has_table_privilege('authenticated', 'public.' || t, 'insert'), t || ': too many rights';
  end loop;
end $$;
