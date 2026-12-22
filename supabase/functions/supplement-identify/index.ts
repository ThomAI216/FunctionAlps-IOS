// supplement-identify — serves ./identify.ts (the reading, the sources and the order live beside it, unit-tested).
// verify_jwt stays ON (not in NO_JWT). Works without AI; the model needs FOOD_LIFE_AI_ENABLED, the web search
// SUPPLEMENT_WEB_SEARCH_ENABLED and EXA_API_KEY. No photo ever reaches it, and no line, name or barcode is logged.
import { memberDoor } from "../food-day/http.ts"
import { LIMITS, runIdentify } from "./identify.ts"

Deno.serve(memberDoor("supplement-identify", LIMITS.bodyChars, (body, db) => runIdentify(body, db)))
