-- Drinks, second lot (owner, 2026-12-23, evening): coffees are counted in espressos, several drinks go in at once, maté and matcha have
-- a published average, the usual café drinks that were missing, and caffeine late against the member's own bedtime.
-- Contract: docs/FOOD_LIFE.md, "Drinks".
--
-- ADDITIVE and IDEMPOTENT: new columns, rows and functions; the RPCs the app in the field calls keep their names, arguments and answers.
-- WRITTEN, NOT APPLIED. Run it in ONE transaction (`set local`), after a dry run that ends in ROLLBACK, on the owner's go; then
-- get_advisors(security) and the types. APPLY IT BEFORE the app that uses it: that app asks for the new columns and functions.
-- Needs 20261223122000_member_drinks.sql, 20261222_food_life.sql (`member_food_life`). Local test: supabase/tests/member_drinks_local.sql.
--
--  1 columns   2 the list   3 helpers   4 RPCs   5 rights, assertions
--
-- A coffee made from espresso: its caffeine is the number of espressos times 80 mg, whatever the water or milk. Until now that number was
-- guessed from the ml (the nearest usual size), so an allongé of 250 ml became two espressos. Now it is kept with the drink (`servings`)
-- and only another number of espressos, or another usual size, changes it.
set local lock_timeout = '5s';

-- ══ 1. Columns ══════════════════════════════════════════════════════════════════════════════════
alter table public.drink_catalogue add column if not exists aliases text[] not null default '{}';
alter table public.drink_catalogue add column if not exists caffeine_is_average boolean not null default false;
comment on column public.drink_catalogue.aliases is 'Other words people look for it by: "yerba", "noisette", "renversé". Search only, never shown.';
comment on column public.drink_catalogue.caffeine_is_average is
  'True when the caffeine is the middle of a range measured in studies (named in `source`) and not a figure of a public authority: leaves, powder and brewing change it a lot. The app says "about".';
comment on column public.drink_catalogue.sizes is
  '[{"key","ml","servings"}], the usual one first. key: ristretto, shot, small, cup, mug, glass, large, can, bottle, double, pint, gourd, thermos. servings (default 1) multiplies caffeine_mg_per_serving: a double espresso = 2.';

-- Maté is a family of its own in the list: it stood 16th, under "Tea", and the person who drinks it every day did not find it.
alter table public.drink_catalogue drop constraint if exists drink_catalogue_grp_check;
alter table public.drink_catalogue add constraint drink_catalogue_grp_check check (grp in ('water','coffee','tea','mate','energy','soft','juice','milk','alcohol','other'));

alter table public.member_drinks add column if not exists servings numeric check (servings between 0.5 and 8);
comment on column public.member_drinks.servings is
  'For a drink whose caffeine comes per serving (made from espresso, matcha): how many. Null for the others. Kept when only the ml change.';

-- ══ 2. The list ═════════════════════════════════════════════════════════════════════════════════
-- Averages, read in the articles (PubMed):
--  Maté, 20 mg per 100 ml. Najman 2024 (PMC11173391) gives, for a first hot infusion, 13.7 to 26.4 mg/100 ml (measured by Meinhart 2010,
--    10.1021/jf903781w) and 11.8 to 25.8 mg/100 ml (Kruszewski 2012): the middles are 20 and 19. A gourd filled again and again gives less
--    each time (1.5 to 6.6 at the 30th), cold tereré more in its first ones (35.8).
--  Matcha, 55 mg a bowl. 18.9 to 44.4 mg per gram of powder (measured by Koláčková 2020, 10.1007/s11130-019-00777-z, given in Kochman 2021,
--    PMC7796401): middle 31.7, times 1.75 g for 100 ml, the preparation of Jakubczyk 2020 (10.3390/foods9040483). Water or milk change nothing.
--  Cold brew, 58 mg per 100 ml: 207 mg in 12 fl oz (355 ml) as sold in cafés (Lane 2017, given in Fuller 2017, PMC5740146). At home without
--    adding water, 1 part of coffee to 10, Fuller measured 99 to 123.
-- No sugar figure is null, never zero: a mocha's and a latte's syrup depend on the café.
insert into public.drink_catalogue as c (key, grp, name_en, name_fr, icon, sizes, caffeine_mg_per_100ml, caffeine_mg_per_serving, sugar_g_per_100ml, alcohol_percent, caffeine_is_average, source, source_url)
select v.key, v.grp, v.name_en, v.name_fr, v.icon, v.sizes::jsonb, v.per_100, v.per_serving, v.sugar, 0, v.average, v.source,
       case v.site when 'efsa' then 'https://www.efsa.europa.eu/en/topics/topic/caffeine' else 'https://doi.org/' || v.site end
