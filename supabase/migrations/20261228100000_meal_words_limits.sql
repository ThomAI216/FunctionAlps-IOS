-- Four doors that spend AI credit had no daily count (an authorised attack, 2026-12-28: analyze-meal, preprocess-meal, checkin-extract, transcribe-audio). Each gets a feature
-- of its own in member_ai_take, for a member and a day:
--   meal          60   analyze-meal: one per analysis. The app asks up to three times for a meal in words, once for a photo, once for "analyse again".
--   meal_words   200   preprocess-meal: one per pause of 0.7 s while a meal is typed, so ten or twenty for one meal is ordinary.
--   checkin_words 100  checkin-extract: up to 13 readings while a member tells their day, and they may tell it several times.
--   voice        150  transcribe-audio: one per clip spoken into any field.
-- and each has a total of its own for everybody together (3000, 6000, 3000, 5000): meals are the core of the app, so they must neither eat the 1000 calls of the
-- other helpers nor be stopped by them.
--
-- BEFORE it is applied the function refuses these names (22023) and the three doors go on without a count (supabase/functions/_shared/ai-count.ts): signed-in
-- members only, and bounded in size, but as often as they like. Deploying the functions first or applying this first are both safe.
--
-- One check is widened and ONE FUNCTION is replaced, as it stands in 20261224160000_orbi_live_limit.sql plus the three features: before applying, compare with the
-- live definition (pg_get_functiondef). If 20261224160000 is still to be applied, apply it BEFORE this one: after it, it would take the three features away.
-- IDEMPOTENT. NOT APPLIED: in ONE transaction, after a dry run that ends in ROLLBACK. Local test: supabase/tests/meal_words_limits_local.sql.
set local lock_timeout = '5s';

do $$ declare c text; begin
  for c in select conname from pg_constraint where conrelid = 'public.member_ai_usage'::regclass and contype = 'c' and pg_get_constraintdef(oid) like '%feature%' loop
    execute format('alter table public.member_ai_usage drop constraint %I', c);
  end loop;
  alter table public.member_ai_usage add constraint member_ai_usage_feature_check
    check (feature in ('coach','talk','menu','supplement','supplement_web','kitchen','recipe','orbi','orbi_look','orbi_live','meal','meal_words','checkin_words','voice'));
end $$;

create or replace function public.member_ai_take(p_feature text)
returns boolean language plpgsql security definer set search_path to 'public', 'pg_temp' as $function$
declare
  v_patient uuid; v_day date := (now() at time zone 'Europe/Zurich')::date;
  v_limit int := case p_feature when 'coach' then 30 when 'talk' then 20 when 'menu' then 10 when 'supplement' then 15
                                when 'supplement_web' then 5 when 'kitchen' then 6 when 'recipe' then 6 when 'orbi' then 60 when 'orbi_look' then 60 when 'orbi_live' then 400
                                when 'meal' then 60 when 'meal_words' then 200 when 'checkin_words' then 100 when 'voice' then 150 end;
  -- the features with a total of their own; every other one shares the 1000
  v_total int := case p_feature when 'orbi_live' then 4000 when 'meal' then 3000 when 'meal_words' then 6000 when 'checkin_words' then 3000 when 'voice' then 5000 end;
begin
  if v_limit is null then raise exception 'feature must be one of: coach, talk, menu, supplement, supplement_web, kitchen, recipe, orbi, orbi_look, orbi_live, meal, meal_words, checkin_words, voice' using errcode = '22023'; end if;
  if public.is_demo_user() then return false; end if;
  v_patient := public._food_member();
  -- both counts are read and raised under one lock, or many calls at once would all see 999
  perform pg_advisory_xact_lock(hashtextextended('member_ai_usage', 0));
  if v_total is not null then
    if (select coalesce(sum(u.uses), 0) from public.member_ai_usage u where u.day = v_day and u.feature = p_feature) >= v_total then return false; end if;
  elsif (select coalesce(sum(u.uses), 0) from public.member_ai_usage u where u.day = v_day and u.feature not in ('orbi_live','meal','meal_words','checkin_words','voice')) >= 1000 then return false; end if;
  insert into public.member_ai_usage as u (patient_id, day, feature, uses) values (v_patient, v_day, p_feature, 1)
  on conflict (patient_id, day, feature) do update set uses = u.uses + 1 where u.uses < v_limit;
  return found;
end $function$;
