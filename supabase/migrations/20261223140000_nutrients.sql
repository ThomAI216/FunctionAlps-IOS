-- Every nutrient the catalogue holds, for one meal and for one day, in one shape (owner, 2026-12-23).
-- See docs/NUTRIENTS.md. The app showed 21 nutrients; nb_nutrients has 141 and real meals carry up to 121.
--
-- WHAT. Three small reference tables (groups, the names and the one plain sentence, the reference-intake sets),
-- rows added to nutrient_reference_intakes where a recognised adult reference exists, and two read-only
-- functions for the app: member_nutrients(meal|day) and member_nutrient_catalogue(locale).
-- It changes no member row, no existing column and no existing value. The micronutrient score is the one the app
-- computes today (Core/Nutrition/MicroCoverage.swift), moved here unchanged — not a new score.

-- ── Groups ────────────────────────────────────────────────────────────────────────────────────────────────────────────
-- Display order and colour name live here, not in the app. `tint` is the app's FuelTint name.
create table if not exists public.nb_nutrient_groups (
  code       text primary key,
  rank       int  not null unique,
  tint       text not null,
  name_en    text not null,
  name_fr    text not null,
  note       text
);
comment on table public.nb_nutrient_groups is 'Display order, colour name and localised name of each nb_nutrients.group_code. docs/NUTRIENTS.md';

insert into public.nb_nutrient_groups (code, rank, tint, name_en, name_fr, note) values
  ('vitamin',       1,  'vitamins',    'Vitamins',            'Vitamines',              null),
  ('mineral',       2,  'minerals',    'Minerals',            'Minéraux',               null),
  ('amino_acid',    3,  'aminoAcids',  'Amino acids',         'Acides aminés',          'no reference intake for a single amino acid'),
  ('fatty_acid',    4,  'fattyAcids',  'Fatty acids',         'Acides gras',            'references only for ALA, LA and EPA+DHA'),
  ('carotenoid',    5,  'carotenoids', 'Carotenoids',         'Caroténoïdes',           'no reference intake'),
  ('other',         6,  'compounds',   'Other compounds',     'Autres composés',        'reference intake for choline only'),
  ('carbohydrate',  7,  'carbs',       'Carbohydrates',       'Glucides',               null),
  ('fat_class',     8,  'fat',         'Fats',                'Lipides',                null),
  ('fibre',         9,  'fibre',       'Fibre',               'Fibres',                 null),
  ('energy_macro', 10,  'kcal',        'Energy and macros',   'Énergie et macros',      null),
  ('omega_metric', 11,  'omega',       'Omega balance',       'Équilibre oméga',        'computed from the single fatty acids')
on conflict (code) do update set rank = excluded.rank, tint = excluded.tint,
  name_en = excluded.name_en, name_fr = excluded.name_fr, note = excluded.note;

-- ── Names and the one plain sentence ──────────────────────────────────────────────────────────────────────────────────
-- `about`: what it is, where it is found in food, what the body does with it. No health claim, no advice, no amount
-- to take, no disease. `about_source`: 'written' = written for this app from general nutrition knowledge,
-- 'library' = nb_micronutrient_library already covers it (the clinician text is served as it is), or a DOI.
create table if not exists public.nb_nutrient_text (
  nutrient_key  text not null references public.nb_nutrients(key) on update cascade,
  locale        text not null check (locale in ('en','fr')),
  name          text not null,
  about         text,
  about_source  text,
  primary key (nutrient_key, locale)
);
comment on table public.nb_nutrient_text is 'Member-facing name and one plain sentence per nutrient, per locale. Seeded by 20261223140100_nutrient_names.sql. docs/NUTRIENTS.md';

alter table public.nb_nutrient_groups enable row level security;
alter table public.nb_nutrient_text   enable row level security;
-- Reference data, read through the definer functions below (as nb_nutrients: a policy, no table grant).
do $$ begin
  if not exists (select 1 from pg_policy where polname = 'nb_nutrient_groups_service_role' and polrelid = 'public.nb_nutrient_groups'::regclass) then
    create policy nb_nutrient_groups_service_role on public.nb_nutrient_groups for all to service_role using (true) with check (true);
  end if;
  if not exists (select 1 from pg_policy where polname = 'nb_nutrient_text_service_role' and polrelid = 'public.nb_nutrient_text'::regclass) then
    create policy nb_nutrient_text_service_role on public.nb_nutrient_text for all to service_role using (true) with check (true);
  end if;
end $$;

-- ── Where a reference intake comes from ───────────────────────────────────────────────────────────────────────────────
-- `precedence`: the lower number wins when two sets give a value for the same nutrient.
create table if not exists public.nutrient_reference_sets (
  set_code   text primary key,
  name       text not null,
  body       text not null,
  year       int,
  url        text,
  precedence int  not null,
  note       text
);
comment on table public.nutrient_reference_sets is 'The published sets nutrient_reference_intakes_daily draws on. docs/NUTRIENTS.md';

