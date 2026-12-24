# The supplements engine: bank, web search, timing, learning

Owner, 2026-12-23: "first we have a mini bank search … if it doesn't find it in the bank it will do a web search … see what type of supplement is it … when is the best moment …
everything will need to be validated by a human afterwards, and every time someone does this I will have a notification … the bank will learn … never, ever naming other people …
it shows inside the wheel of the day when they take it and how long it acts." Builds on `docs/SUPPLEMENTS_SCAN.md`, whose rules stay.

## Why the search found nothing (measured 2026-12-23)
`supplement-identify` answered 200, empty. Our bank only gave products with status `verified`: all 7 are `draft`, and no screen sets `verified`. The public label databases are mostly American; the web step was off.

## Rules
1. **Never an amount.** No suggested dose, no printed directions with a number, no "too much / too little". The practitioner's prescription always wins, also on the moment.
2. **Two kinds of facts.** What is on the pack (name, form, composition, picture) is shown at once with its source and "Not yet checked by our team". What it does in the body (best moment, how long it acts) is shown only once a person of the practice approved it. Until then: "Our team is looking at the best moment for this one."
3. **No person in the search.** Only a product name, brand or barcode goes to the web search; never who asked, never the label's other lines, never a photo of a member. The lookup table holds no person.
4. **Learning counts people, never shows them.** A finding needs at least 10 different people, is computed on groups only, and becomes a sentence only when a person approved it. "In our practice" is said only when that count is real; otherwise "from the research".
5. **Honest time.** Only a compound with a felt or measured course in hours gets an arc on the wheel (caffeine, melatonin, L-theanine, nitrate…). What builds up over weeks (creatine, vitamin D, iron, omega-3, magnesium) gets a point, and the words "builds up over weeks".
6. Behind a switch, `SUPPLEMENT_RESEARCH_ENABLED`, with a limit per member (`supplement_web`, 5 a day) and for everyone (`SUPPLEMENT_RESEARCH_DAILY_MAX`, 40). A product is paid for once: the next member finds it in the bank.

## The way of a search
1. Name typed, or photo → text and barcode read on the phone (unchanged) → `supplement-identify`: label → **our bank, checked and unchecked** → NIH, Open Food Facts.
2. Nothing sure, or a product without its composition: the answer carries `can_search: true`. The app calls `supplement-research`, which answers at once `{id, status}` and works in the background (30 to 120 s). The app asks `member_supplement_lookup(id)` every 3 s, and offers "Add it now, I'll complete it when I've found it".
3. The research: Anthropic web search + web fetch, maker's page first → a strict JSON → the function fetches the maker's page itself for the pictures (front, label) → the label picture is read when the page did not give the composition → the pictures are kept in the private bucket `product-images`.
4. The result goes to the bank as `draft`, own supplements waiting for it are completed, and an email goes to the practice (`CLINICIAN_ALERT_TO`): the product, what was found, the sources. No person in it.
5. A person approves or corrects it.

## Wire shapes (snake_case)
`SupplementProduct` gains, all optional: `entity_id`, `reviewed: bool`, `image` (a path in `product-images`, read as the member), `use: SupplementUse`, `status: "found"|"searching"`.
`SupplementUse` `{form: "capsule"|"tablet"|"softgel"|"powder"|"drops"|"liquid"|"gummy"|"sachet"|"spray"|"other", taken_as: "swallow"|"water"|"food"|"tongue"|"other", temperature: "any"|"cold"|"warm"|"hot", rhythm: "daily"|"occasional"|"around_training"}`: from the pack, never an amount.
`SupplementFinding` gains `can_search: bool`.
`supplement-research` POST `{query?, brand?, barcode?, locale}` → 202 `{id, status}`; 403 `no_member|consent_required|ai_off`, 429 `daily_limit`, 503 `unavailable`.
`SupplementLookup` `{id, status: "queued"|"searching"|"reading"|"done"|"not_found"|"failed", product?: SupplementProduct}`.
`SupplementDay` `{day, taken: [{id, name, moment, at: "HH:mm", ticked: bool, effect?: SupplementEffect}]}`; `at` = the tick's time, else the usual time of that moment in the member's week.
`SupplementEffect` `{key, kind: "felt"|"builds"|"steady", starts?, peaks?, ends?, ends_floor?: true` (minutes after taking; each may be missing, then no source gives it; `ends_floor`: the end is only the longest time a study tested, so the app says "at least until")`, label, words, empty_stomach?: true, caution?}`, the main active compound of the product; only from an approved timing.
`SupplementTip` `{kind: "moment"|"food"|"effect"|"caution"|"learned", text, empty_stomach?: true` (on `food`)`, sources: [{title, url}]}`; only approved.
`OwnSupplementDraft` gains optional `entity_id`, `lookup_id`, `purpose`: `sleep|recovery|training|focus|energy|digestion|immunity|skin_hair|bones_joints|general|practitioner|other` ("What do you take it for?", always skippable).

