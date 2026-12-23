# Orbi: the owner's test notes (round 1, build 87, 2026-12-23)

Status: collected, **nothing built yet**. He is still testing and comes back with more; then one round for all of it.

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

**To decide for 5.** Where the 24 hours live. Proposal: on the phone only, encrypted, gone after 24 hours and at sign-out, and the last turns go with
the next question as they do now within one conversation. Across devices would need a table of health conversations on the server.
