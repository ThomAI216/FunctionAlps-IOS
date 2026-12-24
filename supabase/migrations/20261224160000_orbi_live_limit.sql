-- Orbi writes cards while the member still talks (docs/orbi.md, "While they talk, and when they have finished"): those calls have a count of their own, 400 a day for a member, and a total of
-- their own, 4000 a day for everybody together, so that they never eat the 60 questions a day nor the 1000 calls of the other helpers. `orbi_look` = the second half of a question that needed more data.
--
-- One check is widened and ONE FUNCTION is replaced, as it stands in 20261223180000_orbi_claude_consent.sql plus the two features: before applying, compare with the live definition (pg_get_functiondef). IDEMPOTENT. NOT APPLIED:
-- in ONE transaction, after a dry run that ends in ROLLBACK. Until then the function refuses the feature and Orbi simply makes no live cards. Local test: supabase/tests/orbi_live_limit_local.sql.
set local lock_timeout = '5s';

-- The table's own list of features. In this repository it still names the first four only (20261222_food_life.sql), and then the first counted 'orbi' of a member would be refused by it:
-- the owner's account is not counted, so nobody would have seen it. Whatever stands there now, this is the whole list.
do $$ declare c text; begin
  for c in select conname from pg_constraint where conrelid = 'public.member_ai_usage'::regclass and contype = 'c' and pg_get_constraintdef(oid) like '%feature%' loop
    execute format('alter table public.member_ai_usage drop constraint %I', c);
  end loop;
  alter table public.member_ai_usage add constraint member_ai_usage_feature_check
    check (feature in ('coach','talk','menu','supplement','supplement_web','kitchen','recipe','orbi','orbi_look','orbi_live'));
end $$;

create or replace function public.member_ai_take(p_feature text)
returns boolean language plpgsql security definer set search_path to 'public', 'pg_temp' as $function$
declare
  v_patient uuid; v_day date := (now() at time zone 'Europe/Zurich')::date;
  v_limit int := case p_feature when 'coach' then 30 when 'talk' then 20 when 'menu' then 10 when 'supplement' then 15
                                when 'supplement_web' then 5 when 'kitchen' then 6 when 'recipe' then 6 when 'orbi' then 60 when 'orbi_look' then 60 when 'orbi_live' then 400 end;
begin
  if v_limit is null then raise exception 'feature must be one of: coach, talk, menu, supplement, supplement_web, kitchen, recipe, orbi, orbi_look, orbi_live' using errcode = '22023'; end if;
  if public.is_demo_user() then return false; end if;
  v_patient := public._food_member();
  -- both counts are read and raised under one lock, or many calls at once would all see 999
  perform pg_advisory_xact_lock(hashtextextended('member_ai_usage', 0));
  if p_feature = 'orbi_live' then
    if (select coalesce(sum(u.uses), 0) from public.member_ai_usage u where u.day = v_day and u.feature = 'orbi_live') >= 4000 then return false; end if;
  elsif (select coalesce(sum(u.uses), 0) from public.member_ai_usage u where u.day = v_day and u.feature <> 'orbi_live') >= 1000 then return false; end if;
  insert into public.member_ai_usage as u (patient_id, day, feature, uses) values (v_patient, v_day, p_feature, 1)
  on conflict (patient_id, day, feature) do update set uses = u.uses + 1 where u.uses < v_limit;
  return found;
end $function$;