## Database (`20261223120000_supplement_engine.sql`, additive)
| Table | What |
|---|---|
| `supplement_lookups` | id, `key` (folded brand + name, or barcode; one open lookup per key), query, brand, barcode, locale, status, entity_id, product jsonb, sources jsonb, asked (count), spent jsonb (searches, tokens), error, times. **No person.** Members read through the RPC only |
| `supplement_use_profiles` | one per product entity: the `SupplementUse` fields, best_moments, with_food, sources, status `ai_draft|approved|rejected`, approved_by, approved_at |
| `supplement_timings` | one per compound `key`: names en/fr, aliases, kind, starts/peaks/ends, half-life low/high (minutes), best_moments, with_food (false = no need for food), `empty_stomach` (better without), `caution_en`/`caution_fr`, hours_before_bed, why en/fr, sources (title, doi, pmid), status, approved_by, approved_at. Seed: `supabase/seed/supplement_timings.sql`, all `ai_draft` |
| `supplement_learned` | compound key, purpose, moment, group (`everyone|trains_morning|trains_evening|no_training`), people, share, computed_at; rows under 10 people are never written |
| `supplement_insights` | a sentence en/fr drafted from a `supplement_learned` row, status, approved_by |
`member_supplement_items` gains `entity_id`, `lookup_id`, `purpose`. `member_ai_take` gains `supplement_web` 5, `kitchen` 6, `recipe` 6.
| RPC | Answers |
|---|---|
| `member_supplement_lookup(p_id uuid)` | `SupplementLookup` |
| `member_supplement_catalogue(p_query, p_limit)` | also drafts, with `reviewed: false`; never `deprecated` |
| `member_supplement_day(p_day date default null)` | `SupplementDay`, prescribed and own |
| `member_supplement_tips(p_id text)` | `[SupplementTip]` for `own:<uuid>` or a prescription |
| `supplement_lookup_start / _step / _finish` | service_role only |
| `staff_supplement_reviews()`, `staff_supplement_decide(p_kind, p_id, p_approve, p_edits jsonb)` | lead or above: what waits for a look, and the decision; every decision is dated and signed |
| `supplement_learned_refresh()` | nobody yet: not scheduled, the signed health consent excludes research, even anonymised |

## App
- **Food page**: the supplements are one card in the blue of their page, a pill in its background, today's next moment and its tick.
- **The page**: the pill arrives bigger, centred, tilted up to the right; it opens and lets its molecules out; they float as on a micronutrient page (`MoleculeDrift`), chosen from what the member really takes. Reduce Motion: the open pill, still.
- **The wheel**: when each one is taken and, for those with an arc, from when to when it acts, with its peak; in words too.
- **Home**: a card when a moment is near or late, tick on the card.
- **Orbi**: "Do you take any supplements?" → photos, or in your own words → "When do you take it?" → "What do you take it for?" → next one. Asked once, never again after "no".

## Cost
Web search $10 per 1,000 searches, plus tokens. One new product ≈ 3 to 5 searches and 60 to 100 k tokens read: about $0.30 to $0.50 with Opus 5.6 ($4 / $20 per million tokens), about half with Sonnet 5.6. `SUPPLEMENT_RESEARCH_MODEL` chooses. Estimates, not measured: `spent` records the real figures.