from (values
  ('flat_white','coffee','Flat white','Flat white','cup','[{"key":"cup","ml":160,"servings":2},{"key":"large","ml":240,"servings":2}]',null::numeric,80,2.9,false,'Caffeine: EFSA, an espresso 80 mg, two in it. Sugar, the milk''s own: SFCDB, cappuccino, no sugar added (1121)','efsa'),
  ('macchiato','coffee','Macchiato','Noisette','cup','[{"key":"shot","ml":50},{"key":"double","ml":90,"servings":2}]',null,80,null,false,'Caffeine: EFSA, an espresso 80 mg. No figure for the sugar of its spoon of milk','efsa'),
  ('cortado','coffee','Cortado','Cortado','glass','[{"key":"cup","ml":120,"servings":2},{"key":"small","ml":80}]',null,80,2.9,false,'Caffeine: EFSA, an espresso 80 mg, two in a cup, one in a small one. Sugar, the milk''s own: SFCDB, cappuccino, no sugar added (1121)','efsa'),
  ('latte_macchiato','coffee','Latte macchiato','Latte macchiato','glass','[{"key":"glass","ml":300},{"key":"large","ml":400,"servings":2}]',null,80,2.9,false,'Caffeine: EFSA, an espresso 80 mg, two in a large one. Sugar, the milk''s own: SFCDB, cappuccino, no sugar added (1121)','efsa'),
  ('mocha','coffee','Mocha','Moka au chocolat','mug','[{"key":"cup","ml":250},{"key":"large","ml":350,"servings":2}]',null,80,null,false,'Caffeine: EFSA, an espresso 80 mg, two in a large one; the little its chocolate brings is not counted. No figure for its sugar','efsa'),
  ('iced_latte','coffee','Iced latte','Latte glacé','glass','[{"key":"glass","ml":300,"servings":2},{"key":"small","ml":200}]',null,80,2.9,false,'Caffeine: EFSA, an espresso 80 mg, two in a glass. Sugar, the milk''s own: SFCDB, cappuccino, no sugar added (1121)','efsa'),
  ('iced_americano','coffee','Iced coffee, black','Café glacé noir','glass','[{"key":"glass","ml":300,"servings":2},{"key":"small","ml":200}]',null,80,0,false,'Caffeine: EFSA, an espresso 80 mg, two in a glass. Sugar: SFCDB, coffee, black, no sugar added (994)','efsa'),
  ('cold_brew','coffee','Cold brew','Café infusé à froid (cold brew)','glass','[{"key":"glass","ml":250},{"key":"large","ml":350}]',58,null,0,true,'Caffeine: average as sold in cafés, 207 mg in 355 ml (Lane 2017), read in Fuller 2017, Sci Rep 7:17979, PMC5740146. Sugar: SFCDB, coffee, black, no sugar added (994)','10.1038/s41598-017-18247-4'),
  ('mate','mate','Maté','Maté','mug','[{"key":"cup","ml":250},{"key":"gourd","ml":200},{"key":"thermos","ml":500},{"key":"thermos","ml":1000}]',20,null,0,true,'Caffeine: average, the middle of 13.7 to 26.4 mg per 100 ml of a first hot infusion (Meinhart 2010, doi 10.1021/jf903781w), read in Najman 2024, Molecules 29:2590, PMC11173391. Sugar: none unless it is added','10.3390/molecules29112590'),
  ('matcha','tea','Matcha','Matcha','cup','[{"key":"cup","ml":100},{"key":"double","ml":150,"servings":2}]',null,55,0,true,'Caffeine: average for 1.75 g of powder (Jakubczyk 2020, doi 10.3390/foods9040483) at the middle of 18.9 to 44.4 mg per gram (Koláčková 2020), read in Kochman 2021, Molecules 26:85, PMC7796401','10.3390/molecules26010085'),
  ('matcha_latte','tea','Matcha latte','Matcha latte','mug','[{"key":"cup","ml":250},{"key":"large","ml":350,"servings":2}]',null,55,null,true,'Caffeine: as a matcha, two spoons of powder in a large one: 1.75 g (Jakubczyk 2020, doi 10.3390/foods9040483) at the middle of 18.9 to 44.4 mg per gram, read in Kochman 2021, Molecules 26:85, PMC7796401. No figure for its sugar','10.3390/molecules26010085')
) v(key, grp, name_en, name_fr, icon, sizes, per_100, per_serving, sugar, average, source, site)
on conflict (key) do update set grp = excluded.grp, name_en = excluded.name_en, name_fr = excluded.name_fr, icon = excluded.icon, sizes = excluded.sizes,
  caffeine_mg_per_100ml = excluded.caffeine_mg_per_100ml, caffeine_mg_per_serving = excluded.caffeine_mg_per_serving, sugar_g_per_100ml = excluded.sugar_g_per_100ml,
  caffeine_is_average = excluded.caffeine_is_average, source = excluded.source, source_url = excluded.source_url
