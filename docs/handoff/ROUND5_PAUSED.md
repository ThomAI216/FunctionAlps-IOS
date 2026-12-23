# Food round 5: the second lot

The first lot (supplements, wheel, films, drinks, food day, Home card, meal pages) was merged on 23 December. What follows is the note from the pause.

**Do not `git merge` the paused parts:** the save point made them ancestors of this branch, so a merge brings nothing. Bring each one
as a diff from its own starting point: `git diff $(git merge-base <part> 9fecf12) <part> | git apply -3`.

Paused by the owner to keep his session budget. Nothing below is applied to the database, deployed, on `main` or on TestFlight.
**Go given by the owner (23 December):** send what is finished to TestFlight, internal testers, after the other conversation's build
(`1a97410`), when it costs few tokens. External testers: not asked for this build.

This branch ends with a save point: its tree is the merged part; the parts below are its other parents, so nothing is lost.
Continue from the save point's first parent with real merges, then merge the save point with `-s ours`.

| Part | Commit | State |
|---|---|---|
| Merged: supplements engine and page, drinks, food-day drawing, Home fuel card, nutrient data | first parent | type check of the merge never answered |
| Supplements outside the wheel, Home capsule | be2fdb0 | type check 0 errors; 159 of 160 tests pass (the Bristol image, Linux only) |
| Explainer films | 02103bc | three last fixes written, not checked |
| Meal pages | 77cc5ae | type check 0 errors, tests not run; has its own copy of the day drawing: keep the merged one |
| Kitchen, recipes | c6e283c | photo consent still to change (below) |
| All nutrients: card, pages, structures | ad7d43a | half done |
| Foods lifted off the plate | f26a1f7 | half done |

## First lot, in this order
1. Merge suppwheel, explain, then meal if its tests pass. Keep suppwheel's `SupplementWheelCard`; both sides in `SupplementService` and
   the migration map; `page` in `HomeSupplementMoment` goes to `.supplements`; keep every look in `FuelScene`; `ExplainSpot(.foodDay)` stays after `YourDayCard`.
2. Merge `origin/main` (new bar, Profile, Library, widgets): 3 conflicts were seen on 23 December.
3. Merge `docs/handoff/strings/*.json` into the catalogue (en, fr), drop unused keys, then delete `docs/handoff`.
4. Type check, tests. Unconfirmed: the Bristol image test fails on Linux only.
5. Database: run the new migrations together on a local Postgres, then BEGIN/ROLLBACK on CM OS, apply, seed the timings, security advisors.
   `20261223120000` must not schedule `supplement-learned-refresh`: the signed health consent excludes research, even anonymised.
6. Push this branch with `[food-screens] [home-screens]`, look at the pictures, then `main` (ask), then `release/testflight`.

## Second lot
Kitchen, nutrients card, lifted foods, the planned-meal card on top of Food, Orbi asking about supplements, drinks on Home and on the wheel
(`dependencies.drinks.caffeineTimes`; skip a coffee within 15 minutes of a ticked caffeine supplement, never count it in "x of y taken").

Decisions of the owner not built yet:
- How did it go: slider style; past answers in a thin coloured card with white dots. Macros written in their colour, no dot before the word.
- Nutrients: one card of fully coloured rows with white bars; a row opens in its colour; amino acids green, carotenoids orange, the others plum.
- Drinks: count in espressos (flat white = two and a little milk); published averages for matcha and mate; what matters is the hour against bedtime.
  Nothing may say "only you see this": staff can read drinks, alcohol included.
- Kitchen photos: a recorded, optional, withdrawable consent `kitchen_photo_ai` (feature_consent, `record_consent`), checked by the server with
  `member_has_kitchen_photo_consent()`; `agreed: true` in the request is not enough. Its text, the function and the publishing migration
  (privacy v14, AI notice v9) are still to write.

Privacy text: `docs/legal/food-2026-12` (live v13/v8 plus the food passages, en and fr). The owner reads it before it is published.