insert into public.nutrient_reference_sets (set_code, name, body, year, url, precedence, note) values
  ('efsa_drv_2017', 'Dietary reference values for the EU, summary report', 'EFSA', 2017,
   'https://www.efsa.europa.eu/en/supporting/pub/e15121', 10, 'the default set: Switzerland follows the European values'),
  ('efsa_sodium_2019', 'Dietary reference values for sodium', 'EFSA', 2019,
   'https://www.efsa.europa.eu/en/efsajournal/pub/5778', 20, 'later opinion, not in the 2017 summary tables'),
  ('efsa_chloride_2019', 'Dietary reference values for chloride', 'EFSA', 2019,
   'https://www.efsa.europa.eu/en/efsajournal/pub/5779', 20, 'later opinion, not in the 2017 summary tables'),
  ('us_dri', 'Dietary Reference Intakes', 'US National Academies (IOM/NASEM)', 2005,
   'https://nap.nationalacademies.org/read/11537', 50, 'used only where EFSA sets no per-day adult value')
on conflict (set_code) do update set name = excluded.name, body = excluded.body, year = excluded.year,
  url = excluded.url, precedence = excluded.precedence, note = excluded.note;

-- What each `kind` means in words the app can show. PRI/RDA = a reference intake (covers almost everyone),
-- AI = an adequate intake (an observed intake assumed to be enough, weaker evidence), AR = the average requirement,
-- SAI = safe and adequate, RI = a range of a day's energy, average = a measured population intake, no recommendation.
create table if not exists public.nutrient_reference_kinds (
  kind  text primary key,
  basis text not null,
  note  text
);
insert into public.nutrient_reference_kinds (kind, basis, note) values
  ('PRI',     'reference_intake',           'population reference intake (EFSA)'),
  ('RDA',     'reference_intake',           'recommended dietary allowance (US DRI)'),
  ('AI',      'adequate_intake',            'adequate intake: an observed intake taken as enough'),
  ('AR',      'average_requirement',        'average requirement: half a population needs less'),
  ('SAI',     'safe_and_adequate_intake',   'safe and adequate intake (EFSA 2019 sodium)'),
  ('RI',      'reference_range',            'a share of a day''s energy, not a per-day amount'),
  ('average', 'population_average',         'a measured population intake, not a recommendation')
on conflict (kind) do update set basis = excluded.basis, note = excluded.note;

-- nutrient_reference_intakes_daily is a view on nutrient_reference_intakes: rows go into the table. The view only knows PRI, AI, RI and
-- AR, so member_nutrients reads the table itself. Its kinds are widened by the three used below; nothing that was allowed is refused.
alter table public.nutrient_reference_intakes drop constraint if exists nutrient_reference_intakes_kind_check;
alter table public.nutrient_reference_intakes add constraint nutrient_reference_intakes_kind_check
  check (kind = any (array['PRI','AI','RI','AR','none_set','todo','RDA','SAI','average']));

