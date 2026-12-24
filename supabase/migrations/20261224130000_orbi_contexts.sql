-- What Orbi knows of a member (owner, 2026-12-24: "a day context, a week context, a month context, a general context"). Contract: docs/orbi.md, "He knows the person".
--
-- ADDITIVE and IDEMPOTENT: one new table and six functions; no existing object is changed. NOT APPLIED: the owner's side does it, in ONE transaction (`set local`), after a dry run that ends in
-- ROLLBACK; then get_advisors(security) and the types. Local test: supabase/tests/orbi_contexts_local.sql.
--
-- The member's own and nobody else's: they read, write and delete their rows; there is no policy for the clinic and no grant for the service key, on purpose. The functions run as the caller, so row
-- level security decides. `facts` is worked out by code from what is stored; `notes` are short things they said, checked by code (supabase/functions/orbi/notes.ts). Nothing here is clinical and
-- nothing is scored.
set local lock_timeout = '5s';

create table if not exists public.orbi_contexts (
  id           uuid primary key default gen_random_uuid(),
  patient_id   uuid not null default public.current_member_patient_id() references public.patients(id) on delete cascade,
  scope        text not null check (scope in ('day','week','month','general','habits')),
  period_start date not null,
  facts        jsonb not null default '{}' check (jsonb_typeof(facts) = 'object' and octet_length(facts::text) <= 4000),
  notes        jsonb not null default '[]' check (jsonb_typeof(notes) = 'array' and jsonb_array_length(notes) <= 24 and octet_length(notes::text) <= 12000),
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  constraint orbi_contexts_one unique (patient_id, scope, period_start),
  -- A week begins on Monday, a month on its first, and there is one general row and one of habits.
  constraint orbi_contexts_period check (case scope when 'week' then extract(isodow from period_start) = 1 when 'month' then extract(day from period_start) = 1
                                                    when 'general' then period_start = date '1970-01-01'
                                                    when 'habits' then period_start = date '1970-01-01' else true end)
);
comment on table public.orbi_contexts is
  'What Orbi knows of a member, by day, week, month and in general. facts = figures worked out by code from what is stored; notes = short things they said, each {id, kind, text, on}. Theirs alone: no clinic policy, no service key. They see, correct and delete it in the app.';

do $$
declare t text := 'orbi_contexts';
begin
  execute format('alter table public.%I enable row level security', t);
  execute format('revoke all on table public.%I from public, anon, authenticated, service_role', t);
  execute format('grant select, insert, update, delete on table public.%I to authenticated', t);
end $$;
drop policy if exists orbi_contexts_member_select on public.orbi_contexts;
create policy orbi_contexts_member_select on public.orbi_contexts for select to authenticated using (patient_id = (select public.current_member_patient_id()));
drop policy if exists orbi_contexts_member_insert on public.orbi_contexts;
create policy orbi_contexts_member_insert on public.orbi_contexts for insert to authenticated with check (patient_id = (select public.current_member_patient_id()));
drop policy if exists orbi_contexts_member_update on public.orbi_contexts;
create policy orbi_contexts_member_update on public.orbi_contexts for update to authenticated
  using (patient_id = (select public.current_member_patient_id())) with check (patient_id = (select public.current_member_patient_id()));
drop policy if exists orbi_contexts_member_delete on public.orbi_contexts;
create policy orbi_contexts_member_delete on public.orbi_contexts for delete to authenticated using (patient_id = (select public.current_member_patient_id()));
drop policy if exists experts_excluded on public.orbi_contexts;
create policy experts_excluded on public.orbi_contexts as restrictive for all to authenticated using (not (select public.is_expert_session())) with check (not (select public.is_expert_session()));
drop trigger if exists trg_orbi_contexts_updated_at on public.orbi_contexts;
create trigger trg_orbi_contexts_updated_at before update on public.orbi_contexts for each row execute function public.set_updated_at();

-- Without a class, member_self_erase stops for everyone.
insert into public.member_data_classification (table_name, patient_column, data_class, rationale, classified_by, classified_at)
values ('orbi_contexts', 'patient_id', 'operational', 'Operational: what the assistant of the app keeps of what the member said and logged. Deleted at member erasure (D3/E1).', 'migration 20261224130000_orbi_contexts', now())
on conflict (table_name) do nothing;

