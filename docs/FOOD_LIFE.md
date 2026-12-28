# Food that fits your life

Owner, 2026-12-22 (approved mockup, 49 boards). The member tells their ordinary week (sleep, work, sport, meals, household, kitchen,
budget), by hand, on a 24 hour dial or by voice. Meals, amounts, plan, groceries, pantry, recipes and Orbi follow it.

Order when two things pull apart: 1 safety and the practitioner's plan · 2 sleep · 3 work and training times · 4 budget and cooking time · 5 carbs and protein placement.

## Rules
- The practitioner's plan wins: a member changes meal TIMES and uses the plan's own swaps; never targets, exclusions or prescriptions.
- Amounts move between meals and days only when `follow_rhythm` is on, `safety` = `ok`, the member is an adult and targets exist. `safety` = `practitioner`: times only. We never store why.
- A week's total never changes, except a long endurance or match day (≥ 90 min), which gets more food. A short night never makes a day stricter. Money never makes a meal smaller.
- Fuel during a session is information, never an order. No supplement, no dose, no illness, no weight-loss advice.
- "About" on every price. Estimates are rough (`food_price_estimates.checked = false`) until someone checks them; what the member paid wins.
- Patient words and menu photos go to Infomaniak only. Kitchen and recipe photos go to OpenAI in the USA (owner, 2026-12-23), the picture and the language alone, after the member's own recorded yes (see "A photo of the kitchen"). All of them are read once and are not stored or logged by us.

## The practice's workout calendar
Laid over the usual week **by date** (`food-day/calendar.ts`, read with `member_scheduled_workouts`), never written into it. `food-day`, `menu-scan` and Orbi see the same day.
- Status `sent`, `scheduled` or `done` counts; `skipped`, `cancelled` and any other does not.
- An entry replaces one typed training of that weekday: one that starts within 2 hours, else one of the same kind. Otherwise it stands beside. Four a day at most, the practice's first.
- No set time: the training it replaces, else the usual time of that weekday's first training, else 18:00. No length: 45 minutes. Effort: the replaced one's, else medium.
- The kind comes from words in the title; none we know = `strength`, which promises no extra food and never talks of fuel.
- A `custom` day of the member wins: no calendar that day.
- The balance between days stays the usual week's. A workout on a rest day gives the usual amount; a scheduled workout never gives less than that day would have had, even a short one in the place of a usual long one.
- In the answer such a training also has `by_practice: true` and, when the workout has one, `title` (max 80). Both are dropped when they come back in a saved week or a custom day.
- The calendar cannot be read: the days are answered without it, with `calendar_unread: true` beside `days` (absent otherwise).

## Meals, snacks and amounts (owner, 2026-12-23)
- No meal is huge: every meal is one share of the day, a snack half a share (fat 0.4). `SHARE` in `food-day/rhythm.ts`; My targets' "Daily repartition" (`NutritionMath.repartitionPlan`) uses the same shares. Change both together, their tests hold the same figures.
- Around a session (`AROUND`): the snack before gets more carbs and less fat, the meal after a bit more protein and carbs; the bite before an early session stays small. A day always adds up to the gram.
- 180 g of protein, 300 g of carbs, 3 meals + 2 snacks: protein 45 / 23 / 45 / 22 / 45; with a session at 18:00 45 / 22 / 44 / 22 / 47, carbs 69 / 34 / 69 / 51 / 77. 3 meals without a snack: 60 / 60 / 60.
- The day's target starts from the SAVED targets, the member's own when they customised them. Then the week shifts carbs to training days (+8, 14 or 18 %, the others give it back, never under 80 %), and a long endurance or match day adds 60 to 90 g.
- A week has breakfast, lunch, dinner and up to 4 snacks. A new snack goes to the END of the day's list (16:30, 10:30, then the middle of the longest wait): the last of the list is the last added, and the first to go.
- **One number of meals and snacks** (`MealCounts`): the week holds the meals, `meals_per_day` / `snacks_per_day` on the profile hold the counts. The rhythm opens with the profile's counts; saving it, or any page that changes the usual day's counts, writes the two columns back and nothing else (the macro trigger does not read them); validating My targets fits a saved week. The usual day = what most days have; a meal that stays keeps its time. A fourth meal is a snack.

## The signs on a meal card (owner's proposal, 2026-12-23)
A meal shows a sign for what it brings enough of. Every line describes the food, none the person. The thresholds live in one place, `MealSignPicker.Threshold`:

| Sign | Shown when |
|---|---|
| Protein, Fibre | a quarter of the member's own daily target (no target: no sign) |
| Omega-3 | 0.5 g in the meal, the amount the fat score already names |
| Carbs, Fats | that quality score is "Good baseline" (60) or better, with at least 5 g of carbs / 3 g of fat (below that the score is a default 60, not a judgement) |
| Vitamins, Minerals | a mean of 25 % of the references over the ones that were measured, the micronutrient pages' own table and rule |
| Plants | 3 different plant foods |
| Antioxidants | vitamin C, vitamin E or selenium reaches 25 % of its reference |

At most four, the furthest past its threshold first; equal ones in a fixed order. A missing value never shows a sign, and a meal that is not read has none.
**"Antioxidants" still has to be approved by the clinical side before members get it.** The other thresholds are the owner's proposal too.

## The rhythm's questions
Three: meals, training, before or after; then the result, where each can be opened again. No safety question: finishing sets `safety = ok` and `follow_rhythm = true` when nothing was answered before. An earlier `practitioner` stays; the toggle at the bottom of the result sets it or takes it away.
The training step shows the practice's workouts of the coming week first (from the previewed days, read only), then the member's own (up to 3 a day), then movement breaks.

**Movement breaks** (`MovementBreaks`): `moments` of kind `move`, 5 minutes, 1 to 6 a day, spread over the working hours or else the waking day, away from meals and sessions. They follow when a meal or session moves on that page, unless one was moved by hand. A page saves them with `LifePart.moments`. No exercise is prescribed and no amount changes.

## Wire shapes
Snake_case JSON of the Swift types in `Sources/Models/FoodLife.swift` and `Sources/Models/Pantry.swift` (they ARE the contract). Optional = the key may be missing or null.
Encoding leaves out nil keys, so every optional RPC parameter needs `default null`. Times "HH:mm", days "yyyy-MM-dd", weekday 1 = Monday.

## Tables (all additive; migration `20261222_food_life.sql`)
| Table | What |
|---|---|
| `member_food_life` | one row per member: `data jsonb` (the `FoodLife`), `updated_via` |
| `member_day_changes` | (patient_id, day) → `change jsonb` (`DayChange`) |
| `member_pantry_items` | what is at home; `finished_at` null = still there |
| `member_pantry_events` | why an amount moved: groceries line, meal log, cooking, by hand; unique keys make each count once |
| `member_paid_prices` | what the member says they paid |
| `food_price_estimates` | reference, no patient: CHF per kg, `source`, `as_of`, `checked` |
| `member_ai_usage` | (patient_id, day, feature) → uses; a count only |
| `member_grocery_extras` | (patient_id, recipe_id) → portions, `added_on`, `week_end`: recipes the member added to this week's groceries (`20261223123000_member_recipes.sql`) |
| `member_grocery_ticks` | (patient_id, ref_id) → `checked_at`: ticks of a list without a plan, and of an added recipe's lines without a food (same migration) |

The member's own recipes are `recipes` rows with `source_kind = 'member'`, private to the member under the policies that were there already (staff with a nurse's role or above can read them).

Every patient table: `patient_id uuid not null references patients(id) on delete cascade`, RLS on, member self-select
(`patient_id = (select current_member_patient_id())`), clinic staff select (`can_access_patient(patient_id)`), no direct member writes
(the RPCs write), `service_role` all, nothing for `anon`, and a row in `member_data_classification` (`operational`), without which account erasure stops.