where not c.checked;

-- The order of the list, and the other words for a drink. Neither is a figure, so a checked row takes them too.
update public.drink_catalogue c set sort = x.place * 10
  from unnest(array['water','sparkling_water',
    'espresso','cafe_creme','americano','cappuccino','flat_white','latte','macchiato','cortado','latte_macchiato','mocha','filter_coffee','instant_coffee','decaf_coffee',
    'iced_latte','iced_americano','cold_brew','iced_coffee',
    'mate','black_tea','green_tea','matcha','matcha_latte','herbal_tea','iced_tea','energy_drink','energy_drink_zero','cola','cola_zero','soft_drink','syrup','tonic',
    'orange_juice','apple_juice','fruit_juice','juice_spritzer','vegetable_juice','smoothie','milk','oat_drink','soy_drink','almond_drink','hot_chocolate',
    'beer','beer_free','shandy','red_wine','white_wine','rose_wine','sparkling_wine','wine_spritzer','cider','aperitif_wine','spirits','cocktail',
    'sports_drink','coconut_water','kombucha']) with ordinality x(key, place)
 where c.key = x.key and c.sort is distinct from (x.place * 10)::int;
update public.drink_catalogue c set aliases = x.words
  from (values
    ('espresso', array['ristretto','café serré','expresso','short black']), ('cafe_creme', array['café','kaffee crème','coffee']),
    ('americano', array['allongé','lungo','long black','café long']), ('latte', array['renversé','café renversé','lait russe','caffè latte','schale','milchkaffee']),
    ('macchiato', array['noisette','macchiato','café tacheté','espresso macchiato']), ('mocha', array['mocaccino','mokaccino','café chocolat']),
    ('filter_coffee', array['drip','pour over','v60','cafetière','french press','piston']), ('decaf_coffee', array['déca','décaféiné','decaf espresso','sans caféine']),
    ('iced_latte', array['café glacé au lait','iced coffee','café frappé','freddo']), ('iced_americano', array['café glacé','iced coffee','iced americano']),
    ('cold_brew', array['cold brew','cold drip','infusion à froid']), ('mate', array['mate','yerba','yerba mate','yerba maté','chimarrão','tereré','terere','bombilla','calebasse']),
    ('matcha', array['usucha','thé matcha']), ('matcha_latte', array['matcha','thé matcha au lait']), ('black_tea', array['earl grey','english breakfast','darjeeling','assam']),
    ('green_tea', array['sencha','jasmin','jasmine']), ('herbal_tea', array['infusion','camomille','verveine','menthe','rooibos'])
  ) x(key, words)
 where c.key = x.key and c.aliases is distinct from x.words;

