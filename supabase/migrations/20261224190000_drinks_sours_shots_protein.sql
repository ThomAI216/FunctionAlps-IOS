-- Sours with their egg white, shots, three more spirits, orange soda, and the protein of the drinks that have some (owner, 2026-12-24).
-- Contract: docs/FOOD_LIFE.md, "Drinks".
--
-- ADDITIVE and IDEMPOTENT: one nullable column and rows of the reference table `drink_catalogue`; one size list changes its order. No function or
-- right changes. WRITTEN, NOT APPLIED. Run it in ONE transaction, after a dry run that ends in ROLLBACK, on the owner's go.
-- Needs 20261224180000_drinks_cocktails.sql. Apps in the field name the columns they read, so a new one changes nothing for them; the app that
-- reads it does without it while it is missing.
--
-- PROTEIN is shown beside a drink. It is NOT part of the day's protein: no sum of the day reads `member_drinks` (docs/FOOD_LIFE.md).
--
-- HOW THE FIGURES ARE WORKED OUT, as in 20261224180000: the IBA recipe (iba-world.com, read 2026-12-24), its parts added up over its ml, melted
-- ice not counted. Spirits 40 vol% (SFCDB 646), lemon juice 2.5 g of sugar and 0.4 g of protein (SFCDB 605), 10 ml of syrup 6 g of sugar, egg
-- white 10.8 g of protein and 0.4 g of sugar per 100 g (SFCDB 411), one egg white taken as 30 g. SFCDB protein read from its own service, 2026-12-24.
set local lock_timeout = '5s';

alter table public.drink_catalogue add column if not exists protein_g_per_100ml numeric check (protein_g_per_100ml >= 0);
comment on column public.drink_catalogue.protein_g_per_100ml is
  'Grams of protein per 100 ml; null = no figure noted, never zero. Its source stands in `source`. Shown beside the drink, not part of the day''s protein.';

insert into public.drink_catalogue as c (key, grp, name_en, name_fr, icon, sizes, caffeine_mg_per_100ml, caffeine_mg_per_serving, sugar_g_per_100ml, alcohol_percent, protein_g_per_100ml, source, source_url, as_of)
select v.key, v.grp, v.name_en, v.name_fr, v.icon, v.sizes::jsonb, 0, null, v.sugar, v.alcohol, v.protein, v.source, v.url, date '2026-12-24'
from (values
  ('whisky_sour','alcohol','Whisky sour','Whisky sour','glass','[{"key":"glass","ml":120},{"key":"large","ml":180}]',10.6,15,2.8::numeric,
   'IBA: 45 ml bourbon (40 vol%), 25 ml lemon juice, 20 ml syrup (12 g of sugar), egg white: IBA says a few drops, here a whole one of 30 g as in its pisco sour, 3.2 g of protein (SFCDB 411). Melted ice not counted','https://iba-world.com/iba-cocktail/whiskey-sour/'),
  ('pisco_sour','alcohol','Pisco sour','Pisco sour','glass','[{"key":"glass","ml":140},{"key":"large","ml":200}]',9.2,17.1,2.4,
   'IBA: 60 ml pisco (taken as 40 vol%), 30 ml lemon juice, 20 ml syrup (12 g of sugar), one raw egg white of 30 g, 3.2 g of protein (SFCDB 411). Melted ice not counted','https://iba-world.com/iba-cocktail/pisco-sour/'),
  ('shot','alcohol','Shot','Shot','shot','[{"key":"shot","ml":40},{"key":"small","ml":20},{"key":"large","ml":60}]',0,40,null,
   'SFCDB: spirits, 40 vol% (646), whichever it is: a liqueur has less alcohol and more sugar','https://naehrwertdaten.ch/en/search/'),
  ('tequila','alcohol','Tequila','Tequila','shot','[{"key":"double","ml":40},{"key":"shot","ml":20},{"key":"large","ml":60}]',0,40,null,
   'SFCDB: spirits, 40 vol% (646)','https://naehrwertdaten.ch/en/search/'),
  ('rum','alcohol','Rum','Rhum','shot','[{"key":"double","ml":40},{"key":"shot","ml":20},{"key":"large","ml":60}]',0,40,null,
   'SFCDB: spirits, sugar cane, e.g. rum (520), 33.4 g of alcohol per 100 g as the spirits of 40 vol%','https://naehrwertdaten.ch/en/search/'),
  ('gin','alcohol','Gin','Gin','shot','[{"key":"double","ml":40},{"key":"shot","ml":20},{"key":"large","ml":60}]',0,40,null,
   'SFCDB: spirits, 40 vol%, e.g. vodka, gin (646)','https://naehrwertdaten.ch/en/search/'),
  ('orange_soda','soft','Orange soda','Soda à l''orange','can','[{"key":"can","ml":330},{"key":"glass","ml":200},{"key":"bottle","ml":500}]',9.1,0,null,
   'SFCDB: soft drink, with flavor, sweetened (595), fruit flavours without caffeine','https://naehrwertdaten.ch/en/search/')
) v(key, grp, name_en, name_fr, icon, sizes, sugar, alcohol, protein, source, url)
on conflict (key) do update set grp = excluded.grp, name_en = excluded.name_en, name_fr = excluded.name_fr, icon = excluded.icon, sizes = excluded.sizes,
  caffeine_mg_per_100ml = excluded.caffeine_mg_per_100ml, caffeine_mg_per_serving = excluded.caffeine_mg_per_serving, sugar_g_per_100ml = excluded.sugar_g_per_100ml,
  alcohol_percent = excluded.alcohol_percent, protein_g_per_100ml = excluded.protein_g_per_100ml, source = excluded.source, source_url = excluded.source_url, as_of = excluded.as_of
