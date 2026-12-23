# Supplements: photograph, recognise, track, remind

The bank of products, the web research and what followed are in `docs/SUPPLEMENTS_ENGINE.md`; where the two differ, that one is newer.

Owner, 2026-12-22: "take a picture of the supplements, OCR to recognise it, search it, search the composition … we don't tell them how much
to take, that is the prescription from the clinical dashboard … track, remind through notifications … see them on the page of the food."

## Rules
- **The app never says how much to take.** No suggested amount, no printed directions shown, no "low / too much", no "you should". An amount is either
  the practitioner's (`supplement_plans`) or what the member says they already take, shown as "You told us: 2 capsules".
- The practitioner's supplements stay as they are (`member_supplements()`, `member_log_supplement()`: unchanged). A scan never edits a prescription.
  If the product looks like one they prescribed, we ask "Is this the one your practitioner gave you?"; yes = the composition is kept beside the
  prescription, which keeps its own dose, moments and ticks (no second reminder).
- **The photo stays on the phone.** Apple Vision reads the text and the barcode on the device. Only text lines and the barcode go to our server;
  only the product name, brand and barcode go on to product databases, and to the web research when nothing sure was found, never who asked.
- Amounts come from a source we name (their label, our catalogue, NIH label database, Open Food Facts, the maker's page). A number the model gives
  that is not in the text it read is dropped. Nothing is added without the member checking the list.
- Every product a member adds reaches the practitioner's existing review list (`patient_substance_candidates`), so interactions are looked at by a person.
- No health claims in the app about what a supplement does, except the practice's approved text (`substance_entities.client_*`, status approved).

## Wire shapes (snake_case; Swift types in `Sources/Models/SupplementScan.swift`)
`SupplementFact` `{name, form?, amount?, unit?, nutrient_key?}`: one line of the composition, **per one unit** (capsule, tablet, drop, scoop, ml) when `per` = `unit`, else per serving.
`SupplementProduct` `{ref, name, brand?, form?, unit?, per: "unit"|"serving", units_per_serving?, facts[], other_ingredients?, source: "label"|"catalogue"|"nih"|"open_food_facts"|"web"|"typed", source_name?, source_url?, sure: "yes"|"likely"|"check"}`, and from our bank also `entity_id`, `reviewed`, `image`, `use` (see the engine)
`SupplementFinding` `{products: [SupplementProduct] (best first, max 5), label_read: bool, needs_back: bool, can_search: bool, prescribed?: {id, name}}`
`OwnSupplementDraft` `{product: SupplementProduct, units?: number, moments: [morning|noon|evening|bedtime|day], days_rule: "daily"|"alternate"|"weekdays", days_of_week?: [1…7], remind: bool, plan_id?}`
Own supplements are answered in **the same row shape as `member_supplements()`** with `id` = `"own:<uuid>"`, `prescriber_name` null, `client_share` all true,
`composition` `[{label, amount, unit}]`, plus `source: "own"`, `remind`, `product` (the `SupplementProduct`), `linked_plan_id`.
`SupplementNutrients` `{day, nutrients: [{key, amount, unit, from: [name]}]}`: what the ticked own (or linked) supplements brought that day.

## Database (`supabase/migrations/20261222120000_supplement_scan.sql`, additive)
`member_supplement_items` (id, patient_id, name, brand, form, unit, units, product jsonb, barcode, moments text[], days_rule, days_of_week, remind, linked_plan_id → supplement_plans, candidate_id → patient_substance_candidates, status active|paused|stopped, created_at, updated_at, stopped_at)
`member_supplement_ticks` (id, patient_id, item_id, taken_date, moment, units, taken_at; unique item/date/moment)
Same policies, grants and `member_data_classification` rows as in `docs/FOOD_LIFE.md`.
| RPC | Answers |
|---|---|
| `member_own_supplements()` | the rows above, active and paused; a linked item is left out (its prescription is already in the list) |
| `member_own_supplement_put(p_id uuid default null, p_draft jsonb)` | adds or changes; `{"id": "own:…"}`; validates every field, max 40 active |
| `member_own_supplement_status(p_id uuid, p_status text)` | active, paused, stopped |
| `member_own_supplement_log(p_id uuid, p_moment text, p_taken boolean, p_day date default null)` | today or yesterday, like `member_log_supplement` |
| `member_supplement_nutrients(p_from date, p_to date)` | `[SupplementNutrients]`, max 31 days; own ticks × units; a linked item follows the prescription's ticks and `units_per_moment`. Unknown units or unmatched names are left out, never guessed |
| `member_supplement_catalogue(p_query text, p_limit int default 5)` | our own products as `[SupplementProduct]`: `substance_entities` kind supplement_product with `product_ingredients`, drafts too since the engine (`reviewed: false`), never one that was taken out; no price, no internal note |

## Edge function `supplement-identify` (as the signed-in member, `verify_jwt` on)
`{barcode?, lines?: string[] (≤ 200 × 160), query?, locale}` → `SupplementFinding`.
1 our catalogue → 2 the label text (a plain parser; the model tidies it when `FOOD_LIFE_AI_ENABLED`, consent given and `member_ai_take('supplement')`) →
3 NIH DSLD (by barcode, then brand + name) and Open Food Facts (by barcode). It searches no web page itself: `can_search` = nothing sure with its
composition was found and `supplement-research` is on (`SUPPLEMENT_RESEARCH_ENABLED` and `ANTHROPIC_API_KEY`), so the app can offer "Search the web".
A typed name is forgiving: accents, capitals, any order, brand and name together, half a word, a small typo. A typed barcode counts as a barcode.
What only matched through a typo is never `sure: "yes"`. The label they photographed wins on amounts; databases fill what the label did not show. Works without any AI: then steps 1, 2 (parser) and 3.
Refusals as in `docs/FOOD_LIFE.md`. `needs_back` = we know the product but not its composition: ask for a photo of the back.

## App
Food page: "Supplements" with today's moments and ticks (prescribed and own together), and the camera. Micronutrient pages: food and supplements shown apart, both counted.
Reminders: the grouped reminders that exist (`SupplementReminders`), own items join the moment they belong to when `remind` is on.

## Open for the owner
What a member sees when food plus supplements pass a tolerable upper intake level. Until decided the app says nothing about it.
