// supplement-identify — serves ./identify.ts (the reading, the sources and the order live beside it, unit-tested).
// verify_jwt stays ON (not in NO_JWT). Works without AI; the model needs FOOD_LIFE_AI_ENABLED, and `can_search`
// what supplement-research needs. No photo ever reaches it, and no line, name or barcode is logged.
import { claudeFor } from "../_shared/orbi-anthropic.ts"
import { memberDoor } from "../food-day/http.ts"
import { LIMITS, runIdentify } from "./identify.ts"

Deno.serve(memberDoor("supplement-identify", LIMITS.bodyChars, async (body, db, userId) => runIdentify(body, db, { claude: await claudeFor(db, userId) })))