-- Published reference data: a signed-in person may read it, only the service role writes it.
do $$
declare t text;
begin
  foreach t in array array['nutrient_reference_sets','nutrient_reference_kinds'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists %s_read on public.%I', t, t);
    execute format('create policy %s_read on public.%I for select to authenticated using (true)', t, t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
    execute format('grant all on public.%I to service_role', t);
  end loop;
end $$;

-- Added here, as data: a recognised adult per-day reference for nutrients the 2017 summary tables do not give one for.
-- Nothing is invented. What is still empty, and why, is in docs/NUTRIENTS.md.
insert into public.nutrient_reference_intakes (nutrient_id, set_code, sex, life_stage, kind, basis, amount, unit, citation, note)
select n.id, v.set_code, v.sex, v.life_stage, v.kind, 'per_day', v.amount, v.unit, v.citation, v.note from (values
  ('sodium_mg',    'efsa_sodium_2019',   'any',    'adult', 'SAI', 2000, 'mg',
   'EFSA NDA Panel 2019, Dietary reference values for sodium, EFSA Journal 17(9):5778', 'safe and adequate for adults, not a target to reach'),
  ('chloride_mg',  'efsa_chloride_2019', 'any',    'adult', 'AI',  3100, 'mg',
   'EFSA NDA Panel 2019, Dietary reference values for chloride, EFSA Journal 17(9):5779', 'set equimolar to the sodium value'),
  ('thiamin_mg',   'us_dri', 'male',   'adult', 'RDA', 1.2, 'mg', 'IOM 1998, DRI for thiamin, riboflavin, niacin, B6, folate, B12, pantothenic acid, biotin and choline',
   'EFSA gives thiamin per megajoule of energy (0.1 mg/MJ), so it has no per-day value'),
  ('thiamin_mg',   'us_dri', 'female', 'adult', 'RDA', 1.1, 'mg', 'IOM 1998, DRI for thiamin, riboflavin, niacin, B6, folate, B12, pantothenic acid, biotin and choline',
   'EFSA gives thiamin per megajoule of energy (0.1 mg/MJ), so it has no per-day value'),
  ('niacin_mg',    'us_dri', 'male',   'adult', 'RDA', 16, 'mg', 'IOM 1998, DRI (niacin), expressed in mg niacin equivalents',
   'mg niacin equivalents; the stored niacin_mg is preformed niacin only, so the percentage is a floor'),
  ('niacin_mg',    'us_dri', 'female', 'adult', 'RDA', 14, 'mg', 'IOM 1998, DRI (niacin), expressed in mg niacin equivalents',
   'mg niacin equivalents; the stored niacin_mg is preformed niacin only, so the percentage is a floor'),
  ('ala_g',        'us_dri', 'male',   'adult', 'AI',  1.6, 'g', 'IOM 2005, DRI for energy, carbohydrate, fibre, fat, fatty acids, cholesterol, protein and amino acids',
   'EFSA gives alpha-linolenic acid as 0.5 % of energy, which is not a per-day amount'),
  ('ala_g',        'us_dri', 'female', 'adult', 'AI',  1.1, 'g', 'IOM 2005, DRI for energy, carbohydrate, fibre, fat, fatty acids, cholesterol, protein and amino acids',
   'EFSA gives alpha-linolenic acid as 0.5 % of energy, which is not a per-day amount'),
  ('la_g',         'us_dri', 'male',   'adult', 'AI',  17, 'g', 'IOM 2005, DRI for energy, carbohydrate, fibre, fat, fatty acids, cholesterol, protein and amino acids',
   'adults 19 to 50; 14 g from 51. EFSA gives linoleic acid as 4 % of energy'),
  ('la_g',         'us_dri', 'female', 'adult', 'AI',  12, 'g', 'IOM 2005, DRI for energy, carbohydrate, fibre, fat, fatty acids, cholesterol, protein and amino acids',
   'adults 19 to 50; 11 g from 51. EFSA gives linoleic acid as 4 % of energy'),
  ('chromium_mcg', 'us_dri', 'male',   'adult', 'AI',  35, 'mcg', 'IOM 2001, DRI for vitamin A, vitamin K, arsenic, boron, chromium, copper, iodine, iron, manganese, molybdenum, nickel, silicon, vanadium and zinc',
   'adults 19 to 50; 30 µg from 51. EFSA set no value for chromium'),
  ('chromium_mcg', 'us_dri', 'female', 'adult', 'AI',  25, 'mcg', 'IOM 2001, DRI for vitamin A, vitamin K, arsenic, boron, chromium, copper, iodine, iron, manganese, molybdenum, nickel, silicon, vanadium and zinc',
   'adults 19 to 50; 20 µg from 51. EFSA set no value for chromium'),
  ('vitamin_a_mcg','us_dri', 'male',   'adult', 'RDA', 900, 'mcg', 'IOM 2001, DRI (vitamin A), expressed in µg retinol activity equivalents',
   'µg retinol activity equivalents, the stored definition. EFSA''s 750 µg is retinol equivalents and belongs to vitamin_a_re_mcg'),
  ('vitamin_a_mcg','us_dri', 'female', 'adult', 'RDA', 700, 'mcg', 'IOM 2001, DRI (vitamin A), expressed in µg retinol activity equivalents',
   'µg retinol activity equivalents, the stored definition. EFSA''s 650 µg is retinol equivalents and belongs to vitamin_a_re_mcg')
) v (nutrient_key, set_code, sex, life_stage, kind, amount, unit, citation, note)
join public.nb_nutrients n on n.key = v.nutrient_key
on conflict (nutrient_id, set_code, sex, life_stage, kind, basis) do update set
  amount = excluded.amount, unit = excluded.unit, citation = excluded.citation, note = excluded.note;

-- ── Reading a meal's stored totals ────────────────────────────────────────────────────────────────────────────────────
-- `micronutrient_totals` names four things differently from nb_nutrients. EPA and DHA are stored in mg because the food
-- resolver converts them (supabase/functions/_shared/meals/micro-keys.ts); the two omega totals are an older, narrower
-- sum than the catalogue's own definition, so they are used only when the single acids are missing (`legacy`).
create or replace function public._nutrient_totals_alias()
returns table (key text, json_key text, scale numeric, legacy boolean)
language sql immutable set search_path = public, pg_temp as $$
  values ('epa_g', 'epa_mg', 0.001, false),
         ('dha_g', 'dha_mg', 0.001, false),
         ('omega3_total_g', 'omega3_g', 1, true),
         ('omega6_total_g', 'omega6_g', 1, true)
$$;

-- The totals' own number for a key: the key itself, else the unit alias. Null when the meal has none.
create or replace function public._nutrient_raw(p_totals jsonb, p_key text)
returns numeric language sql immutable set search_path = public, pg_temp as $$
  select coalesce(
    case when jsonb_typeof(p_totals -> p_key) = 'number' then (p_totals ->> p_key)::numeric end,
    (select (p_totals ->> a.json_key)::numeric * a.scale
       from public._nutrient_totals_alias() a
      where a.key = p_key and not a.legacy and jsonb_typeof(p_totals -> a.json_key) = 'number'
      limit 1))
$$;

-- nb_nutrients.formula, evaluated. `sum`: terms, each with alternative keys, an optional weight, `required`;
-- a missing required term means no data. `ratio`: num / den. Calls _nutrient_amount back for a computed term,
-- which the seven stored formulas never make circular.
create or replace function public._nutrient_formula(p_totals jsonb, p_formula jsonb)
returns numeric language plpgsql stable set search_path = public, pg_temp as $$
declare
  t jsonb; v numeric; s numeric := 0; got boolean := false; num numeric; den numeric;
begin
  if p_formula is null then return null; end if;

  if p_formula ->> 'op' = 'ratio' then
    num := public._nutrient_amount(p_totals, p_formula ->> 'num');
    den := public._nutrient_amount(p_totals, p_formula ->> 'den');
    if num is null or den is null or den = 0 then return null; end if;
    return num / den;
  end if;

  if p_formula ->> 'op' <> 'sum' then return null; end if;

  for t in select e.value from jsonb_array_elements(p_formula -> 'terms') with ordinality e(value, pos) order by e.pos loop
    v := (select public._nutrient_raw(p_totals, a.value #>> '{}')
            from jsonb_array_elements(t -> 'alts') with ordinality a(value, pos)
           where public._nutrient_raw(p_totals, a.value #>> '{}') is not null
           order by a.pos limit 1);
    if v is null then
      if coalesce((t ->> 'required')::boolean, false) then return null; end if;
    else
      s := s + v * coalesce((t ->> 'w')::numeric, 1);
      got := true;
    end if;
  end loop;

  if not got then return null; end if;
  return s * coalesce((p_formula ->> 'scale')::numeric, 1);
end $$;

-- The amount of one nutrient in these totals: stored, else computed from the catalogue's formula, else the legacy total.
create or replace function public._nutrient_amount(p_totals jsonb, p_key text)
returns numeric language sql stable set search_path = public, pg_temp as $$
  select coalesce(
    public._nutrient_raw(p_totals, p_key),
    (select public._nutrient_formula(p_totals, n.formula) from public.nb_nutrients n where n.key = p_key and n.kind = 'computed'),
    (select (p_totals ->> a.json_key)::numeric * a.scale
       from public._nutrient_totals_alias() a
      where a.key = p_key and a.legacy and jsonb_typeof(p_totals -> a.json_key) = 'number' limit 1))
$$;

-- Which of the three it came from, for the same key and totals.
create or replace function public._nutrient_origin(p_totals jsonb, p_key text)
returns text language sql stable set search_path = public, pg_temp as $$
  select case
    when public._nutrient_raw(p_totals, p_key) is not null then 'stored'
    when (select public._nutrient_formula(p_totals, n.formula) from public.nb_nutrients n
           where n.key = p_key and n.kind = 'computed') is not null then 'computed'
    when exists (select 1 from public._nutrient_totals_alias() a
                  where a.key = p_key and a.legacy and jsonb_typeof(p_totals -> a.json_key) = 'number') then 'legacy'
  end
$$;

-- The `micronutrient_totals` field a nutrient is counted under, for presence (`MicroPresence` in the app).
create or replace function public._nutrient_field(p_key text)
returns text language sql immutable set search_path = public, pg_temp as $$
  select coalesce((select a.json_key from public._nutrient_totals_alias() a where a.key = p_key and not a.legacy limit 1), p_key)
$$;

-- The 34 keys of the food catalogue (_shared/meals/micro-keys.ts) and the three that are all but empty in it.
create or replace function public._catalogue_micro_keys()
returns text[] language sql immutable set search_path = pg_temp as $$
  select array['sugar_g','saturated_fat_g','alcohol_g','omega3_g','omega6_g','ala_g','epa_mg','dha_mg',
               'vitamin_a_mcg','vitamin_c_mg','vitamin_d_mcg','vitamin_e_mg','vitamin_k_mcg','vitamin_k2_mcg',
               'thiamin_mg','riboflavin_mg','niacin_mg','b6_mg','b12_mcg','folate_mcg','biotin_mcg','choline_mg',
               'calcium_mg','iron_mg','magnesium_mg','phosphorus_mg','potassium_mg','sodium_mg','zinc_mg',
               'selenium_mcg','iodine_mcg','copper_mg','manganese_mg','chromium_mcg']
$$;

create or replace function public._nutrient_sparse_fields()
returns text[] language sql immutable set search_path = pg_temp as $$
  select array['biotin_mcg','chromium_mcg','vitamin_k2_mcg']
$$;

-- ── The score the app already computes ────────────────────────────────────────────────────────────────────────────────
-- Core/Nutrition/MicroCoverage.swift, itself the Expo app's lib/data/nutrients.ts table. Kept to the letter so the
-- number does not move when the app reads it from here: 21 nutrients, each capped at 100 %, averaged over the ones
-- that have a value. Vitamin K2 has no reference and is listed, never scored. These targets are NOT the reference
-- intakes shown per line (those come from nutrient_reference_intakes_daily); docs/NUTRIENTS.md says where they differ.
create or replace function public._micro_score_targets()
returns table (key text, field text, rda_male numeric, rda_female numeric)
language sql immutable set search_path = pg_temp as $$
  values ('vitamin_d3',  'vitamin_d_mcg',  50::numeric, 50::numeric),
         ('vitamin_c',   'vitamin_c_mg',   90,   75),
         ('vitamin_b12', 'b12_mcg',        2.4,  2.4),
         ('folate',      'folate_mcg',     400,  400),
         ('vitamin_a',   'vitamin_a_mcg',  900,  700),
         ('vitamin_k2',  'vitamin_k2_mcg', null, null),
         ('vitamin_e',   'vitamin_e_mg',   15,   15),
         ('biotin',      'biotin_mcg',     30,   30),
         ('magnesium',   'magnesium_mg',   420,  320),
         ('iron',        'iron_mg',        8,    18),
         ('zinc',        'zinc_mg',        11,   8),
         ('calcium',     'calcium_mg',     1000, 1000),
         ('selenium',    'selenium_mcg',   55,   55),
         ('iodine',      'iodine_mcg',     150,  150),
         ('potassium',   'potassium_mg',   3400, 2600),
         ('phosphorus',  'phosphorus_mg',  700,  700),
         ('omega3',      'omega3_g',       1.6,  1.1),
         ('ala',         'ala_g',          1.6,  1.1),
         ('epa',         'epa_mg',         500,  500),
         ('dha',         'dha_mg',         500,  500),
         ('choline',     'choline_mg',     550,  425)
$$;

-- ── Who is asking ─────────────────────────────────────────────────────────────────────────────────────────────────────
-- The same rule as nutrient_rda_for_patient: the app profile first, then the date of birth; no sex on file reads as
-- female, as the app does (MicroCoverage: sex nil → female targets).
create or replace function public._nutrient_member_profile(p_patient uuid)
returns table (sex text, age int, locale text)
language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(case when lower(coalesce(a.app_sex, '')) in ('male','m','man') then 'male'
                       when lower(coalesce(a.app_sex, '')) in ('female','f','woman') then 'female' end, 'female'),
         coalesce(a.app_age, (select extract(year from age(current_date, p.date_of_birth))::int
                                from public.patients p where p.id = p_patient)),
         case when a.locale in ('en','fr') then a.locale end
    from (select 1) one
    left join lateral (select * from public.nb_patient_app_profiles where patient_id = p_patient limit 1) a on true
$$;

-- One reference intake per nutrient for this member: the set with the lowest precedence number, the life stage that
-- fits, a sex-specific row before an 'any' row. Zinc has one row per dietary phytate level; the middle one (600 mg/d)
-- is used, as its note says.
create or replace function public._nutrient_references(p_sex text, p_age int)
returns table (nutrient_key text, amount numeric, amount_max numeric, unit text, kind text, basis text,
               set_code text, sex text, life_stage text, citation text, note text)
language sql stable security definer set search_path = public, pg_temp as $$
  select distinct on (d.nutrient_key)
         d.nutrient_key, d.amount, d.amount_max, d.unit, d.kind, coalesce(k.basis, 'reference_intake'),
         d.set_code, d.sex, d.life_stage, d.citation, d.note
    from (select n.key as nutrient_key, r.set_code, r.sex, r.life_stage, r.kind, r.amount, r.amount_max, r.unit, r.citation, r.note
            from public.nutrient_reference_intakes r join public.nb_nutrients n on n.id = r.nutrient_id
           where r.basis = 'per_day' and r.kind not in ('none_set', 'todo')) d
    join public.nutrient_reference_sets s on s.set_code = d.set_code
    left join public.nutrient_reference_kinds k on k.kind = d.kind
   cross join lateral (select case d.life_stage
             when 'adult' then 1
             when 'adult_25_plus'         then case when coalesce(p_age, 30) >= 25 then 2 else 99 end
             when 'adult_18_24'           then case when p_age is not null and p_age < 25 then 2 else 99 end
             when 'adult_premenopausal'   then case when p_sex = 'female' and coalesce(p_age, 35) < 51 then 2 else 99 end
             when 'adult_postmenopausal'  then case when p_sex = 'female' and coalesce(p_age, 35) >= 51 then 2 else 99 end
             when 'adult_phytate_600'     then 3
             else 99 end as fit) f
   where d.amount is not null and d.sex in (p_sex, 'any') and f.fit < 99
   order by d.nutrient_key, s.precedence, f.fit, (d.sex <> 'any') desc, d.amount
$$;

-- ── The one shape ─────────────────────────────────────────────────────────────────────────────────────────────────────
create or replace function public.member_nutrients(p_meal uuid default null, p_day date default null, p_locale text default null)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  v_patient  uuid := public.current_member_patient_id();
  v_sex text; v_age int; v_profile_locale text;
  v_locale   text;
  v_day      date;
  v_ids      uuid[];
  v_done     uuid[];
  v_totals   jsonb := '{}'::jsonb;
  v_seen     jsonb := '{}'::jsonb;
  v_meals    int := 0;
  v_analysed int := 0;
  v_score    jsonb;
  v_measured jsonb;
  v_groups   jsonb;
  v_omega    jsonb;
  v_keys     int := 0;
begin
  if v_patient is null then raise exception 'not a member session' using errcode = '42501'; end if;
  if (p_meal is null) = (p_day is null) then raise exception 'ask for one meal or one day' using errcode = '22023'; end if;

  select pr.sex, pr.age, pr.locale into v_sex, v_age, v_profile_locale from public._nutrient_member_profile(v_patient) pr;
  v_locale := case when lower(coalesce(p_locale, '')) in ('en','fr') then lower(p_locale) else coalesce(v_profile_locale, 'en') end;

  if p_meal is not null then
    -- Someone else's meal is not an error and says nothing about itself.
    select array[l.id], (l.logged_at at time zone 'Europe/Zurich')::date into v_ids, v_day
      from public.nb_meal_logs l where l.id = p_meal and l.patient_id = v_patient;
    if v_ids is null then return null; end if;
  else
    v_day := p_day;
    select coalesce(array_agg(l.id), '{}'::uuid[]) into v_ids
      from public.nb_meal_logs l
     where l.patient_id = v_patient
       and l.logged_at >= (v_day::timestamp at time zone 'Europe/Zurich')
       and l.logged_at <  ((v_day + 1)::timestamp at time zone 'Europe/Zurich');
  end if;

  v_meals := coalesce(array_length(v_ids, 1), 0);
  select coalesce(array_agg(l.id), '{}'::uuid[]) into v_done
    from public.nb_meal_logs l where l.id = any(v_ids) and l.analysis_status = 'complete';
  v_analysed := coalesce(array_length(v_done, 1), 0);

  -- Every stored number, summed over the meals in scope.
  select coalesce(jsonb_object_agg(s.k, s.v), '{}'::jsonb) into v_totals
    from (select e.key as k, sum((e.value #>> '{}')::numeric) as v
            from public.nb_meal_logs l, lateral jsonb_each(l.micronutrient_totals) e
           where l.id = any(v_ids) and jsonb_typeof(e.value) = 'number'
           group by e.key) s;

  -- How many of the analysed meals carry each field, and whether any of them called it a partial sum.
  select coalesce(jsonb_object_agg(s.k, jsonb_build_object('with', s.c, 'partial', s.p)), '{}'::jsonb) into v_seen
    from (select e.key as k, count(*) as c,
                 bool_or(coalesce((l.resolution_meta #> '{micro_coverage,partial}') ? e.key, false)) as p
            from public.nb_meal_logs l, lateral jsonb_each(l.micronutrient_totals) e
           where l.id = any(v_done) and jsonb_typeof(e.value) = 'number'
           group by e.key) s;

  -- The score, exactly as the app computes it.
  select case when x.included > 0
              then jsonb_build_object('percent', round(x.total / x.included * 100)::int,
                                      'included', x.included, 'total', x.all_n, 'sex', v_sex) end into v_score
    from (select count(*) filter (where i.has) as included,
                 coalesce(sum(least(coalesce(public._nutrient_raw(v_totals, i.field), 0) / i.target, 1))
                          filter (where i.has), 0) as total,
                 (select count(*) from public._micro_score_targets()) as all_n
            from (select t.field,
                         case when v_sex = 'male' then t.rda_male else t.rda_female end as target,
                         coalesce((v_seen #>> array[t.field, 'with'])::int, 0) > 0 as has
                    from public._micro_score_targets() t
                   where coalesce(t.rda_male, t.rda_female) is not null) i
           where i.target is not null) x;

  -- "N of M measured", as MicroPresence.summary.
  select case when x.present > 0 then jsonb_build_object(
           'measured', case when v_analysed = 1 and x.one_measured is not null then x.one_measured
                            else least(x.present, coalesce(x.tracked, array_length(public._catalogue_micro_keys(), 1))) end,
           'tracked', case when v_analysed = 1 and x.one_measured is not null then x.one_tracked
                           else coalesce(x.tracked, array_length(public._catalogue_micro_keys(), 1)) end) end into v_measured
    from (select count(*) filter (where k.key = any(public._catalogue_micro_keys())) as present,
                 (select max((l.resolution_meta #>> '{micro_coverage,tracked}')::int)
                    from public.nb_meal_logs l where l.id = any(v_done)) as tracked,
                 (select (l.resolution_meta #>> '{micro_coverage,measured}')::int
                    from public.nb_meal_logs l where l.id = any(v_done) limit 1) as one_measured,
                 (select (l.resolution_meta #>> '{micro_coverage,tracked}')::int
                    from public.nb_meal_logs l where l.id = any(v_done) limit 1) as one_tracked
            from jsonb_object_keys(v_seen) k(key)) x;

  -- Every group, every nutrient.
  with line as (
    select n.group_code, n.sort_order, n.key, n.unit, n.kind,
           coalesce(x.name, n.name) as name,
           val.amount, val.origin,
           public._nutrient_field(n.key) as field,
           r.amount as ref_amount, r.amount_max as ref_max, r.unit as ref_unit, r.kind as ref_kind, r.basis as ref_basis,
           r.set_code as ref_set, r.sex as ref_sex, r.life_stage as ref_stage, r.citation as ref_citation, r.note as ref_note,
           coalesce((v_seen #>> array[public._nutrient_field(n.key), 'with'])::int, 0) as seen_with,
           coalesce((v_seen #>> array[public._nutrient_field(n.key), 'partial'])::boolean, false) as seen_partial,
           x.about is not null or lib.has_text as has_text
      from public.nb_nutrients n
      left join public.nb_nutrient_text x on x.nutrient_key = n.key and x.locale = v_locale
      left join lateral (select true as has_text from public.nb_micronutrient_library l
                          where l.usda_nutrient_id = n.usda_nutrient_id and l.visibility_class = 'patient_visible' limit 1) lib on true
      left join public._nutrient_references(v_sex, v_age) r on r.nutrient_key = n.key
     cross join lateral (select public._nutrient_amount(v_totals, n.key) as amount,
                                public._nutrient_origin(v_totals, n.key) as origin) val),
  shaped as (
    select l.*,
           case when l.ref_amount > 0 and l.amount is not null then round(l.amount / l.ref_amount * 100)::int end as percent,
           case when l.origin in ('computed','legacy') then case when l.amount is not null then 'measured' else 'no_data' end
                when l.seen_with = 0 then case when l.field = any(public._nutrient_sparse_fields()) then 'not_in_food_data' else 'no_data' end
                when l.seen_with < v_analysed then 'partial'
                when l.seen_partial then 'some_foods_missing'
                else 'measured' end as presence
      from line l)
  select jsonb_agg(g.payload order by g.rank) into v_groups
    from (select gr.rank, jsonb_build_object(
            'code', gr.code, 'rank', gr.rank, 'tint', gr.tint,
            'name', case when v_locale = 'fr' then gr.name_fr else gr.name_en end,
            'coverage', jsonb_build_object(
              'with_data', count(*) filter (where s.amount is not null),
              'total', count(*),
              'percent', round(count(*) filter (where s.amount is not null)::numeric / count(*) * 100)::int,
              'scored', count(*) filter (where s.ref_amount is not null),
              'reference_percent', case when count(*) filter (where s.ref_amount is not null) > 0
                then round(avg(least(coalesce(s.percent, 0), 100)) filter (where s.ref_amount is not null))::int end),
            'nutrients', jsonb_agg(jsonb_build_object(
              'key', s.key, 'name', s.name, 'unit', s.unit, 'order', s.sort_order,
              'computed', s.kind = 'computed',
              'amount', trim_scale(round(s.amount, 6)),
              'no_data', s.amount is null,
              'from', s.origin,
              'percent', s.percent,
              'reference', case when s.ref_amount is not null then jsonb_build_object(
                  'amount', trim_scale(s.ref_amount), 'amount_max', trim_scale(s.ref_max), 'unit', s.ref_unit,
                  'kind', s.ref_kind, 'basis', s.ref_basis, 'set', s.ref_set, 'sex', s.ref_sex,
                  'life_stage', s.ref_stage, 'citation', s.ref_citation, 'note', s.ref_note) end,
              'presence', s.presence,
              'meals_with_value', case when s.origin is null or s.origin = 'stored' then s.seen_with end,
              'has_text', coalesce(s.has_text, false)) order by s.sort_order, s.key)) as payload
          from public.nb_nutrient_groups gr join shaped s on s.group_code = gr.code
         group by gr.code, gr.rank, gr.tint, gr.name_fr, gr.name_en) g;

  select count(*) into v_keys from jsonb_object_keys(v_totals) k(key);

  -- The four numbers the owner wants at the top, as full lines so the app draws them like a row.
  select jsonb_object_agg(w.label, coalesce(l.n, 'null'::jsonb)) into v_omega
    from (values ('omega3_g', 'omega3_total_g'), ('omega6_g', 'omega6_total_g'),
                 ('ratio', 'omega6_omega3_ratio'), ('epa_dha_mg', 'epa_dha_mg')) as w(label, key)
    left join lateral (select e.value as n
                         from jsonb_array_elements(coalesce(v_groups, '[]'::jsonb)) g,
                              jsonb_array_elements(g.value -> 'nutrients') e
                        where e.value ->> 'key' = w.key limit 1) l on true;

  return jsonb_build_object(
    'scope', case when p_meal is not null then 'meal' else 'day' end,
    'meal_id', p_meal,
    'day', v_day,
    'locale', v_locale,
    'meals', v_meals,
    'analysed_meals', v_analysed,
    'keys_with_data', v_keys,
    'score', v_score,
    'measured', v_measured,
    'omega', v_omega,
    'groups', coalesce(v_groups, '[]'::jsonb),
    'generated_at', to_char(now() at time zone 'utc', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'));
end $$;

comment on function public.member_nutrients(uuid, date, text) is
  'Every nutrient of one of the caller''s own meals, or of one of their days, grouped, with references. docs/NUTRIENTS.md';

-- ── What never changes with the meal ──────────────────────────────────────────────────────────────────────────────────
-- Fetched once per locale and kept by the app. Only the client-facing columns of nb_micronutrient_library, and only
-- where it is marked patient_visible: no deficiency sign, no excess risk, no clinic note.
create or replace function public.member_nutrient_catalogue(p_locale text default null)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  v_patient uuid := public.current_member_patient_id();
  v_locale text;
  v_profile_locale text;
begin
  if v_patient is null then raise exception 'not a member session' using errcode = '42501'; end if;
  select pr.locale into v_profile_locale from public._nutrient_member_profile(v_patient) pr;
  v_locale := case when lower(coalesce(p_locale, '')) in ('en','fr') then lower(p_locale) else coalesce(v_profile_locale, 'en') end;

  return jsonb_build_object(
    'locale', v_locale,
    'groups', (select coalesce(jsonb_agg(jsonb_build_object('code', g.code, 'rank', g.rank, 'tint', g.tint,
                        'name', case when v_locale = 'fr' then g.name_fr else g.name_en end,
                        'note', g.note) order by g.rank), '[]'::jsonb) from public.nb_nutrient_groups g),
    'nutrients', (select coalesce(jsonb_agg(jsonb_build_object(
                     'key', n.key, 'group', n.group_code, 'unit', n.unit, 'order', n.sort_order,
                     'computed', n.kind = 'computed',
                     'name', coalesce(x.name, n.name),
                     'about', x.about,
                     'about_source', x.about_source,
                     'library', case when l.id is not null then jsonb_strip_nulls(jsonb_build_object(
                        'name', l.name, 'summary', l.client_summary, 'why', l.why_it_matters,
                        'sources', l.top_food_sources, 'tips', to_jsonb(l.client_tips),
                        'absorption', l.absorption_tips, 'references', to_jsonb(l.sources))) end)
                   order by n.sort_order, n.key), '[]'::jsonb)
                   from public.nb_nutrients n
                   left join public.nb_nutrient_text x on x.nutrient_key = n.key and x.locale = v_locale
                   left join lateral (select * from public.nb_micronutrient_library m
                                       where m.usda_nutrient_id = n.usda_nutrient_id
                                         and m.visibility_class = 'patient_visible' limit 1) l on true));
end $$;

comment on function public.member_nutrient_catalogue(text) is
  'Names, the one plain sentence and the client-facing clinician text for all 141 nutrients, in one locale. docs/NUTRIENTS.md';

-- ── Grants ────────────────────────────────────────────────────────────────────────────────────────────────────────────
-- Supabase grants every new function to anon and authenticated by default: taken away by name.
revoke all on function public._nutrient_totals_alias() from public, anon, authenticated;
revoke all on function public._nutrient_raw(jsonb, text) from public, anon, authenticated;
revoke all on function public._nutrient_formula(jsonb, jsonb) from public, anon, authenticated;
revoke all on function public._nutrient_amount(jsonb, text) from public, anon, authenticated;
revoke all on function public._nutrient_origin(jsonb, text) from public, anon, authenticated;
revoke all on function public._nutrient_field(text) from public, anon, authenticated;
revoke all on function public._catalogue_micro_keys() from public, anon, authenticated;
revoke all on function public._nutrient_sparse_fields() from public, anon, authenticated;
revoke all on function public._micro_score_targets() from public, anon, authenticated;
revoke all on function public._nutrient_member_profile(uuid) from public, anon, authenticated;
revoke all on function public._nutrient_references(text, int) from public, anon, authenticated;
revoke all on function public.member_nutrients(uuid, date, text) from public, anon;
revoke all on function public.member_nutrient_catalogue(text) from public, anon;
grant execute on function public.member_nutrients(uuid, date, text) to authenticated;
grant execute on function public.member_nutrient_catalogue(text) to authenticated;

-- Self-check, without a member row.
do $$
declare v jsonb := '{"epa_mg": 300, "dha_mg": 700, "ala_g": 1.2, "la_g": 10, "omega6_g": 9}'::jsonb;
begin
  assert has_function_privilege('authenticated', 'public.member_nutrients(uuid, date, text)', 'execute')
     and not has_function_privilege('anon', 'public.member_nutrients(uuid, date, text)', 'execute')
     and not has_function_privilege('authenticated', 'public._nutrient_references(text, int)', 'execute'), 'grants';
  assert public._nutrient_amount(v, 'epa_g') = 0.3, 'epa mg to g';
  assert public._nutrient_amount(v, 'omega3_total_g') = 2.2, 'omega-3 total from the parts';
  assert public._nutrient_origin(v, 'omega3_total_g') = 'computed', 'omega-3 origin';
  assert public._nutrient_amount(v, 'epa_dha_mg') = 1000, 'EPA + DHA in mg';
  assert public._nutrient_amount(v, 'omega6_total_g') = 10, 'omega-6 from LA alone';
  assert public._nutrient_amount('{"omega6_g": 9}'::jsonb, 'omega6_total_g') = 9, 'omega-6 falls back to the legacy total';
  assert public._nutrient_origin('{"omega6_g": 9}'::jsonb, 'omega6_total_g') = 'legacy', 'legacy origin';
  assert public._nutrient_amount('{}'::jsonb, 'omega6_omega3_ratio') is null, 'no ratio without the parts';
  assert (select count(*) from public._micro_score_targets()) = 21, 'the score still rests on 21 nutrients';
  assert (select count(*) from public.nb_nutrient_groups) = (select count(distinct group_code) from public.nb_nutrients), 'every group has a row';
end $$;
