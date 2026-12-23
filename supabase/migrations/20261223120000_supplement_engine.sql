-- The supplements engine: what a web search finds, what waits for a person of the practice, what the practice learns.
-- Contract: docs/SUPPLEMENTS_ENGINE.md. Builds on 20261222120000_supplement_scan.sql, whose rules stay.
--
-- ADDITIVE and IDEMPOTENT. Run it in ONE transaction, after a rolled-back dry run. Local proof: supabase/tests/supplement_engine_local.sql.
-- Five existing functions are replaced from their live text, signatures unchanged: supplement_unit_word, member_supplement_catalogue,
-- member_own_supplements, member_own_supplement_put, member_ai_take. Columns are added to member_supplement_items, product_images,
-- product_ingredients.
--
--  1 tables, rights      4 the bank's product      7 the member's day, effect, tips     10 the daily allowance
--  2 small helpers       5 a lookup, start to end  8 what the practice learns           11 pictures
--  3 compounds, effect   6 the member's own items  9 the practice decides               12 rights on functions, nightly run
--
-- No person in supplement_lookups: the link is on the member's side (member_supplement_items.lookup_id). None of the new tables points
-- at a patient, so member_data_classification needs no new row. A member reads none of them: only the functions below, which give
-- pack facts at once, and anything about effect, moment or timing only from a row a person approved.
set local lock_timeout = '5s';

-- ══ 1. Tables, rights ═══════════════════════════════════════════════════════════════════════════
create table if not exists public.supplement_lookups (
  id          uuid primary key default gen_random_uuid(),
  key         text not null check (char_length(key) between 1 and 300),
  query       text check (char_length(query) <= 200),
  brand       text check (char_length(brand) <= 120),
  barcode     text check (barcode ~ '^[0-9]{8,14}$'),
  locale      text check (char_length(locale) <= 16),
  status      text not null default 'queued' check (status in ('queued','searching','reading','done','not_found','failed')),
  entity_id   uuid references public.substance_entities(id) on delete set null,
  product     jsonb,
  sources     jsonb not null default '[]' check (jsonb_typeof(sources) = 'array'),
  asked       integer not null default 1,
  spent       jsonb not null default '{}',
  error       text check (char_length(error) <= 200),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  finished_at timestamptz
);
comment on table public.supplement_lookups is
  'One web search for a supplement product. Holds NO person: no patient, no user, and none may be added; members'' items point here instead. Members read it through member_supplement_lookup() only. `asked` = how often it was asked for, `spent` = searches and tokens.';
create unique index if not exists supplement_lookups_one_open on public.supplement_lookups (key) where status in ('queued','searching','reading');
create index if not exists supplement_lookups_key_idx on public.supplement_lookups (key, created_at desc);
create index if not exists supplement_lookups_entity_idx on public.supplement_lookups (entity_id) where entity_id is not null;
create index if not exists supplement_lookups_day_idx on public.supplement_lookups (created_at);

create table if not exists public.supplement_use_profiles (
  entity_id         uuid primary key references public.substance_entities(id) on delete cascade,
  form              text check (form in ('capsule','tablet','softgel','powder','drops','liquid','gummy','sachet','spray','other')),
  taken_as          text check (taken_as in ('swallow','water','food','tongue','other')),
  temperature       text check (temperature in ('any','cold','warm','hot')),
  rhythm            text check (rhythm in ('daily','occasional','around_training')),
  best_moments      text[] not null default '{}' check (best_moments <@ array['morning','noon','evening','bedtime','before_training','after_training']::text[]),
  with_food         boolean,
  other_ingredients text,
  barcodes          text[] not null default '{}',
  sources           jsonb not null default '[]' check (jsonb_typeof(sources) = 'array'),
  status            text not null default 'ai_draft' check (status in ('ai_draft','approved','rejected')),
  approved_by       uuid references public.users(id) on delete set null,
  approved_at       timestamptz,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now()
);
comment on table public.supplement_use_profiles is
  'How a product is used. form, taken_as, temperature, rhythm, other_ingredients, barcodes: from the pack, shown at once. best_moments and with_food: only once status = approved. Never an amount.';

