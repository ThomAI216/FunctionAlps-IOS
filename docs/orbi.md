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

## `supabase/functions/orbi`
`input` (bounds, closed lists) · `prompt` · `acts` (checks each act) · `reads` (the closed reads) · `kitchen`, `workout` (the picking, code only) · `fill`
(completes an act from the member's data) · `photo` · `say` (what a sentence must pass) · `orbi` (the turn).

**Request** (snake_case): `{text, locale, time_zone, page, menu, history: [{role: "member"|"orbi", text}], drinks: [{id, name}], actions, supplements, workouts, exercises,
articles, bank (same shape, at most 120 each), recent: [{ref, type, about}], acts_version: 2, image?, photo_of?, kitchen_seen?}`.
- `menu` = the check-in's (`checkin-extract`). `recent` = the acts already done in this conversation, under the phone's own refs.
- `acts_version` 2 = this build knows the acts marked ★. Without it the nearest older act comes instead (`kitchen` → `recipes`), and an answer inside `say`.
- `image` = a JPEG in base64, 6 MB at most; `text` may then be empty. `photo_of: "menu"` = the member said it is a menu: it is read. Else Orbi only says what it is.
- `kitchen_seen: [{name, food_item_id?}]` = foods the kitchen's service read on a photo: they count as being at home for this question.

**Reply**: `{say, ask, acts, fixed, referral, looked}`. `referral` true = they asked for a diagnosis, a dose, a treatment or a reading: `say` is the fixed
sentence, the phone adds "Write to your practitioner", and no answer, recipe or exercise comes with it. `fixed` = `{kind: "emergency"|"referral", answer}` and nothing
else (words that need a person; no model). `looked` = what was read for it (names of the reads).
400 `bad_request`, 403 `consent_required`/`choice_required`/`ai_off`, 413 `too_large`, 422 `unreadable`, 429 `daily_limit`, 503 `unavailable`.

| `type` | fields (absent = not said) | the phone does |
|---|---|---|
| `meal` | `slot`, `at`, `words` | logs the meal and analyses it live |
| `drink` | `id`, `ml`, `count`, `at` | logs the drink |
| `workout` | `kind` (strength, endurance, intervals, match, yoga, mobility, walk, snack), `name`, `minutes`, `at`, `effort` | puts it in today |
| `moment` | `kind` (breath, mindful, journal), `minutes`, `at` | puts it in today |
| `checkin` | `day`, `sliders: [{path, index}]`, `pills: [{path, keys}]` | fills those answers |
| `supplement`, `action` | `ids` | ticks them |
| `plan` | `scope` (today, usual), `words` | reads the words with `food-life-extract`, shows the circle, asks for a yes |
| `question` | `words` | a figure: asks `nutrition-coach`, shows its cards |
| `open` | `page` | opens it |
| `message` | `words` (lines kept, 900 characters, unsigned) | a letter to read, change and send (`sendLetter`) |
| `note` | `words` | today's note |
| `show_workouts` · `show_exercises` · `show_articles` | `ids` | cards that open them |
| `suggest_actions` | `ids` (the action bank) | cards with "Add" |
| `recipes` | `query`, `slot`, `max_minutes`, `prep` | recipe cards |
| `tips` | `ids` (closed list `TIPS`) | small cards, the app's own approved words |
| `photo` | `of` (meal, menu, supplement, fridge, recipe) | a camera button |
| `discomfort` | `area`, `words` | the fixed script below |
| ★ `kitchen` | `slot`, `date`, `portions?`, `budget?: {weekly_chf, estimate_chf, spent_chf}` (absent = no amount set), `recipes: [1…3]`: a `RecipeSuggestion` + `uses: [names]`, `missing: [names]`, `reasons: [planned, at_home, budget, after_training, before_training, protein, light, quick]`, `why` (one or two sentences), `plan?: {slot_id, date, recipe_id, title}` (the planned meal it may replace; `recipe_id` = the dish there now) | recipe cards; "Add to my list" (`addMissing`), "Put it in my plan" (`putInPlan`, only with `plan`) |
| ★ `pantry` | `add?: [{name, en, qty?, grams?, place?}]`, `remove?: [{id, name}]` | writes it at once, Undo |
| ★ `groceries` | `add: [{name, qty?}]` | on the list at once, Undo |
| ★ `spent` | `chf`, `label?` | waits for a yes (no way back afterwards) |
| ★ `day_change` | `kind` (slept_badly, late_meeting, eating_out, no_time, travelling, guests), `from`, `to` (14 days at most), `at?`, `people?` | waits for a yes, Undo |
| ★ `workout_short` | `wanted`, `minutes`, `full_minutes`, `session_id`, `entry_id`, `title`, `at?`, `blocks: [{id, name, name_fr, mode, reps, work_sec, sets, full_sets}]` | the shorter session; `shortened()` gives the player its `TrainingSession` |
| ★ `answer` | `words` (follows `say`, its first sentence), `articles: [slug]`, `moments?: [{kind: wake, meal, caffeine or training, at, name?, minutes?}]` | the answer, today's hours, what to read |
| ★ `seen` | `of` (meal, menu, supplement, fridge, recipe, other) | asks if that is right, then `confirmPhoto(ref, as:)` |
| ★ `menu` | `picks: [0…3 {name, price, fit, marks, avoid, why}]`, `dishes` (the whole card, same shape without `why`), `nothing_noted?` | the dishes; `take(dish, ref:)` logs a meal; with `nothing_noted` "tell the restaurant about any allergy" |

`ref` on an act = it completes the one already done ("it was hard" → `{type: "workout", ref, effort: "hard"}`); the phone changes that card.
The model never writes: it sorts, chooses and words; code checks every value against what the phone offered and fills the rest from the member's data; the phone acts as the member.
There is no act for a dose, a treatment, a diagnosis, the practitioner's plan or a deletion.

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
The owner's own account sees everything already. Never shown to any model: calories, a workout's title, a night's hours, anything from a watch.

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
- **The voice**: `LiveSpeech.level` / `SpeechDictation.level` (0…1): the microphone's own power reading (`VoiceMeter`), no sound is kept.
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
- `Features/Orbi/`: `OrbiModel` (+Food, +Day, +Body, +Offers, +Kitchen, +Answers, +KitchenPhoto, +Hearing, +Inside, +Shopping) does each act through the existing services; the
  views only show it (see "The page").
- **Undo**: meal (deleted), drink (removed), workout/moment (today as before), check-in (the earlier answers), note, supplement,
  action, an accepted plan, an added workout or routine, a shopping list put on the week's. An answer moved by hand on a card is never overwritten.
- **Plan, days, money, a shopping list and a letter wait**: nothing is saved before the yes, and the letter leaves only by its own "Send".
- **Barriers on the phone**: emergency, self-harm, eating disorder → fixed answer, never sent. An ordinary ache is sent (the server
  answers `discomfort`). The ache form's answers are in no history, no `recent`, no model; only "Send to my team" sends them.
- **Everything happens inside him** (owner, 2026-12-24: "tout doit pouvoir se passer à l'intérieur de lui"). No card sends the member to a page to do something. A page opens when they ask to
  see one (`open`), or by a quiet "see the page" once it is done. What needs a screen of its own opens **over** Orbi and closes back on him: `model.cover` (`OrbiCover`: an article, a
  supplement's label, cooking ahead, a workout). "Show me my shopping list" shows it here (`openList`).
- Under a card a key says how an offer stands: `added`, `busy`, `offerErrors`, taken back with `takeOff(key)` (`ref|list|<recipe>`, `ref|plan|<recipe>`, `ref|pantry`, `ref|sent`, `ref|shop`).

### The page (owner, 2026-12-23 and 24; pictures approved, then two corrections)
- **Ground**: Home's living ground of the moment he was opened, kept until he closes: light by day, in the evening the night with its stars (`CheckinPaint`, `.livingGround(paint.page)`, as the
  check-in). Never his own black. Inks come from the ground a piece stands on (`groundInk`): the page's outside a card, white inside one (`OrbiDeepCard` says `.stands(on: .food)`).
  What opens over him takes `.offGround()`.
- **One globe** for the whole page (`OrbiSeat`): each part leaves a seat, the globe goes from one to the next. He is large at the opening and while he listens, beside his sentence afterwards.
- **Opening** (`OrbiOpening`, pure): the greeting of the hour, four things to try (those of the page he was called from first). A tap says it, opens the microphone, or the camera.
  The microphone may be open already: the opening stays until the first word.
- **Listening** (`OrbiEar`, pure, on the phone): the words large, those he knows in the colour of their kind, the kind named under them. It says what they speak of, never how it was. Two signals
  or more = the check-in's squares, filled at each breath by `checkin-extract` (three readings at most, a preview: only Orbi's answer writes). "By hand" = the same squares on their sliders.
