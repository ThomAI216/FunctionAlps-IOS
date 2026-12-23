# Estimated digestion profile of a meal

`member_meal_digestion(p_meal_id uuid) returns jsonb` (migration `20261223130000_meal_digestion.sql`, test `supabase/tests/meal_digestion_local.sql`).
Read only, no AI call, the caller's own meals only. An estimate for an ordinary healthy adult from the meal's stored totals. It is wellness, not a
measurement: no glucose or insulin value, no advice, and never "this meal will tire you".

## What it returns

| Field | Meaning |
|---|---|
| `estimated`, `basis` | always `true`; `meal_totals`, or `meal_totals_partial` when part of the plate was not read |
| `hours.from`, `hours.to` | the range to show, in half hours |
| `drawn_minutes` | one length for drawings only (the middle, in quarter hours). Never show it as a number |
| `step_minutes` | 15: every list below starts at 0 min (the logged time of the meal) and has the same length |
| `digestion[]` | the bars: share of the meal still in the stomach, 1 to 0 |
| `curves.protein[]`, `.carbs[]`, `.fat[]` | relative arrival, 0 to 1. Areas are in proportion to grams; the highest point of the three is 1 |
| `grams` | protein, carbs, fat |
| `reasons[]` | at most three `{key, value, unit}` |
| `possible_dip` | `{from_minutes, to_minutes}` after a large meal that is not a drink, otherwise null |
| `own` | the member's own answers after similar meals, or null |

The whole result is null when macros are missing or zero, or under 20 kcal. No member session: error 42501. Unknown meal or somebody else's: P0002,
the same words for both.

"Digestion" here means the time until about a tenth of the meal is left in the stomach. The gut goes on working for much longer.

## The model

1. Half time, solid food: `52 + 0.10 × kcal` minutes (kcal counted up to 1300). Drink only: `15.75 + 0.1075 × kcal`.
2. Fat: up to +15 %, rising from 35 % to 71 % of energy. Fibre: +1 % per gram above 2 g, at most +14 %.
3. Share left after `t`: `2 ^ -((t / half time) ^ 1.8)`. The end is where 10 % is left, about 1.95 half times.
4. Range: 24.5 % either side (one standard deviation between people, so roughly one person in three falls outside), rounded to half hours.
5. Curves: one hump each, highest at 70 min (carbs), 150 (protein), 180 (fat) after a meal of about 600 kcal, moved by the square root of the half time.

## Constants and sources

According to PubMed. **Abstracts only**, except Marciani 2013, Farivar 2026 and Camilleri 2012, read in full. All values live in
`_meal_digestion_constants()`, each marked `measured`, `fitted` (calculated by us from published means) or `assumption`.

