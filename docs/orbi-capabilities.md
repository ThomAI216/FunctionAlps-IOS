# What Orbi can do, section by section

Owner, 2026-12-23: "look at what is in my fridge, and according to the meal plan and the budget find me recipes … he just has to be able to use them intelligently."
This is the map the brain is built on. The contract of each act is in `docs/orbi.md`; the 89 sentences it is measured with, and the small dialogues in `explore.test.ts` are in
`supabase/functions/orbi/tests/sentences.ts`. **Yes** = done inside Orbi. **Page** = it stays a page, with why. **No** = missing, with why.
The rule (owner, 2026-12-24): everything a member may do alone happens inside him; a page opens only for somebody who asks to see it.

Reads = the closed list he may ask for (`orbi/reads.ts`): `day week meals targets drinks checkins workouts supplements pantry budget plan household recipes`.
Lists = what the phone sends with every request: drinks, actions, supplements, workouts, exercises, articles, action bank, check-in questions.

## By section

### Check-in and how they feel
| A member can | Orbi | Needs | Missing |
|---|---|---|---|
| answer the morning or daily check-in, yesterday's too | Yes, `checkin` | the check-in's questions (list) | |
| write today's note | Yes, `note` | | |
| tell a pain | Yes, `discomfort`: the app's fixed form, no model | | a person answers |
| see the last days | Yes, in an `answer` | `checkins` | a watch's figures are never read: they go to no model |
| gut check-in | Yes, `checkin`: its questions are among the check-in's | the check-in's questions (list) | |

### Meals and drinks
| A member can | Orbi | Needs | Missing |
|---|---|---|---|
| log a meal in words | Yes, `meal` | | a meal's hour cannot be changed afterwards |
| log a meal by photo | Yes, `seen` meal → the ordinary analysis | | |
| log a drink | Yes, `drink`; one that is not in the catalogue under its own name | drinks (list) | its caffeine and sugar are then not known |
| ask for a figure (protein, a nutrient, calories) | Yes, `question`: the coach and its cards | | |
| ask what is missing today | Yes, `answer`, and `kitchen` to fill it | `meals targets day` | |
| correct foods or grams of a meal of today | Yes, `meal_fix` in words (or `meal` with its `ref`); by touch on its card | `meals` | an earlier day's meal: its own page |
| say how a meal sat | Yes, by touch on its card | | not in words yet |

### The kitchen
| A member can | Orbi | Needs | Missing |
|---|---|---|---|
| say what is at home and get recipes | Yes, `kitchen` | his own reads: recipes, pantry, plan, budget, day, household | recipes are searched by title and tag, not by one ingredient |
| photograph the fridge | Yes: `seen`, then the kitchen's own service reads it, with its own consent, asked over his page | | closed until the owner approves its text. "I have eggs, spinach and rice" does the same |
| put foods in, take finished ones out | Yes, `pantry`, with Undo | `pantry` | amounts already merged without a weight cannot be put back |
| put a recipe's missing foods on the list | Yes, a tap under `kitchen` | | |
| make a shopping list for a day, some days, a dish, so many people, cheaper, without a food | Yes, `shopping`, changed by words or touch, one yes, Undo | pantry, plan, budget, day, household, by code | meals further than six days ahead |
| put something on the list, food or not | Yes, `groceries`, with Undo, with or without a plan | | |
| read the list, tick, take off, put the shopping away | Yes, `shopping` | the list, by code | a food of a dish or of the plan is ticked off, it cannot leave the dish |
| follow a recipe step by step | Yes, `cook` | plan | |
| say what was paid | Yes, `spent`, after a yes | | no way back afterwards: no service removes a price |
| say what was cooked, portions kept | No | | the service exists (`member_pantry_cooked`) and has no way back: to decide |
| photograph a written recipe | Yes: `seen`, read by the same service, kept as their own after a yes | | same consent as the fridge |
| read a restaurant menu | Yes, `seen` → `menu`: two or three dishes | the day, what they avoid | what was already eaten today does not weigh in yet |

