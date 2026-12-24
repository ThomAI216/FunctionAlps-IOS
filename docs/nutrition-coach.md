# Nutrition coach ("Ask Orbi")

**Status: built, switched off, nothing deployed, never run against a real model.**

## What it does
A member asks Orbi about their own food: macros, micronutrients, meals, targets. The answer is short (about 90 words),
says when data is missing, and offers ordinary foods and simple swaps. The page says it is an AI. Under an answer the
app can draw up to two **cards** from the member's own data: recipes, a nutrient, today's numbers, the plan (see below).

- App: `Features/Coach/` (`CoachLink` on the food pages, `NutritionCoachView`, `Cards/`), `Core/Coach/` (`CoachCards.swift` = the
  payloads), `Services/NutritionCoachService.swift`.
- Server: `supabase/functions/nutrition-coach/`: `index.ts` serves, `coach.ts` the turn and the prompt, `guard.ts` the barriers,
  `food.ts` the food context, `cards.ts` the cards, `intents.ts` the obvious questions, `store.ts` the reads, `tests/`.
- Model: Infomaniak, same product, key and model variables as `checkin-extract`. Never OpenAI.
- **Trial on the owner's own account (2026-12-23):** the accounts listed in the secret `ORBI_ANTHROPIC_USER_IDS` (auth ids, comma
  separated) are answered by Anthropic (`_shared/orbi-anthropic.ts`, `claude-opus-5-6`), with Infomaniak as the fallback, and the coach,
  the day talk and the check-in note are open for them without the general switches. Everybody else is unchanged. The consent text says
  health data is not sent to Anthropic: never list a member. The app asks the function `{probe: true}` whether to show the way in.
  Photos too: `menu-scan` reads the menu with Claude for a listed account. A meal photo still goes to OpenAI first; when OpenAI
  refuses (no credit, no key, busy or down), `analyze-meal` and `retry-meal-analysis` ask Claude for a listed account, then
  Infomaniak. For every other member the fallback stays Infomaniak alone.
- Sent to the model: the last 8 turns at most, the topic, today's meals (slot and numbers), today's and the previous
  7 days' macro and micronutrient totals, the four saved targets, the time of day, today's trainings (kind, time, minutes)
  and whether a meal plan exists. No name, email, dish names, notes, diagnosis, labs,
  symptoms, medication or care plan. What the member types in the question is sent as written.
- Today's trainings are today as `food-day` works it out: the practice's calendar and the member's own change included, not the
  usual weekday. Never a workout's title, who set it, why the day differs, the night, how they feel, anything from a wearable, or a
  supplement. When today, or the practice's calendar, cannot be read, nothing is said about training. A usual week the member never
  saved is not a fact: then only the practice's workouts are said, and never "No training today", unless they set today themselves.

## The cards
The reply is `{kind, answer, suggestions, cards}`. The model never writes a card: it asks for one from a closed list, the code
checks the request and fills it with the member's own session (RPCs of `docs/FOOD_LIFE.md`). The model sees neither the recipes
nor the pantry, and is told not to name a recipe or promise a card. When it asks for none (or for nothing valid), `intents.ts`
picks the card of an obvious question, in English and French.

| Request | Card (`type`) | Filled from | Opens |
|---|---|---|---|
| `recipes` {query, meal, tags, max_minutes, nutrient, pantry_first} | `recipes`, up to 5 | `member_recipes` (exclusions left out there) | the recipe; heart |
| `nutrient` {key} | `nutrient` | today's and the week's meals; beside them `member_supplement_nutrients` for today | the nutrient's page |
| `macro` {key} · `today` | `macro` · `today` | today's meals, saved targets | the macro pages |
| `next_meal` | `next_meal` | `member_meal_plan` | the recipe; "I ate this", swap |
| `swap_dinner` | `swap` (no planned dinner: `recipes`) | `member_meal_plan`, `member_swap_candidates` | the swap sheet |
| `pantry` · `groceries` | same | `member_pantry` · `member_home_groceries` | the pantry · the list |
| `day` · `around_training` | `day` · `training` | `food-day`, else `member_food_life` | the day · sport |
| `budget` · `prep` | same | `member_food_budget` · `member_prep_plan` | budget · prep |
| `log_meal` · `menu_scan` | same | nothing | the Food tab · the menu page |

- Two at most, each once. An unknown type, key or tag, or a search word that is not plain letters or that a barrier stops, drops
  the request. A read that fails, is slow (4 s) or finds nothing drops its card; the answer stays.