create table if not exists public.supplement_timings (
  key               text primary key check (key ~ '^[a-z0-9_]{2,60}$'),
  name_en           text not null,
  name_fr           text not null,
  aliases           text[] not null default '{}',
  kind              text not null check (kind in ('felt','builds','steady')),
  starts_min        integer check (starts_min between 0 and 2880),
  peaks_min         integer check (peaks_min between 0 and 2880),
  ends_min          integer check (ends_min between 0 and 2880),
  -- The longest gap a study tested, when the effect may well last longer: the app then says "at least until" (owner's rule, caffeine).
  ends_is_floor boolean not null default false,
  half_life_low_min integer check (half_life_low_min > 0),
  half_life_high_min integer check (half_life_high_min >= half_life_low_min),
  best_moments      text[] not null default '{}' check (best_moments <@ array['morning','noon','evening','bedtime','before_training','after_training']::text[]),
  with_food         boolean,
  empty_stomach     boolean not null default false,
  hours_before_bed  numeric(4,1) check (hours_before_bed between 0 and 24),
  why_en            text,
  why_fr            text,
  caution_en        text check (char_length(caution_en) <= 300),
  caution_fr        text check (char_length(caution_fr) <= 300),
  sources           jsonb not null default '[]' check (jsonb_typeof(sources) = 'array'),
  status            text not null default 'ai_draft' check (status in ('ai_draft','approved','rejected')),
  approved_by       uuid references public.users(id) on delete set null,
  approved_at       timestamptz,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  constraint supplement_timings_course check (starts_min <= peaks_min and peaks_min <= ends_min and starts_min <= ends_min),
  constraint supplement_timings_stomach check (not (empty_stomach and coalesce(with_food, false))),
  constraint supplement_timings_felt check (status <> 'approved' or kind <> 'felt' or peaks_min is not null or (starts_min is not null and ends_min is not null))
);
comment on table public.supplement_timings is
  'When a compound acts, in minutes after taking it. Empty = no source gives it: never filled in. with_food false = no need for food, empty_stomach = better without. Seeded as ai_draft; a member sees nothing of a row, its caution included, until a person approved it.';

create table if not exists public.supplement_learned (
  compound_key   text not null references public.supplement_timings(key) on update cascade on delete cascade,
  purpose        text not null,
  moment         text not null check (moment in ('morning','noon','evening','bedtime')),
  training_group text not null check (training_group in ('everyone','trains_morning','trains_evening','no_training')),
  people         integer not null check (people >= 10),
  share          numeric(4,3) not null check (share > 0 and share <= 1),
  computed_at    timestamptz not null default now(),
  primary key (compound_key, purpose, moment, training_group)
);
comment on table public.supplement_learned is
  'Groups only, never a person: how many different members take a compound at a moment. Under 10 people a row cannot exist (check). purpose `any` = whatever they take it for. share = of all who take it in that purpose and group. Rewritten by supplement_learned_refresh().';

create table if not exists public.supplement_insights (
  id             uuid primary key default gen_random_uuid(),
  compound_key   text not null references public.supplement_timings(key) on update cascade on delete cascade,
  purpose        text not null default 'any',
  moment         text not null check (moment in ('morning','noon','evening','bedtime')),
  training_group text not null default 'everyone' check (training_group in ('everyone','trains_morning','trains_evening','no_training')),
  text_en        text not null check (char_length(text_en) <= 300),
  text_fr        text not null check (char_length(text_fr) <= 300),
  status         text not null default 'ai_draft' check (status in ('ai_draft','approved','rejected')),
  approved_by    uuid references public.users(id) on delete set null,
  approved_at    timestamptz,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  unique (compound_key, purpose, training_group)
);
comment on table public.supplement_insights is
  'A sentence about a supplement_learned row. Shown to members only when approved AND while the count behind it still stands.';

create table if not exists public.supplement_decisions (
  id         bigint generated always as identity primary key,
  kind       text not null check (kind in ('product','use','timing','insight')),
  item_id    text not null,
  approved   boolean not null,
  edits      jsonb,
  decided_by uuid references public.users(id) on delete set null,
  decided_at timestamptz not null default now()
);
comment on table public.supplement_decisions is 'Every decision of staff_supplement_decide(), refusals too: who and when.';

alter table public.member_supplement_items
  add column if not exists entity_id uuid references public.substance_entities(id) on delete set null,
  add column if not exists lookup_id uuid references public.supplement_lookups(id) on delete set null,
  add column if not exists purpose text check (purpose in ('sleep','recovery','training','focus','energy','digestion','immunity','skin_hair','bones_joints','general','practitioner','other'));
comment on column public.member_supplement_items.entity_id is 'The product in our bank, when known.';
comment on column public.member_supplement_items.lookup_id is 'The search this item waits for or was completed by. Emptied when the member corrects the product by hand.';
comment on column public.member_supplement_items.purpose is 'What the member says they take it for. Optional, never inferred.';
create index if not exists member_supplement_items_lookup_idx on public.member_supplement_items (lookup_id) where lookup_id is not null;
create index if not exists member_supplement_items_entity_idx on public.member_supplement_items (entity_id) where entity_id is not null;

-- The clinical dashboard keeps its pictures in `substance-images`; the engine keeps its own in `product-images`.
alter table public.product_images add column if not exists bucket text not null default 'substance-images' check (bucket in ('substance-images','product-images'));
-- Which of our nutrients the printed line is, as the function matched it. Null = not known: read the words.
alter table public.product_ingredients add column if not exists nutrient_key text;

do $$
declare t text;
begin
  foreach t in array array['supplement_lookups','supplement_use_profiles','supplement_timings','supplement_learned','supplement_insights','supplement_decisions'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from public, anon, authenticated', t);
    execute format('grant all on public.%I to service_role', t);
    execute format('drop policy if exists service_role_bypass_%s on public.%I', t, t);
    execute format('create policy service_role_bypass_%s on public.%I for all to service_role using (true) with check (true)', t, t);
    execute format('drop policy if exists experts_excluded on public.%I', t);
    execute format('create policy experts_excluded on public.%I as restrictive for all to authenticated using (not (select public.is_expert_session())) with check (not (select public.is_expert_session()))', t);
    -- Staff read, like the rest of the bank (a member has no role here); the lookups only through staff_supplement_reviews().
    if t <> 'supplement_lookups' then
      execute format('grant select on public.%I to authenticated', t);
      execute format('drop policy if exists staff_read_%s on public.%I', t, t);
      execute format('create policy staff_read_%s on public.%I for select to authenticated using ((select public.get_current_user_role()) is not null)', t, t);
    end if;
  end loop;
end $$;

-- ══ 2. Small helpers (ours only: section 12) ════════════════════════════════════════════════════
-- "Burgerstein® Zink-Vital" → "burgerstein zink vital"
create or replace function public.supplement_fold(p_text text)
returns text language sql immutable set search_path = public, pg_temp as $$
  select btrim(regexp_replace(translate(replace(replace(replace(replace(lower(coalesce(p_text, '')), 'œ', 'oe'), 'ß', 'ss'), 'β', 'beta'), 'α', 'alpha'),
                                        'àáâäãåçèéêëìíîïñòóôöõùúûü', 'aaaaaaceeeeiiiinooooouuuu'), '[^a-z0-9]+', ' ', 'g'));
$$;

-- The bank names a product with its brand ("Burgerstein ZinkVital").
create or replace function public._supplement_full_name(p_brand text, p_name text)
returns text language sql immutable set search_path = public, pg_temp as $$
  select btrim(left(case when nullif(supplement_fold(p_brand), '') is null or ' ' || supplement_fold(p_name) || ' ' like '% ' || supplement_fold(p_brand) || ' %'
                         then p_name else p_brand || ' ' || p_name end, 160));
$$;

create or replace function public._supplement_uuid(p_text text)
returns uuid language sql immutable set search_path = public, pg_temp as $$
  select case when p_text ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then p_text::uuid end;
$$;

-- A search nobody finished within 10 minutes has failed, for everyone who reads it.
create or replace function public._supplement_lookup_status(p_lookup public.supplement_lookups)
returns text language sql stable set search_path = public, pg_temp as $$
  select case when p_lookup.status in ('queued','searching','reading') and p_lookup.created_at < now() - interval '10 minutes' then 'failed' else p_lookup.status end;
$$;

create or replace function public._supplement_french(p_patient uuid)
returns boolean language sql stable set search_path = public, pg_temp as $$
  select coalesce((select nullif(btrim(a.locale), '') from nb_patient_app_profiles a where a.patient_id = p_patient limit 1),
                  (select p.preferred_language from patients p where p.id = p_patient), 'en') ~* '^fr';
$$;

-- {title, url|doi|pmid} → {title, url}; a source without a web address is left out.
create or replace function public._supplement_sources(p_sources jsonb)
returns jsonb language sql immutable set search_path = public, pg_temp as $$
  select coalesce(jsonb_agg(jsonb_build_object('title', coalesce(nullif(btrim(x.s ->> 'title'), ''), x.url), 'url', x.url) order by x.ord), '[]')
    from (select s, ord, coalesce(substring(s ->> 'url' from '^https://[^\s<>"]+$'), 'https://doi.org/' || substring(s ->> 'doi' from '10\.[0-9]{4,9}/[^\s<>"]+$'),
                                  'https://pubmed.ncbi.nlm.nih.gov/' || substring(s ->> 'pmid' from '^[0-9]{1,9}$') || '/') as url
            from jsonb_array_elements(case when jsonb_typeof(p_sources) = 'array' then p_sources else '[]' end) with ordinality e(s, ord)
           where jsonb_typeof(s) = 'object') x
   where x.url is not null;
$$;

-- Live text + gummies and sprays, which the engine writes too.
create or replace function public.supplement_unit_word(p_unit text)
returns text language sql immutable set search_path = public, pg_temp as $$
  select case
    when u = '' then null
    when u ~ '^(cap|caps|capsules?|softgels?|gelules?|kapseln?|vcaps?|capsula)$' then 'capsule'
    when u ~ '^(tabs?|tablets?|tabletten?|comprimes?|compress[ae])$' then 'tablet'
    when u ~ '^(drops?|gouttes?|tropfen|gocc[ea])$' then 'drop'
    when u ~ '^(scoops?|messloffel|mesures?|misurin[oi])$' then 'scoop'
    when u ~ '^(sachets?|sticks?|beutel|bustin[ae])$' then 'sachet'
    when u ~ '^(gummy|gummies|gommes?|fruchtgummis?)$' then 'gummy'
    when u ~ '^(sprays?|pulverisations?)$' then 'spray'
    when u ~ '^(servings?|portions?|portionen|porzion[ei])$' then 'serving'
    when u ~ '^(ml|millilit(er|re)s?)$' then 'ml'
    when u ~ '^(g|grams?|grammes?|gramm)$' then 'g'
    else u end
  from (select translate(lower(btrim(coalesce(p_unit, ''), ' .')), 'éèêàâäöôüû', 'eeeaaaoouu') as u) x;
$$;

-- ══ 3. Which compound a line names, and what it does ════════════════════════════════════════════
-- One compound per line of the label: the one named first, the longest name of those. Whole words only. Fillers name none.
create or replace function public._supplement_compounds(p_names text[])
returns table (key text, line integer) language sql stable set search_path = public, pg_temp as $$
  with lines as (
    select ord::int as ord, ' ' || supplement_fold(n) || ' ' as l from unnest(p_names) with ordinality x(n, ord)
     where supplement_fold(n) <> '' and supplement_fold(n) !~ '(stearat|stearic|cellulose|gelatin|silicon dioxide|dioxyde de silicium|siliciumdioxid|siliziumdioxid)'),
  words as (
    select t.key, ' ' || supplement_fold(w) || ' ' as w from supplement_timings t
     cross join lateral unnest(array[replace(t.key, '_', ' '), t.name_en, t.name_fr] || t.aliases) w
     where t.status <> 'rejected' and supplement_fold(w) <> '')
  select x.key, min(x.ord) from (
    select distinct on (lines.ord) words.key, lines.ord from lines join words on position(words.w in lines.l) > 0
       -- "Caffeine free", "sans caféine"
       and position(words.w || 'free ' in lines.l) = 0 and lines.l !~ ('(sans|ohne|without|senza|no)' || words.w)
     order by lines.ord, position(words.w in lines.l), char_length(words.w) desc, words.key) x
   group by x.key;
$$;

-- The main compound with an approved timing: something felt first, else the first line that has one.
create or replace function public._supplement_main(p_names text[])
returns setof public.supplement_timings language sql stable set search_path = public, pg_temp as $$
  select t.* from _supplement_compounds(p_names) c join supplement_timings t on t.key = c.key
   where t.status = 'approved' order by t.kind <> 'felt', c.line limit 1;
$$;

-- SupplementEffect. Minutes only for what is felt, and only those a source gives.
create or replace function public._supplement_effect(p_names text[], p_french boolean)
returns jsonb language sql stable set search_path = public, pg_temp as $$
  select jsonb_strip_nulls(jsonb_build_object('key', t.key, 'kind', t.kind,
           'starts', case when t.kind = 'felt' then t.starts_min end, 'peaks', case when t.kind = 'felt' then t.peaks_min end, 'ends', case when t.kind = 'felt' then t.ends_min end, 'ends_floor', case when t.kind = 'felt' and t.ends_is_floor then true end,
           'label', case when p_french then t.name_fr else t.name_en end, 'words', coalesce(case when p_french then t.why_fr else t.why_en end, ''),
           'empty_stomach', case when t.empty_stomach then true end, 'caution', case when p_french then t.caution_fr else t.caution_en end))
    from _supplement_main(p_names) t;
$$;

-- The lines to look at: what is inside, else the name.
create or replace function public._supplement_item_names(p_item public.member_supplement_items)
returns text[] language sql stable set search_path = public, pg_temp as $$
  select coalesce((select array_agg(concat_ws(' ', f ->> 'name', f ->> 'form') order by ord) from jsonb_array_elements(p_item.product -> 'facts') with ordinality x(f, ord)),
                  array[p_item.name]);
$$;

-- For a prescription: the product's lines when the practitioner shares its composition, else those of the box the member linked to
-- it, else the names.
create or replace function public._supplement_plan_names(p_plan public.supplement_plans)
returns text[] language sql stable set search_path = public, pg_temp as $$
  select coalesce(
    (select array_agg(i.label_text order by i.sort) from product_ingredients i
      where (p_plan.client_share ->> 'composition')::boolean and i.product_entity_id = (
        select b.product_entity_id from patient_substances ps join patient_substance_brands b on b.patient_substance_id = ps.id
         where ps.patient_id = p_plan.patient_id and ps.care_plan_item_id = p_plan.care_plan_item_id and ps.status = 'active'
         order by b.rank nulls last, b.created_at limit 1)),
    (select _supplement_item_names(i) from member_supplement_items i where i.linked_plan_id = p_plan.id and i.status <> 'stopped' order by i.created_at desc limit 1),
    (select array_remove(array[c.name, e.canonical_name], null) from supplement_catalog c left join substance_entities e on e.id = c.substance_entity_id where c.id = p_plan.supplement_catalog_id),
    '{}');
$$;

-- ══ 4. The bank's product, as a member may see it ═══════════════════════════════════════════════
-- What a product of the bank adds to a SupplementProduct. Nothing for one the practice took out.
create or replace function public._supplement_extras(p_entity uuid)
returns jsonb language sql stable set search_path = public, pg_temp as $$
  select coalesce((
    select jsonb_strip_nulls(jsonb_build_object('entity_id', e.id, 'reviewed', e.status = 'verified',
             'image', (select i.storage_path from product_images i where i.entity_id = e.id and i.kind = 'front' and i.bucket = 'product-images' and i.storage_path is not null
                        order by i.chosen desc, i.fetched_at desc limit 1),
             'use', (select nullif(jsonb_strip_nulls(jsonb_build_object('form', u.form, 'taken_as', u.taken_as, 'temperature', u.temperature,
                               -- "Around training" is a moment: only once approved.
                               'rhythm', case when u.rhythm <> 'around_training' or u.status = 'approved' then u.rhythm end)), '{}')
                       from supplement_use_profiles u where u.entity_id = e.id and u.status <> 'rejected')))
      from substance_entities e where e.id = p_entity and e.kind = 'supplement_product' and e.status <> 'deprecated'), '{}');
$$;

-- One product of the bank as SupplementProduct. The way of reading the label is the live text of member_supplement_catalogue().
create or replace function public._supplement_bank_product(p_entity uuid)
returns jsonb language sql stable set search_path = public, pg_temp as $$
  with lines as (
    select i.*, regexp_match(lower(btrim(i.per_serving)), '^(?:per |pro |par )?([0-9]{1,3})\s*([a-zéäöü]+)') as serving
      from product_ingredients i where i.product_entity_id = p_entity and i.label_text !~* '^\s*(calories?|energy|serving size|servings? per)\y'),
  servings as (
    -- One size for the whole label, in units; anything else stays "per serving".
    select min(l.serving[1]::numeric) as n, min(supplement_unit_word(l.serving[2])) as unit from lines l
    having count(*) > 0 and count(*) = count(l.serving) and count(distinct (l.serving[1], supplement_unit_word(l.serving[2]))) = 1 and min(l.serving[1]::numeric) > 0
       and min(supplement_unit_word(l.serving[2])) in ('capsule','tablet','drop','scoop','sachet','gummy','spray','ml','g'))
  select jsonb_strip_nulls(jsonb_build_object(
           'ref', 'catalogue:' || e.id, 'name', left(e.canonical_name, 160), 'brand', left(m.name, 120), 'form', f.product ->> 'form', 'unit', coalesce(s.unit, f.product ->> 'unit'),
           'per', case when s.n is null then 'serving' else 'unit' end, 'units_per_serving', s.n,
           'other_ingredients', u.other_ingredients, 'source', 'catalogue', 'source_name', f.product ->> 'source_name', 'source_url', f.product ->> 'source_url', 'sure', 'likely'))
         || jsonb_build_object('facts', coalesce((
              select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
                       'name', l.label_text, 'amount', trim_scale(round(l.amount_value / coalesce(s.n, 1), 6)), 'unit', case when l.amount_value is not null then l.amount_unit end,
                       'nutrient_key', l.nutrient_key, 'amount_basis', case when l.is_proprietary_blend then 'compound' else l.amount_basis end)) order by l.sort)
                from lines l), '[]'::jsonb))
         || _supplement_extras(e.id)
    from substance_entities e
    left join manufacturers m on m.id = e.manufacturer_id
    left join supplement_use_profiles u on u.entity_id = e.id
    left join servings s on true
    left join lateral (select l.product from supplement_lookups l where l.entity_id = e.id and l.status = 'done' order by l.finished_at desc limit 1) f on true
   where e.id = p_entity and e.kind = 'supplement_product' and e.status <> 'deprecated';