| Constant | Source | How sure |
|---|---|---|
| Solid half time, 52 + 0.10/kcal | Line through 7 means: Velchik 1989, 150/300/600 kcal: 57/70/95 min ([PMID 2738691](https://pubmed.ncbi.nlm.nih.gov/2738691/), no DOI); Marciani 2013, rice meal 104 min ([DOI](https://doi.org/10.1038/ejcn.2013.78)); Farivar 2026, 441/726/1278 kcal: 132/158/188 min ([DOI](https://doi.org/10.1007/s00414-026-03836-8)) | Medium. Different methods (isotope, MRI) and small groups. The line misses single studies by up to 36 min |
| Drink half time | Camps 2016, thin shakes: 100 kcal 26.5 min, 500 kcal 69.5 min ([DOI](https://doi.org/10.3945/ajcn.115.129064)) | Medium. Two points. At equal energy solid and liquid can be alike ([Sachdeva 2013](https://doi.org/10.1007/s10620-013-2665-2)). Soup counts as food ([Marciani 2012](https://doi.org/10.3945/jn.112.159830)) |
| Fat, +15 % at 71 % of energy | Slower than carbs at equal energy: [Sidery 1994](https://doi.org/10.1136/gut.35.2.186), [Cecil 1999](https://doi.org/10.1016/s0031-9384(99)00069-4) | Direction good, **size is an assumption** |
| Fibre, +1 % per g, max +14 % | Marciani 2013: +27 % for 14 g more ([DOI](https://doi.org/10.1038/ejcn.2013.78)); we take half, because other fibres did not slow the stomach ([Wanders 2013](https://doi.org/10.1017/S0007114512003145)) | Low to medium, **halving is an assumption**. Totals do not tell viscous fibre from other fibre |
| Shape 1.8, end at 10 % left | Tougas 2000, 123 people: 69/24/1.2 % left at 1/2/4 h ([DOI](https://doi.org/10.1111/j.1572-0241.2000.02076.x)) | Good for the shape; the end point is our choice |
| Range 24.5 % | Camilleri 2012, 319 people ([DOI](https://doi.org/10.1111/j.1365-2982.2012.01972.x)). The same person varies as much from day to day (23.8 %) | Good |
| Carbs highest at 70 min | Between [Freckmann 2007](https://doi.org/10.1177/193229680700100513) (46 to 50) and [DuBose 2021](https://doi.org/10.1177/1932296820905904), free living (97) | Medium |
| Protein highest at 150 min | [Pennings 2011](https://doi.org/10.3168/jds.2011-4451), [Bos 2003](https://doi.org/10.1093/jn/133.5.1308) (soy 2.5 h, milk 3.9 h) | Low to medium, depends on the protein |
| Fat highest at 180 min; "rich in fat" from 15 g | [Dubois 1998](https://doi.org/10.1093/ajcn/67.1.31): 2 to 3 h, no visible rise up to 15 g | Medium |
| Peaks move with the meal, hump shape, end of the drawing | none for the size ([Cunningham 1989](https://doi.org/10.1079/bjn19890116) for the direction) | **Assumption** |
| Small up to 300, large from 800 kcal | near the 305 and 922 kcal lunches of [Reyner 2012](https://doi.org/10.1016/j.physbeh.2011.11.025) | **Assumption** |
| Fibre 8 g, protein 25 g and 20 % of energy, carbs 30 g and 65 % | 65 % is Farivar's line for a high-carb meal; 20 % is the EU label rule for "high protein", from memory, not looked up | **Assumption** |
| Drink words (en, fr) | our list, in `_meal_is_drink`; unknown means food | **Assumption** |

## Tiredness

The studies disagree. More sleepiness after a 922 kcal lunch than after 305, from 30 min on, in drivers short of sleep
([Reyner 2012](https://doi.org/10.1016/j.physbeh.2011.11.025)); sleepier 2 to 3 h after a high-fat meal
([Wells 1997](https://doi.org/10.1016/s0031-9384(96)00519-7)); no effect of the meal's make-up ([Orr 1997](https://doi.org/10.1016/s0031-9384(97)00012-7));
an afternoon dip without any lunch ([Monk 2005](https://doi.org/10.1016/j.csm.2004.12.002)); large differences between people
([Stahl 1983](https://doi.org/10.1093/sleep/6.1.29)). So the function gives a window in which **some** people feel slower (30 to 180 min), only after
a large meal, and leaves the rest to the member's own answers. The app should ask, not tell.

## The member's own answers

Similar means: same size band (small, medium, large), same make-up (`fat_rich`, `carbs_rich`, `mixed`), both food or both drink, in the last 365 days,
this meal left out. The last answer of each meal counts. Each block needs at least 4 answers of its own, otherwise it is null; `own` is null when both are.

- `energy`: `steady` is 5 or more (Steady, Good, Buzzing), `low` is under 5; `sleepy` counts the ticks sleepy, energy crash or fatigue.
- `digestion`: `well` is 7 or more, `rough` is under 4, the rest is in between; `heavy` counts the tick for overfull.

Counts, never a cause: "steady energy after 5 of 6 similar meals".

## Agreement with the day's circle

`DayDialMath` draws 180 min after a main meal and 90 after a snack. Here an ordinary 512 kcal plate gives 210 min and a 100 kcal snack 120. Use
`drawn_minutes` on the circle when the meal is logged and has a profile; keep 180 for planned meals; the snack constant could move from 90 to 120.

## For a clinician to check

1. The lengths and the range for a small, ordinary and large meal.
2. Whether `possible_dip` should be shown at all, and its words.
3. The fat and fibre additions, and the bands.
4. Who should not see this: diabetes, gastroparesis, stomach surgery, pregnancy and medicines that slow the stomach (GLP-1) make it wrong. The function does not look at any of this.

## Words (proposals, the app holds them)

| Key | English | French |
|---|---|---|
| title | Estimated digestion profile for this meal | Profil de digestion estimé de ce repas |
| hours | About {from} to {to} hours | Environ {from} à {to} heures |
| basis | An estimate from what is on your plate. Every body has its own pace. | Une estimation d'après votre assiette. Chaque corps a son rythme. |
| basis partial | Part of this meal could not be read, so this is a rougher estimate. | Une partie du repas n'a pas pu être lue, l'estimation est donc plus approximative. |
| `liquid_light` | A drink usually leaves the stomach sooner than a meal. | Une boisson quitte en général l'estomac plus vite qu'un repas. |
| `large_meal` | A large meal ({value} kcal) usually takes longer. | Un repas copieux ({value} kcal) prend en général plus de temps. |
| `small_meal` | A small portion ({value} kcal) is usually done sooner. | Une petite portion ({value} kcal) se digère en général plus vite. |
| `fat_slows` | {value} g of fat tends to slow things down. | {value} g de lipides ont tendance à ralentir la digestion. |
| `fibre_high` | {value} g of fibre can make it last longer. | {value} g de fibres peuvent la faire durer plus longtemps. |
| `protein_rich` | {value} g of protein arrives slowly, over several hours. | {value} g de protéines arrivent lentement, sur plusieurs heures. |
| `carbs_early` | Mostly carbs ({value} g), which arrive first. | Surtout des glucides ({value} g), qui arrivent en premier. |
| `possible_dip` | Some people feel slower in the hours after a large meal. How about you? | Certaines personnes se sentent plus lentes dans les heures qui suivent un repas copieux. Et vous ? |
| own energy | Steady energy after {steady} of {answered} similar meals | Énergie stable après {steady} repas similaires sur {answered} |
| own digestion | Digested well after {well} of {answered} similar meals | Bonne digestion après {well} repas similaires sur {answered} |
| ask | How did this meal feel? | Comment avez-vous vécu ce repas ? |
