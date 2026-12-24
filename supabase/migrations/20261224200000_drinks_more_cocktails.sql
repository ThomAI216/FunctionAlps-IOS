-- Six more cocktails and four cocktail shots, and an order of the alcohols in which neighbours belong together (owner, 2026-12-24).
-- Contract: docs/FOOD_LIFE.md, "Drinks".
--
-- ADDITIVE and IDEMPOTENT: rows of the reference table `drink_catalogue`, their other words and the order of the list. No table, function or right
-- changes. WRITTEN, NOT APPLIED. Run it in ONE transaction, after a dry run that ends in ROLLBACK, on the owner's go.
-- Needs 20261224190000_drinks_sours_shots_protein.sql. Older apps are safe: groups, icons and size names are ones they know.
--
-- HOW THE FIGURES ARE WORKED OUT, as in the two before: the recipe's parts added up over its ml, melted ice not counted. The recipe is the one
-- of the International Bartenders Association (IBA, iba-world.com, read 2026-12-24) where it has a page; hugo, b52 and baby_guinness follow
-- Difford's Guide, kamikaze the equal parts of its Wikipedia article: "our figures" stands in their source. Parts (vol% / sugar g / protein g per 100 ml):
--   whiskey, vodka, rum, cachaca 40 / 0 / 0: SFCDB, spirits 40 vol% (646)   triple sec 40 / 21.3: Systembolaget, Cointreau (60901)
--   Grand Marnier 40 / 20.2: Systembolaget (62402)                         Irish cream 17 / 18 / 2.8: baileys.com, per 100 ml
--   coffee liqueur 16 / 36.9: Systembolaget, Kahlua (71402)                elderflower liqueur 20 / 18: Difford's Guide, St-Germain, 180 g a litre
--   its caffeine 31 mg: USDA, coffee liqueur 53 proof (175097)             prosecco 11.5 / 1.5: SFCDB (551)
--   pineapple juice 0 / 12.1 / 0.4: SFCDB (13880)                          coconut cream taken as coconut milk 0 / 1.7 / 2.4: SFCDB (13458)
--   tomato juice 0 / 2.1 / 0.8: SFCDB (564)                                cranberry juice 0 / 12.1: CIQUAL (2381)
--   lemon juice 0 / 2.5 / 0.4: SFCDB (605)                                 lime juice 0 / 1.7   a teaspoon or cube of sugar 4 g
set local lock_timeout = '5s';