-- ══ 3. Helpers (ours only) ══════════════════════════════════════════════════════════════════════
-- THE ONE PLACE of the numbers behind "late caffeine". `checked` = false: TO BE CHECKED BY THE CLINICIAN before it is taken for more than a
-- plain remark.
--  What is late, 9 hours. EFSA's opinion on the safety of caffeine (NDA Panel 2015, EFSA Journal 13(5):4102, doi 10.2903/j.efsa.2015.4102;
--  read in its consultation draft, lines 81-83 and 859-860) says that a single dose of about 100 mg may lengthen the time to fall asleep and
--  shorten sleep in some adults, "particularly when consumed close to bedtime", and gives a half-life of about 4 hours, from 2 to 8. It names
--  NO number of hours. The 9 are the hours the app already uses for "Last coffee" (food-day/rhythm.ts, coffeeBeforeBed: 540) and in the
--  supplement timings; they follow a meta-analysis of 24 studies, "at least 8.8 h" for a coffee of 107 mg (Gardiner 2023,
--  doi 10.1016/j.smrv.2023.101764). Change them together.
--  From 20 mg: ours, so that a decaf or a hot chocolate is never spoken of.
create or replace function public._drink_rules()
returns table (late_hours numeric, late_from_mg numeric, checked boolean) language sql immutable set search_path = public, pg_temp as $$
  select 9::numeric, 20::numeric, false;
$$;

-- How many servings are in that many ml, when nobody said: those of the nearest usual size. Null for a drink counted per 100 ml.
create or replace function public._drink_servings(p_key text, p_ml int)
returns numeric language sql stable set search_path = public, pg_temp as $$
  select case when c.caffeine_mg_per_serving is not null then coalesce(
           (select coalesce((s.value ->> 'servings')::numeric, 1) from jsonb_array_elements(c.sizes) with ordinality s(value, place)
             order by abs((s.value ->> 'ml')::int - p_ml), s.place limit 1), 1) end
    from public.drink_catalogue c where c.key = p_key;
$$;

create or replace function public._drink_figures(p_key text, p_ml int, p_servings numeric)
returns table (caffeine_mg numeric, sugar_g numeric, alcohol_g numeric) language sql stable set search_path = public, pg_temp as $$
  select round(case when c.caffeine_mg_per_serving is not null then c.caffeine_mg_per_serving * coalesce(p_servings, public._drink_servings(p_key, p_ml))
               else c.caffeine_mg_per_100ml * p_ml / 100 end, 1),
         round(c.sugar_g_per_100ml * p_ml / 100, 1),
         round(c.alcohol_percent * p_ml / 100 * 0.789, 1)
    from public.drink_catalogue c where c.key = p_key;
$$;

create or replace function public._drink_checked_servings(p_servings numeric)
returns numeric language plpgsql immutable set search_path = public, pg_temp as $$
begin
  if p_servings < 0.5 or p_servings > 8 then raise exception 'servings must be from 0.5 to 8' using errcode = '22023'; end if;
  return p_servings;
end $$;