### The meal plan and the week
| A member can | Orbi | Needs | Missing |
|---|---|---|---|
| put a found recipe in the plan | Yes, a tap under `kitchen`, with Undo; only what the plan's own swap list allows | `plan` | |
| see tonight's planned meal | Yes, `answer` or `question` | `plan` | |
| cook ahead | Yes, `recipes` with `prep` → the cooking page | | |
| change today or the usual week | Yes, `plan`, after a yes | | |
| guests, a trip, eating out, a late meeting, no time, a bad night | Yes, `day_change` over one or several dates, after a yes, with Undo | | |
| household, time to cook, budget amount | Yes, `household`, with Undo | | |
| kitchen at work, usual hours, last coffee | Yes, `plan` for the usual week, after a yes | | |
| calorie and macro targets | Page | | they belong to the practitioner's side too: never his |

### Training
| A member can | Orbi | Needs | Missing |
|---|---|---|---|
| tell a workout or a quiet moment | Yes, `workout`, `moment` | | not linked to the planned session: the player ticks that one |
| tell a workout with its exercises, correct it by words or touch | Yes, `workout_log`: matched to the library when it is surely the same, "as last time, five kilos more" from their own history | exercises, their history, by code | sets of a superset or a circuit are listed one after the other |
| ask what they lifted last time | Yes, `exercise_history`; a page for each exercise from Workouts | their own workouts | |
| do today's session in less time | Yes, `workout_short`: its own exercises, fewer sets | the session, by code | |
| find a workout or exercises | Yes, `show_workouts`, `show_exercises` | lists | |
| add a workout to today | Yes, a tap | | |
| move or cancel a session of the practice | No | | the practice's calendar: `message` |

### Actions, trends, supplements
| A member can | Orbi | Needs | Missing |
|---|---|---|---|
| tick an action | Yes, `action` | actions (list) | |
| add a small habit | Yes, `suggest_actions` and a tap | bank (list) | |
| track questionnaires, evening focus | Page | | a validated questionnaire is answered question by question, in its own words and order: neither guessed from speech nor reworded |
| understand a signal, a curve | Page; a general question gets an `answer` | `checkins` | he does not read Trends' patterns: only the practitioner's shared ones may be shown, to decide |
| tick a supplement | Yes, `supplement` | supplements (list) | |
| add one from its label | `seen` supplement → its page, which reads the label on the phone | | the page takes its own photos |
| ask what to take, how much | **Never** | | the referral |

### What he knows, and looking back
| A member can | Orbi | Needs | Missing |
|---|---|---|---|
| see their cards appear while they talk, correct them on the way | Yes, `mode: "live"`; written only at the end | their lists, habits | an ache and a plan wait for the end |
| say it vaguely ("a coffee", "my walk") | Yes, filled from what is usual for them, marked `as_usual` | habits, counted by code | needs five times in three weeks |
| ask what he knows, correct it, forget it, all of it | Yes, `memory` | their own rows, nobody else's | closed for members until a text that names it is approved |
| ask about their own weeks ("do I rest worse after a late coffee?") | Yes, `history`, `compare`, `find`: counts and averages with the number of days, never a cause | six months of their own logs | a watch's figures, weights and lab values are not in it |
| have everything said again | Yes, `recap`, by itself after a rest | | |

### Library, messages, documents, settings
| A member can | Orbi | Needs | Missing |
|---|---|---|---|
| find something to read | Yes, `show_articles`, or beside an `answer` | articles (list, unlocked ones) | episodes of the Show |
| write to the team | Yes, `message`: read it, change it, send it | | sending has no way back, so it always takes a tap |
| read a document, a lab result, an invoice | Page | | **never** read or explained by him |
| pay, see a subscription | Page | | money that leaves goes through its own screens |
| consents, legal texts | Page | | a consent is given on its own words, never in a conversation (the two he needs himself are asked over his page) |
| notifications, wearables, language, account | Page | | permissions of iOS, sign-ins at the vendor, and settings nobody wants changed by a misheard word |