- **A turn** (`OrbiExchange`): what was said, his sentence, then the cards, each on the deep ground of its kind (`OrbiTone`, white words at 4.5 to 1) with its drawing. Several at once = slim cards.
  Earlier turns fold to one line each and open with a tap; a menu whose dish was taken folds too.
- **Worked by touch**, on the card: a meal's foods and amounts and "how was it", how many drinks and how much, how long and how hard, each food that came in, until when and for how many, the amount
  paid, a recipe read for so many, a letter's words. `amend(ref) { $0.count = 3 }` goes the road of "it was three".
- **Camera** (`OrbiLens`, `OrbiCameraView`): inside the page, one shutter, the photo library second; no permission = said, with Settings, the library still there. Then what he sees, already chosen.
- **The shopping list** (`OrbiShopping`, a value; `OrbiModel+Shopping`; `OrbiShoppingCard`): a proposal (dishes, lines by aisle, for how many, about what it costs; tick = "I have it", add, remove,
  one yes "Put it on my list", Undo), then the week's list: what is left to buy, ticked here. "Make a shopping list" under recipes makes one from what they miss.
- **The last 24 hours** are a page of their own (`OrbiHistoryView`), with the strokes of `OrbiTone.marks`; "Erase all" asks once.
- Screenshots: `orbi-empty` (the opening), `-listening`, `-cards`, `-many`, `-photo`, `-menu`, `-kitchen`, `-shopping`, `-shopping-left`, `-workout`, `-answer`, `-offers`, `-plan`, `-days`, `-message`,
  `-ache`, `-checkin`, `-checkin-done`, `-history`, `-choice`. Tests: `Tests/Core/OrbiLookTests.swift`.