-- ── What is there: the last days, this week and the one before, this month and the one before, and the general row. ──
create or replace function public.member_orbi_contexts()
returns jsonb language sql stable security invoker set search_path = public, pg_temp as $$
  select coalesce(jsonb_agg(jsonb_build_object('scope', c.scope, 'period_start', c.period_start, 'facts', c.facts, 'notes', c.notes, 'updated_at', c.updated_at)
                            order by array_position(array['general','month','week','day','habits'], c.scope), c.period_start desc), '[]')
    from (select x.*, row_number() over (partition by x.scope order by x.period_start desc) as n from public.orbi_contexts x
           where x.patient_id = (select public.current_member_patient_id())) c
   where c.n <= case c.scope when 'day' then 8 when 'general' then 1 when 'habits' then 1 when 'week' then 5 else 3 end;
$$;

-- The figures of some periods, all at once: [{scope, period_start, facts}]. The notes stay as they are. What is too old goes.
create or replace function public.member_orbi_facts_put(p_rows jsonb)
returns int language plpgsql security invoker set search_path = public, pg_temp as $$
declare v_patient uuid := public.current_member_patient_id(); v_count int;
begin
  if v_patient is null then raise exception 'not a member session' using errcode = '42501'; end if;
  if jsonb_typeof(p_rows) is distinct from 'array' or jsonb_array_length(p_rows) > 60 then raise exception 'rows must be a list of at most 60' using errcode = '22023'; end if;
  if exists (select 1 from jsonb_array_elements(p_rows) r where coalesce(r ->> 'scope', '') not in ('general','habits') and (r ->> 'period_start')::date not between current_date - 100 and current_date + 1) then
    raise exception 'a period too far away' using errcode = '22023';
  end if;
  insert into public.orbi_contexts as c (patient_id, scope, period_start, facts)
  select v_patient, r ->> 'scope', (r ->> 'period_start')::date, r -> 'facts' from jsonb_array_elements(p_rows) r
  on conflict (patient_id, scope, period_start) do update
    -- What they had forgotten of their habits stays forgotten, whatever is counted.
    set facts = excluded.facts || case when c.scope = 'habits' and c.facts ? 'off' then jsonb_build_object('off', c.facts -> 'off') else '{}' end
    where c.facts is distinct from excluded.facts;
  get diagnostics v_count = row_count;
  delete from public.orbi_contexts c where c.patient_id = v_patient
     and c.period_start < current_date - case c.scope when 'day' then 14 when 'week' then 70 when 'month' then 400 else 100000 end;
  return v_count;
end $$;

-- One note, new or corrected (the same id), or put back after an Undo. `p_replaces`: the one it takes the place of. The oldest leave when there are too many.
create or replace function public.member_orbi_note_put(p_scope text, p_period_start date, p_note jsonb, p_replaces text default null)
returns jsonb language plpgsql security invoker set search_path = public, pg_temp as $$
declare v_patient uuid := public.current_member_patient_id(); v_note jsonb; v_most int := case p_scope when 'general' then 20 when 'month' then 8 else 6 end;
begin
  if v_patient is null then raise exception 'not a member session' using errcode = '42501'; end if;
  if jsonb_typeof(p_note) is distinct from 'object' or coalesce(p_note ->> 'id', '') !~ '^[a-z0-9-]{4,40}$' or char_length(btrim(coalesce(p_note ->> 'text', ''))) not between 2 and 160
     or coalesce(p_note ->> 'kind', '') not in ('goal','taste','schedule','helps','hinders','family','travel','tone','event') or coalesce(p_note ->> 'on', '') !~ '^\d{4}-\d{2}-\d{2}$' then
    raise exception 'not a note' using errcode = '22023';
  end if;
  v_note := jsonb_build_object('id', p_note ->> 'id', 'kind', p_note ->> 'kind', 'text', btrim(p_note ->> 'text'), 'on', p_note ->> 'on');
  if p_scope = 'habits' then raise exception 'a habit is counted, not written' using errcode = '22023'; end if;
  if p_replaces is not null then perform public.member_orbi_note_forget(p_replaces); end if;
  insert into public.orbi_contexts (patient_id, scope, period_start) values (v_patient, p_scope, p_period_start) on conflict (patient_id, scope, period_start) do nothing;
  update public.orbi_contexts c
     set notes = (select coalesce(jsonb_agg(k.n order by k.n ->> 'on', k.o), '[]') from (
                    select e.n, e.o from jsonb_array_elements(c.notes || v_note) with ordinality e(n, o)
                     where not (e.n ->> 'id' = v_note ->> 'id' and e.o <= jsonb_array_length(c.notes)) order by e.n ->> 'on' desc, e.o desc limit v_most) k)
   where c.patient_id = v_patient and c.scope = p_scope and c.period_start = p_period_start;
  return v_note;