where not c.checked;

-- The protein of drinks that were there already, each with its source behind the others. A second run adds nothing.
update public.drink_catalogue c set protein_g_per_100ml = x.protein, source = c.source || case when position('Protein:' in c.source) > 0 then '' else x.said end
  from (values
    ('milk', 3.2, '. Protein: SFCDB, milk, average (1194)'),
    ('oat_drink', 0.5, '. Protein: SFCDB, oat drink, plain (14114)'),
    ('soy_drink', 3.6, '. Protein: SFCDB, soya drink, plain (72)'),
    ('almond_drink', 1.1, '. Protein: SFCDB, almond drink, plain (14113)'),
    ('cappuccino', 2.0, '. Protein: SFCDB, cappuccino, no sugar added (1121)'),
    ('flat_white', 2.0, '. Protein: SFCDB, cappuccino, no sugar added (1121)'),
    ('latte', 2.0, '. Protein: SFCDB, cappuccino, no sugar added (1121)'),
    ('cortado', 2.0, '. Protein: SFCDB, cappuccino, no sugar added (1121)'),
    ('latte_macchiato', 2.0, '. Protein: SFCDB, cappuccino, no sugar added (1121)'),
    ('iced_latte', 2.0, '. Protein: SFCDB, cappuccino, no sugar added (1121)'),
    ('hot_chocolate', 3.4, '. Protein: SFCDB, cocoa beverage, with sugar, prepared with milk (14220)'),
    ('smoothie', 0.6, '. Protein: CIQUAL, smoothie (2500)')
  ) x(key, protein, said)
 where c.key = x.key and not c.checked and c.protein_g_per_100ml is distinct from x.protein;

-- Four centilitres are the usual glass of a spirit (owner): the size a tap takes.
update public.drink_catalogue c set sizes = '[{"key":"double","ml":40},{"key":"shot","ml":20}]'::jsonb
 where c.key = 'spirits' and not c.checked and c.sizes is distinct from '[{"key":"double","ml":40},{"key":"shot","ml":20}]'::jsonb;

