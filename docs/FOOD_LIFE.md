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
- Patient words and menu photos go to Infomaniak only. Kitchen and recipe photos go to OpenAI in the USA (owner, 2026-12-23), the picture and the language alone, after the member's own yes (see "A photo of the kitchen"). All of them are read once and are not stored or logged by us.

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
| `member_ai_take(p_feature text)` | boolean; per member per day coach 30, talk 20, menu 10, supplement 15; 1000 for everyone together |

**Pantry sync.** `member_pantry()` first takes off meals logged since the pantry began that were not counted yet (no trigger on the meal log):
a planned meal = the recipe's ingredients for the household's portions; any other = the resolved foods the member ate. Raw and shopping
food are matched with `food_item_meta.shopping_food_id`. Below zero stops at zero. Deleting the meal puts its amounts back at the next sync.

## Edge functions (all as the signed-in member, never a service key)
| Function | In → out |
|---|---|
| `food-day` | `{from?, days 1…14, preview?: FoodLife, time_zone}` → `FoodDays`, the practice's calendar included. No AI. |
| `food-life-extract` | `{text, life, asked[], locale}` → `FoodLifeTalk`. The model only fills fields; the next question comes from a fixed list in code. |
| `menu-scan` | `{image_base64, locale, time_zone}` → `MenuScan`. The model reads dishes and plain features; code decides the fit. What the member avoids comes only from `member_menu_avoid()` (an error or no list = 503, before the model) and the profile's `dietary_pattern`. `nothing_noted: true` when both say nothing: the app says to tell the restaurant about any allergy. |
| `kitchen-photo` | `{kind: "fridge" or "recipe", images_base64[1…3], locale, agreed: true}` → `{items: [{name, food_item_id?, place, grams?, count?, unit?, sure}]}` or `{title, portions, minutes, ingredients: [{name, food_item_id?, grams?}], steps}`. OpenAI, `store: false`. The model may point to a food only by a name from `member_food_names()`, checked in code. Writes nothing. |
| `nutrition-coach` | question → `{kind, answer, suggestions, cards}`; the server fills each card from the member's own data. |

AI refusals: 403 `consent_required` / `ai_off` / `no_member`, 429 `daily_limit`, 422 `unreadable`, 503 `unavailable`.
Switches (server secrets, off until the owner says so): `NUTRITION_COACH_ENABLED`, `FOOD_LIFE_AI_ENABLED` (talk and menu), `KITCHEN_PHOTO_ENABLED` (kitchen and recipe photos; it needs `OPENAI_API_KEY`, and takes its model from
`OPENAI_KITCHEN_MODEL`, else `OPENAI_MEAL_MODEL`).

## A photo of the kitchen, a photo of a recipe (owner, 2026-12-23)
- **Before the first photo** a sheet says what is sent (the picture and the language), to whom (OpenAI, USA) and what is kept (nothing by us, up to 30 days by OpenAI against misuse), with "I agree" and "Not now". The yes stays on the phone (`fa.kitchen.photoAgreed`), goes at sign-out, and travels as `agreed: true`; without it the server answers 403 `consent_required` before anything else is read.
- **Before the switch goes on:** the published privacy policy and the `ai_analysis` consent name only meals for OpenAI. Both need a new version that names kitchen and recipe photos, and `member_ai_take` must know the features `kitchen` and `recipe`.
- **The buttons show only when the server reads photos.** `{kind: "status"}` answers `{on}` from `KITCHEN_PHOTO_ENABLED` (and the key) without reading or counting anything. The Food page, At home and Recipes ask once a session (`FoodLifeService.learnPhotos`); no answer, or a function not deployed, keeps them hidden. A link that opens the photo page then says photos can't be read, with no camera.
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

## The dial
96 bars, 15 minutes each, noon on top, midnight at the bottom. Night purple, awake pale, work soft blue-grey, training orange, meals green, the
hours after a meal digestion (a soft yellow-green fading out). Digestion is drawn, not measured: about 3 h after a main meal, 1.5 h after a snack.
Never by colour alone: bar length differs per kind and the legend names each with its hours.
