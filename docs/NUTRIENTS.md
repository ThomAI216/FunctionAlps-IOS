# Every nutrient, one shape (owner, 2026-12-23)

The app showed 21 nutrients. The database stores 141 and real meals already carry up to 121 of
them. This is the contract that makes all of them available to the app, for one meal and for one
day, in the same shape: `member_nutrients()`.

Read with it: `docs/MEAL_DIGESTION.md` (same house style), `/tmp/.../NUTRIENTS.md` (the owner's ask).

> Status of this file: the shape below is frozen (the app is built against it). The numbers,
> references and the clinician notes are in the sections after it.

---

## 1. The one function

```sql
public.member_nutrients(p_meal uuid default null, p_day date default null, p_locale text default null)
  returns jsonb            -- stable, security definer, authenticated only
```

* Exactly one of `p_meal` / `p_day` (both null, or both set → `22023`).
* `p_meal` must be one of the caller's own meals; another member's id returns `null` (not an
  error, and nothing about it leaks). No member session → `42501`, like every other `member_*`.
* `p_day` is a calendar day in `Europe/Zurich`, the same day boundary the rest of the food part
  uses. A day with no meal returns the full shape with every nutrient at `no_data`.
* `p_locale` `'en'` | `'fr'`; null → the member's `nb_patient_app_profiles.locale`, then `'en'`.

A companion, static and cacheable (no member rows, same guard):

```sql
public.member_nutrient_catalogue(p_locale text default null) returns jsonb
```

It carries what never changes with the meal: the groups, and for all 141 nutrients the name, the
one-sentence `about`, the clinician text where `nb_micronutrient_library` has one, and the
reference intake with its source. The app fetches it once per locale and keeps it.

## 2. The shape

```jsonc
{
  "scope": "meal",                  // "meal" | "day"
  "meal_id": "…uuid…",              // null for a day
  "day": "2026-12-23",              // the meal's own day too
  "locale": "en",
  "meals": 3,                       // meals in scope
  "analysed_meals": 3,              // of those, analysis finished (the rest say nothing)
  "keys_with_data": 112,            // nutrient keys with a value in scope

  // The micronutrient score, exactly as the app computes it today (Core/Nutrition/MicroCoverage).
  // null when no scored nutrient has a value: "no data", never 0.
  "score": { "percent": 61, "included": 17, "total": 21, "sex": "female" },

  // "N of M measured", as MicroPresence.summary: how much of the food catalogue the meal measured.
  "measured": { "measured": 29, "tracked": 34 },   // null when nothing measured

  // The four numbers the owner wants at the top. Each is a full nutrient line (section 2.2),
  // so the app draws them with the same code as a row. null inside when the meal has no data.
  "omega": {
    "omega3_g":  { … },             // omega3_total_g, the catalogue's own definition
    "omega6_g":  { … },
    "ratio":     { "key": "omega6_omega3_ratio", "amount": 4.3, "unit": "ratio", … },
    "epa_dha_mg":{ … }
  },

  "groups": [ { … group … } ],      // always all 11, in `rank` order, never filtered

  "generated_at": "2026-12-23T18:02:11Z"
}
```

### 2.1 A group

```jsonc
{
  "code": "vitamin",
  "rank": 1,                        // stable display order, section 3
  "tint": "vitamins",               // the app's colour name, section 3
  "name": "Vitamins",               // localised
  "coverage": {
    "with_data": 21,                // nutrients of the group with a value in scope
    "total": 29,
    "percent": 72,                  // with_data / total, rounded — a data count, NOT a health number
    "scored": 7,                    // of those, how many have an adult reference (a % to show)
    "reference_percent": 54         // mean of the lines' capped `percent`, over `scored`; null if scored = 0
  },
  "nutrients": [ { … line … } ]     // every nutrient of the group, `order` ascending
}
```

`coverage.percent` is "how much of this group the meal has numbers for", and the app must word it
that way. `coverage.reference_percent` is the only fill a group bar may show as nutrition, and it
is null for amino acids, carotenoids and most fatty acids, because they have no reference.

### 2.2 A nutrient line

```jsonc
{
  "key": "vitamin_c_mg",
  "name": "Vitamin C",              // localised, section 4
  "unit": "mg",                     // from nb_nutrients, never converted
  "order": 72,                      // nb_nutrients.sort_order
  "computed": false,                // true = derived by the catalogue (omega totals, ratios, vitamin A RE)

  "amount": 48.2,                   // null ⇔ no_data
  "no_data": false,                 // true = this meal/day has no value for it: show "No data"

  "percent": 51,                    // amount / reference.amount, uncapped, rounded; null without a reference
  "reference": {                    // null when no recognised adult reference exists
    "amount": 95,
    "unit": "mg",
    "kind": "PRI",                  // PRI | AI | AR | RI | average (section 5)
    "basis": "reference_intake",    // reference_intake | adequate_intake | average_requirement
                                    //   | reference_range | population_average
    "set": "efsa_drv_2017",
    "sex": "female",                // the row used: "female" | "male" | "any"
    "life_stage": "adult",          // e.g. adult_25_plus, adult_premenopausal, adult_phytate_600
    "citation": "EFSA DRV summary report 2017, Table 11 (females, vitamins) p.74",
    "note": null
  },

  // Why a number may be incomplete — the same facts MicroPresence shows today.
  "presence": "measured",           // measured | partial | some_foods_missing | not_in_food_data | no_data
  "meals_with_value": 3,            // of `analysed_meals`
  "has_text": true                  // the catalogue has an `about` or clinician text: the row opens a page
}
```

Rules the shape enforces, so the app never has to decide:

* `amount` is `null`, not `0`, when nothing was measured. A measured zero is `0`.
* `percent` exists **only** where `reference` exists. Nothing else carries a percentage.
* `percent` is not capped (a meal can be 180 % of a day's reference); the score caps at 100 %
  internally, as it does today.
* No status, no band, no colour, no "low", no advice. Numbers, units, references.

## 3. The groups, in order

| rank | code | tint | n | has references? |
|---|---|---|---|---|
| 1 | `vitamin` | vitamins (violet) | 29 | 13 of 29 |
| 2 | `mineral` | minerals (teal) | 19 | 15 of 19 |
| 3 | `amino_acid` | aminoAcids (green) | 20 | none |
| 4 | `fatty_acid` | fattyAcids (burnt orange) | 29 | ALA, LA, EPA+DHA only |
| 5 | `carotenoid` | carotenoids (amber) | 7 | none |
| 6 | `other` | compounds (indigo) | 5 | choline only |
| 7 | `carbohydrate` | carbs (blue) | 10 | sugars (range, not a target) |
| 8 | `fat_class` | fat | 6 | SFA, trans (ranges) |
| 9 | `fibre` | fibre (sage) | 3 | total fibre 25 g |
| 10 | `energy_macro` | kcal | 7 | energy, protein, water |
| 11 | `omega_metric` | omega | 6 | EPA+DHA, the ratio has none |

Ranks 7 to 11 are already on the meal page as macros; they are in the payload so that one page can
show everything, and so the day view can list them. The app may collapse them.

## 4. Names and the one sentence

See section "Names" below.

## 5. References — what is a reference and what is not

See section "References" below.

## 6. What a clinician should check

See the last section.