insert into public.drink_catalogue as c (key, grp, name_en, name_fr, icon, sizes, caffeine_mg_per_100ml, caffeine_mg_per_serving, sugar_g_per_100ml, alcohol_percent, protein_g_per_100ml, source, source_url, as_of)
select v.key, 'alcohol', v.name_en, v.name_fr, v.icon, v.sizes::jsonb, v.caffeine, null, v.sugar, v.alcohol, v.protein, v.source, v.url, date '2026-12-24'
from (values
  ('old_fashioned','Old fashioned','Old fashioned','glass','[{"key":"glass","ml":50},{"key":"large","ml":75}]',0,8.0,36.0,null::numeric,
   'IBA: 45 ml bourbon or rye (40 vol%), a sugar cube (4 g), a few dashes of bitters and of water taken as 5 ml. Melted ice not counted: served, it is weaker','https://iba-world.com/iba-cocktail/old-fashioned/'),
  ('pina_colada','Piña colada','Piña colada','glass','[{"key":"glass","ml":130},{"key":"large","ml":200}]',0,5.0,15.4,0.7,
   'IBA: 50 ml white rum (40 vol%), 30 ml coconut cream, 50 ml pineapple juice (SFCDB 13880). The coconut cream is taken as coconut milk without sugar (SFCDB 13458): a sweetened one brings much more sugar. Melted ice not counted','https://iba-world.com/iba-cocktail/pina-colada/'),
  ('cosmopolitan','Cosmopolitan','Cosmopolitan','glass','[{"key":"glass","ml":100},{"key":"large","ml":150}]',0,7.1,22.0,null,
   'IBA: 40 ml lemon vodka (40 vol%), 15 ml Cointreau (40 vol%, 21.3 g of sugar per 100 ml), 15 ml lime juice, 30 ml cranberry juice (CIQUAL 2381). Melted ice not counted','https://iba-world.com/iba-cocktail/cosmopolitan/'),
  ('caipirinha','Caipirinha','Caïpirinha','glass','[{"key":"glass","ml":100},{"key":"large","ml":150}]',0,16.5,24.0,null,
   'IBA: 60 ml cachaca (40 vol%), one lime (taken as 30 ml of juice), 4 teaspoons of sugar (16 g, 10 ml). Melted ice not counted: served on cracked ice, it is weaker','https://iba-world.com/iba-cocktail/caipirinha/'),
  ('hugo','Hugo spritz','Hugo spritz','wine','[{"key":"glass","ml":160},{"key":"large","ml":240}]',0,5.1,9.3,null,
   'No IBA page. Recipe of Difford''s Guide: 40 ml elderflower liqueur (20 vol%, 180 g of sugar a litre), 60 ml soda, 60 ml prosecco (SFCDB 551), mint; our figures. Melted ice not counted','https://www.diffordsguide.com/cocktails/recipe/5039/hugo-spritz'),
  ('bloody_mary','Bloody Mary','Bloody Mary','glass','[{"key":"glass","ml":150},{"key":"large","ml":250}]',0,1.5,12.0,0.5,
   'IBA: 45 ml vodka (40 vol%), 90 ml tomato juice (SFCDB 564), 15 ml lemon juice (SFCDB 605), sauces and spices not counted. Melted ice not counted','https://iba-world.com/iba-cocktail/bloody-mary/'),
  ('b52','B-52','B-52','shot','[{"key":"shot","ml":40},{"key":"small","ml":20},{"key":"large","ml":60}]',10,25.0,24.3,0.9,
   'No IBA page today. Recipe of Difford''s Guide: equal parts of coffee liqueur (Kahlua 16 vol%), Irish cream (17 vol%) and Grand Marnier (40 vol%); our figures. Caffeine: USDA, coffee liqueur (175097)','https://www.diffordsguide.com/cocktails/recipe/133/b-52-shot'),
  ('baby_guinness','Baby Guinness','Baby Guinness','shot','[{"key":"shot","ml":40},{"key":"small","ml":20},{"key":"large","ml":60}]',21,30.6,16.3,0.9,
   'No IBA page. Recipe of Difford''s Guide: two parts of coffee liqueur (Kahlua 16 vol%), one of Irish cream (17 vol%); our figures. Caffeine: USDA, coffee liqueur (175097)','https://www.diffordsguide.com/cocktails/recipe/141/baby-guinness'),
  ('kamikaze','Kamikaze','Kamikaze','shot','[{"key":"shot","ml":40},{"key":"small","ml":20},{"key":"glass","ml":90}]',0,7.7,26.7,null,
   'No IBA page today. Equal parts of vodka (40 vol%), triple sec (40 vol%, 21.3 g of sugar per 100 ml) and lime juice, as in its Wikipedia article; our figures. Melted ice not counted','https://en.wikipedia.org/wiki/Kamikaze_(cocktail)'),
  ('lemon_drop','Lemon drop','Lemon drop','shot','[{"key":"shot","ml":40},{"key":"small","ml":20},{"key":"glass","ml":65}]',0,7.1,30.8,null,
   'IBA, Lemon Drop Martini, also poured as a shot: 30 ml vodka (40 vol%), 20 ml triple sec (40 vol%, 21.3 g of sugar per 100 ml), 15 ml lemon juice. The sugared rim and melted ice not counted','https://iba-world.com/iba-cocktail/lemon-drop-martini/')
) v(key, name_en, name_fr, icon, sizes, caffeine, sugar, alcohol, protein, source, url)
on conflict (key) do update set grp = excluded.grp, name_en = excluded.name_en, name_fr = excluded.name_fr, icon = excluded.icon, sizes = excluded.sizes,
  caffeine_mg_per_100ml = excluded.caffeine_mg_per_100ml, caffeine_mg_per_serving = excluded.caffeine_mg_per_serving, sugar_g_per_100ml = excluded.sugar_g_per_100ml,
  alcohol_percent = excluded.alcohol_percent, protein_g_per_100ml = excluded.protein_g_per_100ml, source = excluded.source, source_url = excluded.source_url, as_of = excluded.as_of
