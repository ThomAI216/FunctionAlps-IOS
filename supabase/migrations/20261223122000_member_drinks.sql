-- What a member drinks: coffee, water, tea, energy drinks, soft drinks, juice, milk, alcohol, with the time (owner, 2026-12-23).
-- Contract: docs/FOOD_LIFE.md, "Drinks".
--
-- ADDITIVE and IDEMPOTENT: two new tables and new functions; no existing object is changed. WRITTEN, NOT APPLIED. Run it in ONE
-- transaction (`set local`), after a dry run that ends in ROLLBACK, on the owner's go; then get_advisors(security) and the types.
-- Needs 20261222_food_life.sql (`_food_member`). Local test: supabase/tests/member_drinks_local.sql.
--
--  1 tables, rights   2 the list of drinks   3 helpers   4 RPCs   5 rights on functions, assertions
--
-- Members never write a table: they call the RPCs, which take the member from the session and check every field.
--
-- WATER AND `patient_daily_checkins.hydration_ml`. That column is one running total per day. The Expo app's glass counter writes the
-- whole number (upsert, creating the day's row); the clinic and the website read it. Here a drink of the group `water` ADDS its ml
-- to the total and remembers how much it added (`counted_ml`), so it counts once, and removing or changing it takes exactly that
-- back. The day's row is never created from here: MEMBERS ticks "check-in done" and leads are counted on that row merely being
-- there, so a glass of water would pass for a check-in. Water drunk before the check-in waits with `counted_ml = 0`, and joins the
-- total at the next read or write of the member's drinks, up to a week later.
set local lock_timeout = '5s';

-- ══ 1. Tables ═══════════════════════════════════════════════════════════════════════════════════
create table if not exists public.drink_catalogue (
  key                     text primary key check (key ~ '^[a-z0-9_]{2,40}$'),
  grp                     text not null check (grp in ('water','coffee','tea','energy','soft','juice','milk','alcohol','other')),
  name_en                 text not null check (char_length(name_en) between 1 and 80),
  name_fr                 text not null check (char_length(name_fr) between 1 and 80),
  icon                    text not null check (icon in ('glass','cup','mug','bottle','can','wine','beer','shot')),
  sizes                   jsonb not null check (jsonb_typeof(sizes) = 'array' and jsonb_array_length(sizes) between 1 and 5),
  caffeine_mg_per_100ml   numeric check (caffeine_mg_per_100ml >= 0),
  caffeine_mg_per_serving numeric check (caffeine_mg_per_serving >= 0),
  sugar_g_per_100ml       numeric check (sugar_g_per_100ml >= 0),
  alcohol_percent         numeric check (alcohol_percent between 0 and 100),
  source                  text not null check (char_length(btrim(source)) > 10),
  source_url              text not null check (source_url like 'https://%'),
  as_of                   date not null default date '2026-12-23',
  checked                 boolean not null default false,
  active                  boolean not null default true,
  sort                    int not null default 0,
  updated_at              timestamptz not null default now(),
  constraint drink_catalogue_one_caffeine check (caffeine_mg_per_100ml is null or caffeine_mg_per_serving is null)
);
comment on table public.drink_catalogue is
  'Reference, no patient: drinks with their usual sizes and about what is in them. Figures of public authorities, named in `source`; `checked` = false until the practice has looked at the row. A null figure = no figure found, never zero. Per 100 g figures are used as per 100 ml.';
comment on column public.drink_catalogue.sizes is
  '[{"key","ml","servings"}], the usual one first. key: ristretto, shot, small, cup, mug, glass, large, can, bottle, double, pint. servings (default 1) multiplies caffeine_mg_per_serving: a double espresso = 2.';
comment on column public.drink_catalogue.caffeine_mg_per_serving is
  'For drinks made from espresso: the caffeine comes with the coffee, not with the water or the milk around it.';

create table if not exists public.member_drinks (
  id          uuid primary key default gen_random_uuid(),
  patient_id  uuid not null references public.patients(id) on delete cascade,
  day         date not null,                     -- the member's calendar day
  taken_at    timestamptz not null,
  key         text references public.drink_catalogue(key) on update cascade,
  label       text check (char_length(btrim(label)) between 1 and 60),  -- the member's own name for it
  ml          int not null check (ml between 5 and 3000),
  caffeine_mg numeric check (caffeine_mg >= 0),  -- worked out when written; null = no figure
  sugar_g     numeric check (sugar_g >= 0),
  alcohol_g   numeric check (alcohol_g >= 0),
  counted_ml  int not null default 0 check (counted_ml >= 0),
  via         text not null default 'app' check (via in ('app','home','voice')),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  constraint member_drinks_named check (key is not null or label is not null)
);
comment on table public.member_drinks is
  'What a member drank and when. caffeine_mg, sugar_g and alcohol_g are about figures from drink_catalogue, kept as they were when it was written. Written by the member_drink_* functions only. Nothing here is scored.';
comment on column public.member_drinks.counted_ml is
  'How much of this drink is inside patient_daily_checkins.hydration_ml of its day. Water only; 0 = not yet, or not water.';
create index if not exists member_drinks_patient_day on public.member_drinks (patient_id, day, taken_at);
create index if not exists member_drinks_key on public.member_drinks (key) where key is not null;

do $$
declare t text;
begin
  drop policy if exists member_drinks_member_self_select on public.member_drinks;
  create policy member_drinks_member_self_select on public.member_drinks for select to authenticated using (patient_id = (select public.current_member_patient_id()));
  drop policy if exists clinic_staff_select_member_drinks on public.member_drinks;
  create policy clinic_staff_select_member_drinks on public.member_drinks for select to authenticated using (public.can_access_patient(patient_id));
  drop policy if exists drink_catalogue_read on public.drink_catalogue;
  create policy drink_catalogue_read on public.drink_catalogue for select to authenticated using (true);
  foreach t in array array['member_drinks','drink_catalogue'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on table public.%I from public, anon, authenticated', t);
    execute format('grant select on table public.%I to authenticated', t);
    execute format('grant all on table public.%I to service_role', t);
    execute format('drop policy if exists service_role_bypass_%s on public.%I', t, t);
    execute format('create policy service_role_bypass_%s on public.%I for all to service_role using (true) with check (true)', t, t);
    execute format('drop policy if exists experts_excluded on public.%I', t);
    execute format('create policy experts_excluded on public.%I as restrictive for all to authenticated using (not (select public.is_expert_session())) with check (not (select public.is_expert_session()))', t);
    execute format('drop trigger if exists trg_%s_updated_at on public.%I', t, t);
    execute format('create trigger trg_%s_updated_at before update on public.%I for each row execute function public.set_updated_at()', t, t);
  end loop;
end $$;

-- Without a class, member_self_erase stops for everyone.
insert into public.member_data_classification (table_name, patient_column, data_class, rationale, classified_by, classified_at)
values ('member_drinks', 'patient_id', 'operational',
        'Operational: produced by the member in the app. Deleted at member erasure (D3/E1). What they drank and when.', 'migration 20261223122000_member_drinks', now())
on conflict (table_name) do nothing;

-- ══ 2. The list of drinks ═══════════════════════════════════════════════════════════════════════
-- EFSA prints per serving: espresso 60 ml 80 mg, filter coffee 200 ml 90 mg, black tea 220 ml 50 mg, cola 355 ml 40 mg, energy
-- drink 250 ml 80 mg. BfR (5 January 2026) adds green tea 200 ml 30 mg. SFCDB = Swiss Food Composition Database (FSVO), item
-- number in brackets; USDA = FoodData Central, SR Legacy; CIQUAL = ANSES. alcohol_percent is the printed vol%, or grams per
-- 100 g divided by 0.789. The number in brackets finds the item on the page of `source_url`. Caffeine 0 where the source gives no figure
-- (water, juice, milk, alcohol, soft drinks without cola) is ours: nothing in them brings caffeine. A row somebody checked is never written over.
insert into public.drink_catalogue as c (sort, key, grp, name_en, name_fr, icon, sizes, caffeine_mg_per_100ml, caffeine_mg_per_serving, sugar_g_per_100ml, alcohol_percent, source, source_url)
select row_number() over (), v.key, v.grp, v.name_en, v.name_fr, v.icon, v.sizes::jsonb, v.per_100, v.per_serving, v.sugar, v.alcohol, v.source,
       case v.site when 'efsa' then 'https://www.efsa.europa.eu/en/topics/topic/caffeine'
                   when 'bfr' then 'https://www.bfr.bund.de/assets/01_Ver%C3%B6ffentlichungen/FAQ_englisch/frequently-asked-questions-on-caffeine-and-foods-containing-caffeine-including-energy-drinks.pdf'
                   when 'swiss' then 'https://naehrwertdaten.ch/en/search/'
                   when 'ciqual' then 'https://ciqual.anses.fr/'
                   when 'usda' then 'https://fdc.nal.usda.gov/food-search' end
from (values
  ('water','water','Water','Eau','glass','[{"key":"glass","ml":250},{"key":"small","ml":150},{"key":"bottle","ml":500},{"key":"large","ml":1000}]',0,null::numeric,0,0,'SFCDB: Drinking water, average Switzerland (47)','swiss'),
  ('sparkling_water','water','Sparkling water','Eau gazeuse','glass','[{"key":"glass","ml":250},{"key":"small","ml":150},{"key":"bottle","ml":500},{"key":"large","ml":1000}]',0,null,0,0,'CIQUAL: Water, mineral, carbonated, bottled, average (18046)','ciqual'),

  ('espresso','coffee','Espresso','Expresso','cup','[{"key":"shot","ml":40},{"key":"ristretto","ml":25},{"key":"double","ml":80,"servings":2}]',null,80,0,0,'Caffeine: EFSA, an espresso 80 mg. Sugar: SFCDB, coffee, black, no sugar added (994)','efsa'),
  ('cafe_creme','coffee','Café crème','Café crème','cup','[{"key":"cup","ml":120},{"key":"large","ml":180}]',null,80,0.3,0,'Caffeine: EFSA, an espresso 80 mg, the same coffee with more water. Sugar: SFCDB, coffee with coffee cream (1188)','efsa'),
  ('americano','coffee','Americano','Café allongé','mug','[{"key":"cup","ml":180},{"key":"large","ml":300,"servings":2}]',null,80,0,0,'Caffeine: EFSA, an espresso 80 mg, two in a large one. Sugar: SFCDB, coffee, black, no sugar added (994)','efsa'),
  ('cappuccino','coffee','Cappuccino','Cappuccino','cup','[{"key":"cup","ml":180},{"key":"large","ml":300,"servings":2}]',null,80,2.9,0,'Caffeine: EFSA, an espresso 80 mg, two in a large one. Sugar, the milk''s own: SFCDB, cappuccino, no sugar added (1121)','efsa'),
  ('latte','coffee','Latte','Café au lait','mug','[{"key":"cup","ml":250},{"key":"large","ml":350,"servings":2}]',null,80,2.9,0,'Caffeine: EFSA, an espresso 80 mg, two in a large one. Sugar, the milk''s own: SFCDB, cappuccino, no sugar added (1121)','efsa'),
  ('filter_coffee','coffee','Filter coffee','Café filtre','mug','[{"key":"cup","ml":200},{"key":"mug","ml":300}]',45,null,0,0,'Caffeine: EFSA, filter coffee 200 ml 90 mg. Sugar: SFCDB, coffee, black, no sugar added (994)','efsa'),
  ('instant_coffee','coffee','Instant coffee','Café soluble','mug','[{"key":"cup","ml":200},{"key":"mug","ml":300}]',26,null,0,0,'USDA: coffee, instant, regular, prepared with water (174130)','usda'),
  ('decaf_coffee','coffee','Decaf coffee','Café décaféiné','cup','[{"key":"cup","ml":120},{"key":"mug","ml":300}]',1,null,0,0,'USDA: coffee, brewed, decaffeinated (171889)','usda'),
  ('iced_coffee','coffee','Iced coffee, ready to drink','Café glacé prêt à boire','bottle','[{"key":"small","ml":230},{"key":"large","ml":330}]',28,null,10.7,0,'USDA: coffee, ready to drink, milk based, sweetened (171880)','usda'),

  ('black_tea','tea','Black tea','Thé noir','mug','[{"key":"cup","ml":220},{"key":"mug","ml":300}]',22.7,null,0,0,'Caffeine: EFSA, black tea 220 ml 50 mg. Sugar: CIQUAL, tea, brewed, without sugar (18020)','efsa'),
  ('green_tea','tea','Green tea','Thé vert','mug','[{"key":"cup","ml":200},{"key":"mug","ml":300}]',15,null,0,0,'Caffeine: BfR, green tea 200 ml 30 mg. Sugar: CIQUAL, tea, brewed, without sugar (18020)','bfr'),
  ('herbal_tea','tea','Herbal tea','Tisane','mug','[{"key":"cup","ml":220},{"key":"mug","ml":300}]',0,null,0,0,'USDA: tea, herb, other than chamomile, brewed (173232)','usda'),
  ('matcha','tea','Matcha','Matcha','cup','[{"key":"cup","ml":100},{"key":"mug","ml":250}]',null,null,null,0,'No figure of a public authority found for its caffeine, it depends on the powder: BfR lists green tea only','bfr'),
  ('mate','tea','Mate','Maté','mug','[{"key":"cup","ml":250},{"key":"bottle","ml":500}]',null,null,null,0,'No figure of a public authority found for its caffeine: BfR does not list it','bfr'),
  ('iced_tea','tea','Iced tea','Thé froid','glass','[{"key":"glass","ml":250},{"key":"can","ml":330},{"key":"bottle","ml":500}]',9,null,7.5,0,'Caffeine: USDA, tea, black, ready-to-drink, lemon, sweetened (171888). Sugar: SFCDB, ice tea, sweetened (804)','usda'),

  ('energy_drink','energy','Energy drink','Boisson énergisante','can','[{"key":"can","ml":250},{"key":"large","ml":355},{"key":"bottle","ml":500}]',32,null,10.3,0,'Caffeine: EFSA, energy drink 250 ml 80 mg. Sugar: SFCDB, energy drink with sugar (13465)','efsa'),
  ('energy_drink_zero','energy','Energy drink, no sugar','Boisson énergisante sans sucre','can','[{"key":"can","ml":250},{"key":"large","ml":355},{"key":"bottle","ml":500}]',32,null,0,0,'Caffeine: EFSA, energy drink 250 ml 80 mg. Sugar: SFCDB, energy drink with sweetener (13436)','efsa'),

  ('cola','soft','Cola','Cola','can','[{"key":"can","ml":330},{"key":"glass","ml":200},{"key":"bottle","ml":500}]',11.3,null,10,0,'Caffeine: EFSA, cola 355 ml 40 mg. Sugar: SFCDB, cola beverage, sweetened (498)','efsa'),
  ('cola_zero','soft','Cola, no sugar','Cola sans sucre','can','[{"key":"can","ml":330},{"key":"glass","ml":200},{"key":"bottle","ml":500}]',12,null,0,0,'Caffeine: USDA, cola, low calorie, with aspartame (175099). Sugar: SFCDB, cola beverage, with sweetener (499)','usda'),
  ('soft_drink','soft','Soft drink','Limonade','can','[{"key":"can","ml":330},{"key":"glass","ml":200},{"key":"bottle","ml":500}]',0,null,9.1,0,'SFCDB: soft drink, with flavor, sweetened (595), fruit flavours without caffeine','swiss'),
  ('syrup','soft','Syrup with water','Sirop à l''eau','glass','[{"key":"glass","ml":250},{"key":"bottle","ml":500}]',0,null,13.5,0,'SFCDB: syrup, ready to drink, dilution 1:5.5 (1132)','swiss'),
  ('tonic','soft','Tonic','Tonic','glass','[{"key":"glass","ml":200},{"key":"can","ml":330}]',0,null,7.4,0,'CIQUAL: tonic drink, with sugar (18344)','ciqual'),

  ('orange_juice','juice','Orange juice','Jus d''orange','glass','[{"key":"glass","ml":200},{"key":"large","ml":330}]',0,null,9.6,0,'SFCDB: orange juice (576)','swiss'),
  ('apple_juice','juice','Apple juice','Jus de pomme','glass','[{"key":"glass","ml":200},{"key":"large","ml":330}]',0,null,10.9,0,'SFCDB: apple juice (568)','swiss'),
  ('fruit_juice','juice','Fruit juice','Jus de fruits','glass','[{"key":"glass","ml":200},{"key":"large","ml":330}]',0,null,10.6,0,'SFCDB: fruit juice, average, no sugar added (1130)','swiss'),
  ('juice_spritzer','juice','Juice with water','Jus coupé d''eau','glass','[{"key":"glass","ml":300},{"key":"bottle","ml":500}]',0,null,6.4,0,'SFCDB: fruit juice diluted, 60 % juice (1131)','swiss'),
  ('vegetable_juice','juice','Vegetable juice','Jus de légumes','glass','[{"key":"glass","ml":200},{"key":"large","ml":330}]',0,null,4.7,0,'SFCDB: carrot juice (566); tomato juice (564) has 2.1','swiss'),
  ('smoothie','juice','Smoothie','Smoothie','glass','[{"key":"glass","ml":250},{"key":"large","ml":330}]',0,null,11.7,0,'CIQUAL: smoothie (2500)','ciqual'),

  ('milk','milk','Milk','Lait','glass','[{"key":"glass","ml":200},{"key":"large","ml":300}]',0,null,4.8,0,'SFCDB: milk, average (1194)','swiss'),
  ('oat_drink','milk','Oat drink','Boisson à l''avoine','glass','[{"key":"glass","ml":200},{"key":"large","ml":300}]',0,null,3.6,0,'SFCDB: oat drink, plain (14114)','swiss'),
  ('soy_drink','milk','Soy drink','Boisson au soja','glass','[{"key":"glass","ml":200},{"key":"large","ml":300}]',0,null,1.4,0,'SFCDB: soya drink, plain (72)','swiss'),
  ('almond_drink','milk','Almond drink','Boisson aux amandes','glass','[{"key":"glass","ml":200},{"key":"large","ml":300}]',0,null,1.3,0,'SFCDB: almond drink, plain (14113)','swiss'),
  ('hot_chocolate','milk','Hot chocolate','Chocolat chaud','mug','[{"key":"cup","ml":200},{"key":"mug","ml":300}]',2,null,9.7,0,'USDA: milk, chocolate beverage, hot cocoa, homemade (171277). BfR gives 8 to 35 mg of caffeine for 200 ml','usda'),

  ('beer','alcohol','Beer','Bière','beer','[{"key":"glass","ml":330},{"key":"small","ml":200},{"key":"pint","ml":500}]',0,null,2.2,5,'SFCDB: beer, lager (816), 4 g of alcohol per 100 g','swiss'),
  ('beer_free','alcohol','Alcohol-free beer','Bière sans alcool','beer','[{"key":"glass","ml":330},{"key":"pint","ml":500}]',0,null,2.6,0.4,'SFCDB: beer, non-alcoholic (13420), 0.3 g of alcohol per 100 g','swiss'),
  ('shandy','alcohol','Shandy','Panaché','beer','[{"key":"glass","ml":330},{"key":"pint","ml":500}]',0,null,6.8,1.6,'SFCDB: beer shandy, average (1183), 1.3 g of alcohol per 100 g','swiss'),
  ('red_wine','alcohol','Red wine','Vin rouge','wine','[{"key":"glass","ml":125},{"key":"small","ml":100},{"key":"large","ml":200}]',0,null,0.2,13.5,'SFCDB: wine red, 13.5 vol% (10477)','swiss'),
  ('white_wine','alcohol','White wine','Vin blanc','wine','[{"key":"glass","ml":125},{"key":"small","ml":100},{"key":"large","ml":200}]',0,null,0.1,12.5,'SFCDB: wine white, 12.5 vol% (511)','swiss'),
  ('rose_wine','alcohol','Rosé wine','Vin rosé','wine','[{"key":"glass","ml":125},{"key":"small","ml":100},{"key":"large","ml":200}]',0,null,null,11.8,'CIQUAL: wine, rosé (5216), 9.3 g of alcohol per 100 g; no figure for its sugar','ciqual'),
  ('sparkling_wine','alcohol','Sparkling wine','Vin mousseux','wine','[{"key":"glass","ml":100},{"key":"large","ml":200}]',0,null,1.5,11.5,'SFCDB: sparkling wine, champagne (551), 9.1 g of alcohol per 100 g','swiss'),
  ('wine_spritzer','alcohol','White wine spritzer','Vin blanc à l''eau gazeuse','wine','[{"key":"glass","ml":200},{"key":"large","ml":300}]',0,null,0.1,6.5,'SFCDB: wine white, spritzer, sour (10478), 5.1 g of alcohol per 100 g','swiss'),
  ('cider','alcohol','Cider','Cidre','beer','[{"key":"glass","ml":330},{"key":"pint","ml":500}]',0,null,2.5,4,'SFCDB: cider, 4 vol% (512)','swiss'),
  ('aperitif_wine','alcohol','Vermouth','Vermouth','wine','[{"key":"small","ml":40},{"key":"glass","ml":80}]',0,null,12.9,15,'SFCDB: vermouth, 15 vol% (514)','swiss'),
  ('spirits','alcohol','Spirits','Alcool fort','shot','[{"key":"shot","ml":20},{"key":"double","ml":40}]',0,null,0,40,'SFCDB: spirits, 40 vol%, e.g. vodka, gin (646)','swiss'),
  ('cocktail','alcohol','Cocktail','Cocktail','glass','[{"key":"glass","ml":150},{"key":"large","ml":250}]',0,null,22.3,12.5,'CIQUAL: rum-based cocktail (1012), 9.9 g of alcohol per 100 g; recipes differ a lot','ciqual'),

  ('sports_drink','other','Sports drink','Boisson pour le sport','bottle','[{"key":"bottle","ml":500},{"key":"glass","ml":250}]',0,null,6.1,0,'USDA: Powerade, lemon-lime, ready-to-drink (175108)','usda'),
  ('coconut_water','other','Coconut water','Eau de coco','glass','[{"key":"glass","ml":250},{"key":"can","ml":330}]',0,null,3.2,0,'Sugar: SFCDB, coconut water (13907)','swiss'),
  ('kombucha','other','Kombucha','Kombucha','bottle','[{"key":"glass","ml":250},{"key":"bottle","ml":330}]',null,null,1.5,0,'CIQUAL: kombucha, prepacked (18025); no figure for its caffeine','ciqual')
) v(key, grp, name_en, name_fr, icon, sizes, per_100, per_serving, sugar, alcohol, source, site)
on conflict (key) do update set grp = excluded.grp, name_en = excluded.name_en, name_fr = excluded.name_fr, icon = excluded.icon, sizes = excluded.sizes,
  caffeine_mg_per_100ml = excluded.caffeine_mg_per_100ml, caffeine_mg_per_serving = excluded.caffeine_mg_per_serving,
  sugar_g_per_100ml = excluded.sugar_g_per_100ml, alcohol_percent = excluded.alcohol_percent, source = excluded.source, source_url = excluded.source_url, sort = excluded.sort
where not c.checked;

-- ══ 3. Helpers (ours only) ══════════════════════════════════════════════════════════════════════
-- What is in it: null where there is no figure. A drink made from espresso takes the servings of the size nearest to its ml.
create or replace function public._drink_figures(p_key text, p_ml int)
returns table (caffeine_mg numeric, sugar_g numeric, alcohol_g numeric) language sql stable set search_path = public, pg_temp as $$
  select round(case when c.caffeine_mg_per_serving is not null then c.caffeine_mg_per_serving * coalesce(
                 (select coalesce((s.value ->> 'servings')::numeric, 1) from jsonb_array_elements(c.sizes) with ordinality s(value, place)
                   order by abs((s.value ->> 'ml')::int - p_ml), s.place limit 1), 1)
               else c.caffeine_mg_per_100ml * p_ml / 100 end, 1),
         round(c.sugar_g_per_100ml * p_ml / 100, 1),
         round(c.alcohol_percent * p_ml / 100 * 0.789, 1)
    from public.drink_catalogue c where c.key = p_key;
$$;

-- One member's drinks are written one after the other, or two glasses at once could lose one of the two amounts.
create or replace function public._drink_lock(p_patient uuid)
returns void language sql volatile set search_path = public, pg_temp as $$
  select pg_advisory_xact_lock(hashtextextended('member_drinks:' || p_patient::text, 0));
$$;

-- Water that is not in its day's total yet joins it, where that day has a check-in row. See the head of this file.
create or replace function public._drink_water(p_patient uuid)
returns void language plpgsql volatile set search_path = public, pg_temp as $$
declare r record;
begin
  for r in select d.day, sum(d.ml - d.counted_ml)::int as more
             from public.member_drinks d join public.drink_catalogue c on c.key = d.key and c.grp = 'water'
            where d.patient_id = p_patient and d.day >= current_date - 8 and d.counted_ml <> d.ml
            group by d.day loop
    update public.patient_daily_checkins k set hydration_ml = greatest(0, k.hydration_ml + r.more)
     where k.patient_id = p_patient and k.checkin_date = r.day;
    if found then
      update public.member_drinks d set counted_ml = d.ml from public.drink_catalogue c
       where c.key = d.key and c.grp = 'water' and d.patient_id = p_patient and d.day = r.day and d.counted_ml <> d.ml;
    end if;
  end loop;
end $$;

-- Takes a drink's share back out of its day's total.
create or replace function public._drink_water_back(p_patient uuid, p_day date, p_ml int)
returns void language sql volatile set search_path = public, pg_temp as $$
  update public.patient_daily_checkins k set hydration_ml = greatest(0, k.hydration_ml - p_ml)
   where p_ml > 0 and k.patient_id = p_patient and k.checkin_date = p_day;
$$;

-- When it was drunk: the last 7 days up to now. A phone's clock may be a few minutes ahead.
create or replace function public._drink_at(p_at timestamptz)
returns timestamptz language plpgsql stable set search_path = public, pg_temp as $$
begin
  if p_at is null then return now(); end if;
  if p_at > now() + interval '10 minutes' or p_at < now() - interval '7 days' then
    raise exception 'the time must be within the last 7 days' using errcode = '22023';
  end if;
  return least(p_at, now());
end $$;

-- The day it belongs to: the phone's, when it is at most a day away from the member's own time zone (they travel), else that one.
create or replace function public._drink_day(p_patient uuid, p_at timestamptz, p_day date)
returns date language sql stable set search_path = public, pg_temp as $$
  select case when p_day between x.d - 1 and x.d + 1 then p_day else x.d end
    from (select (p_at at time zone public.patient_timezone(p_patient))::date as d) x;
$$;

create or replace function public._drink_ml(p_ml int)
returns int language plpgsql immutable set search_path = public, pg_temp as $$
begin
  if p_ml is null or p_ml < 5 or p_ml > 3000 then raise exception 'ml must be from 5 to 3000' using errcode = '22023'; end if;
  return p_ml;
end $$;

create or replace function public._drinks_json(p_patient uuid, p_day date)
returns jsonb language sql stable set search_path = public, pg_temp as $$
  with d as (
    select m.*, coalesce(c.grp, 'other') as grp, coalesce(c.icon, 'glass') as icon, c.name_en, c.name_fr
      from public.member_drinks m left join public.drink_catalogue c on c.key = m.key
     where m.patient_id = p_patient and m.day = p_day)
  select jsonb_build_object(
    'day', p_day,
    'drinks', coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id', d.id, 'key', d.key, 'label', d.label, 'name_en', d.name_en, 'name_fr', d.name_fr,
       'group', d.grp, 'icon', d.icon, 'ml', d.ml, 'taken_at', d.taken_at, 'caffeine_mg', d.caffeine_mg, 'sugar_g', d.sugar_g, 'alcohol_g', d.alcohol_g))
       order by d.taken_at, d.created_at, d.id), '[]'::jsonb),
    'total_ml', coalesce(sum(d.ml), 0),
    'water_ml', coalesce(sum(d.ml) filter (where d.grp = 'water'), 0),
    'caffeine_mg', coalesce(sum(d.caffeine_mg), 0),
    'sugar_g', coalesce(sum(d.sugar_g), 0),
    'alcohol_g', coalesce(sum(d.alcohol_g), 0),
    'caffeine_unknown', count(*) filter (where d.id is not null and d.caffeine_mg is null))
  from d;
