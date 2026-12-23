# Orbi everywhere

Owner, 2026-12-23: "il faut qu'il soit complètement ambiant tout le temps … capter l'intention et capter la feature qu'il doit faire …
faire toutes les actions et tout remplir dans l'application." One Orbi, opened from the middle of the bar or anywhere else. The member
talks or types; each thing they said is done at once and becomes a large card in the conversation, with Undo.

**Open only for the owner's account** (secret `ORBI_ANTHROPIC_USER_IDS`). For everybody else the middle button keeps the check-in talk.
Before opening it to members: a daily limit (`member_ai_take` has no `orbi` feature yet), the consent text, and the clinical team's look at
the sentences Orbi writes himself.

## `supabase/functions/orbi`
Request (snake_case): `{text, locale, time_zone, page, menu, history: [{role: "member"|"orbi", text}], drinks: [{id, name}],
actions: [{id, name}], supplements: [{id, name}], recent: [{ref, type, about}]}`. `menu` = the check-in's (`checkin-extract`).
`recent` = the acts already done in this conversation, under the phone's own refs.
Reply: `{say, ask, acts, fixed}`. `fixed` = `{kind: "emergency"|"referral", answer}` and nothing else (words that need a person; no model).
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

`ref` on an act = it completes the one already done ("it was hard" → `{type: "workout", ref, effort: "hard"}`); the phone changes that card.
The model never writes: it sorts and copies, `orbi.ts` checks every value against what the phone offered, the phone acts as the member.
There is no act for a dose, a treatment, a diagnosis, the practitioner's plan or a deletion.