## Between the function and the database (service_role)
- `supplement_lookup_start(p_key text, p_query text, p_brand text, p_barcode text, p_locale text)` → `{id, status, created}`; `created: false` = the same product is already being searched, or was found less than 30 days ago: no second search. Refuses above the daily maximum (`p_max int default 40`) with `{status: "daily_limit"}`.
- `supplement_lookup_step(p_id uuid, p_status text)`; an open lookup older than 10 minutes counts as `failed` for everyone who reads it.
- `supplement_lookup_finish(p_id uuid, p_status text, p_product jsonb, p_sources jsonb, p_spent jsonb, p_error text)` → `{entity_id, is_new, waiting}`. In one transaction: product, brand, ingredients, pictures and use profile into the bank as `draft` / `ai_draft`, the lookup closed, the `member_supplement_items` with this `lookup_id` completed (never one the member corrected by hand).
- `p_product` = `SupplementProduct` plus `use`, `best_moments: ["morning"|"noon"|"evening"|"bedtime"|"before_training"|"after_training"]`, `with_food: true|false|null`, `images: [{kind: "front"|"label", storage_path, source_url}]`. An existing entity (same folded brand + name, or same barcode) is completed, never overwritten once `verified` / `approved`.

## Decisions of the migration
- **Caution**: two columns, `caution_en` and `caution_fr`, like the other sentences; the app gets one `caution` in the member's language. The effect carries the main compound's; the tips carry one for every approved compound of the product, also on a prescription. Both languages, or none, to approve.
- **Prescription wins**: no `moment` or `food` tip and no `empty_stomach` for a prescribed one.
- **A `felt` timing** is approved with its peak, or with its start and end. A missing time stays missing.
- **"Around training"** in `use.rhythm` is a moment: given only once the use profile is approved.
- **Pictures**: `product_images.bucket` says where a picture is (`substance-images` = the dashboard's, `product-images` = the engine's).
- **Also added**: `barcodes` and `other_ingredients` on the use profile, `product_ingredients.nutrient_key`, and `supplement_decisions` (who decided what, when, refusals too).
- **Refusing a product** makes it `deprecated`: gone for every member, and never searched again.
- **`p_id`** of `staff_supplement_decide` is text: a uuid, or the key of a timing. Corrections made while approving a product reach the members who hold what the machine had read, never what they read or wrote themselves.
- **Learning** counts active own supplements ticked at that moment in the last 28 days, without the demo clinic.

## The 50 first cards (2026-12-23)
Approved by delegation: Thomas asked for all of them to be approved without reading each. Before that, an AI pass compared the 78 PubMed
citations with PubMed (title, year, DOI, no retraction), added 17 cautions from official pages, and took valerian's hours away, as its
study followed a marker in the blood and not an effect. `supplement_decisions.note` says so on each row. Any card can be decided again in the
clinical dashboard (`/substances/review`). Differences from the first seed: `supabase/seed/supplement_timings_review.sql`.

## A search outlives its page (2026-12-25)

What happened: a product was found 40 seconds after it was asked for; the app had been left after 25, and on coming back nobody asked again. `SupplementSearches` (in `SupplementService.searches`) now keeps the search:

- While the waiting page is on screen it asks by itself, every three seconds (`followHunt`), also under the "Add it now" sheet: the answer waits until the sheet is closed.
- The page is left, or the app is: `SupplementSearches` goes on, in the background for as long as iOS allows, and again whenever the list is read (`load()`: the app is back, or was opened again). Written on the phone: the search's id, the typed name, whose it is and when; it goes on sign-out and after a day.
- Found: a notification without the product's name (only when notifications are allowed), and `SupplementSearchCard` on the supplements page and on Food. Opening the scan again (`resumeKept`) shows the product, or the waiting page once more.
- Only the server's answer ends a search. Too long or no connection ends the page's waiting, not the search.
