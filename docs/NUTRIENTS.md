# Every nutrient, one shape (owner, 2026-12-23)

The app showed 21 nutrients. The database stores 141 and real meals already carry up to 121 of
them. This is the contract that makes all of them available to the app, for one meal and for one
day, in the same shape: `member_nutrients()`.

Written with `docs/MEAL_DIGESTION.md` as the house style. Migrations:
`supabase/migrations/20261223140000_nutrients.sql` (tables, references, functions) and
`20261223140100_nutrient_names.sql` (the names and the sentences). Proof:
`supabase/tests/nutrients_local.sql`, on a throwaway PostgreSQL 16.

Nothing here changes a member row, an existing column or an existing value.

---

## 1. The one function

```sql
public.member_nutrients(p_meal uuid default null, p_day date default null, p_locale text default null)
  returns jsonb            -- stable, security definer, authenticated only
```

* Exactly one of `p_meal` / `p_day` (both null, or both set → `22023`).
* `p_meal` must be one of the caller's own meals; another member's id, or one that does not exist,
  returns `null` — the same answer either way, so nothing leaks. No member session → `42501`, the
  same guard as every other `member_*` function (`current_member_patient_id()`).
* `p_day` is a calendar day in `Europe/Zurich`, the boundary the rest of the food part uses. A day
  with no meal returns the full shape with every nutrient at `no_data`.
* `p_locale` `'en'` | `'fr'`; null → `nb_patient_app_profiles.locale`, then `'en'`.

A companion, static per locale and cacheable, same guard:

```sql
public.member_nutrient_catalogue(p_locale text default null) returns jsonb
```

It carries what never changes with the meal: the groups, and for all 141 nutrients the name, the
one-sentence `about`, and the client-facing part of `nb_micronutrient_library` where it has a row.
The app fetches it once per locale and keeps it. Reference intakes are not in it: they depend on
who is asking, so they travel in the payload.

## 2. The shape

```jsonc
{
  "scope": "meal",                  // "meal" | "day"
  "meal_id": "…uuid…",              // null for a day
  "day": "2026-12-23",              // the meal's own day too
  "locale": "en",
  "meals": 3,                       // meals in scope
  "analysed_meals": 3,              // of those, analysis_status = 'complete'; the rest say nothing
  "keys_with_data": 112,            // distinct keys with a value in micronutrient_totals

  // The micronutrient score, exactly as the app computes it today (Core/Nutrition/MicroCoverage).
  // null when no scored nutrient has a value: "no data", never 0.
  "score": { "percent": 61, "included": 17, "total": 21, "sex": "female" },

  // "N of M measured", as MicroPresence.summary: how much of the food catalogue the meal measured.
  "measured": { "measured": 29, "tracked": 34 },   // null when nothing was measured

  // The four numbers the owner wants at the top. Each is a full nutrient line (§2.2), so the app
  // draws them with the same code as a row. A line is present even when it has no data.
  "omega": {
    "omega3_g":  { "key": "omega3_total_g", … },
    "omega6_g":  { "key": "omega6_total_g", … },
    "ratio":     { "key": "omega6_omega3_ratio", "amount": 4.3, "unit": "ratio", … },
    "epa_dha_mg":{ "key": "epa_dha_mg", … }
  },

  "groups": [ { … group … } ],      // always all 11, in `rank` order, never filtered

  "generated_at": "2026-12-23T18:02:11Z"
}
```

### 2.1 A group

```jsonc
{
  "code": "vitamin",
  "rank": 1,                        // stable display order, §3
  "tint": "vitamins",               // the app's colour name, §3
  "name": "Vitamins",               // localised
  "coverage": {
    "with_data": 21,                // nutrients of the group with a value in scope
    "total": 29,
    "percent": 72,                  // with_data / total — a data count, NOT a health number
    "scored": 14,                    // of the group, how many have an adult reference for this member
    "reference_percent": 54          // mean of the lines' `percent`, each capped at 100, over `scored`;
                                     //   null when scored = 0
  },
  "nutrients": [ { … line … } ]      // every nutrient of the group, `order` ascending
}
```

`coverage.percent` answers "how much of this group does the meal have numbers for", and the app
must word it that way. `coverage.reference_percent` is the only fill a group bar may show as
nutrition, and it is null for amino acids, carotenoids and carbohydrates, which have no reference.

### 2.2 A nutrient line

