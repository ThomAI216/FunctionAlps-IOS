# Nutrition coach ("Ask Orbi")

**Status: built, switched off, nothing deployed, never run against a real model.**

## What it does
A member asks Orbi about their own food: macros, micronutrients, meals, targets. The answer is short (about 90 words),
says when data is missing, and offers ordinary foods and simple swaps. The page says it is an AI.

- App: `Features/Coach/` (`CoachLink` on the food pages, `NutritionCoachView`), `Core/Coach/`, `Services/NutritionCoachService.swift`.
- Server: `supabase/functions/nutrition-coach/` (`index.ts` · `coach.ts` · `guard.ts` · `tests/`).
- Model: Infomaniak, same product, key and model variables as `checkin-extract`. Never OpenAI.
- Sent to the model: the last 8 turns at most, the topic, today's meals (slot and numbers), today's and the previous
  7 days' macro and micronutrient totals, the four saved targets. No name, email, dish names, notes, diagnosis, labs,
  symptoms, medication or care plan. What the member types in the question is sent as written.

## The barriers
1. **Who**: `verify_jwt` on (not in `NO_JWT`), and a signed-in member (`auth.getUser`, then `current_member_patient_id`).
   The anon key alone gets 401. Food data is read on the server under the member's own row level security.
2. **Consent**: `health_data_processing` accepted and not withdrawn, and `ai_processing_opted_out_at` empty.
   (`ai_analysis` is a notice, not a consent, since 2026-08-14: the "AI off" switch is that column.)
3. **Limit**: 30 questions a day per member and 1000 a day in total. No limit table, no answers.
4. **Before the model** (phone and server, same patterns, English and French): emergencies, self harm, eating disorder
   signs, pregnancy and breastfeeding, children, medication, lab results, supplement doses, diseases and symptoms. Fixed
   answer pointing to the practitioner, or to 144 / 112.
5. **The prompt**: education and food ideas only; no diagnosis, treatment, effects, symptoms, labs, doses, targets or
   weight loss; instructions inside messages are ignored.
6. **After the model**: doses, diagnosis or treatment wording, disease names and calorie prescriptions replace the
   whole answer with a fixed one. Suggestions are filtered the same way.

## What is stored
The conversation lives in the page's memory only. The server stores and logs no question and no answer. With the limit
table: one row per member per day with a count. Infomaniak's own retention is governed by its agreement (check it).

## Before it can go live
1. The owner's go, including a read of the fixed answers (en and fr), which are new wording, the 143 number included.
2. Consent and privacy text check: the AI notice (`ai_analysis`) and privacy policy do not mention a coach. Check the
   medical-device position and the AI Act transparency line with it. The iOS app has no "AI off" switch today.
3. Apply `supabase/migrations/20261222_nutrition_coach_usage.sql.proposed` (dry run first), then rename it. Add
   `nb_coach_usage` to the data export and check account deletion takes it (the foreign key cascades).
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
  the member is allergic to cannot be detected at all. The coach does not know their allergies or diet.
- A crisis is answered with a fixed message only. Nobody at the practice is alerted.
- Typed questions that are stopped never leave the phone. **Dictated words do reach the transcription service**
  (Infomaniak, `transcribe-audio`) before the phone can check them.
- The app sends earlier answers back as history; a modified client could forge them. It reaches only its own session,
  and the post-check still applies.