-- The member's own bedtime that weekday: their saved week, else what they answered. Null when they never told us: then nothing is said.
create or replace function public._drink_bedtime(p_patient uuid, p_day date)
returns text language sql stable set search_path = public, pg_temp as $$
  select coalesce(
    (select d.value ->> 'sleep' from public.member_food_life l cross join lateral jsonb_array_elements(l.data -> 'days') d
      where l.patient_id = p_patient and (d.value ->> 'weekday')::int = extract(isodow from p_day)::int and d.value ->> 'sleep' ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$' limit 1),
    (select q.answers ->> 'bedtime_workdays' from public.track_questionnaire_response q
      where q.patient_id = p_patient and q.answers ->> 'bedtime_workdays' ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$' order by q.updated_at desc limit 1));
$$;

-- The day's last drink with caffeine, when it stands within the hours above of that bedtime: {"id","before_bed_min","bedtime"}; else null.
-- A fact about the clock: no amount is judged. A bedtime before noon belongs to the night after.
create or replace function public._drink_late(p_patient uuid, p_day date)
returns jsonb language sql stable set search_path = public, pg_temp as $$
  with bed as (select b.t, extract(epoch from b.t::time) / 60 + case when b.t < '12:00' then 1440 else 0 end as at from (select public._drink_bedtime(p_patient, p_day) as t) b where b.t is not null),
  last as (select m.id, extract(epoch from (m.taken_at at time zone public.patient_timezone(p_patient)) - p_day::timestamp) / 60 as at
             from public.member_drinks m, public._drink_rules() r
            where m.patient_id = p_patient and m.day = p_day and m.caffeine_mg >= r.late_from_mg
            order by m.taken_at desc, m.created_at desc limit 1)
  select jsonb_build_object('id', last.id, 'before_bed_min', round(bed.at - last.at)::int, 'bedtime', bed.t)
    from last, bed, public._drink_rules() r where bed.at - last.at < r.late_hours * 60;
$$;

-- As before, with the servings of each drink, the day's espressos, and the late one.
create or replace function public._drinks_json(p_patient uuid, p_day date)
returns jsonb language sql stable set search_path = public, pg_temp as $$
  with d as (
    select m.*, coalesce(c.grp, 'other') as grp, coalesce(c.icon, 'glass') as icon, c.name_en, c.name_fr,
           case when c.grp = 'coffee' and c.caffeine_mg_per_serving is not null then m.servings end as espressos
      from public.member_drinks m left join public.drink_catalogue c on c.key = m.key
     where m.patient_id = p_patient and m.day = p_day)
  select jsonb_build_object(
    'day', p_day,
    'drinks', coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id', d.id, 'key', d.key, 'label', d.label, 'name_en', d.name_en, 'name_fr', d.name_fr,
       'group', d.grp, 'icon', d.icon, 'ml', d.ml, 'servings', d.servings, 'taken_at', d.taken_at, 'caffeine_mg', d.caffeine_mg, 'sugar_g', d.sugar_g, 'alcohol_g', d.alcohol_g))
       order by d.taken_at, d.created_at, d.id), '[]'::jsonb),
    'total_ml', coalesce(sum(d.ml), 0),
    'water_ml', coalesce(sum(d.ml) filter (where d.grp = 'water'), 0),
    'caffeine_mg', coalesce(sum(d.caffeine_mg), 0),
    'espressos', coalesce(sum(d.espressos), 0),
    'sugar_g', coalesce(sum(d.sugar_g), 0),
    'alcohol_g', coalesce(sum(d.alcohol_g), 0),
    'caffeine_unknown', count(*) filter (where d.id is not null and d.caffeine_mg is null))
    || jsonb_strip_nulls(jsonb_build_object('late', public._drink_late(p_patient, p_day)))
  from d;
$$;

-- What was written before today's columns: the espressos that were counted, and a figure where there was none.
update public.member_drinks m set servings = public._drink_servings(m.key, m.ml) where m.servings is null and public._drink_servings(m.key, m.ml) is not null;
update public.member_drinks m set caffeine_mg = f.caffeine_mg, sugar_g = coalesce(m.sugar_g, f.sugar_g)
  from public.member_drinks o cross join lateral public._drink_figures(o.key, o.ml, o.servings) f
 where o.id = m.id and m.key in ('mate','matcha') and m.caffeine_mg is null and f.caffeine_mg is not null;

-- ══ 4. RPCs ═════════════════════════════════════════════════════════════════════════════════════
-- One to 12 drinks at once, all or none. p_drinks: [{"key"|"label","ml","at","servings"}]; ml null = the usual size, at null = now, servings
-- null = those of the nearest usual size. Answers the day of the last one in the list.
create or replace function public.member_drinks_add(p_drinks jsonb, p_day date default null, p_via text default 'app')
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_patient uuid := public._food_member();
  x jsonb; c public.drink_catalogue; v_key text; v_label text; v_at timestamptz; v_day date; v_ml int; v_servings numeric;