## Putting it together
What is said → what is read (by code, before the first call when it is obvious) → the acts, in order → the cards.

| Said | Read | Acts | Cards |
|---|---|---|---|
| "What's in my fridge, with my plan and my budget?" | recipes (pantry, plan, budget, day, household inside) | `kitchen` | one to three recipes: used, missing, price, minutes, why · Add to my list · Put it in my plan |
| Photo of the fridge, "what can I make tonight?" | the kitchen's service, then recipes | `seen` → the foods to tick → `kitchen` | the foods · the recipes |
| "I have eggs, spinach and rice" | recipes | `kitchen` with what was named | the same |
| "I slept badly and I have my session tonight" | day, workouts | `checkin`, `workout_short` or `day_change`, `kitchen` | sleep · the shorter session · an easy dinner |
| Photo of a menu | the day, what they avoid | `seen` → `menu` → `meal` when they choose | the dishes, why, the whole card |
| "I'm away five days next week" | week | `day_change`, and a `message` when sessions need adapting | the dates, yes or no · the letter |
| "Six of us on Saturday" | week, recipes | `day_change` (guests), `kitchen` for six | the date · recipes in six portions |
| "Leftover chicken and courgettes" | recipes | `kitchen` with both, `pantry` if they want it noted | recipes |
| "Training at seven, what do I eat after?" | recipes, day | `kitchen` dinner | recipes "good after your session" |
| "What is missing today?" | meals, targets, day | `answer`, `kitchen` | two sentences · recipes |
| "I only have 20 minutes" | day, workouts | on the Food page `kitchen` in 20 min, elsewhere `workout_short` | the session or the recipes |
| "Why do I crash at 3 pm?" | day, meals, drinks, checkins | `answer` with the day's hours, an article | the answer · the day's curve · to read |
| "What should I ask my practitioner this week?" | checkins, week | `answer`, `message` | the answer · the letter |
| "Make me a shopping list for tomorrow", "do my groceries tomorrow" | pantry, plan, budget, day | `shopping` make | the dishes, the list by aisle, one yes |
| "No fish", "for six", "add milk and dish soap" | the open list | `shopping` with its `ref` | the same list, changed |
| "What do I still have to buy?" | the list | `shopping` read | what is left, to tick |
| "Nothing to eat tomorrow lunch" | recipes | `kitchen` | recipes, each with its missing foods |
| "The milk is finished" | pantry | `pantry`, `groceries` | taken off · on the list |
| "Out with friends tonight" | | `tips`, maybe `day_change` (eating out) | a few ideas · tonight, yes or no |

**An open wish** ("wind down", "sleep better", "stressed", "bored", "help me eat better") is no line of this table: he asks first, one question at a time with answers to tap, three at most, then offers one thing
that fits what they said, inside the conversation (`play`). `docs/orbi.md`, "Curious first, then one thing".

## What he never does
- **Throw everything that matches at them.** Two things at most, one when it can be one; nothing against what they said (in bed, at work, five minutes, "I don't like breathing").
- **Ask about a symptom.** His questions are about habits, place, time and wishes.
- **Diagnosis, the cause of a symptom, a treatment, a dose, a medicine, "it's nothing serious".** The fixed referral, or the emergency words, before any model.
- **Read or explain a lab result, a document or an invoice.** There is no read for them.
- **Change the practitioner's plan, a target, an exclusion, a prescription or their calendar.** A swap goes through the plan's own list; a shorter session leaves the written one as it is.
- **Delete anything**, or do anything without a way back except what waits for a tap (a message, money).
- **Tell them to eat less, or speak of weight loss.**
- **Anybody else's data.** Every read runs as the member; a child's or a partner's question goes to the team.
- **Send a watch's figures, a workout's title or calories to a model.**
