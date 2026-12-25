-- What a member drinks at all (owner, 2026-12-25: "if they say they don't drink alcohol in their profile and questionnaires we need to not show it; let's add a database way to track this").
-- Contract: docs/FOOD_LIFE.md, "What I drink".
--
-- One row per member with two answers, each with who gave it and when. Nothing said there: what their intake questionnaire says, read by a small CLOSED rule (_drink_answer): only a plain
-- "never" or "no" means none, only the questionnaire's own choices mean they do, and anything else means nobody knows. Neither function ever returns the questionnaire's words.
--
-- ADDITIVE and IDEMPOTENT: one table, three functions; no existing object is changed. NOT APPLIED: in ONE transaction (`set local`), after a dry run that ends in ROLLBACK; then get_advisors(security)
-- and the types. Needs 20261222_food_life.sql (_food_member). Local test: supabase/tests/member_drink_habits_local.sql. An app that calls it before it is live treats it as "nobody said".
--
-- RIGHTS follow member_workouts: the member reads their own row, the practice reads those of the patients it can access, nobody writes the table directly. The member writes through
-- member_drink_profile_set; the practice's own answer ('practice') is written by the clinic's server with the service role, until it has a screen for it.
set local lock_timeout = '5s';

create table if not exists public.member_drink_habits (
  patient_id   uuid primary key references public.patients(id) on delete cascade,
  alcohol      text check (alcohol in ('none','drinks')),
  alcohol_by   text check (alcohol_by in ('member','practice')),
  alcohol_at   timestamptz,
  caffeine     text check (caffeine in ('none','drinks')),
  caffeine_by  text check (caffeine_by in ('member','practice')),
  caffeine_at  timestamptz,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  -- An answer says who gave it and when, or there is none.
  constraint member_drink_habits_alcohol_said check ((alcohol is null) = (alcohol_by is null) and (alcohol is null) = (alcohol_at is null)),
  constraint member_drink_habits_caffeine_said check ((caffeine is null) = (caffeine_by is null) and (caffeine is null) = (caffeine_at is null))
);
comment on table public.member_drink_habits is
  'Whether a member drinks alcohol and caffeine: ''none'', ''drinks'', or null when nobody said. The last answer counts, whoever gave it (_by, _at). The app shows no alcohol to who said none. Read it through member_drink_profile(), which falls back on the intake questionnaire.';

do $$
declare t constant text := 'member_drink_habits';
begin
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
  -- (The event trigger demo_fence_new_table adds the demo policy by itself.)
end $$;
drop trigger if exists trg_member_drink_habits_updated_at on public.member_drink_habits;
create trigger trg_member_drink_habits_updated_at before update on public.member_drink_habits for each row execute function public.set_updated_at();

insert into public.member_data_classification (table_name, patient_column, data_class, rationale, classified_by, classified_at)
values ('member_drink_habits', 'patient_id', 'operational', 'Operational: whether the member drinks alcohol and caffeine, as they said in the app. Deleted at member erasure (D3/E1).', 'migration 20261225100000_member_drink_habits', now())
on conflict (table_name) do nothing;

-- THE CLOSED RULE. The whole answer must be one of these words; a longer sentence, a number of cups or a word that is not here is null: nobody knows. A new word goes in here and into the
-- local test, never a pattern: "I never drink more than two" must not read as never. Ours only.
create or replace function public._drink_answer(p_text text)
returns text language sql immutable set search_path = public, pg_temp as $$
  select case
    when w in ('never','no','none','nothing','not at all','i never drink','i do not drink','i dont drink','i dont drink alcohol','i do not drink alcohol','no alcohol','no caffeine','teetotal','non drinker',
               'jamais','non','aucun','aucune','rien','pas du tout','je ne bois pas','je ne bois jamais','je ne bois pas dalcool','je ne bois jamais dalcool','pas dalcool','aucun alcool','sans alcool','pas de cafeine','aucune cafeine',
               'nie','niemals','nein','kein','keine','keinen','keiner','gar nicht','gar keinen','kein alkohol','ich trinke nicht','ich trinke keinen alkohol','kein koffein',
               'mai','no mai','nessuno','niente','per niente','non bevo','non bevo mai','non bevo alcol','non bevo alcolici','niente alcol','nessun alcol','niente caffeina',
               '0') then 'none'
    -- The questionnaire's own choices, as they are stored in every language.
    when w in ('occasionally','1 2 week','3 5 week','daily') then 'drinks'
  end
  from (select btrim(regexp_replace(regexp_replace(translate(lower(coalesce(p_text, '')), 'àâäáéèêëîïìíôöòóùûüúç', 'aaaaeeeeiiiioooouuuuc'), '[''’`]', '', 'g'), '[^a-z0-9]+', ' ', 'g')) as w) x;
$$;

