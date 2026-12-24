-- Ten more drinks: cocktails, whisky and vodka by name, and one cocktail without alcohol (owner, 2026-12-24).
-- Contract: docs/FOOD_LIFE.md, "Drinks".
--
-- ADDITIVE and IDEMPOTENT: rows of the reference table `drink_catalogue`, their other words and the order of the list. No table, function or
-- right changes. WRITTEN, NOT APPLIED. Run it in ONE transaction, after a dry run that ends in ROLLBACK, on the owner's go.
-- Needs 20261223160000_drinks_amounts.sql. An app that is older reads the list as it always did: keys are free text to it, the groups, icons
-- and size names are ones it already knows.
--
-- HOW THE FIGURES ARE WORKED OUT. Each cocktail is the recipe of the International Bartenders Association (IBA, iba-world.com, read
-- 2026-12-24), its parts added up over its ml. The water of the ice that melts is NOT counted: a served glass holds a little more and is a little
-- weaker. What the parts bring (vol% / g of sugar per 100 ml):
--   gin, vodka, rum, tequila 40 / 0: SFCDB, spirits 40 vol% (646)      prosecco 11.5 / 1.5: SFCDB, sparkling wine (551)
--   vermouth 15 / 12.9: SFCDB (514)                                    Aperol 11 / 23.4: Difford's Guide, 234 g a litre
--   Campari 25 / 24.0: Systembolaget (70104)                           Cointreau 40 / 21.3: Systembolaget (60901)
--   Kahlua 16 / 36.9: Systembolaget (71402)                            tonic 0 / 7.4: CIQUAL (18344)
--   ginger beer 0 / 9.1: taken as a sweetened soft drink, SFCDB (595)  lime juice 0 / 1.7   2 teaspoons of sugar 8 g   10 ml of syrup 6 g
-- `checked` stays false: the practice has not looked at them.
set local lock_timeout = '5s';

insert into public.drink_catalogue as c (key, grp, name_en, name_fr, icon, sizes, caffeine_mg_per_100ml, caffeine_mg_per_serving, sugar_g_per_100ml, alcohol_percent, source, source_url, as_of)
select v.key, v.grp, v.name_en, v.name_fr, v.icon, v.sizes::jsonb, v.per_100, v.per_serving, v.sugar, v.alcohol, v.source, v.url, date '2026-12-24'
from (values
  ('spritz','alcohol','Spritz','Spritz','wine','[{"key":"glass","ml":180},{"key":"large","ml":250}]',0::numeric,null::numeric,8.6,9.4,
   'IBA: 90 ml prosecco (11.5 vol%), 60 ml Aperol (11 vol%, 234 g of sugar a litre), a splash of soda taken as 30 ml. Melted ice not counted','https://iba-world.com/iba-cocktail/spritz/'),
  ('gin_tonic','alcohol','Gin and tonic','Gin tonic','glass','[{"key":"glass","ml":200},{"key":"large","ml":300}]',0,null,5.6,10,
   'No IBA recipe: ours, 50 ml gin (40 vol%) and 150 ml tonic, 7.4 g of sugar per 100 ml (CIQUAL 18344). Melted ice not counted','https://ciqual.anses.fr/'),
  ('mojito','alcohol','Mojito','Mojito','glass','[{"key":"glass","ml":200},{"key":"large","ml":300}]',0,null,4.2,9,
   'IBA: 45 ml white rum (40 vol%), 20 ml lime juice, 2 teaspoons of sugar (8 g), soda up to 200 ml. Melted ice not counted','https://iba-world.com/iba-cocktail/mojito/'),
  ('margarita','alcohol','Margarita','Margarita','glass','[{"key":"glass","ml":85},{"key":"large","ml":130}]',0,null,5.3,32.9,
   'IBA: 50 ml tequila (40 vol%), 20 ml triple sec (40 vol%, 21.3 g of sugar per 100 ml), 15 ml lime juice. Melted ice not counted: served, it is weaker','https://iba-world.com/iba-cocktail/margarita/'),
  ('negroni','alcohol','Negroni','Negroni','glass','[{"key":"glass","ml":90},{"key":"large","ml":120}]',0,null,12.3,26.7,
   'IBA: 30 ml gin (40 vol%), 30 ml Campari (25 vol%, 24 g of sugar per 100 ml), 30 ml vermouth (15 vol%, 12.9 g). Melted ice not counted','https://iba-world.com/iba-cocktail/negroni/'),
  ('moscow_mule','alcohol','Moscow mule','Moscow mule','mug','[{"key":"glass","ml":175},{"key":"large","ml":250}]',0,null,6.3,10.3,
   'IBA: 45 ml vodka (40 vol%), 120 ml ginger beer (sugar as a soft drink, SFCDB 595), 10 ml lime juice. Melted ice not counted','https://iba-world.com/iba-cocktail/moscow-mule/'),
  ('espresso_martini','alcohol','Espresso martini','Espresso martini','glass','[{"key":"glass","ml":130},{"key":"small","ml":90}]',null,80,13.1,19.1,
   'IBA: 50 ml vodka (40 vol%), 30 ml Kahlua (16 vol%, 36.9 g of sugar per 100 ml), 10 ml syrup, an espresso (40 ml). Caffeine: EFSA, an espresso 80 mg; the little the liqueur brings is not counted. Melted ice not counted','https://iba-world.com/iba-cocktail/espresso-martini/'),
  ('whisky','alcohol','Whisky','Whisky','shot','[{"key":"double","ml":40},{"key":"shot","ml":20}]',0,null,0,40,
   'SFCDB: spirits, 40 vol% (646)','https://naehrwertdaten.ch/en/search/'),
  ('vodka','alcohol','Vodka','Vodka','shot','[{"key":"double","ml":40},{"key":"shot","ml":20}]',0,null,0,40,
   'SFCDB: spirits, 40 vol%, e.g. vodka, gin (646)','https://naehrwertdaten.ch/en/search/'),
  ('virgin_mojito','soft','Virgin mojito','Mojito sans alcool','glass','[{"key":"glass","ml":200},{"key":"large","ml":300}]',0,null,4.2,0,
   'The IBA mojito without its rum: 20 ml lime juice, 2 teaspoons of sugar (8 g), soda up to 200 ml. Melted ice not counted','https://iba-world.com/iba-cocktail/mojito/')
) v(key, grp, name_en, name_fr, icon, sizes, per_100, per_serving, sugar, alcohol, source, url)
on conflict (key) do update set grp = excluded.grp, name_en = excluded.name_en, name_fr = excluded.name_fr, icon = excluded.icon, sizes = excluded.sizes,
  caffeine_mg_per_100ml = excluded.caffeine_mg_per_100ml, caffeine_mg_per_serving = excluded.caffeine_mg_per_serving, sugar_g_per_100ml = excluded.sugar_g_per_100ml,
  alcohol_percent = excluded.alcohol_percent, source = excluded.source, source_url = excluded.source_url, as_of = excluded.as_of
