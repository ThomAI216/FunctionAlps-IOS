-- Supplements a member photographs, recognises and tracks themselves. Contract: docs/SUPPLEMENTS_SCAN.md.
--
-- What the practitioner prescribed stays where it is (supplement_plans, member_supplements(), member_log_supplement()): nothing
-- here changes it. The member's own supplements live in two new tables, written by the RPCs below only.
--   member_supplement_items   what they take, as THEY said it, with the product they checked (its composition as jsonb)
--   member_supplement_ticks   one row per item, day and moment taken
-- Every item that is not a prescription also reaches the practitioner's existing review list (patient_substance_candidates),
-- so that interactions are looked at by a person. A row a practitioner has reviewed is never touched again.
-- Nothing here suggests an amount, and no name, line or label is ever written to a log.
--
-- APPLIED to CM OS on 2026-12-22, after a rolled-back dry run (BEGIN … ROLLBACK).
-- Additive and idempotent. Local proof: supabase/tests/supplement_scan_local.sql.
-- The demo-fence event trigger adds its own policy to both tables; the classification rows at the end keep account erasure working.

set local lock_timeout = '5s';

-- ── Tables ────────────────────────────────────────────────────────────────────────────────────────────────────────────

create table if not exists public.member_supplement_items (
  id             uuid primary key default gen_random_uuid(),
  patient_id     uuid not null references public.patients(id) on delete cascade,
  name           text not null check (char_length(name) between 1 and 160),
  brand          text,
  form           text,
  unit           text,
  units          numeric(6,2) check (units is null or units > 0),
  product        jsonb not null check (jsonb_typeof(product) = 'object'),
  barcode        text check (barcode is null or barcode ~ '^[0-9]{8,14}$'),
  moments        text[] not null default array['day']
                   check (cardinality(moments) between 1 and 4 and moments <@ array['morning','noon','evening','bedtime','day']::text[]),
  days_rule      text not null default 'daily',
  days_of_week   smallint[],
  remind         boolean not null default false,
  linked_plan_id uuid references public.supplement_plans(id) on delete set null,
  candidate_id   uuid references public.patient_substance_candidates(id) on delete set null,
  status         text not null default 'active' check (status in ('active','paused','stopped')),
  counted_from   date not null default current_date,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  stopped_at     timestamptz,
  constraint member_supplement_items_days_chk check (
    days_rule in ('daily','alternate','weekdays')
    and (days_rule <> 'weekdays'
         or (days_of_week is not null and cardinality(days_of_week) between 1 and 7
             and days_of_week <@ array[1,2,3,4,5,6,7]::smallint[])))
);

comment on table public.member_supplement_items is
  'Supplements a member added themselves (photo, barcode or typed). Their own words, never a prescription. Written by member_own_supplement_put / _status only.';
comment on column public.member_supplement_items.units is 'How many units the member says they take per moment. Null = they did not say. Never a suggestion.';
comment on column public.member_supplement_items.product is 'The product as the member checked it (SupplementProduct, docs/SUPPLEMENTS_SCAN.md). Amounts are as printed; member_supplement_nutrients converts.';
comment on column public.member_supplement_items.linked_plan_id is 'The prescription this product belongs to: that one keeps its dose, moments, ticks and reminders, and this row is not listed.';
comment on column public.member_supplement_items.counted_from is 'Regularity counts from this day: the day it was added, resumed, or its days or moments changed.';
comment on column public.member_supplement_items.stopped_at is 'When it was last paused or stopped. Null while active.';

create index if not exists member_supplement_items_patient_idx on public.member_supplement_items (patient_id, status);
create index if not exists member_supplement_items_plan_idx on public.member_supplement_items (linked_plan_id) where linked_plan_id is not null;
create index if not exists member_supplement_items_candidate_idx on public.member_supplement_items (candidate_id) where candidate_id is not null;

create table if not exists public.member_supplement_ticks (
  id         uuid primary key default gen_random_uuid(),
  patient_id uuid not null references public.patients(id) on delete cascade,
  item_id    uuid not null references public.member_supplement_items(id) on delete cascade,
  taken_date date not null,
  moment     text not null check (moment in ('morning','noon','evening','bedtime','day')),
  units      numeric(6,2),
  taken_at   timestamptz not null default now(),
  constraint member_supplement_ticks_once unique (item_id, taken_date, moment)
);

comment on table public.member_supplement_ticks is 'One row per own supplement, local day and moment the member ticked as taken. Written by member_own_supplement_log only.';
comment on column public.member_supplement_ticks.units is 'How many units the item said at that time, so that a later change does not rewrite the past.';

create index if not exists member_supplement_ticks_patient_day_idx on public.member_supplement_ticks (patient_id, taken_date);

alter table public.member_supplement_items enable row level security;
alter table public.member_supplement_ticks enable row level security;