update public.drink_catalogue c set sort = x.place * 10
  from unnest(array['water','sparkling_water',
    'espresso','cafe_creme','americano','cappuccino','flat_white','latte','macchiato','cortado','latte_macchiato','mocha','filter_coffee','instant_coffee','decaf_coffee',
    'iced_latte','iced_americano','cold_brew','iced_coffee',
    'mate','black_tea','green_tea','matcha','matcha_latte','herbal_tea','iced_tea','energy_drink','energy_drink_zero','cola','cola_zero','soft_drink','orange_soda','syrup','tonic','virgin_mojito',
    'orange_juice','apple_juice','fruit_juice','juice_spritzer','vegetable_juice','smoothie','milk','oat_drink','soy_drink','almond_drink','hot_chocolate',
    'beer','beer_free','shandy','red_wine','white_wine','rose_wine','sparkling_wine','wine_spritzer','cider','spritz','gin_tonic','mojito','moscow_mule','margarita','negroni',
    'espresso_martini','whisky_sour','pisco_sour','cocktail','aperitif_wine','shot','whisky','vodka','gin','rum','tequila','spirits',
    'sports_drink','coconut_water','kombucha']) with ordinality x(key, place)
 where c.key = x.key and c.sort is distinct from (x.place * 10)::int;
update public.drink_catalogue c set aliases = x.words
  from (values
    ('whisky_sour', array['whiskey sour','bourbon sour','sour','whisky sauer','whisky citron']),
    ('pisco_sour', array['pisco','pisco sour','pisco sauer']),
    ('shot', array['shot','shooter','cul sec','kurzer','schnaps','bicchierino','cicchetto','shot d''alcool']),
    ('tequila', array['tequila','téquila','mezcal']),
    ('rum', array['rum','rhum','ron','rhum brun','rhum blanc']),
    ('gin', array['gin','genever','genièvre','gin sec']),
    ('orange_soda', array['fanta','orangina','orange soda','soda orange','orangenlimonade','aranciata'])
  ) x(key, words)
 where c.key = x.key and c.aliases is distinct from x.words;
-- Only added to the words that are there.
update public.drink_catalogue c set aliases = c.aliases || (select array_agg(w) from unnest(array['champagne','prosecco','cava','crémant','sekt','spumante','mousseux','bulles']) w where w <> all (c.aliases))
 where c.key = 'sparkling_wine' and not c.aliases @> array['champagne','prosecco','cava','crémant','sekt','spumante','mousseux','bulles'];

-- The whole transaction fails if one of these does not hold.
do $$
begin
  assert (select count(*) from public.drink_catalogue where active and key = any (array['whisky_sour','pisco_sour','shot','tequila','rum','gin','orange_soda'])) = 7, 'a drink is missing';
  assert (select count(*) from public.drink_catalogue where checked = false and protein_g_per_100ml is null and key = any (array['milk','oat_drink','soy_drink','almond_drink','cappuccino','latte','hot_chocolate','smoothie','whisky_sour','pisco_sour'])) = 0, 'a protein figure is missing';
  assert not exists (select 1 from public.drink_catalogue where source like '%Protein:%Protein:%'), 'a source is written twice';
  assert (select aliases @> array['champagne','prosecco'] from public.drink_catalogue where key = 'sparkling_wine'), 'champagne is not found';
  assert not exists (select 1 from public.drink_catalogue c, jsonb_array_elements(c.sizes) s(v) where coalesce((s.v ->> 'ml')::int, 0) not between 5 and 3000 or s.v ->> 'key' is null), 'a drink has a size without ml or name';
  assert not exists (select 1 from public.drink_catalogue c where c.sort % 10 <> 0), 'a drink has no place in the order of the list';
  assert (select count(*) from public.drink_catalogue) = (select count(distinct sort) from public.drink_catalogue), 'two drinks have the same place';
end $$;