$$;

-- Our own products as [SupplementProduct], best match first: checked and unchecked (`reviewed`), never one that was taken out. No price,
-- no internal note. `amount_basis` on a line says what the amount is of; supplement-identify reads it and takes it off.
create or replace function public.member_supplement_catalogue(p_query text, p_limit integer default 5)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  v_words text[] := public.supplement_words(left(p_query, 200));
begin
  if public.current_member_patient_id() is null then raise exception 'not a member session' using errcode = '42501'; end if;
  if cardinality(v_words) = 0 then return '[]'::jsonb; end if;
  return (
    with products as (
      select e.id, e.status, e.canonical_name as name, supplement_words(e.canonical_name) as name_words,
             supplement_words(concat_ws(' ', e.canonical_name, e.trademark, e.form_label, m.name,
               (select string_agg(a.alias, ' ') from substance_aliases a where a.entity_id = e.id)))
             || coalesce((select u.barcodes from supplement_use_profiles u where u.entity_id = e.id), '{}') as all_words
        from substance_entities e left join manufacturers m on m.id = e.manufacturer_id
       where e.kind = 'supplement_product' and e.status <> 'deprecated'),
    scored as (
      select p.*, (select count(*) from unnest(v_words) q where exists (select 1 from unnest(p.all_words) w where w = q or (char_length(q) >= 3 and starts_with(w, q))))::numeric
                    / cardinality(v_words) as asked,
             (select count(*) from unnest(p.name_words) w where w = any (v_words))::numeric / greatest(cardinality(p.name_words), 1) as named
        from products p),
    best as (select * from scored where asked >= 0.5 or (named = 1 and cardinality(name_words) > 1)
              order by asked + named desc, status = 'verified' desc, name limit least(greatest(coalesce(p_limit, 5), 1), 10))
    select coalesce(jsonb_agg(_supplement_bank_product(b.id) order by b.asked + b.named desc, b.status = 'verified' desc, b.name), '[]'::jsonb) from best b);
end $$;

-- ══ 5. A lookup, start to end ═══════════════════════════════════════════════════════════════════
create or replace function public.supplement_lookup_start(p_key text, p_query text, p_brand text, p_barcode text, p_locale text, p_max integer default 40)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_key text := left(supplement_fold(p_key), 300); l public.supplement_lookups%rowtype; v_gone boolean;
begin
  if v_key = '' then raise exception 'key is missing' using errcode = '22023'; end if;
  perform pg_advisory_xact_lock(hashtextextended('supplement_lookups', 0));
  update supplement_lookups x set status = 'failed', error = 'timeout', updated_at = now(), finished_at = now()
   where x.status in ('queued','searching','reading') and _supplement_lookup_status(x) = 'failed';

  -- The practice took this product out: not searched, not paid for again.
  select x.* into l from supplement_lookups x where x.key = v_key and x.status in ('queued','searching','reading','done','not_found')
     and (x.status in ('queued','searching','reading') or (x.status = 'done' and x.finished_at > now() - interval '30 days' and x.entity_id is not null)
          or x.error = 'taken_out' or exists (select 1 from substance_entities e where e.id = x.entity_id and e.status = 'deprecated'))
   order by x.created_at desc limit 1;
  if found then
    update supplement_lookups set asked = asked + 1 where id = l.id;
    v_gone := exists (select 1 from substance_entities e where e.id = l.entity_id and e.status = 'deprecated');
    return jsonb_build_object('id', l.id, 'status', case when v_gone then 'not_found' else l.status end, 'created', false);
  end if;

  if (select count(*) from supplement_lookups x where x.created_at >= (now() at time zone 'Europe/Zurich')::date::timestamp at time zone 'Europe/Zurich') >= coalesce(p_max, 40) then
    return jsonb_build_object('status', 'daily_limit', 'created', false);
  end if;
  insert into supplement_lookups (key, query, brand, barcode, locale)
  values (v_key, left(nullif(btrim(p_query), ''), 200), left(nullif(btrim(p_brand), ''), 120), substring(p_barcode from '^[0-9]{8,14}$'), left(nullif(btrim(p_locale), ''), 16))
  returning * into l;
  return jsonb_build_object('id', l.id, 'status', l.status, 'created', true);
end $$;

