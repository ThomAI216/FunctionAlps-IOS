// food-day — serves ./day.ts (the rules live in ./rhythm.ts, unit-tested). verify_jwt stays ON (not in NO_JWT).
// No AI and no writes: every read is the signed-in member's own. Contract: docs/FOOD_LIFE.md.
import { BODY_CHARS, runFoodDay } from "./day.ts"
import { memberDoor } from "./http.ts"

Deno.serve(memberDoor("food-day", BODY_CHARS, (body, db) => runFoodDay(body, db)))