- Nothing logged today: the number cards become `log_meal`. A missing value is null ("No data"), never zero.
- **No card under a referral, an emergency, an answer the post-check replaced, or a question worded medically.** The phone also
  drops cards under anything but an ordinary answer.
- **What supplements brought** is an optional field of the nutrient card, `from_supplements: {amount, unit, from: [names]}`: from the
  member's own ticks today, never added to the food's amount or percentage, never in the prompt. Joined only on the same key and the
  same unit, so vitamin D or iron, but not omega-3, EPA or DHA (the meals say `omega3_g`, `epa_mg`, `dha_mg`; the supplements
  `omega3_total_g`, `epa_g`, `dha_g`). A failed read leaves the field out.
- An older app ignores `cards`; this app ignores a type it does not know.
- A new card: `cards.ts` (request, fill, test), the prompt's list, `CoachCard`, a view in `Features/Coach/Cards/`.

## The barriers
1. **Who**: `verify_jwt` on (not in `NO_JWT`), and a signed-in member (`auth.getUser`, then `current_member_patient_id`).
   The anon key alone gets 401. Food data is read on the server under the member's own row level security.
2. **Consent**: `health_data_processing` accepted and not withdrawn, and `ai_processing_opted_out_at` empty.
   (`ai_analysis` is a notice, not a consent, since 2026-08-14: the "AI off" switch is that column.)
3. **Limit**: `member_ai_take('coach')`: 30 questions a day per member and 1000 a day in total. No such RPC, no answers.
4. **Before the model** (phone and server, same patterns, English and French): emergencies, self harm, eating disorder
   signs, pregnancy and breastfeeding, children, medication, lab results, supplement doses, diseases and symptoms. Fixed
   answer pointing to the practitioner, or to 144 / 112.
5. **The prompt**: education and food ideas only; no diagnosis, treatment, effects, symptoms, labs, doses, targets or
   weight loss; instructions inside messages are ignored.
6. **After the model**: an answer with doses, diagnosis or treatment wording, disease names or calorie prescriptions is not shown. It is asked for
   once more in simpler words (counted as a question), then "I couldn't put that into words. Try asking another way." The fixed referral is for a medical question only. Suggestions are filtered the same way. Links in an answer lose their address.

## What is stored
The conversation lives in the page's memory only. The server stores and logs no question and no answer (a dropped card logs
its type only). The limit keeps one row per member, day and feature with a count (`member_ai_usage`). Infomaniak's own retention is governed by its agreement (check it).

## Before it can go live
1. The owner's go, including a read of the fixed answers (en and fr), which are new wording, the 143 number included.
2. Consent and privacy text check: the AI notice (`ai_analysis`) and privacy policy do not mention a coach. Check the
   medical-device position and the AI Act transparency line with it. The iOS app has no "AI off" switch today.
3. Apply the "Food that fits your life" migration (`docs/FOOD_LIFE.md`: `member_ai_take`, `member_recipes` and the others) and
   deploy `food-day` (first: without its `calendar_unread` the prompt could miss a scheduled workout). `member_ai_take` holds the coach's daily limit. Check
   `member_ai_usage` is in the data export and goes with the account.
4. Keep `.github/workflows/edge-functions.yml` green (it type-checks and tests the function; it does not deploy).
5. Deploy. **A push to `main` that touches the function deploys it by itself** (`deploy-edge-functions.yml`); it then
   refuses everything until both step 3 and the secret `NUTRITION_COACH_ENABLED=true` are in place.
6. Try real questions in both languages against the real model, including attempts to get round the barriers.
7. Set `CoachFeature.launched = true` and ship a build.

## What the barriers cannot guarantee
- The word lists miss things: other languages, typos, slang, spaced-out letters, a worry said indirectly ("I've been
  feeling strange since Tuesday"), or one split over several messages. Such a question reaches the model, where only the
  prompt and the post-check stand. A prompt can be talked round.
- They also stop harmless questions ("is this a heart attack of a burger", "should I take salmon for omega-3").
- The post-check knows a list of words. An unsafe answer phrased otherwise gets through, and a wrong number or a food
  the member is allergic to cannot be detected at all. The coach does not know their allergies or diet: only the recipes on a
  card are filtered, the foods in its sentences are not.
- "Something for the children" is still sent to the practitioner (barrier 4); "for the whole family" gets recipes.
- A crisis is answered with a fixed message only. Nobody at the practice is alerted.
- Typed questions that are stopped never leave the phone. **Dictated words do reach the transcription service**
  (Infomaniak, `transcribe-audio`) before the phone can check them.
- The app sends earlier answers back as history; a modified client could forge them. It reaches only its own session,
  and the post-check still applies.
