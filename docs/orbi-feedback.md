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

## Round 3 (build 93, in bed, 2026-12-24)

| # | What he said | What was done |
|---|---|---|
| 8 | Asked for a wind-down routine, got seven things, some for people who are not in bed: "he is just shoving things in my face"; he wants curious questions first | An open wish gets one question at a time with answers to tap, three at most, then one thing; code holds the measure (`explore.ts`) |
| 9 | A resource opens inside the conversation, nothing leaves it; he stays at the bottom right and can be spoken to | The act `play`: breathing, a guided rest, a video, a workout, a read start on his page, as one large card over the conversation; he waits in the lower right corner, listens while it plays, answers in a line |
| 10 | The globe at the top: bigger, up to the limit at the top, a little higher, so that there is more text and bigger cards | He begins at the edge of the screen, as large as the two buttons allow; the words begin about 100 points higher; one proposal is one large card |

## Round 2 (his iPhone, at night, 2026-12-24)

| # | What he said | What was done |
|---|---|---|
| 6 | The background is all black; he wants the homepage's, the starry night that moves and shines a little | Orbi stands on Home's living ground of the moment, light by day |
| 7 | "Do my groceries tomorrow" only offered a page, which did nothing: everything has to happen inside Orbi | Cards worked by touch; what needs a screen opens over him; the act `shopping` makes, changes, reads, ticks and puts away the list on his page, without a meal plan; a page or an unrelated action never stands in for it (`inside.ts`, tested) |
