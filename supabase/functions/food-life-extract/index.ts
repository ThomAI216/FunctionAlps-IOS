// food-life-extract — serves ./extract.ts (gates, prompt, parse and merge live there and in ../food-day, unit-tested).
// verify_jwt stays ON (not in NO_JWT). NOT LIVE: without the secret FOOD_LIFE_AI_ENABLED=true and the limit RPC it refuses.
import { memberDoor } from "../food-day/http.ts"
import { LIMITS, runExtract } from "./extract.ts"

Deno.serve(memberDoor("food-life-extract", LIMITS.bodyChars, (body, db, userId) => runExtract(body, db, { userId })))