- **The last 24 hours** (`OrbiModel.log`, `clearLog()`): on this phone only, in a file unreadable while it is locked and in no backup; an entry goes after 24 hours (when Orbi or the app
  opens) and all of it at sign-out. Newest first: `log.shown(now:)`. `done[].kind` is the act's name, for the colour. Never in it: a photo, words a barrier stopped, anything of the ache form but
  "Something in your body". The end of it goes with the first words of a new conversation, eight turns in all.
- Not done: a meal's time cannot be changed afterwards (its slot and words can); the day talk's own microphone is not closed when a
  link opens Orbi over it.
- Tests of the acts: `Tests/Core/OrbiTests.swift`, `OrbiBrainTests.swift`.
- **Orbi with Claude** (`Core/Orbi/OrbiConsent`, `OrbiConsentView`): Orbi runs on Claude; without a yes there is no Orbi. The probe
  answers `{open, choice}`; the middle button opens Orbi when `open`, or when `choice` and the member has not answered. The page comes
  before the microphone: "I agree, let's start" or "Not now" (recorded as no; Orbi closes, the check-in talk stays). A yes that cannot be
  saved says so and does not open Orbi. The consents page accepts or withdraws later. 403 `choice_required` shows the page.
  Screenshot `orbi-choice` (sample words).