do $$
declare t text;
begin
  foreach t in array array['member_supplement_items','member_supplement_ticks'] loop
    if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = t and policyname = t || '_member_self_select') then
      execute format('create policy %I on public.%I for select to authenticated using (patient_id = (select public.current_member_patient_id()))',
                     t || '_member_self_select', t);
    end if;
    if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = t and policyname = t || '_staff_select') then
      execute format('create policy %I on public.%I for select to authenticated using (public.can_access_patient(patient_id))', t || '_staff_select', t);
    end if;
    if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = t and policyname = t || '_service_role_all') then
      execute format('create policy %I on public.%I for all to service_role using (true) with check (true)', t || '_service_role_all', t);
    end if;
    if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = t and policyname = 'experts_excluded') then
      execute format('create policy experts_excluded on public.%I as restrictive for all to authenticated using (not (select public.is_expert_session())) with check (not (select public.is_expert_session()))', t);
    end if;
    execute format('revoke all on public.%I from public, anon, authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
    execute format('grant all on public.%I to service_role', t);
  end loop;
end $$;

-- ── Helpers (not callable from outside: see the grants at the end) ────────────────────────────────────────────────────

-- A text field of the draft: missing or blank = null, not text or too long = refused.
create or replace function public.supplement_draft_text(p_value jsonb, p_field text, p_max integer)
returns text language plpgsql immutable set search_path = public, pg_temp as $$
declare v text;
begin
  if p_value is null or jsonb_typeof(p_value) = 'null' then return null; end if;
  if jsonb_typeof(p_value) <> 'string' then raise exception '% is not text', p_field using errcode = '22023'; end if;
  v := nullif(btrim(regexp_replace(p_value #>> '{}', '[[:cntrl:][:space:]]+', ' ', 'g')), '');
  if char_length(v) > p_max then raise exception '% is too long', p_field using errcode = '22023'; end if;
  return v;
end $$;

-- A number of the draft: missing = null, not a number or out of bounds = refused.
create or replace function public.supplement_draft_number(p_value jsonb, p_field text, p_over numeric, p_max numeric)
returns numeric language plpgsql immutable set search_path = public, pg_temp as $$
declare v numeric;
begin
  if p_value is null or jsonb_typeof(p_value) = 'null' then return null; end if;
  if jsonb_typeof(p_value) <> 'number' then raise exception '% is not a number', p_field using errcode = '22023'; end if;
  v := (p_value #>> '{}')::numeric;
  if v <= p_over or v > p_max then raise exception '% is out of range', p_field using errcode = '22023'; end if;
  return v;
end $$;

-- "Capsules", "softgel", "Kapseln" → capsule. Unknown words stay as they are, so they only equal themselves.
create or replace function public.supplement_unit_word(p_unit text)
returns text language sql immutable set search_path = public, pg_temp as $$
  select case
    when u = '' then null
    when u ~ '^(cap|caps|capsules?|softgels?|gelules?|kapseln?|vcaps?|capsula)$' then 'capsule'
    when u ~ '^(tabs?|tablets?|tabletten?|comprimes?|compress[ae])$' then 'tablet'
    when u ~ '^(drops?|gouttes?|tropfen|gocc[ea])$' then 'drop'
    when u ~ '^(scoops?|messloffel|mesures?|misurin[oi])$' then 'scoop'
    when u ~ '^(sachets?|sticks?|beutel|bustin[ae])$' then 'sachet'
    when u ~ '^(servings?|portions?|portionen|porzion[ei])$' then 'serving'
    when u ~ '^(ml|millilit(er|re)s?)$' then 'ml'
    when u ~ '^(g|grams?|grammes?|gramm)$' then 'g'
    else u end
  from (select translate(lower(btrim(coalesce(p_unit, ''), ' .')), 'éèêàâäöôüû', 'eeeaaaoouu') as u) x;
$$;

-- The amount of one line in the unit of our own nutrient list, or null when it cannot be known. Weights convert; international
-- units only where the factor is certain (D and A; E when the words name the natural or the synthetic form). FDA factors.
create or replace function public.supplement_in_nutrient_unit(p_key text, p_amount numeric, p_unit text, p_words text)
returns numeric language sql stable set search_path = public, pg_temp as $$
  select case
           when n.unit not in ('g','mg','mcg') or p_amount is null then null
           else (x.mcg / case n.unit when 'g' then 1000000 when 'mg' then 1000 else 1 end)
         end
    from public.nb_nutrients n
    cross join lateral (
      select regexp_replace(translate(lower(coalesce(p_unit, '')), 'µμ', 'uu'), '[^a-z]', '', 'g') as u, lower(coalesce(p_words, '')) as w) t
    cross join lateral (select case
        when t.u = 'g' then p_amount * 1000000
        when t.u = 'mg' or (t.u = 'mgne' and p_key = 'niacin_mg') or (t.u in ('mgte','mgate','mgalphate') and p_key = 'vitamin_e_mg') then p_amount * 1000
        when t.u in ('mcg','ug') or (t.u in ('mcgrae','mcgre','ugrae','ugre') and p_key = 'vitamin_a_mcg') then p_amount
        when t.u in ('mcgdfe','ugdfe') and p_key = 'folate_mcg' and t.w ~ '(folic|folsäure|folsaure|folique|folico)' and t.w !~ 'methyl' then p_amount / 1.7
        when t.u in ('iu','ie','ui') and p_key = 'vitamin_d_mcg' then p_amount * 0.025
        when t.u in ('iu','ie','ui') and p_key = 'vitamin_a_mcg' then p_amount * 0.3
        when t.u in ('iu','ie','ui') and p_key = 'vitamin_e_mg' then
          case when t.w ~ '((^|[^a-z])dl[- ]?(α|alpha|tocopher)|all[- ]?rac|synth|sintetic)' then p_amount * 450
               when t.w ~ '((^|[^a-z])d[- ]?(α|alpha|tocopher)|rrr|natur|natür)' then p_amount * 670 end
        end as mcg) x
   where n.key = p_key;
$$;

-- The product of a draft, field by field: only known keys are kept, everything is bounded. A nutrient key we do not have, or
-- whose amount cannot be put in that nutrient's unit, is dropped (the line itself stays).
create or replace function public.supplement_product_clean(p_product jsonb)
returns jsonb language plpgsql stable set search_path = public, pg_temp as $$
declare
  v_facts  jsonb := '[]'::jsonb;
  v_fact   jsonb;
  v_name   text;
  v_form   text;
  v_unit   text;
  v_amount numeric;
  v_key    text;
  v_url    text;
  v_per    text := coalesce(p_product ->> 'per', 'serving');
  v_source text := p_product ->> 'source';
  v_sure   text := coalesce(p_product ->> 'sure', 'check');
begin
  if p_product is null or jsonb_typeof(p_product) <> 'object' then raise exception 'product is missing' using errcode = '22023'; end if;
  if v_per not in ('unit','serving') then raise exception 'per is unknown' using errcode = '22023'; end if;
  if v_source is null or v_source not in ('label','catalogue','nih','open_food_facts','web','typed') then raise exception 'source is unknown' using errcode = '22023'; end if;
  if v_sure not in ('yes','likely','check') then raise exception 'sure is unknown' using errcode = '22023'; end if;
  if supplement_draft_text(p_product -> 'name', 'name', 160) is null then raise exception 'name is missing' using errcode = '22023'; end if;
  v_url := supplement_draft_text(p_product -> 'source_url', 'source_url', 500);
  if v_url is not null and v_url !~ '^https://[^\s<>"]+$' then raise exception 'source_url is not a web address' using errcode = '22023'; end if;

  if p_product ? 'facts' and jsonb_typeof(p_product -> 'facts') not in ('array','null') then raise exception 'facts is not a list' using errcode = '22023'; end if;
  if jsonb_typeof(p_product -> 'facts') = 'array' then
    if jsonb_array_length(p_product -> 'facts') > 80 then raise exception 'too many facts' using errcode = '22023'; end if;
    for v_fact in select value from jsonb_array_elements(p_product -> 'facts') loop
      if jsonb_typeof(v_fact) <> 'object' then raise exception 'a fact is not an object' using errcode = '22023'; end if;
      v_name := supplement_draft_text(v_fact -> 'name', 'fact name', 160);
      if v_name is null then raise exception 'fact name is missing' using errcode = '22023'; end if;
      v_form := supplement_draft_text(v_fact -> 'form', 'fact form', 160);
      v_unit := supplement_draft_text(v_fact -> 'unit', 'fact unit', 24);
      v_amount := supplement_draft_number(v_fact -> 'amount', 'fact amount', 0, 1000000000000);
      v_key := supplement_draft_text(v_fact -> 'nutrient_key', 'nutrient_key', 60);
      if v_key is not null and supplement_in_nutrient_unit(v_key, v_amount, v_unit, concat_ws(' ', v_name, v_form)) is null then v_key := null; end if;
      v_facts := v_facts || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
        'name', v_name, 'form', v_form, 'amount', v_amount, 'unit', v_unit, 'nutrient_key', v_key)));
    end loop;
  end if;

  return jsonb_strip_nulls(jsonb_build_object(
      'ref', coalesce(supplement_draft_text(p_product -> 'ref', 'ref', 160), v_source),
      'name', supplement_draft_text(p_product -> 'name', 'name', 160),
      'brand', supplement_draft_text(p_product -> 'brand', 'brand', 120),
      'form', supplement_draft_text(p_product -> 'form', 'form', 60),
      'unit', supplement_draft_text(p_product -> 'unit', 'unit', 24),
      'per', v_per,
      'units_per_serving', supplement_draft_number(p_product -> 'units_per_serving', 'units_per_serving', 0, 1000),
      'other_ingredients', supplement_draft_text(p_product -> 'other_ingredients', 'other_ingredients', 2000),
      'source', v_source,
      'source_name', supplement_draft_text(p_product -> 'source_name', 'source_name', 120),
      'source_url', v_url,
      'sure', v_sure)) || jsonb_build_object('facts', v_facts);
end $$;

-- The member's words for the practitioner's review list: "2 capsules" · "morning, evening, every other day".
create or replace function public.supplement_item_dose_text(p_item public.member_supplement_items)
returns text language sql immutable set search_path = public, pg_temp as $$
  select case when p_item.units is null then null
              else trim_scale(p_item.units)::text
                   || coalesce(' ' || p_item.unit || case when p_item.units <> 1 and p_item.unit ~ '^(capsule|tablet|drop|scoop|sachet|serving|spray)$' then 's' else '' end, '') end;
$$;

create or replace function public.supplement_item_frequency_text(p_item public.member_supplement_items)
returns text language sql immutable set search_path = public, pg_temp as $$
  select concat_ws(', ',
    (select string_agg(case m when 'noon' then 'midday' when 'day' then 'once a day, any time' else m end, ', '
                       order by array_position(array['morning','noon','evening','bedtime','day'], m)) from unnest(p_item.moments) m),
    case p_item.days_rule
      when 'alternate' then 'every other day'
      when 'weekdays' then 'on ' || (select string_agg((array['Mon','Tue','Wed','Thu','Fri','Sat','Sun'])[d], ', ' order by d) from unnest(p_item.days_of_week) d)
    end);
$$;

-- Puts an item on the practitioner's review list. A row still pending follows the item; a reviewed one is never touched: when
-- the name or the amount has changed since, a new pending row is added. Whatever goes wrong here, the member's save stands.
create or replace function public.supplement_item_to_review(p_item uuid)
returns void language plpgsql volatile set search_path = public, pg_temp as $$
declare
  v_item    public.member_supplement_items%rowtype;
  v_name    text;
  v_dose    text;
  v_often   text;
  v_hash    text;
  v_excerpt text;
  v_id      uuid;
begin
  select * into v_item from member_supplement_items where id = p_item;
  if not found or v_item.linked_plan_id is not null then return; end if;

  v_name := left(case when v_item.brand is null or position(lower(v_item.brand) in lower(v_item.name)) > 0 then v_item.name
                      else v_item.brand || ' ' || v_item.name end, 200);
  v_dose := supplement_item_dose_text(v_item);
  v_often := supplement_item_frequency_text(v_item);
  -- Built like dedupeHash() in the clinical dashboard (source | source key | name | dose, sha256, 32 characters).
  v_hash := left(encode(sha256(convert_to(concat_ws('|', 'app_onboarding', 'supplement_scan:' || v_item.id,
              btrim(regexp_replace(lower(v_name), '[^[:alnum:]]+', ' ', 'g')), lower(replace(coalesce(v_dose, ''), ' ', ''))), 'UTF8')), 'hex'), 32);
  select left(string_agg(concat_ws(' ', f ->> 'name', '(' || (f ->> 'form') || ')', f ->> 'amount', f ->> 'unit'), '; ')
              || case when v_item.product ->> 'per' = 'unit' then ' (per ' || coalesce(v_item.unit, 'unit') || ')' else ' (per serving)' end, 500)
    into v_excerpt from jsonb_array_elements(v_item.product -> 'facts') f;

  begin
    update patient_substance_candidates
       set raw_name = v_name, dose = v_dose, frequency = v_often, source_excerpt = coalesce(v_excerpt, v_name), dedupe_hash = v_hash,
           status_guess = case when v_item.status = 'stopped' then 'past' else 'current' end,
           kind_guess = case when v_item.product ->> 'sure' = 'check' then 'unknown' else 'supplement' end
     where id = v_item.candidate_id and patient_id = v_item.patient_id and review_status = 'pending'
    returning id into v_id;

    -- Reviewed, and the member now only stopped or paused it: nothing new to look at.
    if v_id is null and v_item.status = 'active' then
      insert into patient_substance_candidates
        (patient_id, source_type, source_ref, source_excerpt, kind_guess, raw_name, dose, frequency, status_guess, confidence, review_status, dedupe_hash)
      values
        (v_item.patient_id, 'app_onboarding',
         jsonb_strip_nulls(jsonb_build_object('via', 'supplement_scan', 'item_id', v_item.id, 'product_ref', v_item.product ->> 'ref',
                                              'composition_source', v_item.product ->> 'source', 'barcode', v_item.barcode)),
         coalesce(v_excerpt, v_name), case when v_item.product ->> 'sure' = 'check' then 'unknown' else 'supplement' end,
         v_name, v_dose, v_often, 'current', case v_item.product ->> 'sure' when 'yes' then 1 when 'likely' then 0.8 else 0.5 end, 'pending', v_hash)
      on conflict (patient_id, dedupe_hash) do nothing
      returning id into v_id;
      if v_id is not null then update member_supplement_items set candidate_id = v_id where id = v_item.id; end if;
    end if;
  exception when others then
    -- The code only: a message could carry the name.
    raise warning 'supplement_scan: item not sent to review (%)', sqlstate;
  end;
end $$;

-- How regularly an own item was taken: the shape and the bands of supplement_observance(), on the member's own ticks. Days
-- before `counted_from` and after a pause are not due; today only counts once taken.
create or replace function public.supplement_item_observance(p_item public.member_supplement_items, p_today date, p_days integer default 14)
returns jsonb language sql stable set search_path = public, pg_temp as $$
  with days as (
    select d::date as day,
           supplement_plan_is_due(p_item.days_rule, p_item.days_of_week, p_item.counted_from, d::date)
             and (p_item.stopped_at is null or d::date <= (p_item.stopped_at at time zone 'Europe/Zurich')::date) as due,
           d::date = p_today or coalesce(d::date = (p_item.stopped_at at time zone 'Europe/Zurich')::date, false) as open_day
      from generate_series(p_today - (p_days - 1), p_today, interval '1 day') d),
  marks as (
    select days.day, days.due, days.open_day, m.moment, m.pos,
           exists (select 1 from member_supplement_ticks t where t.item_id = p_item.id and t.taken_date = days.day and t.moment = m.moment) as taken
      from days cross join unnest(p_item.moments) with ordinality m(moment, pos)),
  counts as (
    select coalesce(count(*) filter (where due and (taken or not open_day)), 0)::int as due,
           coalesce(count(*) filter (where due and taken), 0)::int as taken from marks),
  pct as (select due, taken, case when due > 0 then round(taken::numeric / due, 4) end as pct from counts)
  select jsonb_build_object(
    'days', p_days, 'due', pct.due, 'taken', pct.taken, 'pct', pct.pct,
    'band', case when pct.pct is null then null when pct.pct * 14 < 5 then 'red' when pct.pct * 14 < 8 then 'orange'
                 when pct.pct * 14 < 12 then 'blue' else 'green' end,
    'strip', (select jsonb_agg(s.row order by s.day) from (
        select day, jsonb_build_object('date', day, 'due', bool_and(due), 'today', day = p_today,
                 'moments', jsonb_agg(jsonb_build_object('moment', moment, 'taken', taken) order by pos)) as row
          from marks group by day) s))
    from pct;
$$;

-- ── What the app calls ────────────────────────────────────────────────────────────────────────────────────────────────

-- The member's own supplements, in the row shape of member_supplements(). A linked item is left out: its prescription is listed.
create or replace function public.member_own_supplements()
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  v_patient uuid := public.current_member_patient_id();
  v_today   date;
begin
  if v_patient is null then raise exception 'not a member session' using errcode = '42501'; end if;
  v_today := patient_local_today(v_patient);
  return (
    select coalesce(jsonb_agg(
      jsonb_build_object(
        'id', 'own:' || i.id, 'care_plan_item_id', null, 'name', i.name, 'dose_text', null,
        'units_per_moment', trim_scale(i.units), 'unit', i.unit, 'moments', to_jsonb(i.moments), 'days_rule', i.days_rule, 'days_of_week', to_jsonb(i.days_of_week),
        'due_today', i.status = 'active' and supplement_plan_is_due(i.days_rule, i.days_of_week, i.counted_from, v_today),
        'how_to_take', null, 'why', null, 'status', i.status, 'since', (i.created_at at time zone 'Europe/Zurich')::date, 'prescriber_name', null,
        'client_share', '{"brand": true, "composition": true, "price": true, "learn_more": true}'::jsonb,
        'brand_label', i.brand, 'product_url', i.product ->> 'source_url', 'link_checked_at', null,
        'today', (select jsonb_agg(jsonb_build_object('moment', m.moment, 'taken', t.id is not null, 'taken_at', t.taken_at) order by m.pos)
                    from unnest(i.moments) with ordinality m(moment, pos)
                    left join member_supplement_ticks t on t.item_id = i.id and t.taken_date = v_today and t.moment = m.moment),
        'observance', supplement_item_observance(i, v_today))
      || jsonb_build_object(
        'what_it_does', e.what, 'body_areas', to_jsonb(e.areas),
        'composition', (select jsonb_agg(jsonb_build_object('label', (f.value ->> 'name') || coalesce(' (' || (f.value ->> 'form') || ')', ''),
                                                            'amount', f.value -> 'amount', 'unit', f.value ->> 'unit') order by f.ordinality)
                          from jsonb_array_elements(i.product -> 'facts') with ordinality f),
        'price_text', null, 'price_checked_at', null, 'pack_text', null, 'image_url', null, 'learn_more_url', null,
        'source', 'own', 'remind', i.remind, 'product', i.product, 'linked_plan_id', i.linked_plan_id)
      order by array_position(array['morning','noon','evening','bedtime','day'], i.moments[1]), lower(i.name), i.created_at), '[]'::jsonb)
      from member_supplement_items i
      -- Words about what it does: only the practice's approved text, and only for a product of our own catalogue.
      left join lateral (
        select nullif(btrim(s.client_what_it_does), '') as what, case when cardinality(s.client_body_areas) > 0 then s.client_body_areas end as areas
          from substance_entities s
         where i.product ->> 'ref' ~ '^catalogue:[0-9a-f-]{36}$' and s.id::text = substr(i.product ->> 'ref', 11)
           and s.client_text_status = 'approved') e on true
     where i.patient_id = v_patient and i.linked_plan_id is null and i.status in ('active','paused'));
end $$;

-- Adds (p_id null) or changes one. The draft says everything: what it leaves out is taken away. p_draft has a default only
-- because PostgreSQL asks for one after p_id.
create or replace function public.member_own_supplement_put(p_id uuid default null, p_draft jsonb default null)
returns jsonb language plpgsql volatile security definer set search_path = public, pg_temp as $$
declare
  v_patient uuid := public.current_member_patient_id();
  v_today   date;
  v_old     public.member_supplement_items%rowtype;
  v_product jsonb;
  v_units   numeric;
  v_moments text[];
  v_rule    text;
  v_days    smallint[];
  v_plan    uuid;
  v_remind  boolean;
  v_barcode text;
  v_id      uuid;
begin
  if v_patient is null then raise exception 'not a member session' using errcode = '42501'; end if;
  if p_draft is null or jsonb_typeof(p_draft) <> 'object' then raise exception 'draft is missing' using errcode = '22023'; end if;
  if pg_column_size(p_draft) > 65536 then raise exception 'draft is too large' using errcode = '22023'; end if;
  v_today := patient_local_today(v_patient);

  v_product := supplement_product_clean(p_draft -> 'product');
  v_units := round(supplement_draft_number(p_draft -> 'units', 'units', 0, 1000), 2);
  if v_units = 0 then raise exception 'units is out of range' using errcode = '22023'; end if;

  if p_draft ? 'moments' and jsonb_typeof(p_draft -> 'moments') not in ('array','null') then raise exception 'moments is not a list' using errcode = '22023'; end if;
  if jsonb_typeof(p_draft -> 'moments') = 'array' then
    select array_agg(m order by array_position(array['morning','noon','evening','bedtime','day'], m)) into v_moments
      from (select distinct value as m from jsonb_array_elements_text(p_draft -> 'moments')) x;
    if exists (select 1 from unnest(v_moments) m where m is null or m not in ('morning','noon','evening','bedtime','day')) then
      raise exception 'a moment is unknown' using errcode = '22023';
    end if;
    -- "Any time" next to a real moment says nothing more.
    if cardinality(v_moments) > 1 then v_moments := array_remove(v_moments, 'day'); end if;
  end if;
  v_moments := coalesce(v_moments, array['day']);

  v_rule := coalesce(supplement_draft_text(p_draft -> 'days_rule', 'days_rule', 20), 'daily');
  if v_rule not in ('daily','alternate','weekdays') then raise exception 'days_rule is unknown' using errcode = '22023'; end if;
  if v_rule = 'weekdays' then
    if jsonb_typeof(p_draft -> 'days_of_week') is distinct from 'array' then raise exception 'days_of_week is missing' using errcode = '22023'; end if;
    if exists (select 1 from jsonb_array_elements_text(p_draft -> 'days_of_week') where value is null or value !~ '^[1-7]$') then
      raise exception 'a weekday is out of range' using errcode = '22023';
    end if;
    select array_agg(d order by d) into v_days from (select distinct value::smallint as d from jsonb_array_elements_text(p_draft -> 'days_of_week')) x;
    if v_days is null then raise exception 'days_of_week is missing' using errcode = '22023'; end if;
  end if;

  if p_draft ? 'remind' and jsonb_typeof(p_draft -> 'remind') not in ('boolean','null') then raise exception 'remind is not true or false' using errcode = '22023'; end if;
  v_remind := coalesce((p_draft ->> 'remind')::boolean, false);

  if supplement_draft_text(p_draft -> 'plan_id', 'plan_id', 40) is not null then
    begin
      v_plan := (p_draft ->> 'plan_id')::uuid;
    exception when invalid_text_representation then
      raise exception 'plan_id is not an id' using errcode = '22023';
    end;
    if not exists (select 1 from supplement_plans p where p.id = v_plan and p.patient_id = v_patient and p.status in ('active','paused')
                      and supplement_plan_is_shared(p.care_plan_item_id)) then
      raise exception 'prescription not found' using errcode = 'P0002';
    end if;
    -- The prescription has its own reminder.
    v_remind := false;
  end if;

  v_barcode := coalesce(supplement_draft_text(p_draft -> 'barcode', 'barcode', 40), substring(v_product ->> 'ref' from '^(?:off|barcode):([0-9]{8,14})$'));
  if v_barcode !~ '^[0-9]{8,14}$' then raise exception 'barcode is not a barcode' using errcode = '22023'; end if;

  -- One save at a time per member: the limit and the double tap below are checked against what is really there.
  perform pg_advisory_xact_lock(hashtext('member_supplement_items'), hashtext(v_patient::text));

  if p_id is null then
    -- The same draft sent twice (a lost answer, a double tap) is one supplement.
    select id into v_id from member_supplement_items
     where patient_id = v_patient and status = 'active' and product = v_product and units is not distinct from v_units and moments = v_moments
       and days_rule = v_rule and days_of_week is not distinct from v_days and linked_plan_id is not distinct from v_plan and remind = v_remind
     limit 1;
    if v_id is not null then return jsonb_build_object('id', 'own:' || v_id); end if;
    if (select count(*) from member_supplement_items where patient_id = v_patient and status = 'active') >= 40
       or (select count(*) from member_supplement_items where patient_id = v_patient) >= 400 then
      raise exception 'too many supplements' using errcode = '22023';
    end if;
    insert into member_supplement_items
      (patient_id, name, brand, form, unit, units, product, barcode, moments, days_rule, days_of_week, remind, linked_plan_id, counted_from)
    values
      (v_patient, v_product ->> 'name', v_product ->> 'brand', v_product ->> 'form', v_product ->> 'unit', v_units, v_product, v_barcode,
       v_moments, v_rule, v_days, v_remind, v_plan, v_today)
    returning id into v_id;
  else
    select * into v_old from member_supplement_items where id = p_id and patient_id = v_patient and status in ('active','paused') for update;
    if not found then raise exception 'supplement not found' using errcode = 'P0002'; end if;
    v_id := v_old.id;
    update member_supplement_items
       set name = v_product ->> 'name', brand = v_product ->> 'brand', form = v_product ->> 'form', unit = v_product ->> 'unit', units = v_units,
           product = v_product, barcode = coalesce(v_barcode, v_old.barcode), moments = v_moments, days_rule = v_rule, days_of_week = v_days,
           remind = v_remind, linked_plan_id = v_plan, updated_at = now(),
           -- Another rhythm: the old days would all read as missed.
           counted_from = case when (v_moments, v_rule, v_days, v_plan) is distinct from (v_old.moments, v_old.days_rule, v_old.days_of_week, v_old.linked_plan_id)
                               then v_today else v_old.counted_from end
     where id = v_id;
    -- Today follows the change: a tick on a moment that is gone would be counted but never seen.
    delete from member_supplement_ticks where item_id = v_id and taken_date = v_today and v_plan is null and moment <> all (v_moments);
    if v_units is distinct from v_old.units then
      update member_supplement_ticks set units = v_units where item_id = v_id and taken_date = v_today;
    end if;
  end if;

  -- One product per prescription: a new scan of it replaces the earlier one.
  if v_plan is not null then
    update member_supplement_items set status = 'stopped', stopped_at = now(), updated_at = now()
     where patient_id = v_patient and linked_plan_id = v_plan and id <> v_id and status <> 'stopped';
  end if;

  perform supplement_item_to_review(v_id);
  return jsonb_build_object('id', 'own:' || v_id);
end $$;

create or replace function public.member_own_supplement_status(p_id uuid, p_status text)
returns jsonb language plpgsql volatile security definer set search_path = public, pg_temp as $$
declare
  v_patient uuid := public.current_member_patient_id();
  v_old     public.member_supplement_items%rowtype;
begin
  if v_patient is null then raise exception 'not a member session' using errcode = '42501'; end if;
  if p_status is null or p_status not in ('active','paused','stopped') then raise exception 'status is unknown' using errcode = '22023'; end if;
  perform pg_advisory_xact_lock(hashtext('member_supplement_items'), hashtext(v_patient::text));
  select * into v_old from member_supplement_items where id = p_id and patient_id = v_patient for update;
  if not found then raise exception 'supplement not found' using errcode = 'P0002'; end if;

  if v_old.status is distinct from p_status then
    if p_status = 'active' and (select count(*) from member_supplement_items where patient_id = v_patient and status = 'active') >= 40 then
      raise exception 'too many supplements' using errcode = '22023';
    end if;
    update member_supplement_items
       set status = p_status, updated_at = now(),
           stopped_at = case when p_status = 'active' then null when v_old.status = 'active' then now() else v_old.stopped_at end,
           counted_from = case when p_status = 'active' then patient_local_today(v_patient) else v_old.counted_from end
     where id = v_old.id;
    perform supplement_item_to_review(v_old.id);
  end if;
  return jsonb_build_object('id', 'own:' || v_old.id, 'status', p_status);
end $$;

-- "Taken" / "Not taken" for today or yesterday, like member_log_supplement(). Idempotent.
create or replace function public.member_own_supplement_log(p_id uuid, p_moment text, p_taken boolean, p_day date default null)
returns jsonb language plpgsql volatile security definer set search_path = public, pg_temp as $$
declare
  v_patient uuid := public.current_member_patient_id();
  v_item    public.member_supplement_items%rowtype;
  v_today   date;
  v_day     date;
  v_moment  text := coalesce(nullif(btrim(p_moment), ''), 'day');
  v_taken   boolean := coalesce(p_taken, true);
begin
  if v_patient is null then raise exception 'not a member session' using errcode = '42501'; end if;
  -- A linked item is ticked on its prescription.
  select * into v_item from member_supplement_items where id = p_id and patient_id = v_patient and status = 'active' and linked_plan_id is null;
  if not found then raise exception 'supplement not found' using errcode = 'P0002'; end if;
  if v_moment <> all (v_item.moments) then raise exception 'this moment is not one of its moments' using errcode = '22023'; end if;
  v_today := patient_local_today(v_patient);
  v_day := coalesce(p_day, v_today);
  if v_day < v_today - 1 or v_day > v_today then raise exception 'only today or yesterday can be logged' using errcode = '22023'; end if;

  if v_taken then
    insert into member_supplement_ticks (patient_id, item_id, taken_date, moment, units) values (v_patient, v_item.id, v_day, v_moment, v_item.units)
    on conflict (item_id, taken_date, moment) do nothing;
  else
    delete from member_supplement_ticks where item_id = v_item.id and taken_date = v_day and moment = v_moment;
  end if;
  return jsonb_build_object('id', 'own:' || v_item.id, 'day', v_day, 'moment', v_moment, 'taken', v_taken);
end $$;

-- What the ticked supplements brought, per day. Own items: their ticks × the units the member said. A linked item: the ticks of
-- its prescription × units_per_moment, from the day the member added the product. Left out, never guessed: unknown units, units
-- that differ (drops against capsules), lines without a nutrient, amounts that do not convert. A day without anything is absent.
create or replace function public.member_supplement_nutrients(p_from date, p_to date)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  v_patient uuid := public.current_member_patient_id();
begin
  if v_patient is null then raise exception 'not a member session' using errcode = '42501'; end if;
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 30 then raise exception 'ask for 1 to 31 days' using errcode = '22023'; end if;
  return (
    with items as (
      select i.*, coalesce(supplement_unit_word(i.unit), case when i.product ->> 'per' = 'serving' then 'serving' end) as unit_word,
             (i.created_at at time zone 'Europe/Zurich')::date as first_day, (i.stopped_at at time zone 'Europe/Zurich')::date as last_day
        from member_supplement_items i where i.patient_id = v_patient),
    plan_days as (
      -- A whole-day log ('day') stands for every moment of the prescription, as in supplement_observance().
      select l.supplement_plan_id as plan_id, l.taken_date as day, supplement_unit_word(p.unit) as unit_word,
             p.units_per_moment * case when bool_or(l.moment = 'day') then coalesce(cardinality(p.moments), 1) else count(*) end as units
        from supplement_logs l join supplement_plans p on p.id = l.supplement_plan_id
       where p.patient_id = v_patient and l.taken_date between p_from and p_to and l.taken_status = 'taken'
       group by l.supplement_plan_id, l.taken_date, p.unit, p.units_per_moment, p.moments),
    doses as (
      select t.taken_date as day, i.id, i.name, i.product, sum(coalesce(t.units, i.units)) as units, i.unit_word
        from member_supplement_ticks t join items i on i.id = t.item_id
       where t.taken_date between p_from and p_to
         -- Ticked on both before it was linked: once is enough.
         and not exists (select 1 from plan_days d where d.plan_id = i.linked_plan_id and d.day = t.taken_date)
       group by t.taken_date, i.id, i.name, i.product, i.unit_word
      union all
      select d.day, x.id, x.name, x.product, d.units, x.unit_word
        from plan_days d
        cross join lateral (
          -- The product they had that day: the latest one linked to this prescription.
          select i.* from items i
           where i.linked_plan_id = d.plan_id and i.first_day <= d.day and (i.status <> 'stopped' or d.day <= i.last_day)
           order by i.created_at desc limit 1) x
       where d.unit_word = x.unit_word),
    factors as (
      select d.day, d.id, d.name, d.product,
             case when d.product ->> 'per' = 'unit' then d.units
                  when (d.product ->> 'units_per_serving')::numeric > 0 and d.unit_word <> 'serving' then d.units / (d.product ->> 'units_per_serving')::numeric
                  when d.unit_word = 'serving' then d.units end as times
        from doses d),
    lines as (
      select f.day, f.id, f.name, l.value ->> 'nutrient_key' as key,
             f.times * supplement_in_nutrient_unit(l.value ->> 'nutrient_key', (l.value ->> 'amount')::numeric, l.value ->> 'unit',
                                                   concat_ws(' ', l.value ->> 'name', l.value ->> 'form')) as amount
        from factors f cross join lateral jsonb_array_elements(f.product -> 'facts') l
       where f.times is not null and l.value ? 'nutrient_key'),
    all_lines as (
      select * from lines where amount > 0
      union all
      -- Omega-3 in total, when the label only gives its parts: their sum, as nb_nutrients defines it.
      select a.day, a.id, a.name, 'omega3_total_g', sum(a.amount) from lines a
       where a.key in ('ala_g','sda_g','epa_g','dpa_g','dha_g') and a.amount > 0
         and not exists (select 1 from lines b where b.id = a.id and b.day = a.day and b.key = 'omega3_total_g' and b.amount > 0)
       group by a.day, a.id, a.name),
    per_nutrient as (
      select a.day, n.key, n.unit, n.sort_order, trim_scale(round(sum(a.amount), 6)) as amount, to_jsonb(array_agg(distinct a.name)) as names
        from all_lines a join nb_nutrients n on n.key = a.key
       group by a.day, n.key, n.unit, n.sort_order)
    select coalesce(jsonb_agg(jsonb_build_object('day', x.day, 'nutrients', x.nutrients) order by x.day), '[]'::jsonb)
      from (select day, jsonb_agg(jsonb_build_object('key', key, 'amount', amount, 'unit', unit, 'from', names) order by sort_order, key) as nutrients
              from per_nutrient group by day) x);
end $$;

-- The words of a name, for matching: lower case, no accents, no punctuation.
create or replace function public.supplement_words(p_text text)
returns text[] language sql immutable set search_path = public, pg_temp as $$
  select coalesce(array_agg(distinct w), '{}')
    from regexp_split_to_table(translate(lower(coalesce(p_text, '')), 'àáâäãåçèéêëìíîïñòóôöõùúûü', 'aaaaaaceeeeiiiinooooouuuu'), '[^a-z0-9]+') w
   where w <> '' and w not in ('de','du','des','la','le','et','mit','und','the','of','with','and','a','e','con','di') or w in ('a','e') and p_text ~* 'vitamin';
$$;

-- Our own verified products as [SupplementProduct], best match first. No price, no internal note. `amount_basis` on a line says what
-- the amount is of (elemental, compound, unknown); supplement-identify reads it to match nutrients and takes it off.
create or replace function public.member_supplement_catalogue(p_query text, p_limit integer default 5)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  v_words text[] := public.supplement_words(left(p_query, 200));
begin
  if public.current_member_patient_id() is null then raise exception 'not a member session' using errcode = '42501'; end if;
  if cardinality(v_words) = 0 then return '[]'::jsonb; end if;
  return (
    with products as (
      select e.id, e.canonical_name as name, m.name as brand, supplement_words(e.canonical_name) as name_words,
             supplement_words(concat_ws(' ', e.canonical_name, e.trademark, e.form_label, m.name,
               (select string_agg(a.alias, ' ') from substance_aliases a where a.entity_id = e.id))) as all_words
        from substance_entities e left join manufacturers m on m.id = e.manufacturer_id
       where e.kind = 'supplement_product' and e.status = 'verified'),
    scored as (
      select p.*, (select count(*) from unnest(v_words) q where exists (select 1 from unnest(p.all_words) w where w = q or (char_length(q) >= 3 and starts_with(w, q))))::numeric
                    / cardinality(v_words) as asked,
             (select count(*) from unnest(p.name_words) w where w = any (v_words))::numeric / greatest(cardinality(p.name_words), 1) as named
        from products p),
    best as (select * from scored where asked >= 0.5 or (named = 1 and cardinality(name_words) > 1) order by asked + named desc, name limit least(greatest(coalesce(p_limit, 5), 1), 10)),
    lines as (
      select b.id, i.*, regexp_match(lower(btrim(i.per_serving)), '^(?:per |pro |par )?([0-9]{1,3})\s*([a-zéäöü]+)') as serving
        from best b join product_ingredients i on i.product_entity_id = b.id
       where i.label_text !~* '^\s*(calories?|energy|serving size|servings? per)\y'),
    servings as (
      -- One size for the whole label, in units; anything else stays "per serving".
      select l.product_entity_id as id, min(l.serving[1]::numeric) as n, min(supplement_unit_word(l.serving[2])) as unit
        from lines l group by l.product_entity_id
      having count(*) = count(l.serving) and count(distinct (l.serving[1], supplement_unit_word(l.serving[2]))) = 1 and min(l.serving[1]::numeric) > 0
         and min(supplement_unit_word(l.serving[2])) in ('capsule','tablet','drop','scoop','sachet','ml','g'))
    select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
             'ref', 'catalogue:' || b.id, 'name', b.name, 'brand', b.brand, 'unit', s.unit,
             'per', case when s.n is null then 'serving' else 'unit' end, 'units_per_serving', s.n,
             'source', 'catalogue', 'sure', 'likely'))
             || jsonb_build_object('facts', coalesce((
                  select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
                           'name', l.label_text, 'amount', trim_scale(round(l.amount_value / coalesce(s.n, 1), 6)), 'unit', case when l.amount_value is not null then l.amount_unit end,
                           'amount_basis', case when l.is_proprietary_blend then 'compound' else l.amount_basis end)) order by l.sort)
                    from lines l where l.product_entity_id = b.id), '[]'::jsonb))
             order by b.asked + b.named desc, b.name), '[]'::jsonb)
      from best b left join servings s on s.id = b.id);