-- What is known, and from whom: {"alcohol","alcohol_from","caffeine","caffeine_from"}; "from" is member, practice or questionnaire. Ours only: the callers below say whose it is.
create or replace function public._drink_profile(p_patient uuid)
returns jsonb language sql stable set search_path = public, pg_temp as $$
  with own as (select (select h from public.member_drink_habits h where h.patient_id = p_patient) as h),
  asked as (
    select (select public._drink_answer(q.answers ->> 'alcohol') from public.patient_intake_questionnaire q
             where q.patient_id = p_patient and nullif(btrim(q.answers ->> 'alcohol'), '') is not null order by q.updated_at desc limit 1) as alcohol,
           (select public._drink_answer(q.answers ->> 'caffeine') from public.patient_intake_questionnaire q
             where q.patient_id = p_patient and nullif(btrim(q.answers ->> 'caffeine'), '') is not null order by q.updated_at desc limit 1) as caffeine)
  select jsonb_build_object(
    'alcohol', coalesce((own.h).alcohol, asked.alcohol),
    'alcohol_from', case when (own.h).alcohol is not null then (own.h).alcohol_by when asked.alcohol is not null then 'questionnaire' end,
    'caffeine', coalesce((own.h).caffeine, asked.caffeine),
    'caffeine_from', case when (own.h).caffeine is not null then (own.h).caffeine_by when asked.caffeine is not null then 'questionnaire' end)
    from own, asked;
$$;

create or replace function public.member_drink_profile()
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  return public._drink_profile(public._food_member());
end $$;

-- Said by the member; null leaves the other answer as it is.
create or replace function public.member_drink_profile_set(p_alcohol text default null, p_caffeine text default null)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_patient uuid := public._food_member();
begin
  if p_alcohol not in ('none','drinks') or p_caffeine not in ('none','drinks') then raise exception 'an answer is none or drinks' using errcode = '22023'; end if;
  if p_alcohol is null and p_caffeine is null then raise exception 'nothing was said' using errcode = '22023'; end if;
  insert into public.member_drink_habits as h (patient_id, alcohol, alcohol_by, alcohol_at, caffeine, caffeine_by, caffeine_at)
  values (v_patient, p_alcohol, case when p_alcohol is not null then 'member' end, case when p_alcohol is not null then now() end,
          p_caffeine, case when p_caffeine is not null then 'member' end, case when p_caffeine is not null then now() end)
  on conflict (patient_id) do update set
    alcohol = coalesce(excluded.alcohol, h.alcohol), alcohol_by = coalesce(excluded.alcohol_by, h.alcohol_by), alcohol_at = coalesce(excluded.alcohol_at, h.alcohol_at),
    caffeine = coalesce(excluded.caffeine, h.caffeine), caffeine_by = coalesce(excluded.caffeine_by, h.caffeine_by), caffeine_at = coalesce(excluded.caffeine_at, h.caffeine_at);
  return public._drink_profile(v_patient);
end $$;

-- Who may call what, and assertions: the whole transaction fails if one does not hold.
do $$
declare
  c_rpcs constant text[] := array['member_drink_profile','member_drink_profile_set'];
  c_own constant text[] := array['_drink_answer','_drink_profile'];
  f record;
begin
  for f in select p.oid::regprocedure as sig, p.proname, p.prosecdef, p.proconfig from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (c_rpcs || c_own) loop
    execute format('revoke all on function %s from public, anon, authenticated', f.sig);
    if f.proname = any (c_rpcs) then
      assert f.prosecdef and f.proconfig is not null, f.proname || ': not a definer function with its own search_path';
      execute format('grant execute on function %s to authenticated', f.sig);
    end if;
  end loop;
  assert (select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (c_rpcs)
           and has_function_privilege('authenticated', p.oid, 'execute') and not has_function_privilege('anon', p.oid, 'execute')) = cardinality(c_rpcs), 'an RPC is missing, doubled, or has the wrong rights';
  assert (select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (c_own)
           and not has_function_privilege('authenticated', p.oid, 'execute') and not has_function_privilege('anon', p.oid, 'execute')) = cardinality(c_own), 'an internal function is missing, doubled, or callable';
  assert (select c.relrowsecurity from pg_class c where c.oid = 'public.member_drink_habits'::regclass), 'row level security is off';
  assert not has_table_privilege('anon', 'public.member_drink_habits', 'select, insert, update, delete'), 'anon has rights';
  assert not has_table_privilege('authenticated', 'public.member_drink_habits', 'insert, update, delete, truncate'), 'a member can write';
  assert not exists (select 1 from pg_policy p where p.polrelid = 'public.member_drink_habits'::regclass and (0 = any (p.polroles) or 'anon'::regrole::oid = any (p.polroles))), 'a policy for anon or public';
  assert exists (select 1 from public.member_data_classification m where m.table_name = 'member_drink_habits' and m.data_class = 'operational'), 'no data class: account erasure would stop';
  assert public._drink_answer('Never') = 'none' and public._drink_answer('1-2/week') = 'drinks' and public._drink_answer('never more than two') is null and public._drink_answer(null) is null, 'the closed rule does not hold';
end $$;