end $$;

-- Forgets one note, wherever it stands; answers it, so that an Undo can put it back. Null = there was none.
create or replace function public.member_orbi_note_forget(p_id text)
returns jsonb language plpgsql security invoker set search_path = public, pg_temp as $$
declare v_patient uuid := public.current_member_patient_id(); v_row public.orbi_contexts%rowtype; v_note jsonb;
begin
  if v_patient is null then raise exception 'not a member session' using errcode = '42501'; end if;
  -- A habit: it stays counted and is not used, nor learnt again from the days before today. member_orbi_habit_back() makes it count again.
  if p_id like 'habit:%' then
    update public.orbi_contexts c set facts = jsonb_set(c.facts, '{off}', coalesce(c.facts -> 'off', '{}') || jsonb_build_object(substr(p_id, 7), to_char(public.patient_local_today(v_patient), 'YYYY-MM-DD')))
     where c.patient_id = v_patient and c.scope = 'habits' and exists (select 1 from jsonb_array_elements(coalesce(c.facts -> 'list', '[]')) h where h ->> 'k' = substr(p_id, 7)) returning * into v_row;
    if not found then return null; end if;
    return jsonb_build_object('scope', 'habits', 'period_start', v_row.period_start, 'note', jsonb_build_object('id', p_id, 'kind', 'habit', 'text', substr(p_id, 7), 'on', to_char(current_date, 'YYYY-MM-DD')));
  end if;
  select * into v_row from public.orbi_contexts c where c.patient_id = v_patient and c.notes @> jsonb_build_array(jsonb_build_object('id', p_id)) for update limit 1;
  if not found then return null; end if;
  select n into v_note from jsonb_array_elements(v_row.notes) n where n ->> 'id' = p_id;
  update public.orbi_contexts c set notes = (select coalesce(jsonb_agg(n order by o), '[]') from jsonb_array_elements(c.notes) with ordinality e(n, o) where n ->> 'id' <> p_id) where c.id = v_row.id;
  return jsonb_build_object('scope', v_row.scope, 'period_start', v_row.period_start, 'note', v_note);
end $$;

-- The Undo of a forgotten habit.
create or replace function public.member_orbi_habit_back(p_id text)
returns boolean language plpgsql security invoker set search_path = public, pg_temp as $$
declare v_patient uuid := public.current_member_patient_id();
begin
  if v_patient is null then raise exception 'not a member session' using errcode = '42501'; end if;
  update public.orbi_contexts c set facts = jsonb_set(c.facts, '{off}', coalesce(c.facts -> 'off', '{}') - substr(p_id, 7)) where c.patient_id = v_patient and c.scope = 'habits';
  return found;
end $$;

-- All of it, for good.
create or replace function public.member_orbi_forget_all()
returns int language plpgsql security invoker set search_path = public, pg_temp as $$
declare v_patient uuid := public.current_member_patient_id(); v_count int;
begin
  if v_patient is null then raise exception 'not a member session' using errcode = '42501'; end if;
  delete from public.orbi_contexts c where c.patient_id = v_patient;
  get diagnostics v_count = row_count;
  return v_count;
end $$;

do $$ declare f text; begin
  foreach f in array array['member_orbi_contexts()','member_orbi_facts_put(jsonb)','member_orbi_note_put(text,date,jsonb,text)','member_orbi_note_forget(text)','member_orbi_habit_back(text)','member_orbi_forget_all()'] loop
    execute format('revoke all on function public.%s from public, anon, service_role', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

do $$ begin
  assert (select relrowsecurity from pg_class where oid = 'public.orbi_contexts'::regclass), 'orbi_contexts: RLS off';
  assert not has_table_privilege('anon', 'public.orbi_contexts', 'select') and not has_table_privilege('service_role', 'public.orbi_contexts', 'select'), 'orbi_contexts: somebody else may read';
  -- The database fences the demo account off every new table by itself (`demo_fence`): not counted here.
  assert (select count(*) from pg_policy where polrelid = 'public.orbi_contexts'::regclass and polname <> 'demo_fence') = 5, 'orbi_contexts: policies';
end $$;
