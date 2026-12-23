// menu-scan — serves ./scan.ts (gates, prompt, parse and the fit live there, in ./exclusions.ts and in ../food-day,
// unit-tested). verify_jwt stays ON (not in NO_JWT). NOT LIVE: without the secret FOOD_LIFE_AI_ENABLED=true and the RPCs
// member_ai_take and member_menu_avoid it refuses.
import { memberDoor } from "../food-day/http.ts"
import { LIMITS, runMenuScan } from "./scan.ts"

Deno.serve(memberDoor("menu-scan", LIMITS.bodyChars, (body, db, userId) => runMenuScan(body, db, { userId })))