end $$;

-- ── Grants ────────────────────────────────────────────────────────────────────────────────────────────────────────────

do $$
declare f text;
begin
  -- Supabase grants every new function to anon and authenticated by default: taken away by name.
  foreach f in array array[
    'supplement_draft_text(jsonb, text, integer)', 'supplement_draft_number(jsonb, text, numeric, numeric)', 'supplement_unit_word(text)',
    'supplement_in_nutrient_unit(text, numeric, text, text)', 'supplement_product_clean(jsonb)',
    'supplement_item_dose_text(public.member_supplement_items)', 'supplement_item_frequency_text(public.member_supplement_items)',
    'supplement_item_to_review(uuid)', 'supplement_item_observance(public.member_supplement_items, date, integer)', 'supplement_words(text)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
  end loop;
  foreach f in array array[
    'member_own_supplements()', 'member_own_supplement_put(uuid, jsonb)', 'member_own_supplement_status(uuid, text)',
    'member_own_supplement_log(uuid, text, boolean, date)', 'member_supplement_nutrients(date, date)', 'member_supplement_catalogue(text, integer)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

-- ── Account erasure ───────────────────────────────────────────────────────────────────────────────────────────────────
-- Without these rows member_self_erase refuses to run. What the member produced in the app is deleted with the account; the
-- review-list row stays part of the clinical file, as patient_substance_candidates already is.
insert into public.member_data_classification (table_name, patient_column, data_class, rationale, classified_by, classified_at)
values
  ('member_supplement_items', 'patient_id', 'operational', 'Supplements the member added in the app. Deleted at member erasure.', 'migration 20261222120000_supplement_scan', now()),
  ('member_supplement_ticks', 'patient_id', 'operational', 'Ticks of the member''s own supplements. Deleted at member erasure.', 'migration 20261222120000_supplement_scan', now())
on conflict (table_name) do nothing;