create or replace function public.supplement_lookup_step(p_id uuid, p_status text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare l public.supplement_lookups%rowtype;
begin
  if p_status is null or p_status not in ('queued','searching','reading') then raise exception 'step is unknown' using errcode = '22023'; end if;
  update supplement_lookups set status = p_status, updated_at = now() where id = p_id and status in ('queued','searching','reading');
  select * into l from supplement_lookups where id = p_id;
  if not found then raise exception 'lookup not found' using errcode = 'P0002'; end if;
  return jsonb_build_object('id', l.id, 'status', _supplement_lookup_status(l));
end $$;

-- The printed lines of a product (checked by supplement_product_clean) as the clinical dashboard writes them: per serving, g as mg,
-- µg as mcg, one row per line in the order of the label. A line is linked to a compound we have when it names that very form; none is created.
create or replace function public._supplement_write_lines(p_entity uuid, p_product jsonb)
returns void language sql set search_path = public, pg_temp as $$
  with size as (
    select x.unit, case when x.n between 1 and 999 and x.n = trunc(x.n) then x.n when p_product ->> 'per' = 'unit' then 1 end as n
      from (select supplement_unit_word(p_product ->> 'unit') as unit, (p_product ->> 'units_per_serving')::numeric as n) x),
  facts as (
    select ord, f ->> 'name' as name, f ->> 'form' as form, (f ->> 'amount')::numeric as amount, f ->> 'unit' as unit, f ->> 'nutrient_key' as key,
           supplement_fold(concat_ws(' ', f ->> 'name', f ->> 'form')) as words
      from jsonb_array_elements(p_product -> 'facts') with ordinality x(f, ord)),
  known as materialized (
    select supplement_fold(e.canonical_name) as words, e.id, 0 as rank from substance_entities e where e.kind = 'supplement_compound' and e.status <> 'deprecated'
    union all
    select supplement_fold(a.alias), e.id, 1 from substance_aliases a join substance_entities e on e.id = a.entity_id where e.kind = 'supplement_compound' and e.status <> 'deprecated')
  insert into product_ingredients (product_entity_id, ingredient_entity_id, label_text, amount_value, amount_unit, per_serving, is_proprietary_blend, sort, amount_basis, nutrient_key)
  select p_entity, (select k.id from known k where k.words = f.words order by k.rank, k.id limit 1),
         f.name || coalesce(' (' || f.form || ')', ''),
         trim_scale(f.amount * case when p_product ->> 'per' = 'unit' then coalesce(s.n, 1) else 1 end * case when f.unit = 'g' then 1000 else 1 end),
         case when f.unit = 'g' then 'mg' when f.unit in ('µg','μg','ug') then 'mcg' else f.unit end,
         case when s.unit is null or s.unit = 'serving' or s.n is null then '1 serving'
              else s.n || ' ' || case when s.n = 1 or s.unit in ('ml','g') then s.unit when s.unit = 'gummy' then 'gummies' else s.unit || 's' end end,
         false, (f.ord - 1)::int,
         case when f.form is not null and exists (select 1 from nb_nutrients n where n.key = f.key and n.group_code = 'mineral') then 'elemental' else 'unknown' end,
         f.key
    from facts f cross join size s;
$$;

-- An item becomes the bank's product; what the member said about taking it stays.
create or replace function public._supplement_item_fill(p_item uuid, p_entity uuid)
returns void language plpgsql set search_path = public, pg_temp as $$
declare i public.member_supplement_items%rowtype; v_bank jsonb := _supplement_bank_product(p_entity); v_unit text;
begin
  select * into i from member_supplement_items where id = p_item for update;
  if not found or v_bank is null then return; end if;
  v_unit := supplement_unit_word(v_bank ->> 'unit');
  -- "5 drops" of what turns out to be a capsule: their words stay, nothing is counted from them.
  if i.units is null or i.unit is null or v_unit is null or supplement_unit_word(i.unit) = v_unit then
    v_bank := supplement_product_clean(v_bank);
    update member_supplement_items
       set product = v_bank, name = v_bank ->> 'name', brand = v_bank ->> 'brand', form = coalesce(v_bank ->> 'form', form), unit = coalesce(unit, v_bank ->> 'unit'),
           entity_id = p_entity, updated_at = now() where id = i.id;
    perform supplement_item_to_review(i.id);
  else
    update member_supplement_items set entity_id = p_entity, updated_at = now() where id = i.id and entity_id is distinct from p_entity;
  end if;
end $$;

-- What waits for a search that has found: the product when the member wrote no composition, else only the link to the bank.
create or replace function public._supplement_item_complete(p_item uuid)
returns void language plpgsql set search_path = public, pg_temp as $$
declare v_entity uuid; v_empty boolean;
begin
  select l.entity_id, jsonb_array_length(i.product -> 'facts') = 0 into v_entity, v_empty
    from member_supplement_items i join supplement_lookups l on l.id = i.lookup_id and l.status = 'done' where i.id = p_item;
  if v_entity is null then return; end if;
  if v_empty then perform _supplement_item_fill(p_item, v_entity);
  else update member_supplement_items set entity_id = v_entity, updated_at = now() where id = p_item and entity_id is null; end if;
end $$;

-- Puts what was found into the bank as a draft, closes the lookup, completes what waits. A second call changes nothing.
create or replace function public.supplement_lookup_finish(p_id uuid, p_status text, p_product jsonb default null, p_sources jsonb default null, p_spent jsonb default null, p_error text default null)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  l public.supplement_lookups%rowtype; e public.substance_entities%rowtype;
  v_status text := p_status; v_error text := left(nullif(btrim(p_error), ''), 200); v_product jsonb; v_full text; v_name text; v_brand text; v_barcode text;
  v_use jsonb; v_maker uuid; v_new boolean := false; v_waiting integer := 0; v_sources jsonb; v_row record;
begin
  if p_status is null or p_status not in ('done','not_found','failed') then raise exception 'status must be done, not_found or failed' using errcode = '22023'; end if;
  select * into l from supplement_lookups where id = p_id for update;
  if not found then raise exception 'lookup not found' using errcode = 'P0002'; end if;
  -- Too late is still paid for: a lookup that ran out of time may be finished.
  if l.status in ('done','not_found') or (l.status = 'failed' and l.error is distinct from 'timeout') then
    return jsonb_build_object('entity_id', l.entity_id, 'is_new', false, 'waiting', 0);
  end if;
  v_sources := case when jsonb_typeof(p_sources) = 'array' then p_sources else '[]' end;

  if p_status = 'done' then
    v_product := supplement_product_clean(p_product);
    v_name := v_product ->> 'name'; v_brand := v_product ->> 'brand';
    v_full := _supplement_full_name(v_brand, v_name);
    v_barcode := coalesce(l.barcode, substring(p_product ->> 'barcode' from '^[0-9]{8,14}$'));
    v_use := case when jsonb_typeof(p_product -> 'use') = 'object' then p_product -> 'use' else '{}' end;
    perform pg_advisory_xact_lock(hashtextextended('supplement_bank', 0));

    -- The same barcode, or the same name with its brand. A name alone only counts next to the same brand.
    select n.* into e from substance_entities n left join manufacturers m on m.id = n.manufacturer_id
     cross join lateral (select array[supplement_fold(n.canonical_name)] || array(select supplement_fold(a.alias) from substance_aliases a where a.entity_id = n.id) as names) k
     where n.kind = 'supplement_product'
       and (exists (select 1 from supplement_use_profiles u where u.entity_id = n.id and v_barcode = any (u.barcodes))
            or supplement_fold(n.canonical_name) = supplement_fold(v_full)
            or (v_brand is not null and (supplement_fold(v_full) = any (k.names) or (supplement_fold(m.name) = supplement_fold(v_brand) and supplement_fold(v_name) = any (k.names)))))
     order by n.status = 'deprecated', exists (select 1 from supplement_use_profiles u where u.entity_id = n.id and v_barcode = any (u.barcodes)) desc, n.status = 'verified' desc, n.created_at
     limit 1;

    if e.status = 'deprecated' then
      v_status := 'not_found'; v_error := 'taken_out'; e := null;
    else
      if v_brand is not null then
        select m.id into v_maker from manufacturers m where supplement_fold(m.name) = supplement_fold(v_brand) order by m.created_at limit 1;
        if v_maker is null then insert into manufacturers (name) values (v_brand) on conflict (name) do update set name = excluded.name returning id into v_maker; end if;
      end if;
      if e.id is null then
        insert into substance_entities (kind, canonical_name, status, manufacturer_id) values ('supplement_product', v_full, 'draft', v_maker) returning * into e;
        v_new := true;
      elsif e.status = 'draft' and e.manufacturer_id is null and v_maker is not null then
        update substance_entities set manufacturer_id = v_maker, updated_at = now() where id = e.id;
      end if;
      if e.status = 'draft' then
        if supplement_fold(v_name) <> supplement_fold(e.canonical_name) then
          insert into substance_aliases (entity_id, alias, lang, source) values (e.id, v_name, case when l.locale ~* '^(fr|de|it)' then lower(left(l.locale, 2)) else 'en' end, 'extraction')
          on conflict do nothing;
        end if;
        -- A composition that is there is never replaced by a machine.
        if not exists (select 1 from product_ingredients i where i.product_entity_id = e.id) then perform _supplement_write_lines(e.id, v_product); end if;
      end if;

      if not exists (select 1 from product_images p where p.entity_id = e.id and p.bucket = 'product-images') then
        for v_row in select i ->> 'kind' as kind, i ->> 'storage_path' as path, left(coalesce(i ->> 'source_url', ''), 1000) as url
                   from jsonb_array_elements(case when jsonb_typeof(p_product -> 'images') = 'array' then p_product -> 'images' else '[]' end) with ordinality q(i, ord)
                  where i ->> 'kind' in ('front','label') and i ->> 'storage_path' ~ '^[A-Za-z0-9_-][A-Za-z0-9._/-]{0,250}$' and i ->> 'storage_path' !~ '\.\.' order by ord limit 10 loop
          insert into product_images (entity_id, kind, storage_path, source_url, bucket, chosen)
          values (e.id, v_row.kind, v_row.path, v_row.url, 'product-images', v_row.kind = 'front' and not exists (select 1 from product_images p where p.entity_id = e.id and p.chosen))
          on conflict (entity_id, kind, source_url) do nothing;
        end loop;
      end if;

      -- A word we do not know is left out: a machine wrote it.
      insert into supplement_use_profiles as u (entity_id, form, taken_as, temperature, rhythm, best_moments, with_food, other_ingredients, barcodes, sources)
      values (e.id,
        substring(v_use ->> 'form' from '^(?:capsule|tablet|softgel|powder|drops|liquid|gummy|sachet|spray|other)$'),
        substring(v_use ->> 'taken_as' from '^(?:swallow|water|food|tongue|other)$'),
        substring(v_use ->> 'temperature' from '^(?:any|cold|warm|hot)$'),
        substring(v_use ->> 'rhythm' from '^(?:daily|occasional|around_training)$'),
        array(select distinct m #>> '{}' from jsonb_array_elements(case when jsonb_typeof(p_product -> 'best_moments') = 'array' then p_product -> 'best_moments' else '[]' end) m
               where m #>> '{}' in ('morning','noon','evening','bedtime','before_training','after_training')),
        case when jsonb_typeof(p_product -> 'with_food') = 'boolean' then (p_product ->> 'with_food')::boolean end,
        v_product ->> 'other_ingredients', array_remove(array[v_barcode], null), v_sources)
      on conflict (entity_id) do update set
        barcodes = case when excluded.barcodes <@ u.barcodes then u.barcodes else u.barcodes || excluded.barcodes end,
        form = case when u.status = 'ai_draft' then coalesce(u.form, excluded.form) else u.form end,
        taken_as = case when u.status = 'ai_draft' then coalesce(u.taken_as, excluded.taken_as) else u.taken_as end,
        temperature = case when u.status = 'ai_draft' then coalesce(u.temperature, excluded.temperature) else u.temperature end,
        rhythm = case when u.status = 'ai_draft' then coalesce(u.rhythm, excluded.rhythm) else u.rhythm end,
        best_moments = case when u.status = 'ai_draft' and u.best_moments = '{}' then excluded.best_moments else u.best_moments end,
        with_food = case when u.status = 'ai_draft' then coalesce(u.with_food, excluded.with_food) else u.with_food end,
        other_ingredients = case when u.status = 'ai_draft' then coalesce(u.other_ingredients, excluded.other_ingredients) else u.other_ingredients end,
        sources = case when u.status = 'ai_draft' and u.sources = '[]' then excluded.sources else u.sources end, updated_at = now();
    end if;
  end if;

  update supplement_lookups
     set status = v_status, entity_id = e.id,
         -- With the proposed reasons for a moment, for the person who looks at it.
         product = v_product || case when jsonb_typeof(p_product -> 'moments_why') = 'array' then jsonb_build_object('moments_why', p_product -> 'moments_why') else '{}' end,
         sources = v_sources, spent = coalesce(p_spent, '{}'), error = v_error, updated_at = now(), finished_at = now()
   where id = l.id;
  for v_row in select i.id from member_supplement_items i where i.lookup_id = l.id and i.status <> 'stopped' order by i.id loop
    v_waiting := v_waiting + 1;
    if v_status = 'done' then perform _supplement_item_complete(v_row.id); end if;
  end loop;
  return jsonb_build_object('entity_id', e.id, 'is_new', v_new, 'waiting', v_waiting);
end $$;

-- What the app asks every few seconds: SupplementLookup.
create or replace function public.member_supplement_lookup(p_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare l public.supplement_lookups%rowtype; v_status text; v_product jsonb;
begin
  if public.current_member_patient_id() is null then raise exception 'not a member session' using errcode = '42501'; end if;
  select * into l from supplement_lookups where id = p_id;
  if not found then raise exception 'lookup not found' using errcode = 'P0002'; end if;
  v_status := _supplement_lookup_status(l);
  if v_status = 'done' then
    v_product := _supplement_bank_product(l.entity_id);
    if v_product is null then v_status := 'not_found'; end if;
  end if;
  return jsonb_strip_nulls(jsonb_build_object('id', l.id, 'status', v_status,
    'product', v_product || jsonb_build_object('source', case when (v_product ->> 'reviewed')::boolean then 'catalogue' else 'web' end, 'status', 'found')));
end $$;

-- ══ 6. The member's own items ═══════════════════════════════════════════════════════════════════
-- Live text + purpose, and what the bank says of the product today (picture, use, reviewed, still searching).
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
        'source', 'own', 'remind', i.remind, 'linked_plan_id', i.linked_plan_id, 'purpose', i.purpose, 'lookup_id', i.lookup_id,
        'product', i.product || (_supplement_extras(i.entity_id) - case when i.product ->> 'source' = 'typed' then 'reviewed' else '' end)
                   || case when l.id is not null and _supplement_lookup_status(l) in ('queued','searching','reading') then '{"status": "searching"}'::jsonb
                           when i.entity_id is not null then '{"status": "found"}'::jsonb else '{}'::jsonb end)
      order by array_position(array['morning','noon','evening','bedtime','day'], i.moments[1]), lower(i.name), i.created_at), '[]'::jsonb)
      from member_supplement_items i
      left join supplement_lookups l on l.id = i.lookup_id
      -- Words about what it does: only the practice's approved text, and only for a product of our own catalogue.
      left join lateral (
        select nullif(btrim(s.client_what_it_does), '') as what, case when cardinality(s.client_body_areas) > 0 then s.client_body_areas end as areas
          from substance_entities s
         where s.id = coalesce(i.entity_id, _supplement_uuid(substring(i.product ->> 'ref' from '^catalogue:(.*)$')))
           and s.client_text_status = 'approved') e on true
     where i.patient_id = v_patient and i.linked_plan_id is null and i.status in ('active','paused'));