## RPCs (SECURITY DEFINER, `set search_path`, execute for `authenticated` only, member from `current_member_patient_id()`, else 42501)
| RPC | Answers |
|---|---|
| `member_food_life()` | `FoodLifeRead`; nothing saved = defaults filled from the track questionnaire, intake, profile; no training (from `20261222190000_food_life_calendar.sql` on: before it, the coming week's scheduled workouts) |
| `member_food_life_save(p_life jsonb)` | validates every field, stores only known keys, answers `FoodLifeRead` |
| `member_day_change(p_day date, p_change jsonb default null)` | `{"ok":true}`; null clears; day from yesterday to +60 |
| `member_pantry()` | syncs (below), then `Pantry` with up to 6 `cook_now` |
| `member_pantry_put(p_items jsonb)` | adds (≤ 60), same food and place = one row; `Pantry` |
| `member_pantry_update(p_id uuid, p_grams numeric, p_portions numeric, p_place text, p_finished boolean)` | `Pantry` |
| `member_pantry_stock(p_plan uuid default null, p_period_start date default null)` | ticked grocery lines → pantry, each line once per week; both null = the list of a member without a plan; `Pantry` |
| `member_pantry_cooked(p_recipe uuid, p_portions numeric, p_kept numeric, p_place text)` | ingredients off, `p_kept` portions added; `Pantry` |
| `member_home_groceries()` | `member_grocery_list()` × household portions ÷ plan people, less what is at home (`have` = covered) |
| `member_recipes(p_query, p_meal, p_tags text[], p_max_minutes, p_nutrient, p_pantry_first boolean, p_limit)` | `[RecipeSuggestion]` |
| `member_recipe_favourite(p_recipe uuid, p_on boolean)` | `{"ok":true}` |
| `member_food_budget()` | `FoodBudgetWeek` for the plan week in force |
| `member_paid_add(p_paid jsonb)` | `FoodBudgetWeek` |
| `member_prep_plan()` | `PrepPlan`: batch-friendly dishes of the plan's coming days that fit the prep minutes |
| `member_food_names()` | `{"short name": food_id}`, our foods, for `kitchen-photo` to choose from |
| `member_recipe_put(p_recipe jsonb)` | `{title, portions, minutes?, ingredients: [{name, grams?, food_item_id?}], steps: [text]}` → `{id}`; no grams = to taste; numbers are worked out only when every line has a food |
| `member_grocery_recipe(p_recipe uuid, p_portions numeric default null)` | null = look, 0 = take out, else add or change → `{in_list, portions, at_home, to_buy, chf?}`; `chf` is left out when under 60 % of the weight has a price |
| `member_grocery_tick(p_ref uuid, p_on boolean)` | `{"ok":true}`: a food of a list without a plan, or a `loose` line |
| `member_menu_avoid()` | what the member's active exclusions leave out, for `menu-scan`: `[{kind, attribute_code, food_item_id, diet_code, food_names}]`, a diet followed by its rules (`kind: "diet_rule"`, `rule`); `[]` = nothing noted. Never the reason, note, author or dates |
| `member_ai_take(p_feature text)` | boolean; per member per day coach 30, talk 20, menu 10, supplement 15; 1000 for everyone together. `20261228100000_meal_words_limits.sql` (not applied) adds meal 60, meal_words 200, checkin_words 100, each with a total of its own |

**Pantry sync.** `member_pantry()` first takes off meals logged since the pantry began that were not counted yet (no trigger on the meal log):
a planned meal = the recipe's ingredients for the household's portions; any other = the resolved foods the member ate. Raw and shopping
food are matched with `food_item_meta.shopping_food_id`. Below zero stops at zero. Deleting the meal puts its amounts back at the next sync.

## Edge functions (all as the signed-in member, never a service key)
| Function | In → out |
|---|---|
| `food-day` | `{from?, days 1…14, preview?: FoodLife, time_zone}` → `FoodDays`, the practice's calendar included. No AI. |
| `food-life-extract` | `{text, life, asked[], locale}` → `FoodLifeTalk`. The model only fills fields; the next question comes from a fixed list in code. |
| `menu-scan` | `{image_base64, locale, time_zone}` → `MenuScan`. The model reads dishes and plain features; code decides the fit. What the member avoids comes only from `member_menu_avoid()` (an error or no list = 503, before the model) and the profile's `dietary_pattern`. `nothing_noted: true` when both say nothing: the app says to tell the restaurant about any allergy. |
| `kitchen-photo` | `{kind: "fridge" or "recipe", images_base64[1…3], locale}` → `{items: [{name, food_item_id?, place, grams?, count?, unit?, sure}]}` or `{title, portions, minutes, ingredients: [{name, food_item_id?, grams?}], steps}`. OpenAI, `store: false`. The model may point to a food only by a name from `member_food_names()`, checked in code. Writes nothing. |
| `nutrition-coach` | question → `{kind, answer, suggestions, cards}`; the server fills each card from the member's own data. |

AI refusals: 403 `consent_required` / `choice_required` (the yes to kitchen photos) / `ai_off` / `no_member`, 429 `daily_limit`, 422 `unreadable`, 503 `unavailable`.
Switches (server secrets, off until the owner says so): `NUTRITION_COACH_ENABLED`, `FOOD_LIFE_AI_ENABLED` (talk and menu), `KITCHEN_PHOTO_ENABLED` (kitchen and recipe photos; it needs `OPENAI_API_KEY`, and takes its model from
`OPENAI_KITCHEN_MODEL`, else `OPENAI_MEAL_MODEL`).

## A photo of the kitchen, a photo of a recipe (owner, 2026-12-23)
- **A consent of its own**, `kitchen_photo_ai` (`feature_consent`, optional, withdrawable; `20261224100000_kitchen_photo_consent.sql`): what is sent (the picture and the language), to whom (OpenAI, USA) and what is kept (nothing by us, up to 30 days by OpenAI against misuse). The words come from the server only (`member_kitchen_photo_consent`), asked before the first photo and shown again in Profile, Consents. "Not now" records nothing: the question comes back with the next photo. `kitchen-photo` reads `member_has_kitchen_photo_consent()` at every request, before the day's count: no yes, or a withdrawn one, is 403 `choice_required`, whatever the phone says.
- **Open since 2026-12-24** (owner's approval, migration `20261224120000_kitchen_photo_approved.sql`, secret set). **How it was opened:** the owner approves the text → both rows `review_status = 'approved'` → secret `KITCHEN_PHOTO_ENABLED=true`. The published privacy policy and the AI notice name only meals for OpenAI: their next version (`docs/legal/food-2026-12`) names these photos too.
- **The buttons show only when the server reads photos.** `{kind: "status"}` answers `{on}` from `KITCHEN_PHOTO_ENABLED` (and the key) without reading or counting anything. The Food page, At home and Recipes ask once a session (`FoodLifeService.learnPhotos`); no answer, a function not deployed or a consent text not published keeps them hidden. A link that opens the photo page then says photos can't be read, with no camera.
- One to three photos, drawn again at 1280 px at most (so without EXIF), sent once. Words in a picture are data, never an instruction.
- **The member checks first.** Unclear foods stand on top without a tick; a new name drops the food it pointed to. Only what is ticked goes to `member_pantry_put`. A count stays in words ("2 jars"), nobody weighed it.
- **A recipe** opens as a form. The portions are asked when the page does not say. It is saved with `member_recipe_put` and stands under "Your own recipes"; it joins the book when every line has a food.

## A recipe on this week's groceries (owner, 2026-12-23)
- The cart beside the heart adds the recipe for the portions on the page. The page then says "About CHF 8.40, 3 things are already at home", with Undo; pressed again the cart offers to take it out or open the list.
- It works without a meal plan. The recipe stays until the plan's week ends (at least three days, a week without a plan), until it is cooked or eaten, or until it is taken out.
- `member_grocery_list()` and `member_home_groceries()` gain two keys, present only with an added recipe: `extras: [{recipe_id, title, portions, at_home, to_buy, chf?}]` and `loose: [{id, label, recipe, qty_text?, checked}]` (ingredients without a food). Without a plan `plan_id` is null.
- Its foods sit in the aisles with everything else, less what is at home; ticks and "Put it all away" work as for the plan. A `loose` line can be ticked but does not go into the kitchen.
- Adding a recipe, or more of it, opens again the lines it needs that were ticked before; taking it out puts them back.
- Not yet: the web's range list `member_grocery_list(p_from, p_to)` and the food budget do not count added recipes.

## Drinks (owner, 2026-12-23)

"I also want to be able to add the coffees, caffeines, and other things that people consume." Migrations `20261223122000_member_drinks.sql` (live) and `20261223160000_drinks_amounts.sql` (written, not applied; it must be live BEFORE an app that reads `aliases`, `caffeine_mg_per_serving` and calls `member_drinks_add` / `member_drink_change`). Local proof of both: `supabase/tests/member_drinks_local.sql`.

- **What the member sees**: "The drinks page" below. The same drawing, smaller, is the card on the Food page and on the day's page (`DrinksCard`). Home shows the caffeine in "Fuel today"; the row that waited for a place there (`HomeDrinksRow`) is gone.
- **The day of a drink runs from 04:00 to 04:00** (owner, 2026-12-25: a drink at 00:24 is of the evening before; `DrinkNight`). The phone says the day, for reading and for writing, and the server has always taken it as it is within a day of the clock, so no function changed. What the server sums by `day` (water into the check-in, late caffeine, favourites, Orbi's counts) follows. Older rows move once with `20261225110000_drinks_day_from_four.sql` (written, not applied); one that an older app still writes under the new day stands at the left edge of that day's line, and goes to its evening when it is changed. The food pages follow the clock: they take `DrinksService.clockToday`, what was drunk since midnight.
- **Rules.** Nothing scores, nothing is called much or little, and no limit or goal is stated. A late caffeine is spoken of in the bubble of its glass, in one plain sentence against the member's own bedtime (`late`, from `_drink_late()`; none when they never told us their bedtime). The hours (9) and the smallest amount spoken of (20 mg) stand in `_drink_rules()` with their sources, **to be checked by the clinician**: EFSA's opinion says "close to bedtime" and gives no number of hours; the 9 are those of the "Last coffee" line (`food-day/rhythm.ts`).
- **Coffee is counted in espressos.** `member_drinks.servings` keeps how many are in the cup; more water or milk changes the ml and not the caffeine. The amount and the time are chosen on the drinks screen (below).
- **`drink_catalogue`** (reference): name, group, usual sizes, caffeine per 100 ml or per serving (drinks made from espresso), sugar per 100 ml, vol%. Every row names its public source and is `checked = false` until the practice has looked at it; a checked row is never written over by the migration. A null figure is "no figure found" and is never counted as zero (kombucha). `caffeine_is_average` marks the middle of a range measured in studies: maté 20 mg/100 ml, matcha 55 mg a bowl, cold brew 58 mg/100 ml; the articles and DOIs are in the rows. Maté is a group of its own; `aliases` holds the other words people search by.
- **`member_drinks`**: what, how much, when, and the three figures as they were when it was written. `operational`: erased with the member, in their data copy as `drinks`. The clinic can read it, as it reads meals.
- **RPCs** (each answers the whole day): `member_drinks(p_day)`, `member_drinks_add(p_drinks, p_day, p_via)` (1 to 12, all or none), `member_drink_change(p_id, p_ml, p_at, p_day, p_servings)`, the older `member_drink_add` and `member_drink_update` for builds up to 86, `member_drink_remove(p_id)`; and `member_drink_favourites()`, up to 4 of the last 60 days. Times from the last 7 days up to now. `p_day` is the phone's day, taken when it is at most one day from the member's own time zone.
- **Water and `patient_daily_checkins.hydration_ml`.** The Expo app's glass counter writes that total as a whole number; the clinic and the website read it. A drink of the group `water` adds its ml and remembers it in `counted_ml`, so it counts once, and changing or removing it takes back exactly its share. The day's check-in row is never created from here, because other readers take the row's existence for a check-in done. Water drunk before the check-in joins the total the next time the member's drinks are read or written, up to 7 days later. One gap stays: the Expo counter holds its number in memory, so if both apps are used at the same moment its next glass can write over water added here.
- **A coffee inside a meal** stays with the meal; it is not copied to the drinks.
- **For the dial**: `DrinksService.caffeineTimes` (minute, mg) and `DrinkLogic.caffeineMarks`, which puts them on the dial's grid with a weight from 0 to 1.
- **Not built.** Saying or typing a drink: no function recognises drinks today (`food-life-extract` only reads the time of the last coffee of an ordinary week); it needs an intent that answers key, ml and time, then `member_drink_add(p_via 'voice')`. Apple Health: the app only reads Health and says so in its permission texts; writing water and caffeine needs a new permission, new texts and a way not to count twice.

## The drinks page (owner, 2026-12-25, approved mockup B)
`Features/Drinks/Page/DrinksPage` (`functionalps://nutrition/life/drinks`), on one deep ground. `DrinkDayReader` reads the day for the page and the card; everything that is worked out is pure and tested (`DrinkTimeline`, `DrinkCounts`, `DrinkShelfPlan`, `AlcoholCourse`, `DrinkButton`).
- **Top right**: how many drinks and how much, for water (litres, without wine and stronger), caffeine (mg) and alcohol (g). One with nothing in it is not shown, water always is. A beer counts for water and for alcohol.
- **The line**: the glasses at their hour, two rows, the same drink within 20 minutes as one with "×5" (`grouped`); on a full day they step aside by a few points and get smaller, never one over the other. From each a stem goes down to two courses that lie over each other: caffeine yellow, alcohol rose, **each drink a layer of its own**, dotted after now. Under them the hydration as strokes, an open ring where a drink hydrates a little less and the turned one where it dehydrates. The night is shaded from their own bedtime, or not at all. Six to six, longer in steps of three hours when the alcohol is.
- **Under it** the drinks as large glasses, the last one first, with what each does: "until about 01:00", "half gone 20:10", "like water". A touched glass says more and can be changed, had again or removed.
- **Four buttons**: coffee (with tea, maté and energy drinks), water, soft, alcohol, each with the glass this member usually has of it at this part of the day, the likeliest first and wider. Their own log first; before there is one a coffee in the morning, water later, alcohol last.
- **How long it is drawn**: every number and sentence is in `DrinkEffects.swift` and `CaffeineCourse`, **to be checked by the clinician**. Caffeine: half after 4 hours (EFSA 2015), three quarters of an hour of uptake in the drawing only. Alcohol: a steady 0.15 g per litre of blood an hour in moderate drinkers, 0.10 to 0.35 between people (Jones 2010, doi 10.1016/j.forsciint.2010.02.021), over 0.7 litre a kilo: 7.35 g an hour at 70 kg, scaled by the weight when the profile has it; 0.7 is the middle for men, for women it is less, so theirs lasts longer than drawn. The first drink goes first, uptake about an hour. The end is rounded up to the quarter of an hour. It is a drawing with "about", never a blood level, no threshold, no judgement; wherever alcohol is drawn "Never use this to decide whether to drive" stands under it. Alcohol of the evening before that is still there in the morning is drawn without a glass.

## What I drink (owner, 2026-12-25)
"If they say they don't drink alcohol we need to not show it." `20261225100000_member_drink_habits.sql` (written, not applied; local proof `supabase/tests/member_drink_habits_local.sql`): one row a member, alcohol and caffeine, each `none` or `drinks` with who said it (member, practice) and when. `member_drink_profile()` answers that, else the intake questionnaire read by a closed list of whole answers (`_drink_answer`: "Never", "jamais", "nie", "non bevo"… is none; the questionnaire's own choices from "Occasionally" to "Daily" are drinks; everything else is unknown), with where it came from and never the questionnaire's words. `member_drink_profile_set()` is the member's own word and wins from then on.
- **Alcohol none**: no button, no group in the drinks screen, nothing in the list or the hydration's sources. Called by its own name it is still found ("wine"; "cola" never finds a piña colada), and one that is logged, also by Orbi, is shown like any other. **Caffeine none**: water first, then a decaf or a herbal tea; coffee stays in the list.
- Unknown is unknown: alcohol stands last until one is logged. An older server that does not have the function counts as unknown.
- The last answer is kept on the phone (`DrinksService.habits`), so that nobody who said none sees a wine flash up; before the first answer no alcohol is shown at all. Cleared at sign-out.
- Changed in Profile, "What I drink", which says where the answer comes from; or by a long touch on the alcohol button.

## The drinks screen (owner, 2026-12-24, approved mockup)
`Features/Drinks/Pour/DrinkPourScreen`: one large drink on a ground of its own colours. It opens from every "+" and from a drink that is touched (to change its amount or time, or take it out). A full screen cover and not a sheet: a sheet would take the finger that pulls the level down.
- **It may open before the list has come** (a quick "+"): `DrinkPourModel.stand` is then `waiting`, `open()` waits for the one read on its way (`DrinksService.load` is shared) and opens as it would have with the list. A list that could not be read, or came back empty, says so with "Try again". Never a glass without a drink. The showcase draws with the 86 rows as the database answers them (`ShowcaseDrinkList`); the tests decode the same ones: after a change of the list or of its columns, take them again.
- **Left and right** is another drink (`DrinkShelf`; a word in the row at the top, `DrinkTab`, jumps to their usual one in it: coffee, tea, maté, water, milk, juice, sodas, energy, **beer & wine, cocktails, shots & spirits**, other; the 37 alcohols in one row were too long to slide through, so they stand in three of 10, 17 with the virgin mojito, and 11; the server's `sort` puts neighbours together). **Up and down** is the amount: `DrinkLevel` puts the natural sizes at even distances, they click in under the finger; beyond the smallest and the largest there is room for a little less or more.
- It opens at what they have most at this time of day (`DrinkUsual`, from the last six days read once, `DrinksService.loadPast`), else what they drink most, else a coffee in the morning and water later.
- "Add" adds one more each time and counts at once ("2 added"), with Undo; quick taps wait in line and are written one after the other (`DrinkPourModel.add`). A shot, a spirit or a cocktail can be given its name ("Which one?"): it is saved as `label` beside the key, so the figures stay; a dark one stands amber. "Boissons" with the lens lists every drink and keeps a name the list does not know. A coffee's espressos are one touch under its amount. VoiceOver: the name and the amount are each adjustable.
- **One picture at a time**, the nearest level (`Look.nearest`); under the finger the next one covers it in a tenth of a second, and the handle rests at the surface that is seen. Two pictures laid over each other show two surfaces. A straw or a slice of orange (`crown`, measured by the script) makes its vessel smaller where it would reach the words over it; a cup stands a little higher than a tall glass.
- **Pictures**: `Sources/Resources/Drinks/drink-<look>-<n>.webp` and `drink-looks.json`, written by `FunctionAlps/Scripts/drink_looks.py` (which key has which look stands there; a drink newer than the app takes its group's look). Unpacked off the main thread, only the ones beside the middle stay in memory, under 20 MB together (the script stops above). A gourd or a metal mug is `opaque`: one picture, no surface to point at, only the figure says the amount.

### Hydration
One rule, `DrinkHydration`, tested for every key of the list; a halo beside its sentence, and the sources behind the small "i".
| State | When | From |
|---|---|---|
| Longer, a turn and a half | cow's milk, oral rehydration | index 1.50 to 1.58 at two hours, 72 men, one litre: Maughan 2016, doi 10.3945/ajcn.115.114769 |
| Like water, a full turn | everything else up to 8 % of alcohol | the same study: coffee, tea, cola, orange juice, sports drink and lager did not differ from water |
| A little less, open | 8 to 35 % | wine of 13.5 %: 71 to 88 ml more urine than without alcohol in the first two hours, of 240 ml of water it brought: Polhuis 2017, doi 10.3390/nu9070660, 30 g of alcohol, 20 men of 60 to 75 |
| Dehydrates, against the clock and warm | from 35 % | the same trial: 108 ml of spirits at 35 % brought 70 ml of water and took 81 ml more out after one hour, 74 after two, 31 after four; over the day no difference |
- **"Dehydrates" is about the first two hours** and only where the sum is below zero (`balance`). Short strong cocktails (negroni 26.7 %, margarita 32.9 %, espresso martini 19 %) bring more than they take in that sum: "a little less".
- The older "10 ml a gram of alcohol" is Eggleton 1942 (doi 10.1113/jphysiol.1942.sp003973). Polhuis writes that it rests on one person; the paper itself could only be found as page images and was not read. With it every drink above 11 %, wine too, would lose more than it brings. Not used.
- The day's total is what was drunk except from 8 % on. No target. **To be checked by the clinician**, words included.

### Protein
`drink_catalogue.protein_g_per_100ml` (`20261224190000_drinks_sours_shots_protein.sql`, applied 2026-12-24): milk, oat, soy and almond drinks, the coffees with milk, hot chocolate, smoothie, the two sours (one egg white of 30 g). Shown small under the amount from half a gram on.
**It does not count in the day's protein, and neither does anything else of a drink**: energy, protein, carbs and sugar of the day come from the meals alone (`MacroPageMath`, `FoodDayTotals`, `FuelShare`, Home, `member_nutrients`, `member-scores`); `member_drinks` keeps caffeine, sugar and alcohol for the drinks pages only. To make them count: kcal, protein, carbs and fat per 100 ml in the list; the same four kept on `member_drinks` when it is written, and in its answer; one shared sum of meals and drinks in the app and in the server's functions and scores; and a rule for a coffee or a glass of milk that is already part of a photographed meal, so that it is not counted twice.

### Cocktails
`20261224180000_drinks_cocktails.sql` (applied 2026-12-24): spritz, gin_tonic, mojito, moscow_mule, margarita, negroni, espresso_martini, whisky, vodka, virgin_mojito. Figures from the IBA recipes, melted ice not counted; gin and tonic is not an IBA recipe and is ours. `20261224200000_drinks_more_cocktails.sql` (applied 2026-12-24): old_fashioned, pina_colada, cosmopolitan, caipirinha, hugo, bloody_mary and the shots b52, baby_guinness, kamikaze, lemon_drop; hugo, b52 and baby_guinness follow Difford's Guide, kamikaze equal parts, "our figures" in their source. An old fashioned is 36 % before its ice melts and so says "dehydrates", as the whisky in it; the other nine "a little less". Sours, shot, tequila, rum, gin and orange soda came with the protein's migration (IBA says a few drops of egg white in a whiskey sour; ours counts a whole one, as its pisco sour does). An older app is safe with them, and the new app reads the list without the protein while the column is missing. The app reads `alcohol_percent` from the list, a column that is live since the first migration.

## The day's curve (owner, 2026-12-24)
On the day's page (`Route.macros`, opened by "Your day so far"): `FoodDayCurveSection`, the food day's drawing with its digestion, and under it, on the same hours, one lane for caffeine and one for supplements (`FoodDayLanes`, pure and tested; `FoodDayLanesPainter`).
- **Caffeine**: a bean at each coffee, a leaf at each tea, maté or other drink with caffeine, and a band that halves every **4 hours** (`CaffeineCourse.halfLife`). Figure: EFSA, about 4 hours on average in healthy adults, from 2 to 8 (Scientific Opinion on the safety of caffeine, 2015, doi 10.2903/j.efsa.2015.4102; read in "EFSA explains risk assessment: caffeine", May 2015), the source the milligrams and the drinks migration already use. The owner's brief said "about 5": other reviews give that too; it is one constant and one sentence (`food.curve.caffeine`). Each cup counts from its minute, the uptake is not drawn. **To be checked by the clinician** with the other caffeine figures.
- The height is a scale for the drawing (160 mg, two espressos), never a goal. No word about sleep or about too much.
- A drink without a figure is a mark without a band. Under 3 mg in 100 ml (a decaf) it is neither in the lane nor in the count of coffees.
- **Supplements**: a capsule at the time of each tick. A band only when `member_supplement_day` sends an approved course (`SupplementEffect.Course`), with the dial's light; what builds up over weeks, or is not approved, is a mark alone.
- **In the head of "Your day so far"** (`FoodDaySigns`, `FoodDayCounts`): the coffees of the day (a double is one; a decaf is none) and the supplements taken of those due today. Nothing due: no capsule. Drinks not known: no bean.

- **Home's "Fuel today"** shows the same lanes on the same hours, lower (`FoodDayLanesDrawing(small:)`). Both places read through `FoodDayLive`.

### Only what was eaten (owner, 2026-12-25: "it stays flat")
`Core/FoodLife/MealTruth.swift` is the one rule for every drawing of the day: the past is only what was logged; a planned meal counts while its hour is to come and for 45 minutes after (`grace`), then it leaves nothing, no mark and no digestion. A meal logged late stands at its real hour and takes the planned one's place (same kind within 5 hours, a snack 2.5, a log without a kind the nearest within 1.5).
- What is still ahead is a faint dashed hill: no amounts, no lines of protein, carbs and fats, no digestion.
- Nothing logged: a flat line up to now and "Nothing logged yet." Nobody is said to have skipped a meal or to be fasting.
- Before, a planned meal was drawn with its amounts and digestion until an hour and a half after its time, and kept a ring on the line afterwards.

### Today's drinks on the day's page
`DrinksCard`, under the quality of the plate: the same card as on the Food page ("The drinks page").

### When something is written (why the day stood still)
- `DataFreshness` was a number pages compared in `onAppear` only. Orbi is a cover over the app, so closing him makes no page appear: Food and the day's page kept the old meals. It is observable now, and Food, Trends and the day's page read again at once.
- A meal said so when its row was created, never when it had been read: the page showed it without numbers. `MealService.analyze`, `updateAnalysis`, `setMealType` and a `MealWatcher` that saw a meal finish now say so; `FoodViewModel.followWorking` looks after one the server's worker holds.
- A read of the day that was already on its way could cover a drink just added (`DrinksService.written`).

## The dial
96 bars, 15 minutes each, noon on top, midnight at the bottom. Night purple, awake pale, work soft blue-grey, training orange, meals green, the
hours after a meal digestion (a soft yellow-green fading out). Digestion is drawn, not measured: about 3 h after a main meal, 1.5 h after a snack.
Never by colour alone: bar length differs per kind and the legend names each with its hours.