$$;

-- ══ 4. RPCs ═════════════════════════════════════════════════════════════════════════════════════
-- Volatile: water that waited for the day's check-in joins its total here.
create or replace function public.member_drinks(p_day date default null)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_patient uuid := public._food_member();
begin
  perform public._drink_lock(v_patient);
  perform public._drink_water(v_patient);
  return public._drinks_json(v_patient, coalesce(p_day, public.patient_local_today(v_patient)));
end $$;

-- p_key from the list, or p_label for a drink of their own, which has no figures. p_ml null = the usual size. p_at null = now.
create or replace function public.member_drink_add(p_key text default null, p_ml int default null, p_at timestamptz default null, p_label text default null,
  p_day date default null, p_via text default 'app')
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_patient uuid := public._food_member();
  v_at timestamptz := public._drink_at(p_at);
  v_day date := public._drink_day(v_patient, v_at, p_day);
  v_label text := nullif(btrim(regexp_replace(coalesce(p_label, ''), '[[:cntrl:]]+', ' ', 'g')), '');
  v_usual int;
begin
  if p_key is not null then
    select (c.sizes #>> '{0,ml}')::int into v_usual from public.drink_catalogue c where c.key = p_key and c.active;
    if not found then raise exception 'no such drink' using errcode = 'P0002'; end if;
  elsif v_label is null then
    raise exception 'a drink needs a key or a name' using errcode = '22023';
  end if;
  if char_length(v_label) > 60 then raise exception 'the name is too long' using errcode = '22023'; end if;
  if coalesce(p_via, 'app') not in ('app','home','voice') then raise exception 'via must be one of: app, home, voice' using errcode = '22023'; end if;
  perform public._drink_lock(v_patient);
  if (select count(*) from public.member_drinks m where m.patient_id = v_patient and m.day = v_day) >= 60 then
    raise exception 'that is 60 drinks on one day' using errcode = '22023';
  end if;
  insert into public.member_drinks (patient_id, day, taken_at, key, label, ml, caffeine_mg, sugar_g, alcohol_g, via)
  select v_patient, v_day, v_at, p_key, v_label, x.ml, f.caffeine_mg, f.sugar_g, f.alcohol_g, coalesce(p_via, 'app')
    from (select public._drink_ml(coalesce(p_ml, v_usual, 250)) as ml) x left join lateral public._drink_figures(p_key, x.ml) f on true;
  perform public._drink_water(v_patient);
  return public._drinks_json(v_patient, v_day);
end $$;

-- Another amount or another time; null keeps what it is. Answers the day it belongs to now.
create or replace function public.member_drink_update(p_id uuid, p_ml int default null, p_at timestamptz default null, p_day date default null)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_patient uuid := public._food_member(); d public.member_drinks; v_ml int; v_at timestamptz; v_day date; f record;
begin
  perform public._drink_lock(v_patient);
  select * into d from public.member_drinks m where m.id = p_id and m.patient_id = v_patient for update;
  if d.id is null then raise exception 'no such drink' using errcode = 'P0002'; end if;
  v_ml := case when p_ml is null then d.ml else public._drink_ml(p_ml) end;
  v_at := case when p_at is null then d.taken_at else public._drink_at(p_at) end;
  v_day := case when p_at is null then d.day else public._drink_day(v_patient, v_at, p_day) end;
  if v_ml <> d.ml or v_day <> d.day then
    perform public._drink_water_back(v_patient, d.day, d.counted_ml);
    d.counted_ml := 0;
  end if;
  if v_ml <> d.ml then
    select * into f from public._drink_figures(d.key, v_ml);
    d.caffeine_mg := f.caffeine_mg; d.sugar_g := f.sugar_g; d.alcohol_g := f.alcohol_g;
  end if;
  update public.member_drinks m set ml = v_ml, taken_at = v_at, day = v_day, counted_ml = d.counted_ml,
         caffeine_mg = d.caffeine_mg, sugar_g = d.sugar_g, alcohol_g = d.alcohol_g
   where m.id = d.id;
  perform public._drink_water(v_patient);
  return public._drinks_json(v_patient, v_day);
end $$;

create or replace function public.member_drink_remove(p_id uuid)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_patient uuid := public._food_member(); d public.member_drinks;
begin
  perform public._drink_lock(v_patient);
  delete from public.member_drinks m where m.id = p_id and m.patient_id = v_patient returning * into d;
  if d.id is null then raise exception 'no such drink' using errcode = 'P0002'; end if;
  perform public._drink_water_back(v_patient, d.day, d.counted_ml);
  perform public._drink_water(v_patient);
  return public._drinks_json(v_patient, d.day);
end $$;

-- What they drink most, in the size they take it, over the last 60 days: up to 4, for one tap.
create or replace function public.member_drink_favourites()
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v_patient uuid := public._food_member();
begin
  return (
    select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('key', x.key, 'label', x.label, 'ml', x.ml, 'uses', x.uses)) order by x.uses desc, x.last desc), '[]'::jsonb)
      from (select m.key, min(m.label) as label, mode() within group (order by m.ml) as ml, count(*)::int as uses, max(m.taken_at) as last
              from public.member_drinks m left join public.drink_catalogue c on c.key = m.key
             where m.patient_id = v_patient and m.day >= current_date - 60 and (m.key is null or c.active)
             group by m.key, case when m.key is null then lower(m.label) end
             order by uses desc, last desc limit 4) x);
