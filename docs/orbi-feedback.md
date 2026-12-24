# Orbi: the owner's test notes (round 1, build 87, 2026-12-23)

Status, 2026-12-24: all five are built, with their screens (`docs/orbi.md`, "The page").

| # | What he said | What it needs |
|---|---|---|
| 1 | The cards lack colour | Each card on the deep ground of its kind, as on "Your day" (meal green, drink, workout orange, sleep violet, check-in signal colours, plan blue), white fine drawing |
| 2 | Undo is good | Keep |
| 3 | No disclaimer all the time | "I can only talk about food and your targets, and I couldn't answer that one well. Your practitioner can, in Messages." is odd and must go |
| 4 | Send a photo directly from Orbi | A camera beside the text field from the first moment, before anything is said; meal, menu or supplement recognised by itself |
| 5 | A small history of the day's conversations | The last 24 hours kept and shown when Orbi opens, for continuity, for the member and for Orbi |

**Cause of 3.** Orbi hands every question to `nutrition-coach`, which only knows food. That sentence is its `FALLBACK` (`coach.ts`), shown whenever its
own word check (`guard.ts`, `postcheckHit`) refuses the answer, whatever the question was. Way out: Orbi answers general questions himself from
the member's day; the coach stays for food; a refused answer is asked once more in simpler words before anything fixed is said; the fixed
referral only for a real medical question; emergencies unchanged.

**5, as built.** Where the 24 hours live: on the phone only, encrypted, gone after 24 hours and at sign-out, and the last turns go with
the next question as they do now within one conversation. Across devices would need a table of health conversations on the server.

## Round 5 (build 97, 2026-12-24)

| # | What he said | What was done on the page and in the ear |
|---|---|---|
| 19 | He answers too fast; he must wait for the end of the sentence, dynamically | 3 s, 4.5 s when the sentence or a list is open, learning the person's pauses; a tap or "that's all" ends it |
| 20 | While I talk the cards must appear, without an answer, my text one paragraph above | The paragraph goes at each breath, the cards come and change live under it; his line and one question only at the end |
| 21 | The small band with a coloured line: I only want the large card | Gone everywhere |
| 22 | I tried to change something on a card: it doesn't work | Five causes, all mended: `docs/orbi.md`, "Changing a card" |
| 23 | His text a bit smaller; a question small, in the card or just under it | 18 and 20 points; a question about a card stands under it, 16 points |
| 24 | He should learn: espresso in the morning, my walk of 15 minutes | "As usual" beside what he filled in by himself |

## Round 4 (build 96, a morning with the voice mode, 2026-12-24): "very good, he works very well"

| # | What he said | What was done on the page and in the ear |
|---|---|---|
| 13 | He detects the language badly; French, English, Italian, German; people are bilingual | Each phrase is heard again in the likely languages, on the phone, and stands in the one that understood it best |
| 14 | A bit too fast after I have finished something | 2.6 s instead of 1.4, 4 s for an unfinished sentence, and as long as this person pauses |
| 15 | The cards got lost: they should stay complete, unfolded | What was written down never folds; a corrected card is shown again whole |
| 16 | After a while a small summary, all the cards one after the other | The act `recap`: "Your morning", the cards themselves on glass |
| 17 | A workout I tell him, with all its exercises | The card of `workout_log`: each exercise with its sets, repetitions and weight, changed with a finger or with words, one yes |
| 18 | A context of the day, the week, the month and in general | "What Orbi knows", as a card and as a page from Profile: every line to correct or delete |

## Round 3 (build 93, in bed, 2026-12-24)

| # | What he said | What was done |
|---|---|---|
| 8 | Asked for a wind-down routine, got seven things, some for people who are not in bed: "he is just shoving things in my face"; he wants curious questions first | An open wish gets one question at a time with answers to tap, three at most, then one thing; code holds the measure (`explore.ts`) |
| 9 | A resource opens inside the conversation, nothing leaves it; he stays at the bottom right and can be spoken to | The act `play`: breathing, a guided rest, a video, a workout, a read start on his page, as one large card over the conversation; he waits in the lower right corner, listens while it plays, answers in a line |
| 10 | The globe at the top: bigger and higher; then, on build 93: "way better than before, don't mind that I said bigger and more at the top" | The conversation, the opening and the listening stay exactly as in build 93; one proposal is one large card |
| 11 | Talking again brought the large globe back to the middle: he should listen inside the conversation, the words appear there, one can scroll meanwhile | Large only before the first message; then the words grow at the end with him under them; scrolled away, he waits in the corner |
| 12 | A voice mode as in GPT or Claude: "I don't want to click again and again on talking" | One tap starts it, rests cut it into turns, he listens again by himself; "the second", "yes", "next step" work by voice; it pauses with a tap, a minute of silence, or something that sounds |

## Round 2 (his iPhone, at night, 2026-12-24)

| # | What he said | What was done |
|---|---|---|
| 6 | The background is all black; he wants the homepage's, the starry night that moves and shines a little | Orbi stands on Home's living ground of the moment, light by day |
| 7 | "Do my groceries tomorrow" only offered a page, which did nothing: everything has to happen inside Orbi | Cards worked by touch; what needs a screen opens over him; the act `shopping` makes, changes, reads, ticks and puts away the list on his page, without a meal plan; a page or an unrelated action never stands in for it (`inside.ts`, tested) |