end $$;

-- Live text + entity_id, lookup_id, purpose.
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
  v_entity  uuid;
  v_lookup  uuid;
  v_purpose text;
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

  v_purpose := supplement_draft_text(p_draft -> 'purpose', 'purpose', 40);
  if v_purpose not in ('sleep','recovery','training','focus','energy','digestion','immunity','skin_hair','bones_joints','general','practitioner','other') then
    raise exception 'purpose is unknown' using errcode = '22023';
  end if;
  -- A product or a search we no longer have never stands in the way of the save.
  select e.id into v_entity from substance_entities e
   where e.kind = 'supplement_product' and e.status <> 'deprecated'
     and e.id = coalesce(_supplement_uuid(p_draft ->> 'entity_id'), _supplement_uuid(substring(v_product ->> 'ref' from '^catalogue:(.*)$')));
  -- Locked: a search that ends in this very second either sees this row, or is seen by it.
  select l.id into v_lookup from supplement_lookups l where l.id = _supplement_uuid(p_draft ->> 'lookup_id') for share;

  -- One save at a time per member: the limit and the double tap below are checked against what is really there.
  perform pg_advisory_xact_lock(hashtext('member_supplement_items'), hashtext(v_patient::text));

  if p_id is null then
    -- The same draft sent twice (a lost answer, a double tap) is one supplement.
    select id into v_id from member_supplement_items
     where patient_id = v_patient and status = 'active' and (product = v_product or lookup_id = v_lookup) and units is not distinct from v_units and moments = v_moments
       and days_rule = v_rule and days_of_week is not distinct from v_days and linked_plan_id is not distinct from v_plan and remind = v_remind
     limit 1;
    if v_id is not null then
      update member_supplement_items set purpose = coalesce(v_purpose, purpose), entity_id = coalesce(entity_id, v_entity), lookup_id = coalesce(lookup_id, v_lookup)
       where id = v_id and ((v_purpose is not null and purpose is distinct from v_purpose) or (entity_id is null and v_entity is not null) or (lookup_id is null and v_lookup is not null));
      perform _supplement_item_complete(v_id);
      return jsonb_build_object('id', 'own:' || v_id);
    end if;
    if (select count(*) from member_supplement_items where patient_id = v_patient and status = 'active') >= 40
       or (select count(*) from member_supplement_items where patient_id = v_patient) >= 400 then
      raise exception 'too many supplements' using errcode = '22023';
    end if;
    insert into member_supplement_items
      (patient_id, name, brand, form, unit, units, product, barcode, moments, days_rule, days_of_week, remind, linked_plan_id, counted_from, entity_id, lookup_id, purpose)
    values
      (v_patient, v_product ->> 'name', v_product ->> 'brand', v_product ->> 'form', v_product ->> 'unit', v_units, v_product, v_barcode,
       v_moments, v_rule, v_days, v_remind, v_plan, v_today, v_entity, v_lookup, v_purpose)
    returning id into v_id;
  else
    select * into v_old from member_supplement_items where id = p_id and patient_id = v_patient and status in ('active','paused') for update;
    if not found then raise exception 'supplement not found' using errcode = 'P0002'; end if;
    v_id := v_old.id;
    -- The page was opened before the search ended: what was found since stays.
    if v_lookup = v_old.lookup_id and jsonb_array_length(v_product -> 'facts') = 0 and jsonb_array_length(v_old.product -> 'facts') > 0 then v_product := v_old.product; end if;
    if v_product = v_old.product then
      v_entity := coalesce(v_entity, v_old.entity_id); v_lookup := coalesce(v_lookup, v_old.lookup_id);
    elsif v_lookup = v_old.lookup_id then
      v_lookup := null;   -- corrected by hand: no search writes over it
    end if;
    update member_supplement_items
       set name = v_product ->> 'name', brand = v_product ->> 'brand', form = v_product ->> 'form', unit = v_product ->> 'unit', units = v_units,
           product = v_product, barcode = coalesce(v_barcode, v_old.barcode), moments = v_moments, days_rule = v_rule, days_of_week = v_days,
           remind = v_remind, linked_plan_id = v_plan, entity_id = v_entity, lookup_id = v_lookup, purpose = v_purpose, updated_at = now(),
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

  perform _supplement_item_complete(v_id);
  perform supplement_item_to_review(v_id);
  return jsonb_build_object('id', 'own:' || v_id);
end $$;