where not c.checked;

-- The order of the list (the whole of it, as in 20261223160000), then the other words people say, in French, English, German and Italian.
-- Neither is a figure, so a checked row takes them too.
update public.drink_catalogue c set sort = x.place * 10
  from unnest(array['water','sparkling_water',
    'espresso','cafe_creme','americano','cappuccino','flat_white','latte','macchiato','cortado','latte_macchiato','mocha','filter_coffee','instant_coffee','decaf_coffee',
    'iced_latte','iced_americano','cold_brew','iced_coffee',
    'mate','black_tea','green_tea','matcha','matcha_latte','herbal_tea','iced_tea','energy_drink','energy_drink_zero','cola','cola_zero','soft_drink','syrup','tonic','virgin_mojito',
    'orange_juice','apple_juice','fruit_juice','juice_spritzer','vegetable_juice','smoothie','milk','oat_drink','soy_drink','almond_drink','hot_chocolate',
    'beer','beer_free','shandy','red_wine','white_wine','rose_wine','sparkling_wine','wine_spritzer','cider','spritz','gin_tonic','mojito','moscow_mule','margarita','negroni',
    'espresso_martini','cocktail','aperitif_wine','whisky','vodka','spirits',
    'sports_drink','coconut_water','kombucha']) with ordinality x(key, place)
 where c.key = x.key and c.sort is distinct from (x.place * 10)::int;
update public.drink_catalogue c set aliases = x.words
  from (values
    ('spritz', array['aperol spritz','aperol','spritz aperol','veneziano','campari spritz','apérol']),
    ('gin_tonic', array['gin tonic','gin & tonic','gin and tonic','gin to','g&t','gintonic','gin tonico']),
    ('mojito', array['mojito','rhum menthe','rum minze','mojito cubano']),
    ('margarita', array['margarita','marguerita','frozen margarita','tequila citron vert']),
    ('negroni', array['negroni','campari gin','negroni sbagliato']),
    ('moscow_mule', array['moscow mule','mule','vodka gingembre','vodka ginger beer','wodka ingwerbier','vodka zenzero']),
    ('espresso_martini', array['espresso martini','expresso martini','martini café','martini al caffè','kaffee martini']),
    ('whisky', array['whiskey','scotch','bourbon','whisky','single malt','whisky sec']),
    ('vodka', array['vodka','wodka','shot de vodka','vodka shot']),
    ('virgin_mojito', array['mojito sans alcool','virgin mojito','mocktail','nojito','mojito alkoholfrei','alkoholfreier mojito','mojito analcolico','cocktail sans alcool'])
  ) x(key, words)
 where c.key = x.key and c.aliases is distinct from x.words;

-- The whole transaction fails if one of these does not hold.
do $$
begin
  assert (select count(*) from public.drink_catalogue where active and key = any (array['spritz','gin_tonic','mojito','margarita','negroni','moscow_mule','espresso_martini','whisky','vodka','virgin_mojito'])) = 10, 'a drink is missing';
  assert not exists (select 1 from public.drink_catalogue c, jsonb_array_elements(c.sizes) s(v) where coalesce((s.v ->> 'ml')::int, 0) not between 5 and 3000 or s.v ->> 'key' is null), 'a drink has a size without ml or name';
  assert not exists (select 1 from public.drink_catalogue c where c.sort % 10 <> 0), 'a drink has no place in the order of the list';
  assert (select count(*) from public.drink_catalogue) = (select count(distinct sort) from public.drink_catalogue), 'two drinks have the same place';
end $$;