## To join: the kitchen's photo service
Built in another branch (`ca9d55c`: `kitchen-photo`, `FoodLifeService.learnPhotos / readFridge / choosePhotos / setBasket`, `KitchenPhotoView`). Orbi meets it in **one file**,
`OrbiModel+KitchenPhoto.swift`; until then a kitchen photo answers "tell me what you have" and missing foods go on the list as the member's own lines. When both are on `main`:
```swift
// JOIN 1
func kitchenPhoto(_ jpeg: Data) async -> KitchenRead {
    let life = dependencies.foodLife
    await life.learnPhotos()
    guard life.photosOn == true else { return .closed }
    guard life.photoAgreed else { return .needsYes }
    do {
        return .foods(try await life.readFridge([jpeg]).items.map { find in
            let count = find.grams == nil ? find.count.map { KitchenPhotoWords.count($0, find.unit ?? .piece) } : nil
            return OrbiFood(name: find.name, qty: count, grams: find.grams, place: find.place.rawValue, foodItemId: find.foodItemId, sure: find.sure)
        })
    } catch KitchenPhotoError.choiceRequired {
        try? await life.loadPhotoConsent()
        return .needsYes
    } catch KitchenPhotoError.closed { return .closed } catch { return .failed(await words(error)) }
}
// JOIN 2, in openRecipePhoto: over Orbi, never away from him. Add `case recipePhoto` to OrbiCover and its view to OrbiView.cover.
ready(ref); cover = .recipePhoto
// JOIN 3
func putOnList(_ recipe: OrbiRecipe, key: String) async throws {
    let life = dependencies.foodLife
    _ = try await life.setBasket(recipe.id, portions: max(1, Int((life.life.household?.portions ?? 1).rounded(.up))))
}
func takeOffList(_ key: String) async -> Bool {
    let parts = key.split(separator: "|")
    guard parts.count == 3, parts[1] == "list" else { return await removeLines(key) }
    do { _ = try await dependencies.foodLife.setBasket(String(parts[2]), portions: 0); return true } catch { offerErrors[key] = await words(error); return false }
}
```
**The act `shopping`** (`OrbiShopList`, `OrbiModel+ShopList`, being written with the brain). The card needs a value and its touches, no model of its own: in `OrbiCardView`
```swift
case .shopList(let shop):   // proposed (.asks), then on the groceries (.done)
    OrbiShoppingCard(list: OrbiShopping(shop), touch: OrbiShoppingTouch(
        busy: card.state == .working, error: model.offerErrors[card.ref],
        people: { model.changeList(card.ref, .people($0)) }, tick: { line in model.changeList(card.ref, line.state == .toBuy ? .drop(line.id) : .keep(line.id)) },
        add: { model.changeList(card.ref, .add(name: $0, qty: nil)) }, remove: { model.changeList(card.ref, .removeOwn($0.name)) },
        put: { model.yes(card.ref) }, undo: card.state == .done ? { model.undo(card.ref) } : nil,
        another: { dish in shop.recipes.first { $0.id == dish.id }.map { model.changeList(card.ref, .another($0)) } },
        skip: { dish in shop.recipes.first { $0.id == dish.id }.map { model.changeList(card.ref, .skip($0)) } }, cheaper: { model.changeList(card.ref, .cheaper) }))
case .shopLive(let list, _): // tick: { line in line.target.map { model.tickLine(card.ref, $0, on: line.state == .toBuy) } }
```
`OrbiShopping(shop)` = `stage: .proposed`, `people: shop.ask.people ?? 1`, one line per `aisles[].items` (`words: amount`, `chf`, `aisle: label`), per `own` (`OrbiShopping.ownAisle`), per `atHome` and
`dropped` (`state: .atHome`); the server counts, so no line `scales`.
`GroceryTarget.loose` counts as `removable`. Once it is there, `OrbiModel+Shopping`, `OrbiResult.shopping` and `OrbiMemory.shopping` go, `showList()` runs the act `read`, "Make a shopping list" sends the
words. Its other results (`household`, `cook`, `written`) have no card here yet: `OrbiSlimCard` for the first, `OrbiRecipeDetail` inside an `OrbiDeepCard` for the second, `OrbiAskCard` for the third.

Then, on Orbi's page: when `kitchenChoice` is set, that branch's consent sheet (`photoConsent`, `choosePhotos(true, channel: "orbi")`), and after the yes `confirmPhoto(ref, as: .fridge)`.
The server needs nothing: `kitchen_seen` is read already (`member_food_names` gives the recipes' name for a food; without it the member's word is compared).