-- ══ 7. The member's day, tips ═══════════════════════════════════════════════════════════════════
-- When each moment is on that weekday: the member's week, or the usual one when nothing is saved.
create or replace function public._supplement_usual_times(p_patient uuid, p_day date)
returns jsonb language sql stable set search_path = public, pg_temp as $$
  with life as (select coalesce((select l.data from member_food_life l where l.patient_id = p_patient), _food_life_defaults(p_patient) -> 'life') as data),
  d as (select coalesce(d.value, '{}') as day from life left join lateral jsonb_array_elements(life.data -> 'days') d on (d.value ->> 'weekday')::int = extract(isodow from p_day)::int limit 1),
  m as (select d.day, (select min(x ->> 'at') from jsonb_array_elements(d.day -> 'meals') x where x ->> 'slot' = 'breakfast') as breakfast,
               (select min(x ->> 'at') from jsonb_array_elements(d.day -> 'meals') x where x ->> 'slot' = 'lunch') as lunch,
               (select max(x ->> 'at') from jsonb_array_elements(d.day -> 'meals') x where x ->> 'slot' = 'dinner') as dinner from d),
  t as (select coalesce(m.breakfast, _food_later(coalesce(m.day ->> 'wake', '07:00'), 30)) as morning, coalesce(m.lunch, '12:30') as noon, coalesce(m.dinner, '19:30') as evening,
               _food_later(coalesce(m.day ->> 'sleep', '23:00'), -30) as bedtime from m)
  select jsonb_build_object('morning', morning, 'noon', noon, 'evening', evening, 'bedtime', bedtime, 'day', morning) from t;
$$;

-- SupplementDay: what is due or was ticked that day, prescribed (as member_supplements() shows them) and own. A tick made on another
-- day says nothing about the hour: then the usual one.
create or replace function public.member_supplement_day(p_day date default null)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v_patient uuid := public.current_member_patient_id(); v_today date; v_day date; v_zone text; v_times jsonb; v_french boolean;
begin
  if v_patient is null then raise exception 'not a member session' using errcode = '42501'; end if;
  v_today := patient_local_today(v_patient); v_day := coalesce(p_day, v_today);
  if v_day < v_today - 366 or v_day > v_today + 31 then raise exception 'this day is too far away' using errcode = '22023'; end if;
  v_zone := coalesce((select nullif(btrim(a.timezone), '') from nb_patient_app_profiles a where a.patient_id = v_patient limit 1), 'Europe/Zurich');
  v_times := _supplement_usual_times(v_patient, v_day); v_french := _supplement_french(v_patient);
  return (
    with plans as (
      select p.id::text as id, coalesce(c.name, ci.title) as name, m.moment, l.taken_at, l.id is not null as ticked,
             p.status = 'active' and supplement_plan_is_due(p.days_rule, p.days_of_week, coalesce(p.start_date, p.created_at::date), v_day) as due, _supplement_plan_names(p) as names
        from supplement_plans p
        left join supplement_catalog c on c.id = p.supplement_catalog_id left join care_plan_items ci on ci.id = p.care_plan_item_id
        cross join lateral unnest(coalesce(p.moments, array['day'])) m(moment)
        left join lateral (select x.id, x.taken_at from supplement_logs x where x.supplement_plan_id = p.id and x.taken_date = v_day and x.taken_status = 'taken' and x.moment in (m.moment, 'day')
                            order by x.moment = 'day', x.taken_at limit 1) l on true
       where p.patient_id = v_patient and p.status in ('active','paused') and supplement_plan_is_shared(p.care_plan_item_id)),
    own as (
      select 'own:' || i.id as id, i.name, m.moment, t.taken_at, t.id is not null as ticked,
             i.status = 'active' and m.moment = any (i.moments) and supplement_plan_is_due(i.days_rule, i.days_of_week, i.counted_from, v_day) as due, _supplement_item_names(i) as names
        from member_supplement_items i
        cross join lateral (select unnest(i.moments) as moment union select x.moment from member_supplement_ticks x where x.item_id = i.id and x.taken_date = v_day) m
        left join member_supplement_ticks t on t.item_id = i.id and t.taken_date = v_day and t.moment = m.moment
       where i.patient_id = v_patient and i.linked_plan_id is null),
    rows as (
      select x.*, case when x.ticked and (x.taken_at at time zone v_zone)::date = v_day then to_char(x.taken_at at time zone v_zone, 'HH24:MI') else v_times ->> x.moment end as at
        from (select * from plans union all select * from own) x where x.due or x.ticked)
    select jsonb_build_object('day', v_day, 'taken', coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id', r.id, 'name', r.name, 'moment', r.moment, 'at', r.at, 'ticked', r.ticked,
                                -- A prescription says itself how it is taken.
                                'effect', _supplement_effect(r.names, v_french) - case when r.id like 'own:%' then '' else 'empty_stomach' end)) order by r.at, lower(r.name), r.id), '[]'))
      from rows r);
end $$;

-- 'trains_morning' | 'trains_evening' | 'no_training'; null when the week is not saved, or is neither. A walk is not training.
create or replace function public._supplement_training_group(p_patient uuid)
returns text language sql stable set search_path = public, pg_temp as $$
  select case when count(t.at) = 0 then 'no_training' when count(*) filter (where t.at < '12:00') * 2 > count(*) then 'trains_morning'
              when count(*) filter (where t.at >= '16:00') * 2 > count(*) then 'trains_evening' end
    from member_food_life l
    left join lateral (select x ->> 'at' as at from jsonb_array_elements(l.data -> 'days') d cross join lateral jsonb_array_elements(d -> 'training') x where x ->> 'kind' <> 'walk') t on true
   where l.patient_id = p_patient group by l.patient_id;
$$;

-- [SupplementTip]: approved rows only. For a prescription the practitioner's words win: nothing about the moment or food, and nothing
-- learned that says another moment. A caution is always said.
create or replace function public.member_supplement_tips(p_id text)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  v_patient uuid := public.current_member_patient_id(); v_own boolean := p_id like 'own:%'; v_id uuid := _supplement_uuid(regexp_replace(p_id, '^own:', ''));
  i public.member_supplement_items%rowtype; p public.supplement_plans%rowtype; t public.supplement_timings%rowtype; u public.supplement_use_profiles%rowtype;
  v_french boolean; v_names text[]; v_moments text[]; v_food boolean; v_purpose text; v_out jsonb := '[]'; v_words jsonb; v_cited jsonb;
begin
  if v_patient is null then raise exception 'not a member session' using errcode = '42501'; end if;
  if v_own then
    select * into i from member_supplement_items x where x.id = v_id and x.patient_id = v_patient;
    if not found then raise exception 'supplement not found' using errcode = 'P0002'; end if;
    v_names := _supplement_item_names(i); v_purpose := i.purpose;
    select * into u from supplement_use_profiles x where x.entity_id = i.entity_id and x.status = 'approved'
       and exists (select 1 from substance_entities e where e.id = x.entity_id and e.status <> 'deprecated');
  else
    select * into p from supplement_plans x where x.id = v_id and x.patient_id = v_patient and x.status in ('active','paused') and supplement_plan_is_shared(x.care_plan_item_id);
    if not found then raise exception 'supplement not found' using errcode = 'P0002'; end if;
    v_names := _supplement_plan_names(p); v_purpose := 'practitioner';
  end if;
  v_french := _supplement_french(v_patient);
  select * into t from _supplement_main(v_names);

  if v_own then
    v_words := case when v_french then '{"morning":"le matin","noon":"à midi","evening":"le soir","bedtime":"au coucher","before_training":"avant l''entraînement","after_training":"après l''entraînement"}'::jsonb
                    else '{"morning":"in the morning","noon":"around midday","evening":"in the evening","bedtime":"at bedtime","before_training":"before training","after_training":"after training"}'::jsonb end;
    v_moments := coalesce(nullif(u.best_moments, '{}'), t.best_moments);
    -- The pages about the moment, not those about the pack.
    v_cited := _supplement_sources((select jsonb_agg(s) from jsonb_array_elements(u.sources) s where coalesce(s ->> 'about', 'moment') = 'moment'));
    if cardinality(v_moments) > 0 then
      v_out := v_out || jsonb_build_object('kind', 'moment', 'sources', case when cardinality(u.best_moments) > 0 then v_cited else _supplement_sources(t.sources) end,
        'text', case when v_french then 'Le meilleur moment : ' else 'Best moment: ' end
                || (select string_agg(v_words ->> m, case when v_french then ' ou ' else ' or ' end order by ord) from unnest(v_moments) with ordinality x(m, ord)) || '.');
    end if;
    v_food := coalesce(u.with_food, t.with_food);
    if u.with_food is null and t.empty_stomach then
      v_out := v_out || jsonb_build_object('kind', 'food', 'empty_stomach', true, 'text', case when v_french then 'De préférence à jeun.' else 'Best on an empty stomach.' end, 'sources', _supplement_sources(t.sources));
    elsif v_food is not null then
      v_out := v_out || jsonb_build_object('kind', 'food', 'sources', _supplement_sources(case when u.with_food is not null then u.sources else t.sources end),
        'text', case when v_food and v_french then 'De préférence avec un repas.' when v_food then 'Best taken with food.'
                     when v_french then 'Pas besoin de le prendre avec un repas.' else 'No need to take it with food.' end);
    end if;
  end if;
  if nullif(btrim(case when v_french then t.why_fr else t.why_en end), '') is not null then
    v_out := v_out || jsonb_build_object('kind', 'effect', 'text', btrim(case when v_french then t.why_fr else t.why_en end), 'sources', _supplement_sources(t.sources));
  end if;
  -- Of every compound in it, prescribed or not: a caution on the third line counts as much as one on the first.
  v_out := v_out || coalesce((
    select jsonb_agg(jsonb_build_object('kind', 'caution', 'text', x.text, 'sources', _supplement_sources(x.sources)) order by x.line) from (
      select case when v_french then c.caution_fr else c.caution_en end as text, c.sources, n.line from _supplement_compounds(v_names) n join supplement_timings c on c.key = n.key where c.status = 'approved') x
     where nullif(btrim(x.text), '') is not null), '[]');
  return v_out || coalesce((
    select jsonb_agg(jsonb_build_object('kind', 'learned', 'text', x.text, 'sources', '[]'::jsonb)) from (
      select case when v_french then s.text_fr else s.text_en end as text
        from _supplement_compounds(v_names) c join supplement_insights s on s.compound_key = c.key
        -- The count must still stand today.
        join supplement_learned n on (n.compound_key, n.purpose, n.moment, n.training_group) = (s.compound_key, s.purpose, s.moment, s.training_group) and n.share >= 0.5
       where s.status = 'approved' and s.purpose in ('any', v_purpose) and s.training_group in ('everyone', _supplement_training_group(v_patient))
         and (v_own or s.moment = any (p.moments))
       order by s.training_group = 'everyone', s.purpose = 'any', c.line limit 2) x), '[]');