begin
  if jsonb_typeof(p_drinks) is distinct from 'array' or jsonb_array_length(p_drinks) not between 1 and 12 then
    raise exception 'from 1 to 12 drinks' using errcode = '22023';
  end if;
  if coalesce(p_via, 'app') not in ('app','home','voice') then raise exception 'via must be one of: app, home, voice' using errcode = '22023'; end if;
  perform public._drink_lock(v_patient);
  for x in select e.value from jsonb_array_elements(p_drinks) with ordinality e(value, place) order by e.place loop
    if jsonb_typeof(x) <> 'object' then raise exception 'a drink is an object' using errcode = '22023'; end if;
    v_key := x ->> 'key';
    v_label := nullif(btrim(regexp_replace(coalesce(x ->> 'label', ''), '[[:cntrl:]]+', ' ', 'g')), '');
    v_at := public._drink_at((x ->> 'at')::timestamptz);
    v_day := public._drink_day(v_patient, v_at, p_day);
    c := null;
    if v_key is not null then
      select * into c from public.drink_catalogue k where k.key = v_key and k.active;
      if c.key is null then raise exception 'no such drink' using errcode = 'P0002'; end if;
    elsif v_label is null then
      raise exception 'a drink needs a key or a name' using errcode = '22023';
    end if;
    if char_length(v_label) > 60 then raise exception 'the name is too long' using errcode = '22023'; end if;
    v_ml := public._drink_ml(coalesce((x ->> 'ml')::int, (c.sizes #>> '{0,ml}')::int, 250));
    v_servings := case when c.caffeine_mg_per_serving is not null then coalesce(public._drink_checked_servings((x ->> 'servings')::numeric), public._drink_servings(v_key, v_ml)) end;
    if (select count(*) from public.member_drinks m where m.patient_id = v_patient and m.day = v_day) >= 60 then
      raise exception 'that is 60 drinks on one day' using errcode = '22023';
    end if;
    insert into public.member_drinks (patient_id, day, taken_at, key, label, ml, servings, caffeine_mg, sugar_g, alcohol_g, via)
    select v_patient, v_day, v_at, v_key, v_label, v_ml, v_servings, f.caffeine_mg, f.sugar_g, f.alcohol_g, coalesce(p_via, 'app')
      from (select 1) one left join lateral public._drink_figures(v_key, v_ml, v_servings) f on true;
  end loop;
  perform public._drink_water(v_patient);
  return public._drinks_json(v_patient, v_day);
end $$;

-- The one the app in the field calls: one drink, same arguments, same answer.
create or replace function public.member_drink_add(p_key text default null, p_ml int default null, p_at timestamptz default null, p_label text default null,
  p_day date default null, p_via text default 'app')
returns jsonb language sql security definer set search_path = public, pg_temp as $$
  select public.member_drinks_add(jsonb_build_array(jsonb_build_object('key', p_key, 'ml', p_ml, 'at', p_at, 'label', p_label)), p_day, p_via);
$$;

-- Another amount, another number of espressos, another time; null keeps what it is. When only the ml change, the espressos stay, unless
-- the new amount is exactly another usual size (the app in the field sends nothing else when "Large" is tapped).
create or replace function public.member_drink_change(p_id uuid, p_ml int default null, p_at timestamptz default null, p_day date default null, p_servings numeric default null)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_patient uuid := public._food_member(); d public.member_drinks; c public.drink_catalogue; v_ml int; v_at timestamptz; v_day date; v_servings numeric; f record;
begin
  perform public._drink_lock(v_patient);
  select * into d from public.member_drinks m where m.id = p_id and m.patient_id = v_patient for update;
  if d.id is null then raise exception 'no such drink' using errcode = 'P0002'; end if;
  select * into c from public.drink_catalogue k where k.key = d.key;
  v_ml := case when p_ml is null then d.ml else public._drink_ml(p_ml) end;
  v_at := case when p_at is null then d.taken_at else public._drink_at(p_at) end;
  v_day := case when p_at is null then d.day else public._drink_day(v_patient, v_at, p_day) end;
  if c.caffeine_mg_per_serving is not null then
    v_servings := coalesce(public._drink_checked_servings(p_servings),
      case when v_ml <> d.ml then (select coalesce((s.value ->> 'servings')::numeric, 1) from jsonb_array_elements(c.sizes) s where (s.value ->> 'ml')::int = v_ml limit 1) end,
      d.servings, public._drink_servings(d.key, v_ml));
  end if;
  if v_ml <> d.ml or v_day <> d.day then
    perform public._drink_water_back(v_patient, d.day, d.counted_ml);
    d.counted_ml := 0;
  end if;
  if v_ml <> d.ml or v_servings is distinct from d.servings then
    select * into f from public._drink_figures(d.key, v_ml, v_servings);
    d.caffeine_mg := f.caffeine_mg; d.sugar_g := f.sugar_g; d.alcohol_g := f.alcohol_g;
  end if;
  update public.member_drinks m set ml = v_ml, taken_at = v_at, day = v_day, servings = v_servings, counted_ml = d.counted_ml,
         caffeine_mg = d.caffeine_mg, sugar_g = d.sugar_g, alcohol_g = d.alcohol_g
   where m.id = d.id;
  perform public._drink_water(v_patient);
  return public._drinks_json(v_patient, v_day);
end $$;

create or replace function public.member_drink_update(p_id uuid, p_ml int default null, p_at timestamptz default null, p_day date default null)
returns jsonb language sql security definer set search_path = public, pg_temp as $$
  select public.member_drink_change(p_id, p_ml, p_at, p_day, null);
$$;

-- As before, with the number of espressos they take it with: the amount and that number are the most frequent pair.
create or replace function public.member_drink_favourites()
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v_patient uuid := public._food_member();
begin
  return (
    select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('key', x.key, 'label', x.label, 'ml', x.pair[1]::int, 'servings', x.pair[2], 'uses', x.uses)) order by x.uses desc, x.last desc), '[]'::jsonb)
      from (select m.key, min(m.label) as label, mode() within group (order by array[m.ml::numeric, m.servings]) as pair, count(*)::int as uses, max(m.taken_at) as last
              from public.member_drinks m left join public.drink_catalogue c on c.key = m.key
             where m.patient_id = v_patient and m.day >= current_date - 60 and (m.key is null or c.active)
             group by m.key, case when m.key is null then lower(m.label) end
             order by uses desc, last desc limit 4) x);