```jsonc
{
  "key": "vitamin_c_mg",
  "name": "Vitamin C",              // localised
  "unit": "mg",                     // nb_nutrients.unit, never converted
  "order": 72,                      // nb_nutrients.sort_order
  "computed": false,                // nb_nutrients.kind = 'computed' (omega totals, ratios, vitamin A RE)

  "amount": 48.2,                   // null ⇔ no_data
  "no_data": false,                 // true = this meal/day has no value: the app says "No data"
  "from": "stored",                 // stored | computed | legacy | null when no_data — §6

  "percent": 51,                    // amount / reference.amount, uncapped, rounded; null without a reference
  "reference": {                    // null when no recognised adult reference exists for this member
    "amount": 95,
    "amount_max": null,             // the top of a range, when the set gives one
    "unit": "mg",
    "kind": "PRI",                  // PRI | RDA | AI | AR | SAI | RI | average
    "basis": "reference_intake",    // reference_intake | adequate_intake | average_requirement
                                    //   | safe_and_adequate_intake | reference_range | population_average
    "set": "efsa_drv_2017",
    "sex": "female",                // the row used: "female" | "male" | "any"
    "life_stage": "adult",          // adult, adult_25_plus, adult_premenopausal, adult_phytate_600, …
    "citation": "EFSA DRV summary report 2017, Table 11 (females, vitamins) p.74",
    "note": null
  },

  // Why a number may be incomplete — the facts MicroPresence shows today.
  "presence": "measured",           // measured | partial | some_foods_missing | not_in_food_data | no_data
  "meals_with_value": 3,            // of `analysed_meals`; null for a computed or legacy number
  "has_text": true                  // the catalogue has a sentence or clinician text: the row opens a page
}
```

Rules the shape enforces, so the app never has to decide:

* `amount` is `null`, not `0`, when nothing was measured. A measured zero is `0`.
* `percent` exists **only** where `reference` exists. Nothing else carries a percentage.
* `percent` is not capped (a meal can be 180 % of a day's reference). The score caps each nutrient
  at 100 % internally, as the app does today.
* No status, no band, no colour, no "low", no advice. Numbers, units, references.
* `presence` values: `partial` = some meals of the day carry it, others do not;
  `some_foods_missing` = every meal carries it but a meal's `micro_coverage.partial` lists it, so
  its total is a partial sum; `not_in_food_data` = one of the three columns that are all but empty
  in the food data (biotin, chromium, vitamin K2), so "no data" is about the data, not the meal.

## 3. The groups, in order

| rank | code | tint | n | with a reference (female adult, no age on file) |
|---|---|---|---|---|
| 1 | `vitamin` | vitamins (violet) | 29 | 14 |
| 2 | `mineral` | minerals (teal) | 19 | 15 |
| 3 | `amino_acid` | aminoAcids (green) | 20 | 0 |
| 4 | `fatty_acid` | fattyAcids (burnt orange) | 29 | 2 (ALA, LA) |
| 5 | `carotenoid` | carotenoids (amber) | 7 | 0 |
| 6 | `other` | compounds (indigo) | 5 | 1 (choline) |
| 7 | `carbohydrate` | carbs (blue) | 10 | 0 |
| 8 | `fat_class` | fat | 6 | 0 |
| 9 | `fibre` | fibre (sage) | 3 | 1 (total fibre) |
| 10 | `energy_macro` | kcal | 7 | 0 |
| 11 | `omega_metric` | omega | 6 | 1 (EPA + DHA) |

34 of 141 carry a percentage. Ranks 7 to 11 are already on the meal page as macros; they are in
the payload so one page can show everything and the day view can list them. The app may collapse
them. Order, colour name and group name are rows of `nb_nutrient_groups`, not app constants.

## 4. Names and the one sentence

`nb_nutrient_text (nutrient_key, locale, name, about, about_source)` — two rows per nutrient, 282
in all, seeded by `20261223140100_nutrient_names.sql`.

* **Names**: all 141 in English and French. They follow `nb_nutrients.name` where it is already
  plain, and the fatty acids keep their chain notation with the common name beside it
  (`SFA 16:0 (palmitic)` / `AGS 16:0 (palmitique)`).
* **`about`**: one sentence — what it is, where it is found in food, what the body does with it.
  No health claim, no advice, no amount to take, no disease, no deficiency. A migration assertion
  refuses a sentence containing such words, in either language.
* **`about_source`**:
  * `written` — 99 sentences written for this app from general nutrition knowledge, each checked
    against the composition tables the catalogue draws on (USDA SR Legacy, CIQUAL 2020).
  * a DOI — 2 sentences grounded on a paper read for them (§4.1).
  * `library` — 40 nutrients where `nb_micronutrient_library` already carries clinician-written
    text. We wrote no sentence for them: the app shows the clinician's words, unchanged.

The 56 library rows join `nb_nutrients` on `usda_nutrient_id` (all 56 match, none is orphaned).
Sixteen of them are amino acids and carotenoids: the owner asked for a page of their own, so those
have **both** a plain sentence and the clinician text, and the app shows the sentence first.
Where a fact was not certain it was left out rather than guessed — the clearance of theobromine,
what the body does with boron, any role for nickel.

### 4.1 The two grounded sentences

Based on articles retrieved from PubMed:

* **Betaine** — rich sources (wheat germ and bran, spinach, seafood) and its two roles, methyl
  donor and cell osmolyte: Craig, *Betaine in human nutrition*, Am J Clin Nutr 2004,
  [10.1093/ajcn/80.3.539](https://doi.org/10.1093/ajcn/80.3.539).
* **Theobromine** — that the body makes some of it when it breaks caffeine down (caffeine is
  metabolised in the liver to paraxanthine, theobromine and theophylline): Grzegorzewski et al.,
  *Pharmacokinetics of caffeine*, Front Pharmacol 2021,
  [10.3389/fphar.2021.752826](https://doi.org/10.3389/fphar.2021.752826).

## 5. References — what is one, and what is not

`nutrient_reference_intakes_daily` holds one row per nutrient, set, sex and life stage; a new
unique index keeps it that way. `nutrient_reference_sets` says which published set each row comes
from and in what order the sets win; `nutrient_reference_kinds` turns the `kind` into the word the
app shows. Nothing is in the app.

| kind | basis | what it means |
|---|---|---|
| `PRI` / `RDA` | `reference_intake` | enough for almost everyone in the group |
| `AI` | `adequate_intake` | an intake observed to be enough; weaker evidence than a PRI |
| `AR` | `average_requirement` | half the group needs less than this |
| `SAI` | `safe_and_adequate_intake` | EFSA's 2019 wording for sodium; not a target to reach |
| `RI` | `reference_range` | a share of a day's energy, not a per-day amount |
| `average` | `population_average` | a measured intake, not a recommendation |

**Which row is picked.** Lowest `precedence` set first (EFSA 2017 → the later EFSA opinions → US
DRI), then the life stage that fits, then a sex-specific row before an `any` row. Age and sex come
from `nb_patient_app_profiles` (`app_sex`, `app_age`), then `patients.date_of_birth`; no sex on
file reads as female, which is what the app already does. With no age on file: calcium takes the
25-and-over row, iron the premenopausal row for a woman. Zinc has one EFSA row per dietary phytate
level; the middle one (600 mg/d) is used, and the row's own note says so.

**Added by this migration** (data, with its citation; nothing invented):

| nutrient | value | kind | set | why EFSA 2017 had none |
|---|---|---|---|---|
| sodium | 2000 mg | SAI | EFSA 2019 | a later opinion |
| chloride | 3100 mg | AI | EFSA 2019 | a later opinion |
| thiamin | 1.2 / 1.1 mg | RDA | US DRI 1998 | EFSA gives 0.1 mg per MJ of energy, not per day |
| niacin | 16 / 14 mg | RDA | US DRI 1998 | EFSA gives 1.6 mg NE per MJ |
| ALA | 1.6 / 1.1 g | AI | US DRI 2005 | EFSA gives 0.5 % of energy |
| LA | 17 / 12 g | AI | US DRI 2005 | EFSA gives 4 % of energy |
| chromium | 35 / 25 µg | AI | US DRI 2001 | EFSA set no value |
| vitamin A (RAE) | 900 / 700 µg | RDA | US DRI 2001 | EFSA's value is in retinol **equivalents** |

Two of these carry a warning in their `note`, which the app should show when it shows the
percentage: **niacin** is a reference in niacin *equivalents* while the stored `niacin_mg` is
preformed niacin only, so its percentage is a floor; **LA** and **chromium** are the 19-to-50
values, a little higher than the 51-and-over ones.

**Left empty on purpose** — the app then shows the amount alone:

* **Amino acids (all 20), carotenoids (all 7), the single fatty acids except ALA and LA, CLA,
  phytosterols, betaine, theobromine, polyols, starch, organic acids, the single sugars, sulfur,
  boron, nickel, cobalt**: no recognised body sets a per-day adult intake for them.
* **Caffeine**: EFSA's 2015 opinion gives a ceiling of no safety concern, not an intake to reach.
  A ceiling is neither a reference intake, an adequate intake nor a population average, and the
  owner's rule is that the app never shows an amount to take, so the row stays empty.
* **Protein**: EFSA's PRI is 0.83 g per kg of body weight — it needs a weight, not a table row.
* **Energy, carbohydrate, total fat, sugars, saturated and trans fat**: EFSA gives ranges as a
  share of a day's energy (and "as low as possible" for trans fat). Those live in
  `nutrient_reference_intakes` with `basis = 'e_percent'`, which is not a per-day amount; the daily
  table stays empty for them. The app's own energy and macro targets are unchanged.
* **Water**: EFSA's 2.0 / 2.5 L is *total* water, drinks included. `water_g` is only the water
  inside the food, so a percentage of it would mislead.
* **Total folate (`folate_mcg`)**: EFSA's 330 µg is in dietary folate equivalents, which weigh
  folic acid 1.7 times food folate. The reference sits on `folate_dfe_mcg`, where the units match.
  `folate_mcg` keeps its amount and no percentage.
* **Vitamin K2, retinol, the D2/D3 split, the other tocopherols and tocotrienols,
  dihydrophylloquinone, food folate, folic acid, soluble and insoluble fibre, the fat classes**:
  parts or forms of a total that already has the reference. Showing a percentage on both would
  double-count.
* **The ratios** (omega-6 : omega-3, ARA : EPA): no body has set a target for either. They are
  shown as a number, never as a percentage and never against a "good" value.

## 6. Where every number comes from

| field | source |
|---|---|
| `amount`, `from: "stored"` | the sum of `nb_meal_logs.micronutrient_totals[key]` over the meals in scope |
| `amount`, `from: "computed"` | `nb_nutrients.formula` evaluated on those totals (`_nutrient_formula`) |
| `amount`, `from: "legacy"` | the older `omega3_g` / `omega6_g` total, when the single acids are missing |
| `unit` | `nb_nutrients.unit`; no conversion anywhere, except reading EPA and DHA (see below) |
| `percent` | `amount / reference.amount`, rounded |
| `reference.*` | `nutrient_reference_intakes_daily` + `nutrient_reference_sets` + `nutrient_reference_kinds` |
| `presence`, `meals_with_value` | which analysed meals carry the key, and `resolution_meta.micro_coverage.partial` |
| `measured` | `resolution_meta.micro_coverage` (`tracked` / `measured`), else the catalogue keys present |
| `score` | `_micro_score_targets()`, the app's own 21-nutrient table, unchanged |
| `name`, `about` | `nb_nutrient_text` |
| group `rank`, `tint`, `name` | `nb_nutrient_groups` |

**Four keys are named differently in the stored totals** than in `nb_nutrients`
(`_nutrient_totals_alias()`), because the food resolver writes them that way
(`supabase/functions/_shared/meals/micro-keys.ts`):

* `epa_mg` and `dha_mg` are **milligrams**. `epa_g` and `dha_g` read them and divide by 1000, so
  the line keeps the catalogue's gram unit. This is the only unit conversion in the function.
* `omega3_g` and `omega6_g` are an older, narrower sum than the catalogue's own definition. They
  are read only when the single acids are missing, and the line then says `from: "legacy"`.
  On real meals this matters: 528 meals carry `omega3_g` but only 494 carry EPA, and 300 carry
  `omega6_g` against 130 with linoleic acid, so without the fallback most meals would show no
  omega-6 at all. The two definitions do not always agree — on sampled meals the stored
  `omega3_g` is sometimes ALA alone, sometimes ALA + EPA + DHA — which is why the computed sum
  comes first and why the line says which one it used.

A `computed` or `legacy` line reports `presence` as `measured` or `no_data` and leaves
`meals_with_value` null: it is derived from several keys, so "how many meals carry it" has no one
answer.

## 7. What a clinician should check

1. **The score's targets are not the reference intakes shown per line.** The score keeps the
   figures the app has always used (the Expo `lib/data/nutrients.ts` table, now
   `_micro_score_targets()`), so the number does not move. Some differ sharply from the EFSA value
   now shown on the same screen: **vitamin D 50 µg** against the EFSA AI of 15, **EPA 500 mg** and
   **DHA 500 mg** each against an EFSA AI of 250 mg for the two together, **folate 400 µg** on
   total folate against 330 µg DFE, **vitamin C 75 mg** against 95, **magnesium 320** against 300,
   **iron 18** against 16, **zinc 8** against 9.3, **potassium 2600** against 3500. A member can
   therefore read "50 % of the reference" on a line and see a score built on another figure.
   Deciding which set the score should use is a clinical decision, not ours; until then the doc and
   the payload both say where each number comes from.
2. **The values added in §5 were entered from the published summary tables.** The citation on each
   row names the document, the table and the page where the EFSA ones were read; the US DRI rows
   name the report. They should be read back against the PDFs once before launch.
3. **The sentences.** 101 of them, in two languages, in `nb_nutrient_text`. They are plain
   description, but they are new text about nutrition and no clinician has read them yet.
4. **Vitamin A is counted twice**, on purpose: `vitamin_a_mcg` in retinol *activity* equivalents
   (the stored USDA definition, US DRI reference) and `vitamin_a_re_mcg` computed in retinol
   equivalents (the EFSA definition, EFSA reference). Showing both percentages side by side may
   confuse; the app may want to show one and keep the other on the nutrient's page.
5. **Niacin's percentage is a floor** (equivalents against preformed niacin), and **tryptophan is
   not added into it**. The note says so; the app should carry the note.
6. **Caffeine and alcohol have no reference**, by the owner's rule. If a ceiling is ever wanted,
   it belongs in the table as its own `kind`, never in the app.

## The micronutrients page and the family pages (2026-12-23)

Both read `member_nutrients` for the day; the overall number on the page stays the app's own (`MicroCoverage`, the practice's targets).
`Core/Nutrition/FamilyDigest.swift` (pure, tested) counts a family:

- two or more nutrients with an official reference: "N of M on target" (100 % or more of the reference), M = the referenced ones; the
  others of the family are listed apart, with amounts and no percentage;
- otherwise (none, or choline alone): "N of M measured";
- nothing measured: "No data", never "0 on target".

Rows are sorted by share, lowest first, then measured without a share, then no data. The day's mean on a family page is
`NutrientShelf.share` (each share capped at 100, no data left out). The omega-3 / omega-6 figures stand on the fatty acids page.

## Every nutrient drawn, and the fields they float in (2026-12-24, after build 92)

**One drawing for every nutrient**, balls and bars (`NutrientModel`): each atom but hydrogen a ball (carbon small, the others large, with their
letter where there is room), each bond a bar. `NutrientStructures.drawing(for:)` takes the database's key or the catalogue's.

| Drawn as | How many | Where |
|---|---|---|
| Its own structure | 96 molecules (89 nutrients under their own key, 7 that only stand for a sum) | `NutrientSkeletonData`, source in `tools/molecules/structures.tsv` |
| Its element with its electron shells | 19 minerals | `NutrientStructures.elements` |
| One molecule standing for several counted together | 25 sums, forms and totals (saturated fat → palmitic acid, polyols → sorbitol, 18:1 trans → elaidic acid…) | `NutrientStructures.standsFor`; the page says "Drawn here: …" |
| A mark | 8: energy twice, two ratios, protein, fat, carbohydrate, ash | `NutrientStructures.marks` |

`tools/molecules/build.py` checks each drawing against its SMILES (stereochemistry included) and its formula, and lays out a new one
(`--write`, needs `pip install rdkit`). ChEBI writes some aromatic nitrogens without their hydrogen; the two concerned (tryptophan, theobromine)
carry it in the table. Vitamin K2 is MK-4, folate is folic acid, B12 is cyanocobalamin (its layout is our own: RDKit tangles it).

**The fields** (`NutrientFieldCast` who, `NutrientFieldLayout` where, `NutrientFieldView` the one canvas):

- the micronutrients page floats 73: all vitamins, 19 minerals, 8 fatty acids, 20 amino acids, 6 carotenoids, 7 compounds. Not there, but on
  their family's page: the finer forms of a nutrient that floats already (tocotrienols, D2, single saturated acids… `finerForms`);
- a family's page floats all of its members (23, 19, 28, 20, 6, 7); a card floats 6 to 9 of its own behind its words;
- nobody is dropped, cut or laid on another: the whole field is made smaller until the last one has its room; the title is kept clear. On a card
  what comes under the words is at 8 % white, so that they keep 4.5 to 1.
- 24 pictures a second (15 on a card), half of it in Low Power Mode, at rest off screen, in the background and with Reduce Motion
  (`LivingClock`). Laid out once a size and kept.

Each row of a family's page carries the nutrient's own model (64 by 56 points, a long chain lying from corner to corner). Every nutrient's page
has the same order: its model, large and alive; today against the reference; the days before; what brought it; what it is.