where not c.checked;

-- Beers, wines, sparkling, long cocktails, short cocktails, spirits, shots: who slides meets what belongs together.
update public.drink_catalogue c set sort = x.place * 10
  from unnest(array['water','sparkling_water',
    'espresso','cafe_creme','americano','cappuccino','flat_white','latte','macchiato','cortado','latte_macchiato','mocha','filter_coffee','instant_coffee','decaf_coffee',
    'iced_latte','iced_americano','cold_brew','iced_coffee',
    'mate','black_tea','green_tea','matcha','matcha_latte','herbal_tea','iced_tea','energy_drink','energy_drink_zero','cola','cola_zero','soft_drink','orange_soda','syrup','tonic','virgin_mojito',
    'orange_juice','apple_juice','fruit_juice','juice_spritzer','vegetable_juice','smoothie','milk','oat_drink','soy_drink','almond_drink','hot_chocolate',
    'beer','beer_free','shandy','cider', 'red_wine','white_wine','rose_wine','aperitif_wine', 'sparkling_wine','wine_spritzer',
    'spritz','hugo','gin_tonic','moscow_mule','mojito','bloody_mary','pina_colada',
    'caipirinha','margarita','cosmopolitan','whisky_sour','pisco_sour','espresso_martini','negroni','old_fashioned','cocktail',
    'whisky','rum','gin','vodka','tequila','spirits', 'shot','lemon_drop','kamikaze','b52','baby_guinness',
    'sports_drink','coconut_water','kombucha']) with ordinality x(key, place)
 where c.key = x.key and c.sort is distinct from (x.place * 10)::int;
update public.drink_catalogue c set aliases = x.words
  from (values
    ('old_fashioned', array['old fashioned','old fashion','bourbon sucre','whisky old fashioned']),
    ('pina_colada', array['pina colada','piña colada','pinacolada','rhum coco ananas','rum kokos ananas']),
    ('cosmopolitan', array['cosmo','cosmopolitan','vodka cranberry','vodka canneberge']),
    ('caipirinha', array['caipi','caipirinha','caïpirinha','caipiroska','cachaça','cachaca']),
    ('hugo', array['hugo','hugo spritz','spritz sureau','saint germain spritz','st germain spritz','holunder spritz','spritz al sambuco','elderflower spritz']),
    ('bloody_mary', array['bloody mary','bloody','vodka tomate','wodka tomatensaft','vodka pomodoro']),
    ('b52', array['b52','b 52','b-52','bifi']),
    ('baby_guinness', array['baby guinness','bébé guinness','mini guinness']),
    ('kamikaze', array['kamikaze','kamikaze shot','kami']),
    ('lemon_drop', array['lemon drop','lemondrop','lemon drop martini','lemon shot','shot citron','zitronen shot','shot al limone'])
  ) x(key, words)
 where c.key = x.key and c.aliases is distinct from x.words;

-- The whole transaction fails if one of these does not hold.
do $$
begin
  assert (select count(*) from public.drink_catalogue where active and key = any (array['old_fashioned','pina_colada','cosmopolitan','caipirinha','hugo','bloody_mary','b52','baby_guinness','kamikaze','lemon_drop'])) = 10, 'a drink is missing';
  assert not exists (select 1 from public.drink_catalogue c, jsonb_array_elements(c.sizes) s(v) where coalesce((s.v ->> 'ml')::int, 0) not between 5 and 3000 or s.v ->> 'key' is null), 'a drink has a size without ml or name';
  assert not exists (select 1 from public.drink_catalogue c where c.sort % 10 <> 0), 'a drink has no place in the order of the list';
  assert (select count(*) from public.drink_catalogue) = (select count(distinct sort) from public.drink_catalogue), 'two drinks have the same place';
end $$;
