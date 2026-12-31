# Orbi everywhere

Owner, 2026-12-23: "il faut qu'il soit complètement ambiant tout le temps … capter l'intention et capter la feature qu'il doit faire …
faire toutes les actions et tout remplir dans l'application." One Orbi, opened from the middle of the bar or anywhere else. The member
talks or types; each thing they said is done at once and becomes a large card in the conversation, with Undo.

**Who has it.** Today the owner's account (secret `ORBI_ANTHROPIC_USER_IDS`); for everybody else the middle button keeps the check-in talk.
**Opening it to every member** (the owner's go of 2026-12-23) is two steps, in this order, on his approval of the text: 1. `review_status =
'approved'` with `approved_by`/`approved_at` on both rows of `consent_definitions` `orbi_claude` v1; 2. the secret `ORBI_OPEN=true`. Then each
member is asked once: yes = Orbi, on Claude (`claudeFor`, read on every request, so a withdrawal counts at once); no or nothing = the check-in
talk as before. Infomaniak answers only when Claude cannot. 60 calls a day
per member (`member_ai_take('orbi')`; most messages take one, see "Calls"), 1000 AI calls a day for everybody together. To close it again: remove `ORBI_OPEN`.

What he can do, section by section, and how acts go together: **`docs/orbi-capabilities.md`**.

He is also a coach who speaks first, with his own questions and barriers: **`docs/orbi-coach.md`**.

## `supabase/functions/orbi`
`input` (bounds, closed lists) · `inside` (the rule below) · `explore` (curious first, then one thing) · `live` (cards while they talk) · `calm`, `triggers` (nothing offered while they tell, one question that matters) · `contexts`, `notes`, `habits` (what he knows) · `look` (looking further) · `logbook` (workouts with exercises) · `night` (the hours of a night) · `recall` (recap, memory) · `tongues` (four languages) · `shopping`, `list`, `foods` (the shopping list) · `prompt` · `acts` (checks each act) · `reads` (the closed reads) · `kitchen`, `workout` (the picking, code only) · `fill`
(completes an act from the member's data) · `photo` · `say` (what a sentence must pass) · `orbi` (the turn).

**Request** (snake_case): `{text, locale, time_zone, page, menu, history: [{role: "member"|"orbi", text}], drinks: [{id, name}], actions, supplements, workouts, exercises,
articles, bank (same shape, at most 120 each), recent: [{ref, type, about}], acts_version: 5, image?, photo_of?, kitchen_seen?, proposal?, recount?, play?, thread?, day_said?, heard?, workout?, recapped?, asked?, mode?, talk?, part?, cards_so_far?, look?}`.
- `menu` = the check-in's (`checkin-extract`). `recent` = the acts already done in this conversation, under the phone's own refs.
- `acts_version` 2 = this build knows the acts marked ★ (3: also ◆). Without it the nearest older act comes instead (`kitchen` → `recipes`), and an answer inside `say`.
- `acts_version` 3 = this build also knows `ask` as an object and the act `play` (◆). A build before it gets `ask` as plain text and the nearest act it has.
- `acts_version` 4 = it also knows ▲: `workout_log`, `exercise_history`, `memory`, `recap`. A build before it gets a plain `workout` and sentences.
- `acts_version` 5 = it also knows ●: the two modes of a telling, `as_usual`, `looking`. See "While they talk, and when they have finished".
- `asked: [topic]` = what he was curious about in the last 24 hours (`topic` of a question with the key `skip`): not again that day.
- `heard: "fr"|"en"|"de"|"it"` = the language the ear settled on for these words, when it knows. Orbi reads the words himself too; the reply's `language` says which one he answers in.
- `workout: {ref, draft}` = the workout card that waits for a yes, `draft` exactly as it came (or as they changed it by touch): "no, 70 kilos" changes it. `recapped: [refs]` = cards already in a recap.
- `play: [{id, name, kind, minutes?}]` (60 at most) = what can start inside the conversation: `kind` is breath, nsdr or video. Workouts and articles are in their own lists.
- `thread: {topic, step, asking, said: [their words since the wish], shown: [ids already offered], key?}` = the exploration under way (see "Curious first"); `key` = the answer they tapped.
- `day_said: [their sentences of the last 24 hours]` (20 at most, 160 characters each): what they said they do not like holds for that time.
- `image` = a JPEG in base64, 6 MB at most; `text` may then be empty. `photo_of: "menu"` = the member said it is a menu: it is read. Else Orbi only says what it is.
- `proposal: {ref, ask, picks: [{id, date, slot}]}` = the shopping list that waits for a yes. `recount: true` = it was changed by touch: `text` is empty, no model is asked, the reply holds the new list.
- `kitchen_seen: [{name, food_item_id?}]` = foods the kitchen's service read on a photo: they count as being at home for this question.

**Reply**: `{say, ask, acts, fixed, referral, looked, topic, language}`. ◆ `ask` = `null` or `{text, choices: [{key, label}], step, of}`: see "Curious first". `topic` = the exploration goes on (the phone keeps
its `thread`); `null` = it is over, or there was none. `referral` true = they asked for a diagnosis, a dose, a treatment or a reading: `say` is the fixed
sentence, the phone adds "Write to your practitioner", and no answer, recipe or exercise comes with it. `fixed` = `{kind: "emergency"|"referral", answer}` and nothing
else (words that need a person; no model). `looked` = what was read for it (names of the reads).
400 `bad_request`, 403 `consent_required`/`choice_required`/`ai_off`, 413 `too_large`, 422 `unreadable`, 429 `daily_limit`, 503 `unavailable`.

| `type` | fields (absent = not said) | the phone does |
|---|---|---|
| `meal` | `slot`, `at`, `words` | logs the meal and analyses it live |
| `drink` | `id`, or `name` when it is not in the catalogue, `ml`, `count`, `at` | logs the drink |
| `workout` | `kind` (strength, endurance, intervals, match, yoga, mobility, walk, snack), `name`, `minutes`, `at`, `effort` | puts it in today |
| `moment` | `kind` (breath, mindful, journal), `minutes`, `at` | puts it in today |
| `checkin` | `day`, `sliders: [{path, index}]`, `pills: [{path, keys}]` | fills those answers |
| `supplement`, `action` | `ids` | ticks them |
| `plan` | `scope` (today, usual), `words` | reads the words with `food-life-extract`, shows the circle, asks for a yes |
| `question` | `words` | a figure: asks `nutrition-coach`, shows its cards |
| `open` | `page` | opens it, only for somebody who asked to see it |
| `message` | `words` (lines kept, 900 characters, unsigned) | a letter to read, change and send (`sendLetter`) |
| `note` | `words` | today's note |
| `show_workouts` · `show_exercises` · `show_articles` | `ids` | cards that open them |
| `suggest_actions` | `ids` (the action bank) | cards with "Add"; only for somebody who wants a habit |
| `recipes` | `query`, `slot`, `max_minutes`, `prep` | recipe cards |
| `tips` | `ids` (closed list `TIPS`) | small cards, the app's own approved words |
| `photo` | `of` (meal, menu, supplement, fridge, recipe) | a camera button |
| `discomfort` | `area`, `words` | the fixed script below |
| ★ `kitchen` | `slot`, `date`, `portions?`, `budget?: {weekly_chf, estimate_chf, spent_chf}` (absent = no amount set), `recipes: [1…3]`: a `RecipeSuggestion` + `uses: [names]`, `missing: [names]`, `reasons: [planned, at_home, budget, after_training, before_training, protein, light, quick]`, `why` (one or two sentences), `plan?: {slot_id, date, recipe_id, title}` (the planned meal it may replace; `recipe_id` = the dish there now) | recipe cards; "Add to my list" (`addMissing`), "Put it in my plan" (`putInPlan`, only with `plan`) |
| ★ `pantry` | `add?: [{name, en, qty?, grams?, place?}]`, `remove?: [{id, name}]` | writes it at once, Undo |
| ★ `groceries` | `add: [{name, qty?, grams?, food_item_id?}]` | on the list at once, Undo |
| ★ `shopping` `do: "make"` | `ref?`, `ask` (sent back as it is), `recipes: [{id, title, date, slot (a meal, or dish), portions, to_add, planned, image_path?, minutes?, chf_per_portion?, asked?, pinned?}]`, `aisles: [{code, label, items: [{id, name, qty?, unit?, buy_count?, buy_label?, approx_pieces?, chf?, staple?, for}]}]`, `own: [{name, qty?, grams?, food_item_id?}]`, `at_home: [name]`, `dropped: [{id, name}]`, `total_chf?`, `not_found: [dish]` | the proposed list, one yes, Undo |
| ★ `shopping` `do: "yes"` | `ref` | the same as the button |
| ★ `shopping` `do: "read"` | `left`, `done`, `names: {food id: name}` | the live list, ticked here |
| ★ `shopping` `do: "tick"`, `"untick"`, `"bought"` | `items: [{target (food, custom, loose), id, name}]`, `not_found?` | does it, Undo |
| ★ `shopping` `do: "remove"` | `items: [{how (custom, line, recipe, tick), id, name, and what the way back needs}]`, `not_found?` | does it, Undo |
| ◆ `play` | `kind` (breath, nsdr, video, workout, article, recipe), `id`, `title`, `minutes?`, `start` (true = they asked for it by name: it may begin at once; false = it stands ready, their tap starts it) | the thing itself, inside the conversation |
| ▲ `workout_log` | `title`, `kind`, `date`, `at?`, `minutes?`, `effort?`, `exercises: [{name, exercise_id?, variation_id?, sets?, reps?, weight_kg?, seconds?, distance_m?, side? (left, right, each), detail?: [{reps?, weight_kg?, seconds?}], last?: {on, sets?, reps?, weight_kg?, seconds?, distance_m?}}]`, `missing?: [sets, reps, weight]` | a card to check, worked by touch and by words, saved after a yes, Undo. What they did not say is absent, never filled |
| ▲ `exercise_history` | `name`, `exercise_id?`, `count`, `times: [{on, sets?, reps?, weight_kg?, seconds?, distance_m?}]` (newest first, 12), `best?` (same shape) | the exercise's card: the last times, the best, a small curve |
| ▲ `recap` | `title`, `refs` | those cards again, whole, one after the other, in one card |
| ▲ `memory` `do: "read"` | `parts: [{scope (general, month, week, day), from, facts: [sentence], notes: [{id, kind, text, on}]}]` | what he knows, each note with "forget" and "correct" |
| ▲ `memory` `do: "forget"` | `items: [{id, text}]` or `all: true` | a note is forgotten at once, Undo; all of it waits for a yes, no way back |
| ▲ `memory` `do: "correct"` | `id`, `text`, `was` | corrected at once, Undo |
| ★ `cook` | `recipe_id`, `title`, `portions` | the recipe step by step, on his page |
| ★ `household` | `adults?`, `children?`, `cook_weekday?`, `cook_weekend?`, `budget_chf?` (for the week) | kept at once, Undo |
| ★ `meal_fix` | `meal_id`, `name`, `at`, `slot`, `words` | a meal of today logged before, analysed again with the correction; Undo = as it was, never deleted |
| ★ `spent` | `chf`, `label?` | waits for a yes (no way back afterwards) |
| ★ `day_change` | `kind` (slept_badly, late_meeting, eating_out, no_time, travelling, guests), `from`, `to` (14 days at most), `at?`, `people?` | waits for a yes, Undo |
| ★ `workout_short` | `wanted`, `minutes`, `full_minutes`, `session_id`, `entry_id`, `title`, `at?`, `blocks: [{id, name, name_fr, mode, reps, work_sec, sets, full_sets}]` | the shorter session; `shortened()` gives the player its `TrainingSession` |
| ★ `answer` | `words` (follows `say`, its first sentence), `articles: [slug]`, `moments?: [{kind: wake, meal, caffeine or training, at, name?, minutes?}]` | the answer, today's hours, what to read |
| ★ `seen` | `of` (meal, menu, supplement, fridge, recipe, other) | asks if that is right, then `confirmPhoto(ref, as:)` |
| ★ `menu` | `picks: [0…3 {name, price, fit, marks, avoid, why}]`, `dishes` (the whole card, same shape without `why`), `nothing_noted?` | the dishes; `take(dish, ref:)` logs a meal; with `nothing_noted` "tell the restaurant about any allergy" |

`ref` on an act = it completes the one already done ("it was hard" → `{type: "workout", ref, effort: "hard"}`); the phone changes that card.
The model never writes: it sorts, chooses and words; code checks every value against what the phone offered and fills the rest from the member's data; the phone acts as the member.
There is no act for a dose, a treatment, a diagnosis, the practitioner's plan or a deletion.

### The rule: everything happens inside him
`open` is for "show me", "open", "where is" and nothing else: never a page in the place of an act, never "open the page to do it" in a sentence. The model is told; `inside.ts` makes sure: an `open` nobody
asked for is dropped when Orbi has an act for that page, the groceries are always shown here, an action of the bank comes only to somebody who wants a habit, "faire les courses demain" becomes the list, and a
sentence that sends them to a page is not shown. What stays a page, and why: `docs/orbi-capabilities.md`.

### Calm while they tell (owner, 2026-12-24, build 96)
"I like that he is active … in the morning, or while the person is talking, he should not throw things out."
- **While somebody tells their day he writes it down and offers nothing**: one short human line. An offer comes when they ask, or when the telling is over ("that's all") and one thing truly fits. `calm.ts`.
- **A few things make him curious** (`triggers.ts`: slept badly, stressed, tired, low mood, a skipped meal, a hard workout, an action missed several days): one question, two at most, about habits and
  circumstances (the hour to bed, a screen, a late meal or coffee, what was different), never one whose answer is known, never a cause said as a fact. It comes as `ask` with `topic` = the trigger, `of` 2 at
  most, its answers to tap and a last one, key `skip` ("Never mind"), which ends it without a call: `OrbiAsk.skip`. They go on to something else: dropped, not asked again that day. An ache keeps its form.
- **The recap.** After three things or more written down in a stretch, then a rest or "that's all": all those cards once more, whole, one after the other, with one line. The rest is the ear's to say:
  call `model.rested()` after about 20 s of silence; the phone then makes the recap by itself (no model) when one is due, once for each stretch. "What did you write down?" gives one at any time (`recap`).
  `OrbiResult.recap(title: String, refs: [String])`: draw the cards of `refs` as they stand now (`conversation.card(ref)`), whole, never folded.

### ● While they talk, and when they have finished (owner, 2026-12-24, build 97)
"While I talk he makes the cards appear, my text stays above as one paragraph, he does not answer and does not cut. I can change them as I talk: ah no, you did not get that right. Only at the end of my
paragraph does he ask me something, in the card or just below it, a small discreet question."
A paragraph has an id of the phone's (`talk`) and is sent whole each time. **One live request at a time**: the next leaves when the last has answered, with the paragraph as it is then.

**`mode: "live"`**, at each breath with something new (four words or more since the last one, or a correction):
`{mode: "live", talk, part: 1…25, text: the paragraph so far, cards_so_far: [{ref, act}], heard?, menu, drinks, actions, supplements, locale, time_zone, acts_version: 5}`. Nothing else is read but their habits.
- Reply `{mode: "live", talk, part, acts, gone: [ref], language}`. **Only what changed**: an act with a `ref` of `cards_so_far` takes the place of that card's act, whole; one without a `ref` is a new card, the
  phone gives it its ref; `gone` = a card that was a mistake or was taken back ("no, no coffee"). What is not named stays. `say` and `ask` never come: no word, no question, no offer, no proposal.
- Acts that log and nothing else: `meal`, `drink`, `workout`, `workout_log`, `moment`, `checkin`, `supplement`, `action`, `note`. What he is not sure of he leaves out until the end.
- `checkin` comes as one card per subject: `about` = sleep, energy, mood, focus, stress, digestion or motivation. `sliders: [{path, index, score?}]`, `score` 1 to 10 only when they said a figure ("I'd say 7"; for stress: how stressed, `SignalKind.shown`):
  the card shows it as it was said, else the step of `index`. `pills` = the check-in's own answers; `ticks: ["read before bed", "woke at 3"]` (4 at most, a few of their own words) = what no question of the check-in
  has: ticked lines on the card, kept in the day's note.
- **Nothing is written anywhere in live mode**, by the server or by the phone. A card changed with a finger goes back in `cards_so_far` as it stands with `touched: true`: only their words change it again.
- 429 `enough` (more than 25 in a paragraph, 400 a day, or the day's total for everybody) and 503: the phone says nothing, shows nothing, and waits for the end.
**`mode: "end"`**, once, when the paragraph is over: the request as always, with `talk`, the whole paragraph as `text` and `cards_so_far`. Reply as always and `mode: "end"`, `gone`: acts with a `ref` = the last correction
of that card, without = what live had missed; a card not named is right as it is. Then, and only then, the phone writes all of them. `say` = one short line; at most one question, `ask.for_ref` = the card it belongs
to (absent = it stands alone; `ask.for_act` = the place in `acts` of a new one, which has no ref yet). Offers, triggers and the recap as described above. It counts as one of the 60; live requests never do.
Without `mode` (typed words, a tap) everything is as before.
**On the phone**: `model.tells(paragraph)` at each breath, `model.told(paragraph)` at its end, `model.unsaid()` when it is dropped. The cards stand in `conversation.live: [OrbiCard]`, state `.live`, drawn whole, under the paragraph; a finger
changes them with `model.changeLive(ref) { $0.minutes = 40 }` (`OrbiAct`), `model.dropLive(ref)` takes one away. At the end they become the cards of the turn, with the same refs, so nothing moves.
`OrbiAsk.forRef: String?` = draw the question on that card or just under it.

### ● The hours of a night (`acts_version` 6)
"I slept from 5 to 9:30" is stored now. `checkin` with `about: "sleep"` has `night?: {bed?: "HH:mm", wake?: "HH:mm", minutes?}`, live and at the end, on their own clock of 24 hours.
- **Only what was said** (`night.ts`): the model writes the clock, code holds each hour against the words in the four languages ("couché à 5 h", "half past eleven", "halb zwölf", "le sette e mezza"); an hour nobody
  spoke of is dropped, two that cannot be one night (under 1 h, over 16 h) both are, and an answer to tap such as "before 11 pm" is no hour. `minutes` only when they said how long; else the length follows from the two.
- **Written with the check-in** into `sleep_bed_time`, `sleep_wake_time`, `sleep_duration_min` (`OrbiNight.into`); an end they did not name keeps what stood there; Undo puts all three back.
- **On the sleep card** the two hours stand under the scale and move by quarters (`OrbiNightTools`, `model.setNight`).
- **The circle** reads the check-in: words whose hours got there (`OrbiLog.Entry.night`) are not read again by `SpokenNight`, which stays for an older server.
- **As usual**: told nights are kept with their day in `orbi_contexts` and make the usual hours of bed and waking (five nights). The check-in's columns are not read for it, because a watch may have filled them.
  An hour moved with a finger afterwards, or an Undo, changes the check-in and not that note.
A build before 6 never gets the field, and no empty sleep card either.

### ● Habits, learnt
"If in the morning I always have espressos, he notes it as an espresso … that he really learns from the person." Counted by code (`habits.ts`) from their own logs of the last three weeks, never by a model: the usual drink of
each kind and its size by part of the day, the usual walk or sport (minutes, hour), breakfast, supplements, the hours of bed and waking they told. A habit = 5 times at least and 70 % of the cases; it carries its count and its last date
and fades when it stops (10 days without). The last three times all the same and different from it: that is the habit now. Said words always win; what was left open is filled, and the card says so:
**`as_usual: ["id", "ml", "minutes", "at", "words", "ids"]`** = the fields filled from a habit (draw "as usual" beside them; a tap changes them as any other). Kept with the contexts (scope `habits`): in `memory` `do: "read"` as a fifth
part `{scope: "habits", from, facts, notes: [{id: "habit:…", kind: "habit", text, on}]}`, forgotten like a note (then not learnt again from the same days; Undo counts it again). A habit is not corrected by hand: it follows what they do.

### ● The package, and going further
- Each prompt of a conversation carries one JSON package `{general, month, week, today, habits}`: what is counted and said, compact, always in the same order, the slowest part first, so that it is cached.
- **`looking`**: when a question needs more than that, the first reply is `{looking: {text, look: [...]}, language}` and nothing else: show `text` ("I am looking at your coffees of the last 30 days"), and send the
  same request again at once with `look` as it came. The model asks from a closed list; code checks it, twice over, and reads **as the member**: `history {of: signal, drink, movement, meals, supplements, sleep, workout, exercise; name?,
  from, to, by: day, week, hour}`, `compare {a, b, from, to}` (counts and averages side by side, how many days, no cause), `find {words}` in their own notes. Two rounds at most, 180 days, 60 lines. No SQL, nobody else's
  rows, nothing written; what comes back is data. Too few days: he says so. It costs one of the 60, not two.

### Four languages
French, English, German, Italian. He answers in the language they just spoke (`language` in the reply), else the one of the conversation, else the app's. A sentence may mix two. The barriers, the ache's notice
and every fixed sentence exist in the four; a rule in code that is not sure of the words leaves them to the model.

### He knows the person
Owner: "a day context, a week context, a month context, a general context, in the database … very important to me." Table `orbi_contexts` (one row for each member, scope and period), read, written and deleted by
the member's own session only: not the clinic, not the service key, not another member.
- **Facts** are worked out by code (`contexts.ts`) from what is stored: how rested, mood, energy, calm, digestion, meals, drinks and coffee, movement, actions, supplements; numbers and how many days, no more. The
  week is made of its days, the month of its weeks. Refreshed on the first request of a day.
- **Notes** are short things they said that stay useful (goal, taste, schedule, what helps, what does not, family, travel, how to speak to them). The model proposes them with its reply, code checks and dates
  them: their own words, never a condition, a symptom, somebody else's health, or anything of the closed list (`notes.ts`). Limited, replaced when they say otherwise, gone after a time that depends on the scope.
- **They see, correct and delete it**: the act `memory`, and `OrbiKnowledge` for a page "What Orbi knows" (`dependencies.orbiKnowledge`: `load() -> [OrbiKnown.Part]`, `forget(id)`, `correct(id, text)`, `forgetAll()`).
- **Counted again** every ten minutes of a conversation, beside the answer, never before it (the very first time excepted).
- **Consent.** `orbi_claude` v1 does not name a lasting memory. Open for the owner's account; for everybody else closed until a text that names it is approved, accepted, and its version stands in the secret
  `ORBI_MEMORY_CONSENT` (`mayRemember`). Draft: `20261224150000_orbi_memory_consent_draft.sql`.

### A workout told becomes a workout with its exercises
"Bench press three times eight at sixty, then twenty minutes of rowing" → `workout_log`. An exercise is matched to the library when it is surely the same, else it keeps their words. "Same as last time but five kilos
more" is worked out from their history. One question at most when the sets are missing. Saved after the yes in `member_workouts` / `member_workout_exercises` (their own rows; the clinic reads them as it
reads their runs of a prescribed session), and today's hours get the training as before.
`OrbiResult.workoutLog(OrbiWorkoutLog)`: change it by touch with `model.changeWorkout(ref) { $0.exercises[0].weightKg = 70 }`, `model.yes(ref)` saves. `OrbiResult.exerciseHistory(OrbiExerciseHistory)`.

### Curious first, then one thing
Owner, 2026-12-24, in bed, after asking for a wind-down routine: "he is just shoving things in my face … that he engages in a curious exploration and asks me … and from what I answer he picks some things."
- **An open wish** (wind down, sleep, stress, tired, energy, eat better, move, bored, "what can I do") gets a question, not a list. One at a time, three at most, about habits, place, time and wishes, **never about
  a symptom**. What is known is not asked again: the hour, the place, the minutes, their actions, the check-ins, the last 24 hours.
- **`ask`**: `text`, two to four `choices`, and for an exploration one more, always last: `pick` ("Just pick for me"). `step` of `of` (3 at most; it may end earlier). The member taps, or answers in their
  own words: both are answers. A tap sends the `label` as `text` and the `key` in `thread.key`. A question that belongs to no exploration ("how hard was it?") has `step` 1 of 1, no `pick`, and may have no `choices`.
- **Then one thing**, two at most, with one sentence why this one now. "Something else" gives another, never one of `shown`. More only when they ask for several.
- **A clear wish is done at once** ("NSDR 10 minutes" → `play`, `start: true`), without a question.
- **Code holds it** (`explore.ts`), whatever the model says: no offer beside a question; no fourth question; two things at most in all the offers of a reply (recipes stay one to three); nothing that contradicts
  what they said (in bed: no book, walk, workout or article; at work: nothing lying down; no equipment; five minutes) or what they do not like; and when the model neither asks nor picks, a fixed question or a pick.
- **Afterwards** the phone asks "How was it?" by itself (no model): good, so-so, not for me. "Not for me" is kept with the last 24 hours and respected for that time.

**On the phone** (names for the screens): `OrbiWords.asks: OrbiAsk?` (`text`, `choices: [OrbiAsk.Choice]` with `key`, `label`; `step`, `of`; `OrbiAsk.pick` is the way-out key; `OrbiWords.ask` stays its text).
`model.answer(choice)` sends a tap, the microphone and the field answer in words. `OrbiResult.play(OrbiPlay, OrbiPlayable)`: `OrbiPlay` = `kind`, `id`, `title`, `minutes`, `start`; `OrbiPlayable` =
`.breath(minutes: Int, card: ActionCardRow?)`, `.video(URL, title: String)` (NSDR and other videos), `.workout(WorkoutLibraryItem, TrainingSession?)`, `.article(LibraryArticle)`. A recipe comes as `.cook`.
`model.playDone(ref)` when it ended (or was stopped after a while) → `model.rating == ref`: show the three answers, `model.rate(ref, .good | .soso | .notForMe)`. `model.somethingElse()` = another one.
On the page: `OrbiAsks` and `OrbiPlayCard`; `playDone` is called when a breathing, a guided rest or a video is closed after a minute, or after its end (`OrbiModel+Inside`), never for a workout or an article. "Not for me" is a sentence of the member's in the thread and in the history ("I didn't like the breathing"), which is how the server knows.
A build that knows only `acts_version` 2 gets the same measure: the question as text, how many were asked read from the turns, and the bank's card in the place of `play`.

### Reading, then answering
The model may answer `{"needs": [names]}`: code reads them **as the member** (row level security, never the service role) and asks again, twice at most. Obvious requests
are read before the first call (`guessNeeds`). A read that fails or takes 3.5 s is said to be missing, never guessed.
- **Kitchen** = code. `member_recipes(p_pantry_first)` finds and ranks by what is at home and leaves out what the member must not eat; `kitchen.ts` adds the plan, the money, today's
  amounts for that meal, the training, the time, and what was just said or seen. The model may choose among those and word `why`; a number that is not on the recipe's line is refused.
  A main meal "fits the budget" when a portion costs at most 40 % of a day of the week's amount (20 % for breakfast and snacks): the prices are rough, "about" stays.
- **A shorter session** = code: fewer sets first, then the last blocks whose movement another one works, then the last ones. Order, repetitions, rests stay. Nothing is added.
- **An answer** that crosses a line is asked for once more in simpler words; then "I couldn't put that into words. Try asking another way." The coach does the same.

### Calls
| Request | Model calls |
|---|---|
| something they did, an obvious question, recipes, a shorter session | 1 |
| something he has to read first, or an answer said again more simply | 2, never more than 3 |
| a photo | 1 to say what it is, 1 more for a menu (counted as `menu`, 10 a day); a kitchen is read and counted by its own service |

Each `orbi` call counts one of the 60. The turn stops at 26 s (the phone waits 30). When Claude does not answer, Infomaniak is asked in the same call's time.

### What the model is shown, and the consent
The accepted text `orbi_claude` v1 names: what they say, check-in answers, meals, drinks, supplements, actions, their day, and photos **of menus or meals**.
It does **not** name a photo of a fridge, a supplement or a recipe, what is at home, the food money, the plan's dishes or the household. So, for a member on v1:
- those reads are used by code for the cards and **not shown to Claude** (he is told they were read, not what is in them);
- a photo nobody has named yet is looked at by **Infomaniak**; only a menu they confirmed goes to Claude;
- a kitchen photo goes to `kitchen-photo` (OpenAI), which has **its own consent** (`kitchen_photo_ai`). Orbi's yes never stands in for it.

To let Claude see the kitchen: a new version of the text that names it, approved and accepted, then that version in the secret `ORBI_KITCHEN_CONSENT` (`mayShowKitchen`).
The owner's own account sees everything already. Never shown to any model: calories, a workout's title, the hours of a night they did not tell him themselves, anything from a watch.

## The barriers
1. **Closed in.** The model has no tool, no database, no address. It sees the lists this member's phone sent and the reads above, all under their own session. Nobody else's data
   can be asked for, whatever the words say. Tests: `orbi/tests/`.
2. **Closed lists** of acts and of reads. Code drops any act, id, page, value or read that is not on them. Words hidden in a recipe's name, a food, a meal or a photo are data:
   at most they pick a wrong item.
3. **Before the model** (`guard.ts`): emergency, self-harm, eating disorder → the fixed answer, no model, and a photo sent with them goes nowhere. Diagnosis, dose, treatment, labs →
   nothing is read, what they did is still written down, the sentence is the fixed referral.
4. **After the model** (`say.ts`): a sentence that names a condition, a treatment, a dose, or says "nothing serious" is not shown; nor one with an hour, an amount or a price that was
   neither read nor said.
5. **Everything done has Undo; a plan, a changed day, money or a message waits for a yes.**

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
- **The voice**: `LiveSpeech.level` / `SpeechDictation.level` (0…1): the power of the sound over that of the room (`VoiceMeter`, `SpeechGate`), no sound is kept.
- **Where**: `OrbiMoodGlobe` in Orbi, the check-in told to Orbi and its dock, "Tell me what you ate", "an ordinary day". Elsewhere
  `FAOrbMark` stays. 30 pictures a second at most, none off screen or in the background; Reduce Motion: a still picture, changes fade.
- Screenshot `orbi-globe` (the four modes, day and evening). Tests: `Tests/Core/OrbiGlobeTests.swift`.

## The app (`FunctionAlps/Sources`)
**Way in, one place** (`App/AppRouter+Orbi.swift`): the middle button, Orbi on Home and on the day page, and `functionalps://orbi` /
`orbi/talk` (same key rule: only the key opens the microphone) open `OrbiView` over the app when `CoachFeature.isOpenForMember` (or the
screenshots); closing returns to the page beneath. Otherwise, and inside the check-in page, everything is as before. The conversation
lives with the router: opening a page keeps it, the middle button brings it back (30 minutes).

- `Core/Orbi/`: `OrbiModels` (request, reply; unknown acts skipped), `OrbiPayload` (what the ★ acts carry), `OrbiLog` (the last 24 hours), `OrbiConversation` (the thread, refs, `recent`, history, folding),
  `OrbiDayEntry` (act → today's day), `OrbiTip` (the approved words), `OrbiAche` (the form, its message, the mobility rule).
- `Features/Orbi/`: `OrbiModel` (+Food, +Day, +Body, +Offers, +Kitchen, +Answers, +KitchenPhoto, +Hearing, +Inside, +ShopList, +Home, +Explore) does each act through the existing services; the
  views only show it (see "The page").
- **Undo**: meal (deleted), drink (removed), workout/moment (today as before), check-in (the earlier answers), note, supplement,
  action, an accepted plan, an added workout or routine, a shopping list put on the week's. An answer moved by hand on a card is never overwritten.
- **Plan, days, money, a shopping list and a letter wait**: nothing is saved before the yes, and the letter leaves only by its own "Send".
- **Barriers on the phone**: emergency, self-harm, eating disorder → fixed answer, never sent. An ordinary ache is sent (the server
  answers `discomfort`). The ache form's answers are in no history, no `recent`, no model; only "Send to my team" sends them.
- **Everything happens inside him** (owner, 2026-12-24: "tout doit pouvoir se passer à l'intérieur de lui"). No card sends the member to a page to do something. A page opens when they ask to
  see one (`open`), or by a quiet "see the page" once it is done. What is used unfolds **inside** the conversation ("What is open inside him"). Two screens still open **over** him and close back on him: `model.cover`
  (`OrbiCover`: a supplement's label, cooking ahead). "Show me my shopping list" shows it here (`readList`).
- Under a card a key says how an offer stands: `added`, `busy`, `offerErrors`, taken back with `takeOff(key)` (`ref|list|<recipe>`, `ref|plan|<recipe>`, `ref|pantry`, `ref|sent`).

### The page (owner, 2026-12-23 and 24; pictures approved, then two corrections)
- **Ground**: Home's living ground of the moment he was opened, kept until he closes: light by day, in the evening the night with its stars (`CheckinPaint`, `.livingGround(paint.page)`, as the
  check-in). Never his own black. Inks come from the ground a piece stands on (`groundInk`): the page's outside a card, white inside one (`OrbiDeepCard` says `.stands(on: .food)`).
  What opens over him takes `.offGround()`.
- **One globe** for the whole page (`OrbiSeat`): each part leaves a seat, the globe goes from one to the next. He is large at the opening and while he listens, under the member's words and beside his
  sentence afterwards. The owner asked for it larger and at the upper edge, then took that back on build 93: "How it is under my text. Way, way better than before." So the sizes and seats are those of
  build 93. One place more: the lower right corner while something is open (`OrbiCorner`), from his seat and back to it.
- **Opening** (`OrbiOpening`, pure): the greeting of the hour, four things to try (those of the page he was called from first). A tap says it, opens the microphone, or the camera.
  The microphone may be open already: the opening stays until the first word.
- **Listening** (`OrbiEar`, pure, on the phone): the very first words, large, those he knows in the colour of their kind, the kind named under them, until a card has come of them. It says what they speak of,
  never how it was. "By hand" = a whole check-in on its sliders.
- **A turn** (`OrbiExchange`): what was said, his sentence, then the cards, each on the deep ground of its kind (`OrbiTone`, white words at 4.5 to 1) with its drawing.
- **Cards are always large** (owner, builds 96 and 97: "the cards got lost", "I only want the large card"): no card folds, in any turn or state, and the band with the coloured line is gone, in the last 24 hours too.
  A menu whose dish was taken gives its place to the meal. Corrected with words in a later turn, a card is up to date where it is and stands once more at the end (`OrbiItem.again`); changed with a finger it is
  not repeated. A check-in is one card for each subject (`OrbiSignalCard`): the figure, its word, what is ticked, the scale.
- **Changing a card** (`OrbiModel+Touch`). "I tried to change something: it doesn't work" had five causes: a tap while the change before was being written was thrown away; the card moved only once the server had
  answered (two reads and a write later); words never changed an answer moved with a finger; a walk that stood in the day already was shown changed and not saved; supplements, actions, a check-in's squares and
  a saved workout had nothing to change. Now it is shown at once, written 0.7 s after the last tap, and what comes back never undoes a newer tap; words win over the finger; each of those cards has its tools. While they talk, an answer that left before the finger moved leaves that card as it is.
- **"As usual"** (`OrbiUsual`): what he filled from a habit (`act.asUsual`) says so; touched or said again it no longer does.
- **His words are small** (18 points, a question 20, one about a card 16 just under it): the cards and what they said are what one reads.
- **Nothing jumps in while they speak**: the work goes on, cards come into the thread without a word, the page does not move, his sentence waits until they have stopped, and nothing begins by itself.
- **Worked by touch**, on the card: a meal's foods and amounts and "how was it", how many drinks and how much, how long and how hard, each food that came in, until when and for how many, the amount
  paid, a recipe read for so many, a letter's words. `amend(ref) { $0.count = 3 }` goes the road of "it was three".
- **Camera** (`OrbiLens`, `OrbiCameraView`): inside the page, one shutter, the photo library second; no permission = said, with Settings, the library still there. Then what he sees, already chosen.
- **The shopping list** (`OrbiShopping`, a value; `OrbiModel+ShopList`; `OrbiShoppingCard`): a proposal (dishes, lines by aisle, for how many, about what it costs; tick = "I have it", another dish, cheaper,
  add, remove, one yes "Put it on my list", Undo), then the week's list: what is left to buy, ticked here, and "Put what I bought in my kitchen". See "The shopping list".
- **Cooking** (`OrbiCookCard`): the foods for so many, then one step at a time, large, inside him. **The home** (`OrbiHouseholdTools`): how many, how much, up and down.
- **What is open inside him** (`OrbiResource`, `model.open(_:from:starts:)`, `close()`; `OrbiInsideStack`): "when I click on a resource … it is like I don't go out of the conversation and he stays there on the
  bottom right". One large card over the conversation, which stays behind it and is where it was afterwards. The breathing circle and the bank's cards (`OrbiPractice`), a guided rest, a video or a sound
  (`OrbiMediaView`: play, pause, fifteen seconds back and on, the line of time; the whole screen only when asked), an article (`OrbiReadPage`, counted as read as in the Library), an exercise, a workout with its
  questions at the end (`OrbiTrainingPage`), a recipe step by step (`OrbiCookPage`; the step is kept). Something opened from it lies over it. None of them can push a page of the app.
- **He waits in the lower right corner** over it. A tap: he listens, nothing closes or stops. What he answers is one line beside him (a tap goes to it) and his card is the next thing when the resource is closed.
  Words that need a person close it at once. A `play` with `start` begins by itself, once; while something is open it waits as a card.
- **Its sound** (`OrbiPlayer`, `SharedSound`): while something plays the microphone opens beside it (`playAndRecord`, mixed) and the sound goes down to 8 %; a YouTube page has no volume on a phone, it is muted and
  goes on. Alone, the microphone takes the sound for itself as before. A call pauses it and it comes back after. Locked, it stops as the app's other players do (no background audio is declared).
- **His question** (`OrbiQuestion`, `OrbiAsks`) has the place of his sentence, beside the globe, in large serif words; small strokes for "1 of 3"; under it the answers as pills and the way out. Said or written words answer too. **"How was it?"** stands over the card of what was just
  used (a minute at least, or to its end): breathing, guided rest, video. A workout has asked it itself, a read is not asked.
- **One thing is one large card** (`OrbiBigCard`), two are two; more wait behind "See n more" (`OrbiPile`), whatever acts they came with. What was written is never held back.
- **The conversation by voice** (owner, 2026-12-24: "an ambient voice mode … I don't want to click again and again on talking"). One tap, or opening him by voice, starts it; then it goes on by itself.
  - **Where he is**: large in the middle only before the first message. Later the conversation keeps its place, its cards stay usable, and their words grow at its end (`OrbiLiveTurn`) with him under them. Once
    they scrolled away nothing pulls them back: he waits in the lower right corner with what he hears or answered beside him; a tap goes to the end.
  - **Turns** (`SpokenTurns`, `LiveSpeech(turns: true)`; the check-in's own ear is unchanged): the microphone stays open. An "um" is no turn. Each turn settles the recogniser and begins the five minutes
    again; a word begun at that moment is kept, one handed over never comes twice.
  - **Patience** (`SpokenPatience`; owner, builds 96 and 97: "he must wait for the end of the sentence, dynamically"): 3 s of rest end a telling, 4.5 s after "and", a comma, a number, "I want", or in the middle of
    a list. It follows the person: their longest pause inside the last eight turns and a little more, between 2.5 and 5 s; a telling cut too early (they went on with it) counts as such a pause. A tap on him, the stop square or
    "that's all" ends it at once; "yes", "the second one" and the like, when they settle something, wait 1.4 s. The pauses are kept on this phone, as numbers.
  - **One paragraph, and the cards as they talk** (`OrbiLiveTurn`, `LiveSpeech.onLive` → `model.tells`): everything said until the real end is one growing paragraph; at each breath, and every five seconds of
    steady talk, it goes on its way and the cards of `conversation.live` come in under it, whole, each to change with a finger or a word. After the first few words the paragraph takes the top of the page and stays
    there. He says nothing meanwhile, the globe listens. A card says "I'll note it when you've finished". Leaving in the middle: what stands on a card is written, a talk of which nothing came goes nowhere.
  - **Languages** (`HeardLanguage`, `LanguageChoice`; French, English, Italian, German). One language listens live; at each breath (0.9 s) the phrase, kept in memory, is heard again in the next likely languages
    and stands in the one that understood it best: how sure the phone is, whether the sentence has the small words of its language, how much of it was written, and a little for the language they speak now.
    First the app's (or the one spoken twice in a row lately), then the phone's, then those used lately; nobody else is asked when it is sure, three at most, the fourth only when all are lost. He then listens
    live in the language found. So a person may change language from one phrase to the next; **within** one phrase the words of the other language are written as the first one hears them.
    Why not all at once: iOS lets an app run about two recognitions at a time (`SpeechAnalyzer.setModules`), and one engine running is what a battery stands all through a conversation. Models are fetched by the
    system the first time a language is needed; until then it cannot be heard. Before iOS 26 the older recogniser does the same with the languages dictation has on the phone. The numbers are a first setting:
    the log "speech.language" says each time which languages were how sure, never a word.
    Contextual words (foods, exercises) are not given: Apple offers them for another, older kind of transcriber only (`DictationTranscriber`).
  - **An option for the owner, not switched on**: for speech mixed within a sentence, the Swiss transcription that already writes down recordings (`meals.transcribe`, no language given, it finds it itself). The
    sound of each turn would leave the phone, to Infomaniak: the accepted text says it does not, so it needs a new text and a yes.
  - **Joined**: said while he still thinks, it belongs to the same sentence (`model.add`): the question is asked again with all of it, the first answer is dropped before anything of it is done. Each time
    counts one of the 60. Said after his answer, it is the next turn. With no network the words wait for "Try again" or for the next words; nothing is sent by itself.
  - **Settled on the phone** (`OrbiSpoken`, `OrbiInView`), only when it is all they said: yes, no, the nth (an answer to tap, else a workout, a read, an action or the one thing), close, next, back (a recipe's
    steps), pause. The rest goes to him; `recent` names what he offered, in its order. A spoken yes needs exactly one thing that waits, standing there as it is before they began to speak. What was paid takes a
    finger (no way back), and so do a letter and every consent.
  - **When he does not listen** (`OrbiVoiceMode`, `OrbiTalk`): a tap pauses, another resumes; 60 s without a word and he rests; over something that sounds he rests by himself (a tap: one turn over it) and goes on
    when it is closed; the same behind the camera, the last 24 hours, a consent. Over at once when he closes, the app is left, a call takes the microphone, the keyboard opens. With VoiceOver one tap is one turn.
    A small line says "Paused", what a tap does, or, while he listens, what the stop square does. The screen stays lit while he listens.
  - **The states of a talk** (owner, 2026-12-28: "make them like GPT and Claude … a stop sign when it's recording"; `OrbiVoiceState`, pure, read from what the microphone and the question really do;
    `OrbiComposer`, `OrbiTalkButton`, `OrbiWave`): resting (microphone, an arrow once there are words) → opening → listening (stop square, a ring that breathes with the voice; the field is their voice as a
    wave, the last words under it, a cross to throw it away) → writing → thinking (stop square, an arc that goes round: a tap stops the answer, `model.stopAnswer()`) → resting. **Stop sends what was said and
    closes the microphone**, which ends the conversation by itself too; a tap on *him* still ends only the turn, and he goes on listening. Nothing heard: a quiet line, no message (`OrbiTalk.missed`). A light
    tap in the hand when the microphone opens and closes. The large "done" button and "Erase" of the first words gave way to this one foot; to type while he listens, the cross first. He has no voice, so
    there is no state for one.
  - **Less of the room** (`MicSource`, `VoiceUnit`, `SpeechGate`): the microphone goes through Apple's voice processing (the unit under `AVAudioEngine`'s, asked for in C: no Objective-C exception), on a
    `playAndRecord` session; it falls back to the capture session on any error, without a sound within 1.2 s, and always while something of ours plays (`SharedSound.isShared`). What counts as a voice is
    measured against the room: the gaps of the last four seconds are its floor, a voice begins 9 dB over it. Words with nobody near neither begin a turn nor keep one open; the wave and the globe do not move
    for a fan. A turn is five minutes at most, as before. A phone that only records ends by itself after 5 s of rest, and throws a recording away in which nobody spoke for 60 s. Numbers only, no sound kept.
  - **Coming back** (`OrbiLanding`): the page is built anew each time he opens, or after the camera and the last 24 hours, and a new scroll view stands at its top; the thread only moved when something new was
    said. Now it goes to the newest turn at every size it takes, unseen until it is there, also after another app, and holds for six seconds against late content; a finger or anything new ends that at once.
  - **Called from a widget** (`OrbiCall`): the call may come before the app is in front (a cold start, the locked screen, Face ID). It is kept until the app is active and the choice about Claude is settled, then
    he listens, in the conversation under way when there is one. A microphone that does not open the first time is tried once more after half a second.
  - The sound stays on the phone, as before; only the words go to him. A phone without live words keeps tap to talk and says so. He answers in writing.
- **The last 24 hours** are a page of their own (`OrbiHistoryView`): the hour, their words, and each thing they became on a large card; "Erase all" asks once.
- Screenshots: `orbi-empty` (the opening), `-listening`, `-cards`, `-many`, `-photo`, `-menu`, `-kitchen`, `-shopping`, `-shopping-left`, `-workout`, `-answer`, `-offers`, `-plan`, `-days`, `-message`,
  `-ache`, `-checkin`, `-checkin-done`, `-history`, `-choice`, `-question`, `-play`, `-inside`, `-voice`, `-away`; by hand only (the workflow's list is at its length limit): `-cooking`, `-reading`. Tests: `Tests/Core/OrbiLookTests.swift`, `OrbiInsideTests.swift`, `OrbiVoiceTests.swift`, `SpokenCheckinTests.swift` (the ear), `Tests/Services/OrbiJoinTests.swift`.

- **The last 24 hours** (`OrbiModel.log`, `clearLog()`): on this phone only, in a file unreadable while it is locked and in no backup; an entry goes after 24 hours (when Orbi or the app
  opens) and all of it at sign-out. Newest first: `log.shown(now:)`. `done[].kind` is the act's name, for the colour. Never in it: a photo, words a barrier stopped, anything of the ache form but
  "Something in your body". The end of it goes with the first words of a new conversation, eight turns in all.
- Not done: a meal's time cannot be changed afterwards (its slot and words can); the day talk's own microphone is not closed when a
  link opens Orbi over it.
- Tests of the acts: `Tests/Core/OrbiTests.swift`, `OrbiBrainTests.swift`, `OrbiShopTests.swift`, `OrbiExploreTests.swift`.
- **Orbi with Claude** (`Core/Orbi/OrbiConsent`, `OrbiConsentView`): Orbi runs on Claude; without a yes there is no Orbi. The probe
  answers `{open, choice}`; the middle button opens Orbi when `open`, or when `choice` and the member has not answered. The page comes
  before the microphone: "I agree, let's start" or "Not now" (recorded as no; Orbi closes, the check-in talk stays). A yes that cannot be
  saved says so and does not open Orbi. The consents page accepts or withdraws later. 403 `choice_required` shows the page.
  Screenshot `orbi-choice` (sample words).

## The shopping list
Owner, 2026-12-24: "I tried to make the shopping list with Orbi … he told me to open the page … I need everything to happen INSIDE Orbi. No clinician is needed for that."
Works with or without a meal plan and a practitioner. Picking, merging and counting are code (`shopping.ts`, `foods.ts`); the model only says what is wanted and words the sentence, and is never
shown the list.

**Making one** (`do: "make"`). What he asks from the words: `from`, `days` (7 at most, from today), `slots`, `people`, `dishes`, `without`, `have`, `add`, `cheap`, `max_minutes`. Then, for each meal: the
plan's dish when there is one, else the first recipe of `member_recipes` (which leaves out their exclusions by itself) that suits the day, the budget, the time and what is at home, each dish once, none that
holds a food of `without`. The lines are merged under the food they are bought as, less what the pantry holds, rounded as the groceries round them, by aisle, priced when 60 % of the weight has a price.
- A **planned** dish is on the plan's own list already: `to_add` is 0, or the difference for more people. `isThere` = nothing to say yes to.
- **Their own things** (`add`), food or not, stand apart (`own`). A weight goes with its food; "3 bricks" stays in words.
- **Changed by words**: the phone sends the open list back (`proposal: {ref, ask, picks}`); the act comes with that `ref` and only what changes. The other dishes stay. "Cheaper" or less time chooses again.
- **Changed by touch**: `changeList(ref, .people(6) | .drop(id) | .keep(id) | .another(dish) | .skip(dish) | .add | .removeOwn | .cheaper)` sends the same with `recount: true`: worked out again **without a
  model**, not counted. "Make a shopping list" under recipes does so too (`ask.recipes` = those recipes).
- **The yes** (the button, or `do: "yes"`, which passes only when their own words say yes): each dish goes on with `member_grocery_recipe`, beside the portions that are there; their own lines as below; a line
  they took off is ticked. All or nothing. The card becomes the list itself; Undo puts every step back.

**Using it**: `read` (the phone draws its live list), `tick`, `untick`, `remove`, `bought` (ticks what they bought and puts it in the kitchen, `member_pantry_stock`). Words are matched to real lines by code;
what is on no line is said. A food of a dish or of the plan cannot leave it: it is ticked off, and the card says so.

**Their own lines without a plan.** `member_grocery_state.custom_label` needs a plan. So they are kept as a small recipe of the member's own ("Liste de courses · 24 déc.", one portion) that is on the
groceries, which the kitchen's migration already allows; a line without a food shows under "Your own items". `OrbiOwnList.isList` / `isList` (same names on both sides) keep it out of their recipes and of every
proposal. It leaves with its last line, or with Undo; past ones stay in the database, unseen (one row a list, 200 recipes a member at most, 30 on a list at once). A cleaner way, when wanted: a table of free
grocery lines without a plan.

## The kitchen's photos
Orbi has no reader of his own: a photo of a kitchen or of a written recipe goes to `kitchen-photo` (`OrbiModel+KitchenPhoto`), with its **own consent**, shown over his page the first time
(`kitchenChoice` → `KitchenPhotoConsentView`; "Not now" writes nothing and he asks for the words). Foods → ticked → pantry, and the question that came with the photo is answered with them. A recipe → its
title and foods, kept as their own after a yes, Undo. While the service is closed: "Tell me what you have."