end $$;

-- ══ 8. What the practice learns ═════════════════════════════════════════════════════════════════
-- Groups of at least 10 different people, or nothing. Someone "takes" it when the item is active and was ticked at that moment in the
-- last 28 days. Demo members never count. Where most agree, a sentence is drafted for a person to approve. A decided one
-- is touched only when most now take it at another moment: that is a new sentence, to be looked at again.
create or replace function public.supplement_learned_refresh()
returns integer language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_now timestamptz := clock_timestamp(); v_rows integer;
  c_people constant integer := 10;
  c_for constant jsonb := '{"sleep":["for sleep","pour le sommeil"],"recovery":["for recovery","pour la récupération"],"training":["for training","pour l''entraînement"],"focus":["for focus","pour la concentration"],
    "energy":["for energy","pour l''énergie"],"digestion":["for digestion","pour la digestion"],"immunity":["for immunity","pour l''immunité"],"skin_hair":["for skin and hair","pour la peau et les cheveux"],
    "bones_joints":["for bones and joints","pour les os et les articulations"],"general":["for general health","pour la santé en général"]}';
  c_when constant jsonb := '{"morning":["in the morning","le matin"],"noon":["around midday","à midi"],"evening":["in the evening","le soir"],"bedtime":["at bedtime","au coucher"]}';
