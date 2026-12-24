// kitchen-photo — serves ./photo.ts (gates and run), ./read.ts (prompts and checks) and ./openai.ts (the call), unit-tested.
// verify_jwt stays ON (not in NO_JWT). Live since 2026-12-24; without the secret KITCHEN_PHOTO_ENABLED=true and the RPC member_food_names
// (migration 20261223123000) it refuses.
import { memberDoor } from "../food-day/http.ts"
import { LIMITS, runKitchenPhoto } from "./photo.ts"

Deno.serve(memberDoor("kitchen-photo", LIMITS.bodyChars, (body, db) => runKitchenPhoto(body, db)))
