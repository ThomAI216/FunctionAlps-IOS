// transcribe-audio — serves ./transcribe.ts. verify_jwt is OFF in production (NO_JWT in .github/workflows/deploy-edge-functions.yml), so the login is
// checked HERE: until 2026-12-28 nobody checked it, and anybody could have their recordings written down on our key.
import { takeOne } from "../_shared/ai-count.ts"
import { memberDoor } from "../food-day/http.ts"
import { LIMITS, transcribe } from "./transcribe.ts"

Deno.serve(memberDoor("transcribe-audio", LIMITS.bodyChars, (body, db) => transcribe(body, () => takeOne(db, "voice"))))