begin
  perform pg_advisory_xact_lock(hashtextextended('supplement_learned', 0));
  with takes as materialized (
    select distinct i.patient_id, c.key, v.purpose, m.moment
      from member_supplement_items i
      join patients p on p.id = i.patient_id and p.clinic_id is distinct from 'dec0dec1-0000-4000-a000-000000000001'::uuid and p.archived_at is null
      cross join lateral _supplement_compounds(_supplement_item_names(i)) c
      cross join lateral unnest(i.moments) m(moment)
      cross join lateral (values ('any'), (i.purpose)) v(purpose)
     where i.status = 'active' and i.linked_plan_id is null and m.moment <> 'day' and v.purpose is not null
       and exists (select 1 from member_supplement_ticks t where t.item_id = i.id and t.moment = m.moment and t.taken_date > current_date - 28)),
  who as materialized (
    select x.patient_id, g.training_group from (select distinct patient_id from takes) x
     cross join lateral (values ('everyone'), (_supplement_training_group(x.patient_id))) g(training_group) where g.training_group is not null),
  everyone as (select t.key, t.purpose, w.training_group, count(distinct t.patient_id) as people from takes t join who w using (patient_id) group by 1, 2, 3),
  at_moment as (select t.key, t.purpose, w.training_group, t.moment, count(distinct t.patient_id) as people from takes t join who w using (patient_id) group by 1, 2, 3, 4)
  insert into supplement_learned as l (compound_key, purpose, moment, training_group, people, share, computed_at)
  select a.key, a.purpose, a.moment, a.training_group, a.people, round(a.people::numeric / e.people, 3), v_now
    from at_moment a join everyone e using (key, purpose, training_group) where a.people >= c_people
  on conflict (compound_key, purpose, moment, training_group) do update set people = excluded.people, share = excluded.share, computed_at = excluded.computed_at;
  get diagnostics v_rows = row_count;
  delete from supplement_learned where computed_at <> v_now;

  insert into supplement_insights as s (compound_key, purpose, moment, training_group, text_en, text_fr)
  select distinct on (l.compound_key, l.purpose) l.compound_key, l.purpose, l.moment, 'everyone',
         'In our practice, most people who take ' || concat_ws(' ', t.name_en, c_for #>> array[l.purpose, '0']) || ' take it ' || (c_when #>> array[l.moment, '0']) || '.',
         'Dans notre pratique, la plupart des personnes qui prennent ce complément (' || t.name_fr || ')' || coalesce(' ' || (c_for #>> array[l.purpose, '1']), '') || ' le prennent ' || (c_when #>> array[l.moment, '1']) || '.'
    from supplement_learned l join supplement_timings t on t.key = l.compound_key
   where l.training_group = 'everyone' and l.share >= 0.6 and (l.purpose = 'any' or c_for ? l.purpose)
   order by l.compound_key, l.purpose, l.share desc, l.moment
  on conflict (compound_key, purpose, training_group) do update set moment = excluded.moment, text_en = excluded.text_en, text_fr = excluded.text_fr,
         status = 'ai_draft', approved_by = null, approved_at = null, updated_at = now()
   where s.moment <> excluded.moment;
  return v_rows;
end $$;

-- ══ 9. The practice decides ═════════════════════════════════════════════════════════════════════
create or replace function public._supplement_reviewer()
returns uuid language plpgsql stable set search_path = public, pg_temp as $$
declare v uuid;
begin
  -- The demo clinic has leads too: they look at nothing here and decide nothing.
  if not coalesce(public.is_lead_or_above(), false) or public.is_demo_user() then raise exception 'lead or above only' using errcode = '42501'; end if;
  select u.id into v from users u where u.auth_user_id = auth.uid() and u.status = 'active' limit 1;
  if v is null then raise exception 'lead or above only' using errcode = '42501'; end if;
  return v;
end $$;

-- What waits for a look, newest first: [{kind, id, title, since, data, sources}]. `data` holds the fields p_edits may correct.
create or replace function public.staff_supplement_reviews()
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  perform _supplement_reviewer();
  return (select coalesce(jsonb_agg(jsonb_build_object('kind', x.kind, 'id', x.id, 'title', x.title, 'since', x.since, 'data', x.data, 'sources', x.sources) order by x.since desc, x.kind, x.id), '[]') from (
    select 'product' as kind, e.id::text as id, e.canonical_name as title, e.created_at as since,
           _supplement_bank_product(e.id) || jsonb_build_object('asked', coalesce((select sum(l.asked) from supplement_lookups l where l.entity_id = e.id), 0),
             'images', (select coalesce(jsonb_agg(jsonb_build_object('kind', i.kind, 'bucket', i.bucket, 'path', i.storage_path, 'source_url', i.source_url) order by i.kind), '[]') from product_images i where i.entity_id = e.id)) as data,
           coalesce((select l.sources from supplement_lookups l where l.entity_id = e.id and l.status = 'done' order by l.finished_at desc limit 1), '[]') as sources
      from substance_entities e where e.kind = 'supplement_product' and e.status = 'draft'
    union all
    select 'use', u.entity_id::text, e.canonical_name, u.created_at, to_jsonb(u) - array['sources','entity_id','approved_by','approved_at']
             || jsonb_build_object('moments_why', coalesce((select l.product -> 'moments_why' from supplement_lookups l where l.entity_id = e.id and l.status = 'done' order by l.finished_at desc limit 1), '[]')), u.sources
      from supplement_use_profiles u join substance_entities e on e.id = u.entity_id where u.status = 'ai_draft' and e.status <> 'deprecated'
    union all
    select 'timing', t.key, t.name_en, t.created_at, to_jsonb(t) - array['sources','approved_by','approved_at'], t.sources from supplement_timings t where t.status = 'ai_draft'
    union all
    select 'insight', s.id::text, s.text_en, s.created_at, to_jsonb(s) - array['approved_by','approved_at'] || jsonb_build_object('people', l.people, 'share', l.share), '[]'
      from supplement_insights s join supplement_learned l on (l.compound_key, l.purpose, l.moment, l.training_group) = (s.compound_key, s.purpose, s.moment, s.training_group) where s.status = 'ai_draft') x);
end $$;

-- Approve or refuse, with corrections. A decided row may be decided again. A product: approve = verified, refuse = deprecated (gone for
-- every member, never searched again); `facts` in its edits replaces the composition. p_id = the uuid, or the key of a timing.
create or replace function public.staff_supplement_decide(p_kind text, p_id text, p_approve boolean, p_edits jsonb default null)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_user uuid := _supplement_reviewer(); v_edits jsonb := coalesce(nullif(p_edits, 'null'), '{}'); v_allowed text[]; v_status text := case when p_approve then 'approved' else 'rejected' end;
  e public.substance_entities%rowtype; u public.supplement_use_profiles%rowtype; t public.supplement_timings%rowtype; s public.supplement_insights%rowtype;
  v_product jsonb; v_maker uuid; v_bad text; v_item record;
begin
  if p_approve is null then raise exception 'approve must be true or false' using errcode = '22023'; end if;
  v_allowed := case p_kind
    when 'product' then array['name','brand','facts','per','unit','units_per_serving','other_ingredients']
    when 'use' then array['form','taken_as','temperature','rhythm','best_moments','with_food','other_ingredients','sources']
    when 'timing' then array['name_en','name_fr','aliases','kind','starts_min','peaks_min','ends_min','ends_is_floor','half_life_low_min','half_life_high_min','best_moments','with_food','empty_stomach','hours_before_bed','why_en','why_fr','caution_en','caution_fr','sources']
    when 'insight' then array['text_en','text_fr'] end;
  if v_allowed is null then raise exception 'kind must be one of: product, use, timing, insight' using errcode = '22023'; end if;
  if jsonb_typeof(v_edits) <> 'object' or pg_column_size(v_edits) > 65536 then raise exception 'edits is not an object' using errcode = '22023'; end if;
  select min(k) into v_bad from jsonb_object_keys(v_edits) k where k <> all (v_allowed);
  if v_bad is not null then raise exception '% cannot be corrected here', left(v_bad, 40) using errcode = '22023'; end if;

  if p_kind = 'product' then
    perform pg_advisory_xact_lock(hashtextextended('supplement_bank', 0));
    select * into e from substance_entities x where x.id = _supplement_uuid(p_id) and x.kind = 'supplement_product' for update;
    if not found then raise exception 'not found' using errcode = 'P0002'; end if;
    if v_edits <> '{}' then
      v_product := _supplement_bank_product(e.id);
      if v_product is null then raise exception 'approve this product before correcting it' using errcode = '22023'; end if;
      v_product := supplement_product_clean(v_product || v_edits);
      if v_edits ? 'brand' and v_product ->> 'brand' is not null then
        insert into manufacturers (name) values (v_product ->> 'brand') on conflict (name) do update set name = excluded.name returning id into v_maker;
      end if;
      update substance_entities set canonical_name = case when v_edits ? 'name' then v_product ->> 'name' else canonical_name end,
             manufacturer_id = case when v_edits ? 'brand' then v_maker else manufacturer_id end where id = e.id;
      if v_edits ?| array['facts','per','unit','units_per_serving'] then
        delete from product_ingredients where product_entity_id = e.id;
        perform _supplement_write_lines(e.id, v_product);
      end if;
      if v_edits ? 'other_ingredients' then
        insert into supplement_use_profiles as x (entity_id, other_ingredients) values (e.id, v_product ->> 'other_ingredients')
        on conflict (entity_id) do update set other_ingredients = excluded.other_ingredients, updated_at = now();
      end if;
      -- Members who hold what the machine had read get the corrected one; what they read or wrote themselves stays.
      if p_approve then
        for v_item in select i.id from member_supplement_items i where i.entity_id = e.id and i.status = 'active' and i.product ->> 'ref' = 'catalogue:' || e.id
                    and i.product ->> 'source' in ('web','catalogue') order by i.id loop
          perform _supplement_item_fill(v_item.id, e.id);
        end loop;
      end if;
    end if;
    v_status := case when p_approve then 'verified' else 'deprecated' end;
    update substance_entities set status = v_status, verified_by = case when p_approve then v_user end, verified_at = case when p_approve then now() end, updated_at = now() where id = e.id;
  elsif p_kind = 'use' then
    select * into u from supplement_use_profiles x where x.entity_id = _supplement_uuid(p_id) for update;
    if not found then raise exception 'not found' using errcode = 'P0002'; end if;
    u := jsonb_populate_record(u, v_edits);
    update supplement_use_profiles set form = u.form, taken_as = u.taken_as, temperature = u.temperature, rhythm = u.rhythm, best_moments = u.best_moments, with_food = u.with_food,
           other_ingredients = u.other_ingredients, sources = u.sources, status = v_status, approved_by = case when p_approve then v_user end, approved_at = case when p_approve then now() end, updated_at = now()
     where entity_id = u.entity_id;
  elsif p_kind = 'timing' then
    select * into t from supplement_timings x where x.key = p_id for update;
    if not found then raise exception 'not found' using errcode = 'P0002'; end if;
    t := jsonb_populate_record(t, v_edits);
    if p_approve and t.kind = 'felt' and t.peaks_min is null and (t.starts_min is null or t.ends_min is null) then
      raise exception 'a felt compound needs its peak, or its start and its end' using errcode = '22023';
    end if;
    if p_approve and (nullif(btrim(t.caution_en), '') is null) <> (nullif(btrim(t.caution_fr), '') is null) then
      raise exception 'the caution is missing in one language' using errcode = '22023';
    end if;
    update supplement_timings set name_en = t.name_en, name_fr = t.name_fr, aliases = t.aliases, kind = t.kind, starts_min = t.starts_min, peaks_min = t.peaks_min, ends_min = t.ends_min,
           ends_is_floor = t.ends_is_floor, half_life_low_min = t.half_life_low_min, half_life_high_min = t.half_life_high_min, best_moments = t.best_moments, with_food = t.with_food, empty_stomach = t.empty_stomach, hours_before_bed = t.hours_before_bed,
           why_en = t.why_en, why_fr = t.why_fr, caution_en = nullif(btrim(t.caution_en), ''), caution_fr = nullif(btrim(t.caution_fr), ''), sources = t.sources, status = v_status, approved_by = case when p_approve then v_user end, approved_at = case when p_approve then now() end, updated_at = now()
     where key = t.key;
  else
    select * into s from supplement_insights x where x.id = _supplement_uuid(p_id) for update;
    if not found then raise exception 'not found' using errcode = 'P0002'; end if;
    s := jsonb_populate_record(s, v_edits);
    update supplement_insights set text_en = s.text_en, text_fr = s.text_fr, status = v_status, approved_by = case when p_approve then v_user end, approved_at = case when p_approve then now() end, updated_at = now()
     where id = s.id;
  end if;
  insert into supplement_decisions (kind, item_id, approved, edits, decided_by) values (p_kind, p_id, p_approve, nullif(v_edits, '{}'), v_user);
  return jsonb_build_object('kind', p_kind, 'id', p_id, 'status', v_status);
end $$;

-- ══ 10. The daily allowance ═════════════════════════════════════════════════════════════════════
-- Live text + supplement_web, kitchen, recipe.
create or replace function public.member_ai_take(p_feature text)
returns boolean language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_patient uuid; v_day date := (now() at time zone 'Europe/Zurich')::date;
  v_limit int := case p_feature when 'coach' then 30 when 'talk' then 20 when 'menu' then 10 when 'supplement' then 15
                                    when 'supplement_web' then 5 when 'kitchen' then 6 when 'recipe' then 6 end;
begin
  if v_limit is null then raise exception 'feature must be one of: coach, talk, menu, supplement, supplement_web, kitchen, recipe' using errcode = '22023'; end if;
  if public.is_demo_user() then return false; end if;
  v_patient := public._food_member();
  -- both counts are read and raised under one lock, or many calls at once would all see 999
  perform pg_advisory_xact_lock(hashtextextended('member_ai_usage', 0));
  if (select coalesce(sum(u.uses), 0) from public.member_ai_usage u where u.day = v_day) >= 1000 then return false; end if;
  insert into public.member_ai_usage as u (patient_id, day, feature, uses) values (v_patient, v_day, p_feature, 1)
  on conflict (patient_id, day, feature) do update set uses = u.uses + 1 where u.uses < v_limit;
  return found;
end $$;

-- ══ 11. Pictures ════════════════════════════════════════════════════════════════════════════════
-- A member may read a picture of a product of the bank that was not taken out, and nothing else in the bucket.
create or replace function public.supplement_image_member_can_read(p_name text)
returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select public.current_member_patient_id() is not null and exists (
    select 1 from product_images i join substance_entities e on e.id = i.entity_id
     where i.bucket = 'product-images' and i.storage_path = p_name and e.kind = 'supplement_product' and e.status <> 'deprecated');
$$;
create index if not exists product_images_path_idx on public.product_images (storage_path) where bucket = 'product-images';

drop policy if exists supplement_images_member_read on storage.objects;
create policy supplement_images_member_read on storage.objects for select to authenticated
  using (bucket_id = 'product-images' and (select public.supplement_image_member_can_read(objects.name)));
drop policy if exists supplement_images_staff_read on storage.objects;
create policy supplement_images_staff_read on storage.objects for select to authenticated
  using (bucket_id = 'product-images' and (select public.get_current_user_role()) is not null);
-- LEFT TO THE OWNER: the bucket already has a policy that lets anyone holding the public key read all of it, which makes the two above
-- the wider door's equals. The bucket is empty today and no code of ours reads it. To close it:
--   drop policy "Public read access for product images" on storage.objects;

-- ══ 12. Rights on functions, nightly run ════════════════════════════════════════════════════════
do $$
declare f record;
begin
  -- Supabase grants every new function to everyone: taken away by name.
  for f in select p.oid::regprocedure as sig, p.proname as name from pg_proc p where p.pronamespace = 'public'::regnamespace
            and p.proname in ('supplement_fold','_supplement_full_name','_supplement_uuid','_supplement_lookup_status','_supplement_french','_supplement_sources','supplement_unit_word','_supplement_compounds',
              '_supplement_main','_supplement_effect','_supplement_item_names','_supplement_plan_names','_supplement_extras','_supplement_bank_product','_supplement_write_lines','_supplement_item_fill','_supplement_item_complete',
              '_supplement_usual_times','_supplement_training_group','_supplement_reviewer','supplement_lookup_start','supplement_lookup_step','supplement_lookup_finish','supplement_learned_refresh',
              'member_supplement_catalogue','member_own_supplements','member_own_supplement_put','member_supplement_lookup','member_supplement_day','member_supplement_tips','member_ai_take',
              'staff_supplement_reviews','staff_supplement_decide','supplement_image_member_can_read') loop
    execute format('revoke all on function %s from public, anon, authenticated', f.sig);
    execute format('grant execute on function %s to service_role', f.sig);
    if f.name like 'member\_%' or f.name like 'staff\_%' or f.name = 'supplement_image_member_can_read' then execute format('grant execute on function %s to authenticated', f.sig); end if;
  end loop;

  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('supplement-learned-refresh', '50 3 * * *', 'select public.supplement_learned_refresh()');
  end if;
end $$;