end $$;

-- ══ 5. Who may call what, and assertions: the whole transaction fails if one does not hold ══════
do $$
declare
  c_rpcs constant text[] := array['member_drinks','member_drinks_add','member_drink_add','member_drink_change','member_drink_update','member_drink_remove','member_drink_favourites'];
  c_own constant text[] := array['_drink_rules','_drink_servings','_drink_figures','_drink_checked_servings','_drink_bedtime','_drink_late','_drink_lock','_drink_water','_drink_water_back','_drink_at','_drink_day','_drink_ml','_drinks_json'];
  f record;
begin
  for f in select p.oid::regprocedure as sig, p.proname, p.prosecdef, p.proconfig from pg_proc p
            where p.pronamespace = 'public'::regnamespace and p.proname = any (c_rpcs || c_own) loop
    execute format('revoke all on function %s from public, anon, authenticated', f.sig);
    if f.proname = any (c_rpcs) then
      assert f.prosecdef and f.proconfig is not null, f.proname || ': not a definer function with its own search_path';
      execute format('grant execute on function %s to authenticated', f.sig);
    end if;
  end loop;
  assert (select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (c_rpcs)
           and has_function_privilege('authenticated', p.oid, 'execute') and not has_function_privilege('anon', p.oid, 'execute')) = cardinality(c_rpcs), 'an RPC is missing, doubled, or has the wrong rights';
  -- _drink_figures stands twice: the first one, of two arguments, is no longer called.
  assert (select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (c_own)
           and not has_function_privilege('authenticated', p.oid, 'execute') and not has_function_privilege('anon', p.oid, 'execute')) = cardinality(c_own) + 1, 'an internal function is missing, doubled, or callable';
  assert not exists (select 1 from public.drink_catalogue c, jsonb_array_elements(c.sizes) s(v) where coalesce((s.v ->> 'ml')::int, 0) not between 5 and 3000 or s.v ->> 'key' is null), 'a drink has a size without ml or name';
  assert not exists (select 1 from public.drink_catalogue c where c.sort % 10 <> 0), 'a drink has no place in the order of the list';
  assert not exists (select 1 from public.member_drinks m join public.drink_catalogue c on c.key = m.key where (c.caffeine_mg_per_serving is not null) <> (m.servings is not null)), 'a drink has servings it should not have, or none';
end $$;
