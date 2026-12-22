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
- Patient words and photos go to Infomaniak only, are read once and are not stored or logged.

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
| `member_pantry_stock(p_plan uuid, p_period_start date)` | ticked grocery lines → pantry, each line once per week; `Pantry` |
| `member_pantry_cooked(p_recipe uuid, p_portions numeric, p_kept numeric, p_place text)` | ingredients off, `p_kept` portions added; `Pantry` |
| `member_home_groceries()` | `member_grocery_list()` × household portions ÷ plan people, less what is at home (`have` = covered) |
| `member_recipes(p_query, p_meal, p_tags text[], p_max_minutes, p_nutrient, p_pantry_first boolean, p_limit)` | `[RecipeSuggestion]` |
| `member_recipe_favourite(p_recipe uuid, p_on boolean)` | `{"ok":true}` |
| `member_food_budget()` | `FoodBudgetWeek` for the plan week in force |
| `member_paid_add(p_paid jsonb)` | `FoodBudgetWeek` |
| `member_prep_plan()` | `PrepPlan`: batch-friendly dishes of the plan's coming days that fit the prep minutes |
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
| `nutrition-coach` | question → `{kind, answer, suggestions, cards}`; the server fills each card from the member's own data. |

AI refusals: 403 `consent_required` / `ai_off` / `no_member`, 429 `daily_limit`, 422 `unreadable`, 503 `unavailable`.
Switches (server secrets, off until the owner says so): `NUTRITION_COACH_ENABLED`, `FOOD_LIFE_AI_ENABLED` (talk and menu).

## The dial
96 bars, 15 minutes each, noon on top, midnight at the bottom. Night purple, awake pale, work soft blue-grey, training orange, meals green, the
hours after a meal digestion (a soft yellow-green fading out). Digestion is drawn, not measured: about 3 h after a main meal, 1.5 h after a snack.
Never by colour alone: bar length differs per kind and the legend names each with its hours.
