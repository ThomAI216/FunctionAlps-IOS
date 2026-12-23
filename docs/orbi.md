# Orbi everywhere

Owner, 2026-12-23: "il faut qu'il soit complètement ambiant tout le temps … capter l'intention et capter la feature qu'il doit faire …
faire toutes les actions et tout remplir dans l'application." One Orbi, opened from the middle of the bar or anywhere else. The member
talks or types; each thing they said is done at once and becomes a large card in the conversation, with Undo.

**Who has it.** Today the owner's account (secret `ORBI_ANTHROPIC_USER_IDS`); for everybody else the middle button keeps the check-in talk.
**Opening it to every member** (the owner's go of 2026-12-23) is two steps, in this order, on his approval of the text: 1. `review_status =
'approved'` with `approved_by`/`approved_at` on both rows of `consent_definitions` `orbi_claude` v1; 2. the secret `ORBI_OPEN=true`. Then each
member is asked once: yes = Orbi, on Claude (`claudeFor`, read on every request, so a withdrawal counts at once); no or nothing = the check-in
talk as before. Infomaniak answers only when Claude cannot. 60 messages a day
per member (`member_ai_take('orbi')`), 1000 AI calls a day for everybody together. To close it again: remove `ORBI_OPEN`.

## `supabase/functions/orbi`
Request (snake_case): `{text, locale, time_zone, page, menu, history: [{role: "member"|"orbi", text}], drinks: [{id, name}],
actions: [{id, name}], supplements: [{id, name}], workouts, exercises, articles, bank (same shape, at most 120 each), recent: [{ref, type, about}]}`. `menu` = the check-in's (`checkin-extract`).
`recent` = the acts already done in this conversation, under the phone's own refs.
Reply: `{say, ask, acts, fixed, referral}`. `referral` true = they asked for a diagnosis, a dose, a treatment or a reading: `say` is the fixed
sentence, the phone adds "Write to your practitioner". `fixed` = `{kind: "emergency"|"referral", answer}` and nothing else (words that need a person; no model).
403 `consent_required`/`ai_off`, 422 `unreadable`, 503 `unavailable`.

| `type` | fields (absent = not said) | the phone does |
|---|---|---|
| `meal` | `slot`, `at`, `words` | logs the meal and analyses it live |
| `drink` | `id`, `ml`, `count`, `at` | logs the drink |
| `workout` | `kind` (strength, endurance, intervals, match, yoga, mobility, walk, snack), `name`, `minutes`, `at`, `effort` | puts it in today |
| `moment` | `kind` (breath, mindful, journal), `minutes`, `at` | puts it in today |
| `checkin` | `day`, `sliders: [{path, index}]`, `pills: [{path, keys}]` | fills those answers |
| `supplement`, `action` | `ids` | ticks them |
| `plan` | `scope` (today, usual), `words` | reads the words with `food-life-extract`, shows the circle, asks for a yes |
| `question` | `words` | asks `nutrition-coach`, shows its cards |
| `open` | `page` | opens it |
| `message` | `words` | a draft; the member sends it |
| `note` | `words` | today's note |
| `show_workouts` · `show_exercises` · `show_articles` | `ids` | cards that open them |
| `suggest_actions` | `ids` (the action bank) | cards with "Add" |
| `recipes` | `query`, `slot`, `max_minutes`, `prep` | recipe cards |
| `tips` | `ids` (closed list `TIPS`) | small cards, the app's own approved words |
| `photo` | `of` (meal, menu, supplement) | a camera button |
| `discomfort` | `area`, `words` | the fixed script below |

`ref` on an act = it completes the one already done ("it was hard" → `{type: "workout", ref, effort: "hard"}`); the phone changes that card.
The model never writes: it sorts and copies, `orbi.ts` checks every value against what the phone offered, the phone acts as the member.
There is no act for a dose, a treatment, a diagnosis, the practitioner's plan or a deletion.

## The barriers
1. **Closed in.** The model has no tool, no database, no address. It sees the lists this member's phone sent, read under their own session (row
   level security). Nobody else's data can be asked for, whatever the words say. Tests: `orbi/tests/orbi.test.ts`.
2. **Closed list of acts.** Code drops any act, id, page or value that was not offered. A hidden instruction can at most pick a wrong item.
3. **Before the model** (`guard.ts`): emergency, self-harm, eating disorder → the fixed answer, no model. Diagnosis, dose, treatment, labs → what
   they did is still written down, the sentence is the fixed referral.
4. **After the model**: a sentence that names a condition, a treatment, a dose, or says "nothing serious" is not shown.
5. **Everything done has Undo; a plan or a message waits for a yes.**

## An ache ("I have a bit of neck pain")
CLINICAL `AI_WELLNESS_REGULATORY_ARCHITECTURE` §13-15: no symptom triage, no urgency classification in v1. So no model asks, reads or weighs
the answers. The phone runs one fixed form (since when, how it started, "do you also notice"), says first that the answers go to the
FunctionAlps team, and sends them as an ordinary member message (`patient_messages`), which emails the practice within seconds. Everybody sees the same
notice about when to see a professional. **Under the notice, the same for everybody:** up to three published mobility exercises of the area (`OrbiMobility`, which takes the area
alone), openable, with "Add to my routine"; nothing published = no block. **The form concludes nothing**: no exercise, no advice and no other sentence depends on an
answer (a rule written by hand counts as much as a model for the medical device question). A person of the team answers and sends the exercises.
**Before any member gets this: a regulatory assessment** (symptom questions are on the list that needs one) and the clinical team's approval of the words.

## The globe (owner, 2026-12-23)
"When he listens the dots connect, a bit scattered at first, they move. If he has to think longer, Rubik's cube. Then waving." No rings, no
halo around him any more: the globe itself says what he does.

- **What he does → what one sees** (`Core/Orbi/OrbiMood`, tested): listening = `connecting`; the words are on their way or the answer is
  awaited = still `connecting`, and after 1.2 s `solving`; the answer is there, or nothing goes on = `wave`.
- **The four modes** (`DesignSystem/Globe`): the website's hero orb (`makeOrb`), with 646 points instead of about 1060. `scattered`: groups
  drifting apart. `connecting`: from half scattered to one loose sphere, threads between near points (pairs known in advance), the voice
  carries points and threads. `solving`: quarter turns, each landing on the lattice before the next. `wave`: dot for dot `FAOrbMark`.
- **One set of points.** Every passage (1 to 1.4 s) carries the same points; interrupted, it goes on from where they are; a quarter turn
  under way always finishes first, so the wave can come up to a second after the answer.
- **The voice**: `LiveSpeech.level` / `SpeechDictation.level` (0…1): the microphone's own power reading (`VoiceMeter`), no sound is kept.
- **Where**: `OrbiMoodGlobe` in Orbi, the check-in told to Orbi and its dock, "Tell me what you ate", "an ordinary day". Elsewhere
  `FAOrbMark` stays. 30 pictures a second at most, none off screen or in the background; Reduce Motion: a still picture, changes fade.
- Screenshot `orbi-globe` (the four modes, day and evening). Tests: `Tests/Core/OrbiGlobeTests.swift`.

## The app (`FunctionAlps/Sources`)
**Way in, one place** (`App/AppRouter+Orbi.swift`): the middle button, Orbi on Home and on the day page, and `functionalps://orbi` /
`orbi/talk` (same key rule: only the key opens the microphone) open `OrbiView` over the app when `CoachFeature.isOpenForMember` (or the
screenshots); closing returns to the page beneath. Otherwise, and inside the check-in page, everything is as before. The conversation
lives with the router: opening a page keeps it, the middle button brings it back (30 minutes).

- `Core/Orbi/`: `OrbiModels` (request, reply; unknown acts skipped), `OrbiConversation` (the thread, refs, `recent`, history, folding),
  `OrbiDayEntry` (act → today's day), `OrbiTip` (the approved words), `OrbiAche` (the form, its message, the mobility rule).
- `Features/Orbi/`: `OrbiModel` (+Food, +Day, +Body, +Offers) does each act through the existing services; the views draw the cards.
- **Undo**: meal (deleted), drink (removed), workout/moment (today as before), check-in (the earlier answers), note, supplement,
  action, an accepted plan, an added workout or routine. An answer moved by hand on a card is never overwritten.
- **Plan and message wait**: nothing of a plan is saved before "Yes, change it"; a message only opens in the composer.
- **Barriers on the phone**: emergency, self-harm, eating disorder → fixed answer, never sent. An ordinary ache is sent (the server
  answers `discomfort`). The ache form's answers are in no history, no `recent`, no model; only "Send to my team" sends them.
- Earlier cards fold to one line when the member speaks again.
- Not done: a meal's time cannot be changed afterwards (its slot and words can); the day talk's own microphone is not closed when a
  link opens Orbi over it.
- Screenshots: `orbi-empty`, `orbi-cards`, `orbi-plan`, `orbi-ache`, `orbi-offers`. Tests: `Tests/Core/OrbiTests.swift`.
- **Orbi with Claude** (`Core/Orbi/OrbiConsent`, `OrbiConsentView`): Orbi runs on Claude; without a yes there is no Orbi. The probe
  answers `{open, choice}`; the middle button opens Orbi when `open`, or when `choice` and the member has not answered. The page comes
  before the microphone: "I agree, let's start" or "Not now" (recorded as no; Orbi closes, the check-in talk stays). A yes that cannot be
  saved says so and does not open Orbi. The consents page accepts or withdraws later. 403 `choice_required` shows the page.
  Screenshot `orbi-choice` (sample words).