end $$;

-- ══ 5. Who may call what, and assertions: the whole transaction fails if one does not hold ══════
do $$
declare
  c_rpcs constant text[] := array['member_drinks','member_drink_add','member_drink_update','member_drink_remove','member_drink_favourites'];
  c_own constant text[] := array['_drink_figures','_drink_lock','_drink_water','_drink_water_back','_drink_at','_drink_day','_drink_ml','_drinks_json'];
  f record; t text;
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
  assert (select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (c_own)
           and not has_function_privilege('authenticated', p.oid, 'execute') and not has_function_privilege('anon', p.oid, 'execute')) = cardinality(c_own), 'an internal function is missing, doubled, or callable';
  foreach t in array array['member_drinks','drink_catalogue'] loop
    assert (select c.relrowsecurity from pg_class c where c.oid = ('public.' || t)::regclass), t || ': row level security is off';
    assert not has_table_privilege('anon', 'public.' || t, 'select, insert, update, delete'), t || ': anon has rights';
    assert not has_table_privilege('authenticated', 'public.' || t, 'insert, update, delete, truncate'), t || ': a member can write';
    assert not exists (select 1 from pg_policy p where p.polrelid = ('public.' || t)::regclass and (0 = any (p.polroles) or 'anon'::regrole::oid = any (p.polroles))), t || ': a policy for anon or public';
  end loop;
  assert exists (select 1 from public.member_data_classification m where m.table_name = 'member_drinks' and m.data_class = 'operational'), 'member_drinks has no data class: account erasure would stop';
  assert not exists (select 1 from public.drink_catalogue c, jsonb_array_elements(c.sizes) s(v) where coalesce((s.v ->> 'ml')::int, 0) not between 5 and 3000 or s.v ->> 'key' is null), 'a drink has a size without ml or name';
end $$;
